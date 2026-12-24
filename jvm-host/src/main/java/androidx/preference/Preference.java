package androidx.preference;

import android.content.Context;

public class Preference {
    private final Context context;
    public Preference(Context context) { this.context = context; }
    public Context getContext() { return context; }
    public void setKey(String key) {}
    public void setTitle(CharSequence title) {}
    public void setSummary(CharSequence summary) {}
    public void setDefaultValue(Object defaultValue) {}
}
