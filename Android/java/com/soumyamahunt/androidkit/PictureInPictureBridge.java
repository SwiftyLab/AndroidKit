package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.app.AppOpsManager;
import android.app.Application;
import android.app.PictureInPictureParams;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.Process;
import android.util.Rational;

/**
 * AVKit's Picture in Picture on Android (AndroidJNIServices' PictureInPicture.swift calls the static methods):
 * {@link Activity#enterPictureInPictureMode(PictureInPictureParams)} for the whole activity, which AVKit fills with
 * the video while it's small.
 *
 * <p>The activity must declare {@code android:supportsPictureInPicture="true"} in the manifest (and handle the size
 * changes itself, with {@code configChanges} including {@code screenSize|smallestScreenSize|screenLayout|orientation},
 * as a UIKit app's activity does). Changes go to {@link #nativeEvent} on the main thread: {@link #ENTERED}, then
 * {@link #EXPANDED} when the user brings the app back full screen or {@link #CLOSED} when they dismiss the small
 * window. They're seen through the activity's lifecycle, so they reach a plain NativeActivity too;
 * {@link UIKitActivity} reports them sooner, and on Android 11 also enters automatically as the user leaves the app.
 */
public final class PictureInPictureBridge {
    static final int ENTERED = 0, EXPANDED = 1, CLOSED = 2;
    static native void nativeEvent(int kind);

    /** {@code ActivityInfo.FLAG_SUPPORTS_PICTURE_IN_PICTURE}, which the SDK hides. */
    private static final int FLAG_SUPPORTS_PICTURE_IN_PICTURE = 0x400000;

    private static final Handler main = new Handler(Looper.getMainLooper());
    private static Application.ActivityLifecycleCallbacks callbacks;
    private static boolean inPictureInPicture;
    private static boolean autoEnter;
    private static Rational aspectRatio;

    private PictureInPictureBridge() {}

    /** Whether the device has Picture in Picture and the activity declares that it supports it. */
    public static boolean isSupported(Activity activity) {
        if (!activity.getPackageManager().hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) return false;
        try {
            ActivityInfo info = activity.getPackageManager().getActivityInfo(activity.getComponentName(), 0);
            return (info.flags & FLAG_SUPPORTS_PICTURE_IN_PICTURE) != 0;
        } catch (PackageManager.NameNotFoundException e) {
            return false;
        }
    }

    /** Whether the user allows the app Picture in Picture (Settings, Special app access). */
    @SuppressWarnings("deprecation")
    public static boolean isAllowed(Activity activity) {
        AppOpsManager ops = activity.getSystemService(AppOpsManager.class);
        if (ops == null) return true;
        int mode = ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_PICTURE_IN_PICTURE, Process.myUid(), activity.getPackageName());
        return mode == AppOpsManager.MODE_ALLOWED;
    }

    public static boolean isActive(Activity activity) {
        return activity.isInPictureInPictureMode();
    }

    private static PictureInPictureParams params(int width, int height) {
        PictureInPictureParams.Builder builder = new PictureInPictureParams.Builder();
        if (width > 0 && height > 0) {
            // Android takes ratios between 1:2.39 and 2.39:1.
            double ratio = Math.max(1 / 2.39, Math.min(2.39, (double) width / height));
            aspectRatio = new Rational((int) Math.round(ratio * 10000), 10000);
        }
        if (aspectRatio != null) builder.setAspectRatio(aspectRatio);
        if (Build.VERSION.SDK_INT >= 31) builder.setAutoEnterEnabled(autoEnter);
        return builder.build();
    }

    /** Starts reporting changes; once per process. */
    public static void observe(Activity activity) {
        if (callbacks != null) return;
        inPictureInPicture = activity.isInPictureInPictureMode();
        final Class<?> observed = activity.getClass();
        callbacks = new Application.ActivityLifecycleCallbacks() {
            @Override public void onActivityCreated(Activity a, Bundle state) {}
            @Override public void onActivityStarted(Activity a) {}
            @Override public void onActivityResumed(Activity a) { if (a.getClass() == observed) changed(a, RESUMED); }
            @Override public void onActivityPaused(Activity a) {
                // Entering Picture in Picture pauses the activity; the mode may be set just after.
                if (a.getClass() == observed) main.postDelayed(() -> changed(a, PAUSED), 250);
            }
            @Override public void onActivityStopped(Activity a) { if (a.getClass() == observed) changed(a, STOPPED); }
            @Override public void onActivitySaveInstanceState(Activity a, Bundle state) {}
            @Override public void onActivityDestroyed(Activity a) {}
        };
        activity.getApplication().registerActivityLifecycleCallbacks(callbacks);
    }

    private static final int RESUMED = 0, PAUSED = 1, STOPPED = 2, MODE_CHANGED = 3;

    /** UIKitActivity's {@code onPictureInPictureModeChanged}: entering is reported at once, leaving by what follows. */
    static void modeChanged(Activity activity, boolean active) {
        if (active) changed(activity, MODE_CHANGED);
    }

    /** UIKitActivity's {@code onUserLeaveHint}: enters on its own before Android 12, which does it for the params. */
    static void userLeaving(Activity activity) {
        if (Build.VERSION.SDK_INT < 31 && autoEnter && !activity.isInPictureInPictureMode()) enter(activity, 0, 0);
    }

    private static void changed(Activity activity, int event) {
        // Before AVKit observes, nativeEvent isn't registered.
        if (callbacks == null) return;
        boolean active = activity.isInPictureInPictureMode();
        if (active && !inPictureInPicture) {
            inPictureInPicture = true;
            nativeEvent(ENTERED);
        } else if (!active && inPictureInPicture && (event == RESUMED || event == STOPPED)) {
            // Bringing the app back full screen resumes the activity; dismissing the small window stops it.
            inPictureInPicture = false;
            nativeEvent(event == RESUMED ? EXPANDED : CLOSED);
        }
    }

    /** Enters Picture in Picture with the video's size (0 to keep the last). Whether it could. */
    public static boolean enter(Activity activity, int width, int height) {
        try {
            return activity.enterPictureInPictureMode(params(width, height));
        } catch (IllegalStateException | IllegalArgumentException e) {
            // The activity doesn't declare supportsPictureInPicture, or the user turned it off for the app.
            return false;
        }
    }

    /** Whether to enter on its own as the user leaves the app, with the video's size (0 to keep the last). */
    public static void setAutoEnter(Activity activity, boolean enabled, int width, int height) {
        autoEnter = enabled;
        if (!isSupported(activity)) return;
        try {
            activity.setPictureInPictureParams(params(width, height));
        } catch (IllegalStateException | IllegalArgumentException e) {
            // Not supported after all: nothing to set.
        }
    }

    /** Brings the activity back full screen: Android has no call that leaves Picture in Picture. */
    public static void expand(Activity activity) {
        if (!activity.isInPictureInPictureMode()) return;
        Intent intent = new Intent(activity, activity.getClass());
        intent.addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        activity.startActivity(intent);
    }
}
