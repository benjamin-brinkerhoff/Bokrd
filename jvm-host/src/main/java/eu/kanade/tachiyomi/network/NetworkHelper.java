package eu.kanade.tachiyomi.network;

import okhttp3.OkHttpClient;
import java.util.concurrent.TimeUnit;

public class NetworkHelper {
    private final OkHttpClient client;
    private final OkHttpClient cloudflareClient;

    public static final class UncaughtExceptionInterceptor implements okhttp3.Interceptor {
        @Override
        public okhttp3.Response intercept(Chain chain) throws java.io.IOException {
            try {
                return chain.proceed(chain.request());
            } catch (java.io.IOException e) {
                throw e;
            } catch (Throwable t) {
                throw new java.io.IOException(t.getMessage() != null ? t.getMessage() : t.toString(), t);
            }
        }
    }

    public static final class UserAgentInterceptor implements okhttp3.Interceptor {
        private final String userAgent;
        public UserAgentInterceptor(String userAgent) { this.userAgent = userAgent; }
        @Override
        public okhttp3.Response intercept(Chain chain) throws java.io.IOException {
            okhttp3.Request req = chain.request();
            if (req.header("User-Agent") == null) {
                req = req.newBuilder().header("User-Agent", userAgent).build();
            }
            return chain.proceed(req);
        }
    }

    public static final class CloudflareInterceptor implements okhttp3.Interceptor {
        @Override
        public okhttp3.Response intercept(Chain chain) throws java.io.IOException {
            return chain.proceed(chain.request());
        }
    }

    public NetworkHelper() {
        this.client = new OkHttpClient.Builder()
            .addInterceptor(new UncaughtExceptionInterceptor())
            .addInterceptor(new UserAgentInterceptor(getDefaultUserAgent()))
            .addInterceptor(new CloudflareInterceptor())
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build();
        this.cloudflareClient = this.client;
    }

    public NetworkHelper(OkHttpClient client) {
        this.client = client;
        this.cloudflareClient = client;
    }

    public OkHttpClient getClient() {
        return client;
    }

    public OkHttpClient getCloudflareClient() {
        return cloudflareClient;
    }

    public String getDefaultUserAgent() {
        return "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1";
    }
}
