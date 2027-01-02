package com.soumyamahunt.androidkit;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * Gets the alarms, proximity alerts and background actions of UIKit's local notifications (see
 * {@link NotificationBridge}) and of UserNotifications (see {@link UserNotificationBridge}). Declare it in the
 * manifest, not exported: {@code <receiver android:name="com.soumyamahunt.androidkit.UIKitNotificationReceiver"
 * android:exported="false" />}.
 */
public final class UIKitNotificationReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        String kind = intent.getStringExtra(UserNotificationBridge.EXTRA_KIND);
        if (UserNotificationBridge.KIND_FIRE.equals(kind)) {
            UserNotificationBridge.fire(context, intent);
        } else if (UserNotificationBridge.KIND_ACTION.equals(kind)) {
            UserNotificationBridge.act(context, intent);
        } else {
            NotificationBridge.fire(context, intent);
        }
    }
}
