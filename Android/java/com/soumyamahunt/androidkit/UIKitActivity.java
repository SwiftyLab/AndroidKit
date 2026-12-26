package com.soumyamahunt.androidkit;

import android.app.NativeActivity;
import android.content.Intent;
import android.content.res.Configuration;

/**
 * NativeActivity that keeps the newest intent, so a URL or app shortcut opened while the app is running
 * reaches UIKit.
 *
 * <p>An activity declared {@code singleTop} or {@code singleTask} gets later intents through
 * {@link #onNewIntent}, which NativeActivity doesn't pass to native code and which leaves
 * {@link #getIntent} at the launching intent. This makes the new intent the activity's intent; the activity
 * resumes right after, when UIKit (AndroidJNIServices/System.swift) reads {@code getIntent()} and hands a new
 * one's URL to {@code scene(_:openURLContexts:)} or {@code application(_:open:options:)}.
 *
 * <p>It also tells AVKit's Picture in Picture ({@link PictureInPictureBridge}) as soon as the activity enters it, and
 * on Android 11 enters it as the user leaves the app when a controller asks for that.
 *
 * <p>Optional: name it as the activity in the manifest instead of {@code android.app.NativeActivity}. With
 * plain NativeActivity, URLs still arrive at launch.
 */
public class UIKitActivity extends NativeActivity {
    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
    }

    @Override
    public void onPictureInPictureModeChanged(boolean active, Configuration configuration) {
        super.onPictureInPictureModeChanged(active, configuration);
        PictureInPictureBridge.modeChanged(this, active);
    }

    @Override
    protected void onUserLeaveHint() {
        super.onUserLeaveHint();
        PictureInPictureBridge.userLeaving(this);
    }
}
