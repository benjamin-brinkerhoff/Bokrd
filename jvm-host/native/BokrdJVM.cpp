/*
 * Adapted from Kototoro (https://github.com/Kototoro-app/Kototoro)
 * iosApp/Native/KototoroJVM.cpp — Licensed under the Apache License, Version 2.0.
 *
 * Manages a single process-wide OpenJDK Mobile Zero JavaVM instance for Bokrd+
 * and exposes a small UTF-16 JSON C ABI to Swift (BokrdJvmHost).
 */

#include "BokrdJVM.h"

#include <cstdlib>
#include <cstring>

#if BOKRD_HAS_JVM
#include <jni.h>
#include <fstream>
#include <limits>
#include <mutex>
#include <string>
#include <vector>

namespace {
JavaVM *g_vm = nullptr;
std::mutex g_vm_mutex;
std::string g_vm_home;
std::string g_vm_classpath;
std::vector<std::string> g_vm_options;
bool g_vm_attempted = false;

jclass g_bridge_class = nullptr;
jmethodID g_load_jar_method = nullptr;
jmethodID g_dispatch_method = nullptr;
jmethodID g_runtime_info_method = nullptr;

void report(char **error, const std::string &message) {
    if (error == nullptr) return;
    *error = static_cast<char *>(std::malloc(message.size() + 1));
    if (*error != nullptr) std::memcpy(*error, message.c_str(), message.size() + 1);
}

// JNI environments and local references belong to a thread, never to a shared object.
class Environment {
    JavaVM *owner = nullptr;
public:
    JNIEnv *value = nullptr;
    bool attached = false;

    Environment() {
        {
            std::lock_guard<std::mutex> lock(g_vm_mutex);
            owner = g_vm;
        }
        if (owner == nullptr) return;
        const jint status = owner->GetEnv(reinterpret_cast<void **>(&value), JNI_VERSION_1_8);
        if (status == JNI_EDETACHED) {
            attached = owner->AttachCurrentThreadAsDaemon(reinterpret_cast<void **>(&value), nullptr) == JNI_OK;
            if (!attached) value = nullptr;
        } else if (status != JNI_OK) {
            value = nullptr;
        }
        if (value != nullptr && value->PushLocalFrame(32) < 0) {
            value->ExceptionClear();
            if (attached) owner->DetachCurrentThread();
            attached = false;
            value = nullptr;
        }
    }

    ~Environment() {
        if (value != nullptr) value->PopLocalFrame(nullptr);
        if (attached) owner->DetachCurrentThread();
    }
};

std::string exception_message(JNIEnv *env) {
    jthrowable exception = env->ExceptionOccurred();
    if (exception == nullptr) return "Java operation failed";
    env->ExceptionClear();
    jclass type = env->GetObjectClass(exception);
    jmethodID describe = env->GetMethodID(type, "toString", "()Ljava/lang/String;");
    auto description = describe == nullptr ? nullptr :
        static_cast<jstring>(env->CallObjectMethod(exception, describe));
    if (description == nullptr || env->ExceptionCheck()) {
        env->ExceptionClear();
        return "Unable to describe Java exception";
    }
    // NewStringUTF/GetStringUTFChars use modified UTF-8, which is not Swift's UTF-8 encoding.
    jclass string_type = env->FindClass("java/lang/String");
    if (string_type == nullptr) {
        env->ExceptionClear();
        return "Unable to load java/lang/String";
    }
    jmethodID encode = env->GetMethodID(string_type, "getBytes", "(Ljava/lang/String;)[B");
    jstring charset = encode == nullptr ? nullptr : env->NewStringUTF("UTF-8");
    auto bytes = encode == nullptr ? nullptr :
        static_cast<jbyteArray>(env->CallObjectMethod(description, encode, charset));
    if (bytes == nullptr || env->ExceptionCheck()) {
        env->ExceptionClear();
        return "Unable to encode Java exception";
    }
    std::string message(static_cast<size_t>(env->GetArrayLength(bytes)), '\0');
    env->GetByteArrayRegion(bytes, 0, static_cast<jsize>(message.size()),
                            reinterpret_cast<jbyte *>(message.data()));
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
        return "Unable to copy Java exception";
    }
    return message;
}

bool valid_text(const uint16_t *text, size_t length) {
    return (text != nullptr || length == 0) && length <= static_cast<size_t>(std::numeric_limits<jsize>::max());
}

jstring java_string(JNIEnv *env, const uint16_t *text, size_t length) {
    static const jchar empty = 0;
    return env->NewString(text == nullptr ? &empty : reinterpret_cast<const jchar *>(text),
                          static_cast<jsize>(length));
}

