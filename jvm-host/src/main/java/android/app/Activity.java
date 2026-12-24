package android.app;

import android.content.Context;
import android.content.Intent;
import android.os.Bundle;

public class Activity extends Context {
    private Intent intent = new Intent();

    public Activity() {}
    protected void onCreate(Bundle savedInstanceState) {}
    public Intent getIntent() { return intent; }
    public void setIntent(Intent intent) { this.intent = intent; }
    public void finish() {}
}
