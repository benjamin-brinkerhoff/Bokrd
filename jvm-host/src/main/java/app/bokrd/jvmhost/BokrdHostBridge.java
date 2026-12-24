package app.bokrd.jvmhost;

import java.io.File;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.net.URL;
import java.net.URLClassLoader;
import java.util.ArrayList;
import java.util.Enumeration;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.concurrent.ConcurrentHashMap;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;

/**
 * Entry point invoked from Swift (BokrdJvmHost) over JNI inside Bokrd+.
 *
 * Isolates each installed third-party extension JAR in its own URLClassLoader
 * while sharing the bundled JVM runtime libraries (OkHttp, Okio, Jsoup,
 * Kotlin stdlib, kotlinx.coroutines, kotlinx.serialization) from the parent classloader.
 */
public final class BokrdHostBridge {
    private static final Map<String, URLClassLoader> LOADERS = new ConcurrentHashMap<>();
    private static final Map<String, List<Long>> PACKAGE_SOURCES = new ConcurrentHashMap<>();
    private static final Map<Long, SourceRecord> SOURCES = new ConcurrentHashMap<>();

    private static final class SourceRecord {
        final long id;
        final String packageKey;
        final String name;
        final String lang;
        final String baseUrl;
        final boolean supportsLatest;
        final String className;
        final Object instance;

        SourceRecord(long id, String packageKey, String name, String lang, String baseUrl,
                     boolean supportsLatest, String className, Object instance) {
            this.id = id;
            this.packageKey = packageKey;
            this.name = name;
            this.lang = lang;
            this.baseUrl = baseUrl;
            this.supportsLatest = supportsLatest;
            this.className = className;
            this.instance = instance;
        }
    }

    private BokrdHostBridge() {}

    /**
     * Registers and loads an extension JAR file under the given package key,
     * scanning its classes for Tachiyomi/Mihon/NovelSourcery sources and factories.
     */
    public static String loadExtensionJar(String packageKey, String jarPath) {
        try {
            File file = new File(jarPath);
            if (!file.exists()) {
                return jsonError("JAR file not found: " + jarPath);
            }
            unloadInternal(packageKey);

            URL[] urls = new URL[] { file.toURI().toURL() };
            URLClassLoader loader = new URLClassLoader(urls, BokrdHostBridge.class.getClassLoader());
            LOADERS.put(packageKey, loader);

            List<SourceRecord> discovered = new ArrayList<>();
            List<String> classNames = collectClassNames(file);
            List<String> warnings = new ArrayList<>();

            for (String className : classNames) {
                try {
                    Class<?> cls = Class.forName(className, false, loader);
                    if (cls.isInterface() || cls.isEnum() || cls.isAnnotation()) continue;
                    if (java.lang.reflect.Modifier.isAbstract(cls.getModifiers())) continue;

                    boolean isFactory = implementsOrExtends(cls, "eu.kanade.tachiyomi.source.SourceFactory");
                    boolean isSource = implementsOrExtends(cls, "eu.kanade.tachiyomi.source.Source")
                        || implementsOrExtends(cls, "eu.kanade.tachiyomi.source.online.HttpSource")
                        || implementsOrExtends(cls, "eu.kanade.tachiyomi.source.CatalogueSource");

                    if (!isFactory && !isSource) continue;

                    Constructor<?> ctor;
                    try {
                        ctor = cls.getDeclaredConstructor();
                    } catch (NoSuchMethodException ignored) {
                        continue;
                    }
                    ctor.setAccessible(true);
                    Object obj = ctor.newInstance();

                    if (isFactory) {
                        Method createSources = obj.getClass().getMethod("createSources");
                        Object listObj = createSources.invoke(obj);
                        if (listObj instanceof Iterable<?>) {
                            for (Object src : (Iterable<?>) listObj) {
                                if (src != null) {
                                    discovered.add(describeSource(packageKey, src));
                                }
                            }
                        }
                    } else {
                        discovered.add(describeSource(packageKey, obj));
                    }
                } catch (Throwable t) {
                    if (warnings.size() < 5) {
                        warnings.add(className + ": " + t.getClass().getSimpleName()
                            + (t.getMessage() != null ? " (" + t.getMessage() + ")" : ""));
                    }
                }
            }

            List<Long> ids = new ArrayList<>();
            StringBuilder sourcesJson = new StringBuilder("[");
            for (int i = 0; i < discovered.size(); i++) {
                SourceRecord rec = discovered.get(i);
                SOURCES.put(rec.id, rec);
                ids.add(rec.id);
                if (i > 0) sourcesJson.append(',');
                sourcesJson.append("{\"id\":").append(rec.id)
                    .append(",\"name\":\"").append(escape(rec.name)).append('"')
                    .append(",\"lang\":\"").append(escape(rec.lang)).append('"')
                    .append(",\"baseUrl\":\"").append(escape(rec.baseUrl)).append('"')
                    .append(",\"supportsLatest\":").append(rec.supportsLatest)
                    .append(",\"className\":\"").append(escape(rec.className)).append("\"}");
            }
            sourcesJson.append(']');
            PACKAGE_SOURCES.put(packageKey, ids);

            StringBuilder warnJson = new StringBuilder("[");
            for (int i = 0; i < warnings.size(); i++) {
                if (i > 0) warnJson.append(',');
                warnJson.append('"').append(escape(warnings.get(i))).append('"');
            }
            warnJson.append(']');

            return "{\"ok\":true"
                + ",\"package\":\"" + escape(packageKey) + "\""
                + ",\"jar\":\"" + escape(file.getName()) + "\""
                + ",\"scannedClasses\":" + classNames.size()
                + ",\"sources\":" + sourcesJson
                + ",\"warnings\":" + warnJson
                + "}";
        } catch (Throwable t) {
            return jsonError(t.getClass().getSimpleName() + ": " + t.getMessage());
        }
    }

