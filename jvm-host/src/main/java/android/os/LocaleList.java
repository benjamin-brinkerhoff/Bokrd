package android.os;

import java.util.Locale;

public final class LocaleList {
    private static final LocaleList DEFAULT = new LocaleList(new Locale[] { Locale.getDefault() });
    private final Locale[] locales;

    public LocaleList(Locale... locales) {
        this.locales = locales == null ? new Locale[0] : locales;
    }

    public static LocaleList getDefault() {
        return DEFAULT;
    }

    public int size() {
        return locales.length;
    }

    public Locale get(int index) {
        return locales[index];
    }
}
