package com.teskann.quax;

import android.content.Context;
import androidx.multidex.MultiDex;

import io.flutter.app.FlutterApplication;
import java.io.File;
import kotlin.io.FilesKt;

public class QuaxApplication extends FlutterApplication {

    @Override
    protected void attachBaseContext(Context base) {
        super.attachBaseContext(base);
        MultiDex.install(this);
    }

    @Override
    public void onCreate() {
        super.onCreate();
        // Android may have closed the app with a page of X open, which then could not clear its session. Here, as no
        // WebView uses the files yet
        FilesKt.deleteRecursively(new File(getApplicationInfo().dataDir, "app_webview"));
    }
}