    /**
     * Generic request dispatcher for runtime introspection, JAR management, and source execution.
     */
    public static String dispatch(String action, String payloadJson) {
        if (action == null) {
            return jsonError("Missing action");
        }
        switch (action) {
            case "runtimeInfo":
                return runtimeInfo();
            case "listLoaded":
                return listLoaded();
            case "unloadJar":
                return unloadJar(payloadJson);
            case "popular":
            case "latest":
            case "search":
            case "details":
            case "chapters":
            case "pages":
            case "pageText": {
                Long sourceId = extractLongField(payloadJson, "sourceId");
                SourceRecord rec = sourceId != null ? SOURCES.get(sourceId) : null;
                if (rec == null) {
                    return jsonError("Source " + sourceId + " is not loaded in Bokrd+ JVM (" + SOURCES.size() + " loaded). "
                        + "If this extension depends on Android/Mihon compat APIs (Context, NetworkHelper, Injekt), "
                        + "ensure the compat API JARs are bundled in BokrdPlus.app/lib.");
                }
                return jsonError("JVM source '" + rec.name + "' loaded (" + rec.className
                    + "); live execution for action='" + action
                    + "' requires Mihon/Android compat APIs (eu.kanade.tachiyomi.source.*).");
            }
            default:
                return jsonError("Unknown JVM host action: " + action);
        }
    }

    /**
     * Reports the embedded JVM version, vendor, loaded extension JAR count,
     * discovered source count, and availability of bundled runtime libraries.
     */
    public static String runtimeInfo() {
        String ver = System.getProperty("java.version", "unknown");
        String vm = System.getProperty("java.vm.name", "OpenJDK Zero");
        boolean hasOkHttp = hasClass("okhttp3.OkHttpClient");
        boolean hasOkio = hasClass("okio.Buffer");
        boolean hasJsoup = hasClass("org.jsoup.Jsoup");
        boolean hasKotlin = hasClass("kotlin.Unit");
        boolean hasCoroutines = hasClass("kotlinx.coroutines.BuildersKt");
        boolean hasSerialization = hasClass("kotlinx.serialization.json.Json");
        boolean hasSourceApi = hasClass("eu.kanade.tachiyomi.source.online.HttpSource");
        return "{\"ok\":true"
            + ",\"javaVersion\":\"" + escape(ver) + "\""
            + ",\"vmName\":\"" + escape(vm) + "\""
            + ",\"loadedJars\":" + LOADERS.size()
            + ",\"loadedSources\":" + SOURCES.size()
            + ",\"libs\":{"
            + "\"kotlin\":" + hasKotlin
            + ",\"coroutines\":" + hasCoroutines
            + ",\"serialization\":" + hasSerialization
            + ",\"okhttp\":" + hasOkHttp
            + ",\"okio\":" + hasOkio
            + ",\"jsoup\":" + hasJsoup
            + ",\"sourceApi\":" + hasSourceApi
            + "}}";
    }

