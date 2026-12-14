package dev.sourajit.studysync;

import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;

import io.flutter.embedding.android.FlutterFragmentActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public final class MainActivity extends FlutterFragmentActivity {

    private boolean splashFinished = Build.VERSION.SDK_INT < 31;
    private MethodChannel.Result pendingResult;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        long started = SystemClock.elapsedRealtime();

        super.onCreate(savedInstanceState);

        if (Build.VERSION.SDK_INT >= 31) {
            getSplashScreen().setOnExitAnimationListener(view -> {
                long elapsed = SystemClock.elapsedRealtime() - started;
                long remaining = Math.max(0L, 1500L - elapsed);

                new Handler(Looper.getMainLooper()).postDelayed(() -> {
                    view.remove();
                    splashFinished = true;

                    if (pendingResult != null) {
                        pendingResult.success(true);
                        pendingResult = null;
                    }
                }, remaining);
            });
        }
    }

    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);

        new MethodChannel(
            flutterEngine.getDartExecutor().getBinaryMessenger(),
            "dev.studysync/splash"
        ).setMethodCallHandler((call, result) -> {
            if ("waitForNativeSplash".equals(call.method)) {
                if (splashFinished) {
                    result.success(true);
                } else {
                    pendingResult = result;
                }
            } else {
                result.notImplemented();
            }
        });
    }
}