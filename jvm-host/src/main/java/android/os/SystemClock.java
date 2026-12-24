package android.os;

public final class SystemClock {
    private static final long START_NANOS = System.nanoTime();

    private SystemClock() {}

    public static long elapsedRealtime() {
        return (System.nanoTime() - START_NANOS) / 1_000_000L;
    }

    public static long elapsedRealtimeNanos() {
        return System.nanoTime() - START_NANOS;
    }

    public static long uptimeMillis() {
        return elapsedRealtime();
    }

    public static void sleep(long ms) {
        try {
            Thread.sleep(ms);
        } catch (InterruptedException ignored) {
            Thread.currentThread().interrupt();
        }
    }
}
