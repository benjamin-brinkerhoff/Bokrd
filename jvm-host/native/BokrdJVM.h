#ifndef BOKRD_JVM_H
#define BOKRD_JVM_H

/*
 * Adapted from Kototoro (https://github.com/Kototoro-app/Kototoro)
 * iosApp/Native/include/KototoroJVM.h — Licensed under the Apache License, Version 2.0.
 */

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

int bokrd_vm_available(void);

/* Starts the embedded OpenJDK Mobile Zero VM once per process. A second distinct config is rejected. */
int bokrd_vm_start(const char *java_home, const char *classpath,
                   const char *const *additional_options, size_t option_count, char **error);

/* Invokes app.bokrd.jvmhost.BokrdHostBridge.loadExtensionJar(packageKey, jarPath). */
int bokrd_host_load_jar(const uint16_t *package_key, size_t package_key_length,
                        const uint16_t *jar_path, size_t jar_path_length,
                        uint16_t **response, size_t *response_length, char **error);

/* Invokes app.bokrd.jvmhost.BokrdHostBridge.dispatch(action, payloadJson). */
int bokrd_host_dispatch(const uint16_t *action, size_t action_length,
                        const uint16_t *payload, size_t payload_length,
                        uint16_t **response, size_t *response_length, char **error);

/* Invokes app.bokrd.jvmhost.BokrdHostBridge.runtimeInfo(). */
int bokrd_host_runtime_info(uint16_t **response, size_t *response_length, char **error);

void bokrd_free(void *memory);

#ifdef __cplusplus
}
#endif
#endif
