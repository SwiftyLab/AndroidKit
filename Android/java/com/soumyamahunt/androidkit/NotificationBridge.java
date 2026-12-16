package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import java.util.Calendar;

/**
 * Local notifications for UIKit's UILocalNotification (AndroidJNIServices' Documents.swift): each is an
 * AlarmManager alarm that {@link UIKitNotificationReceiver} gets at the fire date. While the app is in the
 * foreground the receiver hands the notification to UIKit ({@link #nativeDeliver}) instead of showing it, as
 * iOS does; otherwise it posts it, and tapping it opens the app with the notification in the intent's
 * {@link #EXTRA} extra, which UIKit takes with {@link #takeOpened}. Repeating ones are scheduled again.
 *
 * <p>The receiver must be declared in the manifest, and {@code android.permission.POST_NOTIFICATIONS} for
 * Android 13 and later.
 */
public final class NotificationBridge {
    static final String EXTRA = "com.soumyamahunt.androidkit.notification";
    static final String CHANNEL = "uikit.notifications", SILENT_CHANNEL = "uikit.notifications.silent";
    static volatile boolean active;
    static volatile boolean nativeReady;

    /**
     * Payloads that came due while the app was paused in front of the user without being allowed to post: while
     * the permission dialog is up, say. They're delivered once the app is active again.
     */
    private static final java.util.ArrayList<String> undelivered = new java.util.ArrayList<>();

    static native void nativeDeliver(String payload);

    private NotificationBridge() {}

    /** Called by UIKit when its native methods are registered, and as the app goes to and from the foreground. */
    public static void setActive(boolean isActive) {
        nativeReady = true;
        active = isActive;
        if (!isActive || undelivered.isEmpty()) return;
        new android.os.Handler(android.os.Looper.getMainLooper()).post(() -> {
            if (!active) return;
            java.util.List<String> due = new java.util.ArrayList<>(undelivered);
            undelivered.clear();
            for (String payload : due) nativeDeliver(payload);
        });
    }

    private static PendingIntent alarmIntent(Context context, String id, Intent extras, int flags) {
        Intent intent = new Intent(context, UIKitNotificationReceiver.class);
        intent.setData(Uri.parse("uikit-notification:" + Uri.encode(id)));
        if (extras != null) intent.putExtras(extras);
        return PendingIntent.getBroadcast(context, 0, intent, flags | PendingIntent.FLAG_IMMUTABLE);
    }

    /** Schedules a notification; {@code repeat} is NSCalendar.Unit's raw value, 0 for none. */
    public static boolean schedule(Activity activity, String id, String title, String body, long fireMillis, int repeat,
                                   boolean sound, String payload) {
        Context context = activity.getApplicationContext();
        Intent extras = new Intent();
        extras.putExtra("id", id);
        extras.putExtra("title", title);
        extras.putExtra("body", body);
        extras.putExtra("fire", fireMillis);
        extras.putExtra("repeat", repeat);
        extras.putExtra("sound", sound);
        extras.putExtra("payload", payload);
        return setAlarm(context, id, extras, fireMillis);
    }

