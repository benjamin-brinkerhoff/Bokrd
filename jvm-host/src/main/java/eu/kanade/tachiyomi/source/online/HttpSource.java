package eu.kanade.tachiyomi.source.online;

import eu.kanade.tachiyomi.network.NetworkHelper;
import eu.kanade.tachiyomi.source.model.FilterList;
import okhttp3.Headers;
import okhttp3.OkHttpClient;
import uy.kohesive.injekt.InjektKt;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;

public abstract class HttpSource {
    private final NetworkHelper network;

    protected HttpSource() {
        NetworkHelper helper;
        try {
            helper = (NetworkHelper) InjektKt.getInjekt().getInstance(NetworkHelper.class);
        } catch (Throwable ignored) {
            helper = new NetworkHelper();
        }
        this.network = helper;
    }

    public abstract String getName();
    public abstract String getLang();
    public abstract String getBaseUrl();

    public int getVersionId() {
        return 1;
    }

    public boolean getSupportsLatest() {
        return false;
    }

    public long getId() {
        String key = getName().toLowerCase(java.util.Locale.ROOT) + "/" + getLang() + "/" + getVersionId();
        try {
            byte[] bytes = MessageDigest.getInstance("MD5").digest(key.getBytes(StandardCharsets.UTF_8));
            long result = 0L;
            for (int i = 0; i < 8; i++) {
                result = (result << 8) | (bytes[i] & 0xFFL);
            }
            return result & Long.MAX_VALUE;
        } catch (Exception e) {
            return Math.abs((long) key.hashCode());
        }
    }

    public NetworkHelper getNetwork() {
        return network;
    }

    public OkHttpClient getClient() {
        return network.getClient();
    }

    private final kotlin.Lazy<Headers> headers$delegate = kotlin.LazyKt.lazy(() -> headersBuilder().build());

    public Headers.Builder headersBuilder() {
        return new Headers.Builder()
            .add("User-Agent", network.getDefaultUserAgent());
    }

    public Headers getHeaders() {
        return headers$delegate.getValue();
    }

    public FilterList getFilterList() {
        return new FilterList();
    }
}
