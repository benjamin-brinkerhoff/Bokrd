package app.bokrd.jvmhost;

import java.io.File;
import java.net.URL;
import java.net.URLClassLoader;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Entry point invoked from Swift (BokrdJvmHost) over JNI inside Bokrd+.
 *
 * Isolates each installed third-party extension JAR in its own URLClassLoader
 * while sharing the bundled JVM runtime libraries (OkHttp, Okio, Jsoup,
 * Kotlin stdlib, kotlinx.coroutines, kotlinx.serialization) from the parent classloader.
 */
public final class BokrdHostBridge {
    private static final Map<String, URLClassLoader> LOADERS = new ConcurrentHashMap<>();

    private BokrdHostBridge() {}

    /**
     * Registers and loads an extension JAR file under the given package key.
     * Returns a JSON status string: {"ok":true,"package":"..."} or {"ok":false,"error":"..."}.
     */
    public static String loadExtensionJar(String packageKey, String jarPath) {
        try {
            File file = new File(jarPath);
            if (!file.exists()) {
                return jsonError("JAR file not found: " + jarPath);
            }
            URL[] urls = new URL[] { file.toURI().toURL() };
            URLClassLoader loader = new URLClassLoader(urls, BokrdHostBridge.class.getClassLoader());
            URLClassLoader previous = LOADERS.put(packageKey, loader);
            if (previous != null) {
                try { previous.close(); } catch (Exception ignored) {}
            }
            return "{\"ok\":true,\"package\":\"" + escape(packageKey) + "\",\"jar\":\"" + escape(file.getName()) + "\"}";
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
            default:
                return jsonError("Source-api runner pending binding for action=" + action);
        }
    }

    /**
     * Reports the embedded JVM version, vendor, loaded extension JAR count,
     * and availability of bundled runtime libraries.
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
        return "{\"ok\":true"
            + ",\"javaVersion\":\"" + escape(ver) + "\""
            + ",\"vmName\":\"" + escape(vm) + "\""
            + ",\"loadedJars\":" + LOADERS.size()
            + ",\"libs\":{"
            + "\"kotlin\":" + hasKotlin
            + ",\"coroutines\":" + hasCoroutines
            + ",\"serialization\":" + hasSerialization
            + ",\"okhttp\":" + hasOkHttp
            + ",\"okio\":" + hasOkio
            + ",\"jsoup\":" + hasJsoup
            + "}}";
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
        sb.append("]}");
        return sb.toString();
    }

    private static String unloadJar(String packageKey) {
        if (packageKey == null || packageKey.isEmpty()) {
            return jsonError("Missing packageKey");
        }
        URLClassLoader removed = LOADERS.remove(packageKey);
        if (removed != null) {
            try { removed.close(); } catch (Exception ignored) {}
        }
        return "{\"ok\":true,\"removed\":" + (removed != null) + "}";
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