    private static List<String> collectClassNames(File jarFile) throws Exception {
        List<String> names = new ArrayList<>();
        try (JarFile jar = new JarFile(jarFile)) {
            Enumeration<JarEntry> entries = jar.entries();
            while (entries.hasMoreElements()) {
                JarEntry entry = entries.nextElement();
                String entryName = entry.getName();
                if (!entryName.endsWith(".class")) continue;
                if (entryName.startsWith("META-INF/")) continue;
                if (entryName.equals("module-info.class")) continue;
                String className = entryName.substring(0, entryName.length() - 6).replace('/', '.');
                names.add(className);
            }
        }
        return names;
    }

    private static boolean implementsOrExtends(Class<?> cls, String targetName) {
        Class<?> current = cls;
        while (current != null) {
            if (current.getName().equals(targetName)) return true;
            for (Class<?> iface : current.getInterfaces()) {
                if (implementsOrExtends(iface, targetName)) return true;
            }
            current = current.getSuperclass();
        }
        return false;
    }

    private static SourceRecord describeSource(String packageKey, Object instance) {
        long id = invokeLong(instance, "getId", packageKey.hashCode());
        String name = invokeString(instance, "getName", packageKey);
        String lang = invokeString(instance, "getLang", "all");
        String baseUrl = invokeString(instance, "getBaseUrl", "");
        boolean supportsLatest = invokeBoolean(instance, "getSupportsLatest", false);
        return new SourceRecord(id, packageKey, name, lang, baseUrl, supportsLatest, instance.getClass().getName(), instance);
    }

    private static long invokeLong(Object target, String method, long fallback) {
        try {
            Object v = target.getClass().getMethod(method).invoke(target);
            return (v instanceof Number) ? ((Number) v).longValue() : fallback;
        } catch (Throwable ignored) {
            return fallback;
        }
    }

    private static String invokeString(Object target, String method, String fallback) {
        try {
            Object v = target.getClass().getMethod(method).invoke(target);
            return v != null ? v.toString() : fallback;
        } catch (Throwable ignored) {
            return fallback;
        }
    }

    private static boolean invokeBoolean(Object target, String method, boolean fallback) {
        try {
            Object v = target.getClass().getMethod(method).invoke(target);
            return (v instanceof Boolean) ? (Boolean) v : fallback;
        } catch (Throwable ignored) {
            return fallback;
        }
    }

    private static Long extractLongField(String json, String key) {
        if (json == null || key == null) return null;
        String needle = "\"" + key + "\":";
        int idx = json.indexOf(needle);
        if (idx < 0) return null;
        int start = idx + needle.length();
        while (start < json.length() && Character.isWhitespace(json.charAt(start))) start++;
        int end = start;
        if (end < json.length() && json.charAt(end) == '-') end++;
        while (end < json.length() && Character.isDigit(json.charAt(end))) end++;
        if (end == start) return null;
        try {
            return Long.parseLong(json.substring(start, end));
        } catch (NumberFormatException ignored) {
            return null;
        }
    }

    private static String listLoaded() {
        Set<String> keys = new TreeSet<>(LOADERS.keySet());
        StringBuilder sb = new StringBuilder("{\"ok\":true,\"packages\":[");
        boolean first = true;
        for (String k : keys) {
            if (!first) sb.append(',');
            first = false;
            sb.append('"').append(escape(k)).append('"');
        }
        sb.append("],\"sourceCount\":").append(SOURCES.size()).append('}');
        return sb.toString();
    }

    private static void unloadInternal(String packageKey) {
        List<Long> oldIds = PACKAGE_SOURCES.remove(packageKey);
        if (oldIds != null) {
            for (Long id : oldIds) {
                SOURCES.remove(id);
            }
        }
        URLClassLoader previous = LOADERS.remove(packageKey);
        if (previous != null) {
            try { previous.close(); } catch (Exception ignored) {}
        }
    }

    private static String unloadJar(String packageKey) {
        if (packageKey == null || packageKey.isEmpty()) {
            return jsonError("Missing packageKey");
        }
        boolean existed = LOADERS.containsKey(packageKey);
        unloadInternal(packageKey);
        return "{\"ok\":true,\"removed\":" + existed + "}";
    }

    private static boolean hasClass(String name) {
        try {
            Class.forName(name, false, BokrdHostBridge.class.getClassLoader());
            return true;
        } catch (Throwable ignored) {
            return false;
        }
    }

    private static String jsonError(String message) {
        return "{\"ok\":false,\"error\":\"" + escape(message == null ? "unknown error" : message) + "\"}";
    }

    private static String escape(String s) {
        return s
            .replace("\\", "\\\\")
            .replace("\"", "\\\"")
            .replace("\n", "\\n")
            .replace("\r", "\\r");
    }
}