int copy_jstring(JNIEnv *env, jstring output, uint16_t **response, size_t *response_length, char **error) {
    if (output == nullptr || env->ExceptionCheck()) {
        report(error, exception_message(env));
        return -1;
    }
    const jsize length = env->GetStringLength(output);
    auto *buffer = static_cast<uint16_t *>(std::malloc((static_cast<size_t>(length) + 1) * sizeof(uint16_t)));
    if (buffer == nullptr) {
        report(error, "Unable to allocate response buffer");
        return -1;
    }
    env->GetStringRegion(output, 0, length, reinterpret_cast<jchar *>(buffer));
    if (env->ExceptionCheck()) {
        std::free(buffer);
        report(error, exception_message(env));
        return -1;
    }
    buffer[length] = 0;
    *response = buffer;
    *response_length = static_cast<size_t>(length);
    return 0;
}

bool resolve_bridge_locked(JNIEnv *env, char **error) {
    if (g_bridge_class != nullptr) return true;
    jclass local = env->FindClass("app/bokrd/jvmhost/BokrdHostBridge");
    if (local == nullptr || env->ExceptionCheck()) {
        report(error, exception_message(env));
        return false;
    }
    jmethodID load_jar = env->GetStaticMethodID(
        local, "loadExtensionJar", "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;");
    jmethodID dispatch = load_jar == nullptr ? nullptr : env->GetStaticMethodID(
        local, "dispatch", "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;");
    jmethodID info = dispatch == nullptr ? nullptr : env->GetStaticMethodID(
        local, "runtimeInfo", "()Ljava/lang/String;");
    if (info == nullptr || env->ExceptionCheck()) {
        report(error, exception_message(env));
        return false;
    }
    auto global = static_cast<jclass>(env->NewGlobalRef(local));
    if (global == nullptr) {
        report(error, "Unable to retain BokrdHostBridge class reference");
        return false;
    }
    g_bridge_class = global;
    g_load_jar_method = load_jar;
    g_dispatch_method = dispatch;
    g_runtime_info_method = info;
    return true;
}
} // namespace

int bokrd_vm_available(void) { return 1; }

int bokrd_vm_start(const char *java_home, const char *classpath,
                   const char *const *additional_options, size_t option_count, char **error) {
    if (error != nullptr) *error = nullptr;
    if (java_home == nullptr || classpath == nullptr || option_count > 64 ||
        (option_count > 0 && additional_options == nullptr)) {
        report(error, "Java home and classpath are required");
        return -1;
    }
    std::lock_guard<std::mutex> lock(g_vm_mutex);
    std::vector<std::string> extra;
    for (size_t index = 0; index < option_count; ++index) {
        if (additional_options[index] == nullptr) {
            report(error, "Null JVM option");
            return -1;
        }
        extra.emplace_back(additional_options[index]);
    }
    if (g_vm != nullptr) {
        if (g_vm_home == java_home && g_vm_classpath == classpath && g_vm_options == extra) return 0;
        report(error, "The process already owns a JVM with a different configuration");
        return -1;
    }
    if (g_vm_attempted) {
        report(error, "JVM initialization previously failed; restart the app before retrying");
        return -1;
    }
    if (!std::ifstream(std::string(java_home) + "/lib/modules").good()) {
        report(error, "Bundled JVM module image (jre/lib/modules) is missing or unreadable");
        return -1;
    }
    // OpenJDK Mobile uses JAVA_HOME while resolving its statically linked module image.
    setenv("JAVA_HOME", java_home, 1);
    std::string home_option = std::string("-Djava.home=") + java_home;
    std::string path_option = std::string("-Djava.class.path=") + classpath;
    std::vector<JavaVMOption> options = {
        {home_option.data(), nullptr},
        {path_option.data(), nullptr},
        {const_cast<char *>("-Xrs"), nullptr},
        {const_cast<char *>("-Xms16m"), nullptr},
        {const_cast<char *>("-Xmx128m"), nullptr},
        {const_cast<char *>("-Xss512k"), nullptr},
        {const_cast<char *>("-Djava.awt.headless=true"), nullptr},
        {const_cast<char *>("-Dfile.encoding=UTF-8"), nullptr},
    };
    for (auto &option : extra) options.push_back({option.data(), nullptr});

    JavaVMInitArgs arguments{};
    arguments.version = JNI_VERSION_1_8;
    arguments.nOptions = static_cast<jint>(options.size());
    arguments.options = options.data();
    arguments.ignoreUnrecognized = JNI_FALSE;

    JNIEnv *env = nullptr;
    g_vm_attempted = true;
    const jint status = JNI_CreateJavaVM(&g_vm, reinterpret_cast<void **>(&env), &arguments);
    if (status != JNI_OK || g_vm == nullptr || env == nullptr) {
        g_vm = nullptr;
        report(error, "JNI_CreateJavaVM failed: " + std::to_string(status));
        return -1;
    }
    if (!resolve_bridge_locked(env, error)) {
        g_vm->DetachCurrentThread();
        return -1;
    }
    g_vm_home = java_home;
    g_vm_classpath = classpath;
    g_vm_options = extra;
    g_vm->DetachCurrentThread();
    return 0;
}

