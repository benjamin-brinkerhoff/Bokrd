package eu.kanade.tachiyomi.source.model;

import java.util.Collections;
import java.util.List;

public class SMangaUpdate {
    private final SManga manga;
    private final List<SChapter> chapters;

    public SMangaUpdate(SManga manga, List<SChapter> chapters) {
        this.manga = manga;
        this.chapters = chapters == null ? Collections.emptyList() : chapters;
    }

    public SManga getManga() { return manga; }
    public List<SChapter> getChapters() { return chapters; }
}
