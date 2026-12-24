package eu.kanade.tachiyomi.source.model;

import android.net.Uri;

public class Page {
    private final int index;
    private final String url;
    private final String imageUrl;
    private final Uri uri;

    public Page(int index, String url, String imageUrl, Uri uri) {
        this.index = index;
        this.url = url == null ? "" : url;
        this.imageUrl = imageUrl;
        this.uri = uri;
    }

    public Page(int index) {
        this(index, "", null, null);
    }

    public int getIndex() { return index; }
    public String getUrl() { return url; }
    public String getImageUrl() { return imageUrl; }
    public Uri getUri() { return uri; }
}