int bokrd_host_load_jar(const uint16_t *package_key, size_t package_key_length,
                        const uint16_t *jar_path, size_t jar_path_length,
                        uint16_t **response, size_t *response_length, char **error) {
    if (error != nullptr) *error = nullptr;
    if (response != nullptr) *response = nullptr;
    if (response_length != nullptr) *response_length = 0;
    if (response == nullptr || response_length == nullptr ||
        !valid_text(package_key, package_key_length) || !valid_text(jar_path, jar_path_length)) {
        report(error, "Invalid loadExtensionJar arguments");
        return -1;
    }
    Environment thread;
    JNIEnv *env = thread.value;
    if (env == nullptr || g_bridge_class == nullptr || g_load_jar_method == nullptr) {
        report(error, "Embedded JVM is not started");
        return -1;
    }
    jstring key = java_string(env, package_key, package_key_length);
    jstring path = key == nullptr ? nullptr : java_string(env, jar_path, jar_path_length);
    if (path == nullptr || env->ExceptionCheck()) {
        report(error, exception_message(env));
        return -1;
    }
    auto output = static_cast<jstring>(env->CallStaticObjectMethod(g_bridge_class, g_load_jar_method, key, path));
    return copy_jstring(env, output, response, response_length, error);
}

int bokrd_host_dispatch(const uint16_t *action, size_t action_length,
                        const uint16_t *payload, size_t payload_length,
                        uint16_t **response, size_t *response_length, char **error) {
    if (error != nullptr) *error = nullptr;
    if (response != nullptr) *response = nullptr;
    if (response_length != nullptr) *response_length = 0;
    if (response == nullptr || response_length == nullptr ||
        !valid_text(action, action_length) || !valid_text(payload, payload_length)) {
        report(error, "Invalid dispatch arguments");
        return -1;
    }
    Environment thread;
    JNIEnv *env = thread.value;
    if (env == nullptr || g_bridge_class == nullptr || g_dispatch_method == nullptr) {
        report(error, "Embedded JVM is not started");
        return -1;
    }
    jstring action_str = java_string(env, action, action_length);
    jstring payload_str = action_str == nullptr ? nullptr : java_string(env, payload, payload_length);
    if (payload_str == nullptr || env->ExceptionCheck()) {
        report(error, exception_message(env));
        return -1;
    }
    auto output = static_cast<jstring>(env->CallStaticObjectMethod(g_bridge_class, g_dispatch_method, action_str, payload_str));
    return copy_jstring(env, output, response, response_length, error);
}

int bokrd_host_runtime_info(uint16_t **response, size_t *response_length, char **error) {
    if (error != nullptr) *error = nullptr;
    if (response != nullptr) *response = nullptr;
    if (response_length != nullptr) *response_length = 0;
    if (response == nullptr || response_length == nullptr) {
        report(error, "Invalid runtimeInfo arguments");
        return -1;
    }
    Environment thread;
    JNIEnv *env = thread.value;
    if (env == nullptr || g_bridge_class == nullptr || g_runtime_info_method == nullptr) {
        report(error, "Embedded JVM is not started");
        return -1;
    }
    auto output = static_cast<jstring>(env->CallStaticObjectMethod(g_bridge_class, g_runtime_info_method));
    return copy_jstring(env, output, response, response_length, error);
}

#else
static void unavailable(char **error) {
    if (error != nullptr) *error = strdup("Embedded JVM is not included in this build");
}
int bokrd_vm_available(void) { return 0; }
int bokrd_vm_start(const char *, const char *, const char *const *, size_t, char **error) {
    unavailable(error);
    return -1;
}
int bokrd_host_load_jar(const uint16_t *, size_t, const uint16_t *, size_t,
                        uint16_t **response, size_t *length, char **error) {
    if (response != nullptr) *response = nullptr;
    if (length != nullptr) *length = 0;
    unavailable(error);
    return -1;
}
int bokrd_host_dispatch(const uint16_t *, size_t, const uint16_t *, size_t,
                        uint16_t **response, size_t *length, char **error) {
    if (response != nullptr) *response = nullptr;
    if (length != nullptr) *length = 0;
    unavailable(error);
    return -1;
}
int bokrd_host_runtime_info(uint16_t **response, size_t *length, char **error) {
    if (response != nullptr) *response = nullptr;
    if (length != nullptr) *length = 0;
    unavailable(error);
    return -1;
}
#endif

void bokrd_free(void *memory) { std::free(memory); }
