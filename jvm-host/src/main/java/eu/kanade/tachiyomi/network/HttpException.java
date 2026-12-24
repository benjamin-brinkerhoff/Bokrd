package eu.kanade.tachiyomi.network;

public final class HttpException extends RuntimeException {
    private final int code;

    public HttpException(int code) {
        super("HTTP error " + code);
        this.code = code;
    }

    public int getCode() {
        return code;
    }
}
