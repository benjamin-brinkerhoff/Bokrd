package android.content;

import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

public class Context {
    private static final Map<String, SharedPreferences> PREFS = new ConcurrentHashMap<>();

    public SharedPreferences getSharedPreferences(String name, int mode) {
        return PREFS.computeIfAbsent(name == null ? "default" : name, k -> new SharedPreferences.InMemory());
    }

    public Context getApplicationContext() {
        return this;
    }

    public void startActivity(Intent intent) {
        // No-op in headless JVM host
    }
}
