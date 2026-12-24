package androidx.preference;

import android.content.Context;

public class PreferenceScreen extends Preference {
    public PreferenceScreen(Context context) { super(context); }
    public boolean addPreference(Preference preference) { return true; }
}
