package app.bokrd.jvmhost;

import java.io.File;
import java.net.URL;
import java.net.URLClassLoader;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Entry point invoked from Swift (BokrdJvmHost) over JNI inside Bokrd+.
 *
 * Isolates each installed third-party extension JAR in its own URLClassLoader
 * and exchanges UTF-8 JSON payloads with Swift so the JNI surface stays tiny and stable.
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
            return "{\"ok\":true,\"package\":\"" + escape(packageKey) + "\"}";
        } catch (Throwable t) {
            return jsonError(t.getClass().getSimpleName() + ": " + t.getMessage());
        }
    }

    /**
     * Generic request dispatcher for catalog, details, chapters, pages, and novel chapter text.
     * Concrete source-api invocation binds once the host JAR is built with OkHttp/Jsoup/kotlinx.serialization.
     */
    public static String dispatch(String action, String payloadJson) {
        return jsonError("JVM host handler ready; pending source-api runner bind for action=" + action);
    }

    /**
     * Reports the embedded JVM version and vendor so Bokrd+ can display runtime status in Settings.
     */
    public static String runtimeInfo() {
        String ver = System.getProperty("java.version", "unknown");
        String vm = System.getProperty("java.vm.name", "OpenJDK Zero");
        return "{\"ok\":true,\"javaVersion\":\"" + escape(ver) + "\",\"vmName\":\"" + escape(vm) + "\",\"loadedJars\":" + LOADERS.size() + "}";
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