    static boolean setAlarm(Context context, String id, Intent extras, long fireMillis) {
        AlarmManager alarms = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        if (alarms == null) return false;
        PendingIntent pending = alarmIntent(context, id, extras, PendingIntent.FLAG_UPDATE_CURRENT);
        long at = Math.max(fireMillis, System.currentTimeMillis());
        try {
            if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending);
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending);
            }
            return true;
        } catch (SecurityException e) {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending);
            return true;
        }
    }

    /** Cancels a scheduled notification and removes it if it's showing. */
    public static void cancel(Activity activity, String id) {
        Context context = activity.getApplicationContext();
        AlarmManager alarms = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        PendingIntent pending = alarmIntent(context, id, null, PendingIntent.FLAG_NO_CREATE);
        if (pending != null) {
            if (alarms != null) alarms.cancel(pending);
            pending.cancel();
        }
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        if (manager != null) manager.cancel(id, 0);
    }

    public static boolean areEnabled(Activity activity) {
        NotificationManager manager = activity.getSystemService(NotificationManager.class);
        return manager != null && manager.areNotificationsEnabled();
    }

    /** Asks for POST_NOTIFICATIONS where it's a runtime permission; the result comes as DocumentsBridge's. */
    public static boolean requestPermission(Activity activity, long token) {
        if (Build.VERSION.SDK_INT < 33
            || activity.checkSelfPermission("android.permission.POST_NOTIFICATIONS") == PackageManager.PERMISSION_GRANTED) {
            DocumentsBridge.finish(token, DocumentsBridge.DONE, areEnabled(activity) ? "true" : "false");
            return true;
        }
        return DocumentsBridge.requestPermission(activity, token, "android.permission.POST_NOTIFICATIONS");
    }

    /** The payload of the notification that opened the app, removed from the intent so it's taken once. */
    public static String takeOpened(Activity activity) {
        Intent intent = activity.getIntent();
        if (intent == null || !intent.hasExtra(EXTRA)) return null;
        String payload = intent.getStringExtra(EXTRA);
        intent.removeExtra(EXTRA);
        return payload;
    }

    /** The receiver's work: deliver or post, then schedule the next repeat. */
    static void fire(Context context, Intent intent) {
        String id = intent.getStringExtra("id");
        if (id == null) return;
        String payload = intent.getStringExtra("payload");
        int repeat = intent.getIntExtra("repeat", 0);
        if (repeat != 0) {
            long next = next(intent.getLongExtra("fire", System.currentTimeMillis()), repeat);
            Intent extras = new Intent();
            extras.putExtras(intent);
            extras.putExtra("fire", next);
            setAlarm(context, id, extras, next);
        }
        if (active && nativeReady) {
            nativeDeliver(payload);
        } else if (nativeReady && !context.getSystemService(NotificationManager.class).areNotificationsEnabled()) {
            undelivered.add(payload);
        } else {
            post(context, id, intent.getStringExtra("title"), intent.getStringExtra("body"), intent.getBooleanExtra("sound", false), payload);
        }
    }

    /** The first repeat after now. */
    static long next(long from, int unit) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(from);
        long now = System.currentTimeMillis();
        int field, amount = 1;
        if ((unit & (2 | 4)) != 0) field = Calendar.YEAR;            // era, year
        else if ((unit & 2048) != 0) { field = Calendar.MONTH; amount = 3; } // quarter
        else if ((unit & (8 | 1024)) != 0) field = Calendar.MONTH;    // month, weekdayOrdinal
        else if ((unit & (512 | 4096 | 8192)) != 0) { field = Calendar.DAY_OF_YEAR; amount = 7; } // weekday, weeks
        else if ((unit & 16) != 0) field = Calendar.DAY_OF_YEAR;
        else if ((unit & 32) != 0) field = Calendar.HOUR_OF_DAY;
        else if ((unit & 64) != 0) field = Calendar.MINUTE;
        else field = Calendar.SECOND;
        do {
            c.add(field, amount);
        } while (c.getTimeInMillis() <= now);
        return c.getTimeInMillis();
    }

    static void post(Context context, String id, String title, String body, boolean sound, String payload) {
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        if (manager == null) return;
        CharSequence appName = context.getApplicationInfo().loadLabel(context.getPackageManager());
        String channel = sound ? CHANNEL : SILENT_CHANNEL;
        if (manager.getNotificationChannel(channel) == null) {
            NotificationChannel made = new NotificationChannel(channel, sound ? appName : appName + " (silent)",
                sound ? NotificationManager.IMPORTANCE_DEFAULT : NotificationManager.IMPORTANCE_LOW);
            if (!sound) made.setSound(null, null);
            manager.createNotificationChannel(made);
        }
        Intent open = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        if (open == null) open = new Intent();
        open.setPackage(context.getPackageName());
        open.putExtra(EXTRA, payload);
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent content = PendingIntent.getActivity(context, id.hashCode(), open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        int icon = context.getApplicationInfo().icon;
        Notification notification = new Notification.Builder(context, channel)
            .setSmallIcon(icon != 0 ? icon : android.R.drawable.ic_dialog_info)
            .setContentTitle(title != null && !title.isEmpty() ? title : appName)
            .setContentText(body)
            .setStyle(new Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(content)
            .build();
        try {
            manager.notify(id, 0, notification);
        } catch (SecurityException ignored) {
            // No POST_NOTIFICATIONS: nothing shows, as on iOS without authorization.
        }
    }
}
