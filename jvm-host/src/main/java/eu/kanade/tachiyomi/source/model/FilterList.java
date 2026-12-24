package eu.kanade.tachiyomi.source.model;

import java.util.AbstractList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;

public final class FilterList extends AbstractList<Filter<?>> {
    private final List<Filter<?>> list;

    public FilterList(List<Filter<?>> list) {
        this.list = list == null ? Collections.emptyList() : list;
    }

    public FilterList(Filter<?>... filters) {
        this.list = filters == null ? Collections.emptyList() : Arrays.asList(filters);
    }

    public List<Filter<?>> getList() { return list; }

    @Override public Filter<?> get(int index) { return list.get(index); }
    @Override public int size() { return list.size(); }
}
