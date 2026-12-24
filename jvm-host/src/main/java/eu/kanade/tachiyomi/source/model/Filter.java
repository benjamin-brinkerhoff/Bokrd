package eu.kanade.tachiyomi.source.model;

import kotlin.jvm.internal.DefaultConstructorMarker;
import java.util.Collections;
import java.util.List;

public abstract class Filter<T> {
    private final String name;
    private T state;

    protected Filter(String name, T state) {
        this.name = name;
        this.state = state;
    }

    public String getName() { return name; }
    public T getState() { return state; }
    public void setState(T state) { this.state = state; }

    public static class Header extends Filter<Object> {
        public Header(String name) { super(name, 0); }
    }

    public static class Separator extends Filter<Object> {
        public Separator(String name) { super(name == null ? "" : name, 0); }
        public Separator(String name, int mask, DefaultConstructorMarker marker) {
            this((mask & 1) != 0 ? "" : name);
        }
    }

    public static class CheckBox extends Filter<Boolean> {
        public CheckBox(String name, boolean state) { super(name, state); }
        public CheckBox(String name, boolean state, int mask, DefaultConstructorMarker marker) {
            this(name, (mask & 2) == 0 && state);
        }
    }

    public static class TriState extends Filter<Integer> {
        public static final int STATE_IGNORE = 0;
        public static final int STATE_INCLUDE = 1;
        public static final int STATE_EXCLUDE = 2;

        public TriState(String name, int state) { super(name, state); }
        public TriState(String name, int state, int mask, DefaultConstructorMarker marker) {
            this(name, (mask & 2) != 0 ? 0 : state);
        }
    }

    public static class Text extends Filter<String> {
        public Text(String name, String state) { super(name, state == null ? "" : state); }
        public Text(String name, String state, int mask, DefaultConstructorMarker marker) {
            this(name, (mask & 2) != 0 ? "" : state);
        }
    }

    public static class Select<V> extends Filter<Integer> {
        private final V[] values;

        public Select(String name, V[] values, int state) {
            super(name, state);
            this.values = values;
        }
        public Select(String name, V[] values, int state, int mask, DefaultConstructorMarker marker) {
            this(name, values, (mask & 4) != 0 ? 0 : state);
        }
        public V[] getValues() { return values; }
    }

    public static class Group<V> extends Filter<List<V>> {
        public Group(String name, List<V> state) {
            super(name, state == null ? Collections.emptyList() : state);
        }
    }

    public static class Sort extends Filter<Sort.Selection> {
        private final String[] values;

        public Sort(String name, String[] values, Selection state) {
            super(name, state);
            this.values = values;
        }
        public Sort(String name, String[] values, Selection state, int mask, DefaultConstructorMarker marker) {
            this(name, values, (mask & 4) != 0 ? null : state);
        }
        public String[] getValues() { return values; }

        public static final class Selection {
            private final int index;
            private final boolean ascending;

            public Selection(int index, boolean ascending) {
                this.index = index;
                this.ascending = ascending;
            }
            public int getIndex() { return index; }
            public boolean getAscending() { return ascending; }
        }
    }
}
