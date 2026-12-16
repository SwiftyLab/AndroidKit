package com.soumyamahunt.androidkit;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * Gets UIKit's local notification alarms (see {@link NotificationBridge}). Declare it in the manifest, not
 * exported: {@code <receiver android:name="com.soumyamahunt.androidkit.UIKitNotificationReceiver"
 * android:exported="false" />}.
 */
public final class UIKitNotificationReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        NotificationBridge.fire(context, intent);
    }
}
