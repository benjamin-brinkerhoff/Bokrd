package eu.kanade.tachiyomi.source.model;

import kotlinx.serialization.json.JsonObject;

public interface SChapter {
    Companion Companion = new Companion();

    String getUrl();
    void setUrl(String url);
    String getName();
    void setName(String name);
    long getDate_upload();
    void setDate_upload(long dateUpload);
    float getChapter_number();
    void setChapter_number(float chapterNumber);
    String getScanlator();
    void setScanlator(String scanlator);
    JsonObject getMemo();
    void setMemo(JsonObject memo);

    final class Companion {
        public SChapter create() {
            return new Impl();
        }
    }

    final class Impl implements SChapter {
        private String url = "";
        private String name = "";
        private long dateUpload = 0L;
        private float chapterNumber = -1f;
        private String scanlator;
        private JsonObject memo;

        @Override public String getUrl() { return url; }
        @Override public void setUrl(String v) { url = v == null ? "" : v; }
        @Override public String getName() { return name; }
        @Override public void setName(String v) { name = v == null ? "" : v; }
        @Override public long getDate_upload() { return dateUpload; }
        @Override public void setDate_upload(long v) { dateUpload = v; }
        @Override public float getChapter_number() { return chapterNumber; }
        @Override public void setChapter_number(float v) { chapterNumber = v; }
        @Override public String getScanlator() { return scanlator; }
        @Override public void setScanlator(String v) { scanlator = v; }
        @Override public JsonObject getMemo() { return memo; }
        @Override public void setMemo(JsonObject v) { memo = v; }
    }
}
