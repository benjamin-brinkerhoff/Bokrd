package eu.kanade.tachiyomi.source.model;

import kotlinx.serialization.json.JsonObject;

public interface SManga {
    Companion Companion = new Companion();

    String getUrl();
    void setUrl(String url);
    String getTitle();
    void setTitle(String title);
    String getArtist();
    void setArtist(String artist);
    String getAuthor();
    void setAuthor(String author);
    String getDescription();
    void setDescription(String description);
    String getGenre();
    void setGenre(String genre);
    int getStatus();
    void setStatus(int status);
    String getThumbnail_url();
    void setThumbnail_url(String thumbnailUrl);
    UpdateStrategy getUpdate_strategy();
    void setUpdate_strategy(UpdateStrategy strategy);
    boolean getInitialized();
    void setInitialized(boolean initialized);
    JsonObject getMemo();
    void setMemo(JsonObject memo);

    final class Companion {
        public SManga create() {
            return new Impl();
        }
    }

    final class Impl implements SManga {
        private String url = "";
        private String title = "";
        private String artist;
        private String author;
        private String description;
        private String genre;
        private int status = 0;
        private String thumbnailUrl;
        private UpdateStrategy updateStrategy = UpdateStrategy.ALWAYS_UPDATE;
        private boolean initialized = false;
        private JsonObject memo;

        @Override public String getUrl() { return url; }
        @Override public void setUrl(String v) { url = v == null ? "" : v; }
        @Override public String getTitle() { return title; }
        @Override public void setTitle(String v) { title = v == null ? "" : v; }
        @Override public String getArtist() { return artist; }
        @Override public void setArtist(String v) { artist = v; }
        @Override public String getAuthor() { return author; }
        @Override public void setAuthor(String v) { author = v; }
        @Override public String getDescription() { return description; }
        @Override public void setDescription(String v) { description = v; }
        @Override public String getGenre() { return genre; }
        @Override public void setGenre(String v) { genre = v; }
        @Override public int getStatus() { return status; }
        @Override public void setStatus(int v) { status = v; }
        @Override public String getThumbnail_url() { return thumbnailUrl; }
        @Override public void setThumbnail_url(String v) { thumbnailUrl = v; }
        @Override public UpdateStrategy getUpdate_strategy() { return updateStrategy; }
        @Override public void setUpdate_strategy(UpdateStrategy v) { updateStrategy = v == null ? UpdateStrategy.ALWAYS_UPDATE : v; }
        @Override public boolean getInitialized() { return initialized; }
        @Override public void setInitialized(boolean v) { initialized = v; }
        @Override public JsonObject getMemo() { return memo; }
        @Override public void setMemo(JsonObject v) { memo = v; }
    }
}
