package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.RemoteInput;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.location.LocationManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.service.notification.StatusBarNotification;
import java.util.Calendar;
import java.util.TimeZone;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * The notifications behind the UserNotifications module (AndroidJNIServices' UserNotifications.swift calls
 * {@link #call}). Each scheduled request is an AlarmManager alarm, or a LocationManager proximity alert, that
 * {@link UIKitNotificationReceiver} gets; the receiver posts the notification, or hands it to Swift
 * ({@link #nativeDeliver}) while the app is in front, and sets the next alarm of a repeating one. Category actions
 * become the notification's action buttons, a text input action a RemoteInput. Taps, actions and dismissals come
 * back as responses: through {@link #nativeRespond} while the app runs, otherwise kept (in the launch intent's
 * {@link #EXTRA_RESPONSE} extra or in shared preferences) until Swift takes them.
 *
 * <p>Requests and categories are JSON (see UIKitPlatform's UserNotificationServices.swift). The scheduled specs
 * and categories are kept in shared preferences so the receiver can post while the app isn't running. Needs the
 * receiver in the manifest and {@code POST_NOTIFICATIONS}; location triggers need location permission too.
 */
public final class UserNotificationBridge {
    static final String EXTRA_RESPONSE = "com.soumyamahunt.androidkit.usernotification.response";
    static final String EXTRA_KIND = "com.soumyamahunt.androidkit.usernotification.kind";
    static final String KIND_FIRE = "fire", KIND_ACTION = "action";
    static final String KEY_PAYLOAD = "com.soumyamahunt.androidkit.usernotification.payload";
    static final String KEY_TEXT = "com.soumyamahunt.androidkit.usernotification.text";
    static final String PREFS = "com.soumyamahunt.androidkit.usernotifications";
    static final String CHANNEL = "uikit.usernotifications", SILENT_CHANNEL = "uikit.usernotifications.silent";
    /** The notification id the posts use, with the request's identifier as the tag (UILocalNotification's use 0). */
    static final int NOTIFICATION_ID = 1;

    static volatile boolean active;
    static volatile boolean nativeReady;

    static native void nativeDeliver(String delivery);
    static native void nativeRespond(String response);

    private UserNotificationBridge() {}

    /** One entry point for Swift: {@code method} and its JSON argument; returns JSON (or null). */
    public static String call(Activity activity, String method, String argument) {
        Context context = activity.getApplicationContext();
        try {
            switch (method) {
                case "schedule": return schedule(context, new JSONObject(argument)) ? "true" : "false";
                case "cancel": cancel(context, new JSONArray(argument)); return null;
                case "present": post(context, new JSONObject(argument), System.currentTimeMillis()); return null;
                case "delivered": return delivered(context);
                case "removeDelivered": removeDelivered(context, argument == null ? null : new JSONArray(argument)); return null;
                case "categories": prefs(context).edit().putString("categories", argument).apply(); return null;
                case "status": return Integer.toString(status(activity));
                case "active": setActive("true".equals(argument)); return null;
                case "responses": return takeResponses(activity);
                case "fired": return takeFired(context);
                default: return null;
            }
        } catch (JSONException e) {
            return null;
        }
    }

    /** Asks for POST_NOTIFICATIONS; the result comes back as DocumentsBridge's, "true" or "false". */
    public static boolean requestPermission(Activity activity, long token) {
        prefs(activity).edit().putBoolean("asked", true).apply();
        return NotificationBridge.requestPermission(activity, token);
    }

    static SharedPreferences prefs(Context context) {
        return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    static void setActive(boolean isActive) {
        nativeReady = true;
        active = isActive;
    }

    /** 0 not asked yet, 1 off, 2 allowed. */
    static int status(Activity activity) {
        NotificationManager manager = activity.getSystemService(NotificationManager.class);
        boolean enabled = manager != null && manager.areNotificationsEnabled();
        if (Build.VERSION.SDK_INT < 33) return enabled ? 2 : 1;
        boolean granted = activity.checkSelfPermission("android.permission.POST_NOTIFICATIONS") == PackageManager.PERMISSION_GRANTED;
        if (granted) return enabled ? 2 : 1;
        return prefs(activity).getBoolean("asked", false) ? 1 : 0;
    }

    // MARK: Scheduling

    private static PendingIntent fireIntent(Context context, String id, int flags) {
        Intent intent = new Intent(context, UIKitNotificationReceiver.class);
        intent.setData(Uri.parse("uikit-usernotification:" + Uri.encode(id)));
        intent.putExtra(EXTRA_KIND, KIND_FIRE);
        intent.putExtra("id", id);
        return PendingIntent.getBroadcast(context, 0, intent, flags);
    }

    static boolean schedule(Context context, JSONObject spec) {
        String id = spec.optString("id");
        cancel(context, new JSONArray().put(id));
        unmarkFired(context, id);
        prefs(context).edit().putString("spec:" + id, spec.toString()).apply();
        JSONObject fence = spec.optJSONObject("geofence");
        if (fence != null) {
            LocationManager locations = context.getSystemService(LocationManager.class);
            if (locations == null) return false;
            // Mutable: the system adds whether the device entered or left.
            PendingIntent pending = fireIntent(context, id, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_MUTABLE);
            try {
                locations.addProximityAlert(fence.optDouble("latitude"), fence.optDouble("longitude"), (float) fence.optDouble("radius"), -1, pending);
                return true;
            } catch (SecurityException e) {
                return false;
            }
        }
        long fire = spec.optLong("fire", System.currentTimeMillis());
        return setAlarm(context, id, fire);
    }

    static boolean setAlarm(Context context, String id, long fireMillis) {
        AlarmManager alarms = context.getSystemService(AlarmManager.class);
        if (alarms == null) return false;
        PendingIntent pending = fireIntent(context, id, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        long at = Math.max(fireMillis, System.currentTimeMillis());
        try {
            if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending);
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending);
            }
        } catch (SecurityException e) {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending);
        }
        return true;
    }

    static void cancel(Context context, JSONArray ids) {
        AlarmManager alarms = context.getSystemService(AlarmManager.class);
        LocationManager locations = context.getSystemService(LocationManager.class);
        SharedPreferences.Editor editor = prefs(context).edit();
        for (int i = 0; i < ids.length(); i++) {
            String id = ids.optString(i);
            PendingIntent pending = fireIntent(context, id, PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_MUTABLE);
            if (pending != null) {
                if (alarms != null) alarms.cancel(pending);
                if (locations != null) {
                    try {
                        locations.removeProximityAlert(pending);
                    } catch (SecurityException ignored) {
                        // Never added without the permission.
                    }
                }
                pending.cancel();
            }
            editor.remove("spec:" + id);
        }
        editor.apply();
    }

    /** The receiver's work for an alarm or proximity alert: deliver or post, then set up the next repeat. */
    static void fire(Context context, Intent intent) {
        String id = intent.getStringExtra("id");
        if (id == null) return;
        String text = prefs(context).getString("spec:" + id, null);
        if (text == null) return;
        JSONObject spec;
        try {
            spec = new JSONObject(text);
        } catch (JSONException e) {
            return;
        }
        long now = System.currentTimeMillis();
        JSONObject fence = spec.optJSONObject("geofence");
        boolean last = false;
        if (fence != null) {
            boolean entering = intent.getBooleanExtra(LocationManager.KEY_PROXIMITY_ENTERING, true);
            if (entering ? !fence.optBoolean("entry", true) : !fence.optBoolean("exit", true)) return;
            if (!fence.optBoolean("repeats", false)) {
                cancel(context, new JSONArray().put(id));
                last = true;
            }
        } else {
            long interval = spec.optLong("interval", 0);
            JSONObject calendar = spec.optJSONObject("calendar");
            long next = 0;
            if (interval > 0) {
                next = spec.optLong("fire", now);
                while (next <= now) next += interval;
            } else if (calendar != null) {
                next = nextMatch(calendar, now);
            }
            if (next > 0) {
                try {
                    spec.put("fire", next);
                } catch (JSONException ignored) {
                    // A long always goes in.
                }
                prefs(context).edit().putString("spec:" + id, spec.toString()).apply();
                setAlarm(context, id, next);
            } else {
                prefs(context).edit().remove("spec:" + id).apply();
            }
        }
        if (active && nativeReady) {
            nativeDeliver(delivery(spec.optString("payload"), now).toString());
        } else {
            // Swift drops time triggers from its pending list by their dates; a location trigger it learns of here.
            if (last) markFired(context, id);
            post(context, spec, now);
        }
    }

    /** Requests that fired for the last time while Swift wasn't listening, until it takes them. */
    static synchronized void markFired(Context context, String id) {
        try {
            JSONArray fired = new JSONArray(prefs(context).getString("fired", "[]"));
            fired.put(id);
            prefs(context).edit().putString("fired", fired.toString()).apply();
        } catch (JSONException ignored) {
            // Unreadable: the request stays pending in Swift until it's removed.
        }
    }

    /** A request added again is pending again. */
    static synchronized void unmarkFired(Context context, String id) {
        try {
            JSONArray fired = new JSONArray(prefs(context).getString("fired", "[]"));
            JSONArray kept = new JSONArray();
            for (int i = 0; i < fired.length(); i++) if (!id.equals(fired.optString(i))) kept.put(fired.optString(i));
            if (kept.length() != fired.length()) prefs(context).edit().putString("fired", kept.toString()).apply();
        } catch (JSONException ignored) {
            // Nothing marked.
        }
    }

    static synchronized String takeFired(Context context) {
        String fired = prefs(context).getString("fired", "[]");
        prefs(context).edit().remove("fired").apply();
        return fired;
    }

    /**
     * The first time after {@code from} whose fields match the calendar's: given fields must match, the time fields
     * below the smallest one given are zero, and the rest match anything. Steps by the smallest field left free.
     */
    static long nextMatch(JSONObject calendar, long from) {
        int[] fields = { Calendar.YEAR, Calendar.MONTH, Calendar.DAY_OF_MONTH, Calendar.HOUR_OF_DAY, Calendar.MINUTE, Calendar.SECOND };
        String[] keys = { "year", "month", "day", "hour", "minute", "second" };
        int[] want = new int[6];
        int smallest = -1;
        for (int i = 0; i < 6; i++) {
            want[i] = calendar.has(keys[i]) ? calendar.optInt(keys[i]) - (i == 1 ? 1 : 0) : Integer.MIN_VALUE;
            if (want[i] != Integer.MIN_VALUE) smallest = i;
        }
        int weekday = calendar.optInt("weekday", 0);
        if (weekday != 0 && smallest < 2) smallest = 2;
        if (smallest < 0) return 0;
        for (int i = smallest + 1; i < 6; i++) if (want[i] == Integer.MIN_VALUE && i >= 3) want[i] = 0;
        int step = -1;
        for (int i = smallest; i >= 0; i--) {
            if (want[i] == Integer.MIN_VALUE || (i == 2 && weekday != 0 && want[2] == Integer.MIN_VALUE)) { step = i; break; }
        }
        if (step < 0) return 0; // Every field given: one date, already passed.
        Calendar c = Calendar.getInstance();
        if (calendar.has("timeZone")) c.setTimeZone(TimeZone.getTimeZone(calendar.optString("timeZone")));
        c.setTimeInMillis(from);
        c.set(Calendar.MILLISECOND, 0);
        resetBelow(c, step, fields, want);
        // A wrong field coarser than the step skips to the start of that field's next unit, so a yearly date takes
        // about a dozen tries a year rather than one per step. Swift has already refused triggers that never match.
        for (int tries = 0; tries < 20_000; tries++) {
            int wrong = -1;
            if (c.getTimeInMillis() <= from) {
                wrong = step;
            } else {
                for (int i = 0; i < 6 && wrong < 0; i++) if (want[i] != Integer.MIN_VALUE && c.get(fields[i]) != want[i]) wrong = i;
                if (wrong < 0 && weekday != 0 && c.get(Calendar.DAY_OF_WEEK) != weekday) wrong = 2;
            }
            if (wrong < 0) return c.getTimeInMillis();
            if (wrong == 0 && want[0] != Integer.MIN_VALUE && c.get(Calendar.YEAR) > want[0]) return 0; // The year has passed.
            int level = Math.min(wrong, step);
            c.add(fields[level], 1);
            resetBelow(c, level, fields, want);
        }
        return 0;
    }

    /** Sets the fields finer than {@code level} to the wanted values, or to their first when free. */
    private static void resetBelow(Calendar c, int level, int[] fields, int[] want) {
        for (int i = level + 1; i < 6; i++) {
            int first = fields[i] == Calendar.DAY_OF_MONTH ? 1 : 0;
            c.set(fields[i], want[i] == Integer.MIN_VALUE ? first : want[i]);
        }
    }

    static JSONObject delivery(String payload, long date) {
        JSONObject json = new JSONObject();
        try {
            json.put("payload", payload);
            json.put("date", date);
        } catch (JSONException ignored) {
            // Strings and longs always go in.
        }
        return json;
    }

    // MARK: Posting

    static void post(Context context, JSONObject spec, long date) {
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        if (manager == null) return;
        String id = spec.optString("id");
        String payload = spec.optString("payload");
        CharSequence appName = context.getApplicationInfo().loadLabel(context.getPackageManager());
        boolean silent = spec.optBoolean("silent", !spec.optBoolean("sound", false));
        String channel = silent ? SILENT_CHANNEL : CHANNEL;
        if (manager.getNotificationChannel(channel) == null) {
            NotificationChannel made = new NotificationChannel(channel, silent ? appName + " (silent)" : appName,
                silent ? NotificationManager.IMPORTANCE_LOW : NotificationManager.IMPORTANCE_DEFAULT);
            if (silent) made.setSound(null, null);
            manager.createNotificationChannel(made);
        }
        int icon = context.getApplicationInfo().icon;
        String title = spec.optString("title");
        String body = spec.optString("body");
        Bundle extras = new Bundle();
        extras.putString(KEY_PAYLOAD, payload);
        Notification.Builder builder = new Notification.Builder(context, channel)
            .setSmallIcon(icon != 0 ? icon : android.R.drawable.ic_dialog_info)
            .setContentTitle(title.isEmpty() ? appName : title)
            .setContentText(body)
            .setWhen(date)
            .setShowWhen(true)
            .setAutoCancel(true)
            .addExtras(extras)
            .setContentIntent(activityIntent(context, id, response(payload, date, null, null), 0));
        String subtitle = spec.optString("subtitle");
        if (!subtitle.isEmpty()) builder.setSubText(subtitle);
        if (spec.has("badge") && spec.optInt("badge") > 0) builder.setNumber(spec.optInt("badge"));
        String thread = spec.optString("thread");
        if (!thread.isEmpty()) builder.setGroup(thread);
        Bitmap image = spec.has("image") ? BitmapFactory.decodeFile(spec.optString("image")) : null;
        if (image != null) {
            builder.setLargeIcon(image).setStyle(new Notification.BigPictureStyle().bigPicture(image));
        } else if (!body.isEmpty()) {
            builder.setStyle(new Notification.BigTextStyle().bigText(body));
        }
        JSONObject category = category(context, spec.optString("category"));
        if (category != null) {
            JSONArray actions = category.optJSONArray("actions");
            for (int i = 0; actions != null && i < actions.length() && i < 3; i++) {
                JSONObject action = actions.optJSONObject(i);
                if (action != null) builder.addAction(action(context, id, payload, date, action, i + 1));
            }
            if (category.optBoolean("dismiss", false)) {
                builder.setDeleteIntent(broadcastIntent(context, id, response(payload, date, "com.apple.UNNotificationDismissActionIdentifier", null), 9, false));
            }
        }
        try {
            manager.notify(id, NOTIFICATION_ID, builder.build());
        } catch (SecurityException ignored) {
            // No POST_NOTIFICATIONS: nothing shows, as on iOS without authorization.
        }
    }

    static JSONObject category(Context context, String identifier) {
        if (identifier.isEmpty()) return null;
        try {
            JSONArray categories = new JSONArray(prefs(context).getString("categories", "[]"));
            for (int i = 0; i < categories.length(); i++) {
                JSONObject category = categories.optJSONObject(i);
                if (category != null && identifier.equals(category.optString("id"))) return category;
            }
        } catch (JSONException ignored) {
            // No categories.
        }
        return null;
    }

    static JSONObject response(String payload, long date, String action, String text) {
        JSONObject json = delivery(payload, date);
        try {
            json.put("action", action != null ? action : "com.apple.UNNotificationDefaultActionIdentifier");
            if (text != null) json.put("text", text);
        } catch (JSONException ignored) {
            // Strings always go in.
        }
        return json;
    }

    private static PendingIntent activityIntent(Context context, String id, JSONObject response, int slot) {
        Intent open = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        if (open == null) open = new Intent();
        open.setPackage(context.getPackageName());
        open.putExtra(EXTRA_RESPONSE, response.toString());
        open.putExtra("id", id);
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        // Mutable only for a reply, whose text the system adds.
        int flags = PendingIntent.FLAG_UPDATE_CURRENT | (slot < 0 ? PendingIntent.FLAG_MUTABLE : PendingIntent.FLAG_IMMUTABLE);
        return PendingIntent.getActivity(context, (id + "#" + Math.abs(slot)).hashCode(), open, flags);
    }

    private static PendingIntent broadcastIntent(Context context, String id, JSONObject response, int slot, boolean mutable) {
        Intent intent = new Intent(context, UIKitNotificationReceiver.class);
        intent.setData(Uri.parse("uikit-usernotification-action:" + Uri.encode(id) + "/" + slot));
        intent.putExtra(EXTRA_KIND, KIND_ACTION);
        intent.putExtra(EXTRA_RESPONSE, response.toString());
        intent.putExtra("id", id);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT | (mutable ? PendingIntent.FLAG_MUTABLE : PendingIntent.FLAG_IMMUTABLE);
        return PendingIntent.getBroadcast(context, 0, intent, flags);
    }

    private static Notification.Action action(Context context, String id, String payload, long date, JSONObject action, int slot) {
        String actionId = action.optString("id");
        boolean text = action.optBoolean("text", false);
        JSONObject response = response(payload, date, actionId, null);
        PendingIntent pending = action.optBoolean("foreground", false)
            ? activityIntent(context, id, response, text ? -slot : slot)
            : broadcastIntent(context, id, response, slot, text);
        Notification.Action.Builder builder = new Notification.Action.Builder(null, action.optString("title"), pending);
        if (text) {
            String placeholder = action.optString("placeholder");
            builder.addRemoteInput(new RemoteInput.Builder(KEY_TEXT).setLabel(placeholder.isEmpty() ? action.optString("title") : placeholder).build());
        }
        return builder.build();
    }

    // MARK: Responses

    /** The receiver's work for an action that doesn't open the app, and for a dismissal. */
    static void act(Context context, Intent intent) {
        String text = intent.getStringExtra(EXTRA_RESPONSE);
        String id = intent.getStringExtra("id");
        if (text == null) return;
        JSONObject response = withReply(text, intent);
        // An action button leaves the notification up; iOS removes it.
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        if (manager != null && id != null) manager.cancel(id, NOTIFICATION_ID);
        if (nativeReady && active) {
            nativeRespond(response.toString());
            return;
        }
        SharedPreferences prefs = prefs(context);
        try {
            JSONArray queued = new JSONArray(prefs.getString("responses", "[]"));
            queued.put(response.toString());
            prefs.edit().putString("responses", queued.toString()).apply();
        } catch (JSONException ignored) {
            // Lost: the queue was unreadable.
        }
    }

    private static JSONObject withReply(String text, Intent intent) {
        JSONObject response;
        try {
            response = new JSONObject(text);
        } catch (JSONException e) {
            response = new JSONObject();
        }
        Bundle results = RemoteInput.getResultsFromIntent(intent);
        CharSequence reply = results != null ? results.getCharSequence(KEY_TEXT) : null;
        if (reply != null) {
            try {
                response.put("text", reply.toString());
            } catch (JSONException ignored) {
                // A string always goes in.
            }
        }
        return response;
    }

    /** The responses kept for Swift: the one that opened the activity, then those the receiver queued. Taken once. */
    static String takeResponses(Activity activity) {
        JSONArray result = new JSONArray();
        Intent intent = activity.getIntent();
        SharedPreferences prefs = prefs(activity);
        if (intent != null && intent.hasExtra(EXTRA_RESPONSE)) {
            String text = intent.getStringExtra(EXTRA_RESPONSE);
            String id = intent.getStringExtra("id");
            intent.removeExtra(EXTRA_RESPONSE);
            // A recreated activity (after a configuration change or process death) gets its first intent again,
            // extra and all: the response it carries was handed over already.
            if (text != null && !text.equals(prefs.getString("launchResponse", null))) {
                prefs.edit().putString("launchResponse", text).apply();
                result.put(withReply(text, intent).toString());
            }
            NotificationManager manager = activity.getSystemService(NotificationManager.class);
            if (manager != null && id != null) manager.cancel(id, NOTIFICATION_ID);
        }
        if (intent != null && intent.hasCategory("android.intent.category.NOTIFICATION_PREFERENCES")) {
            intent.removeCategory("android.intent.category.NOTIFICATION_PREFERENCES");
            result.put("{\"settings\":true}");
        }
        try {
            JSONArray queued = new JSONArray(prefs.getString("responses", "[]"));
            for (int i = 0; i < queued.length(); i++) result.put(queued.optString(i));
        } catch (JSONException ignored) {
            // Nothing queued.
        }
        prefs.edit().remove("responses").apply();
        return result.toString();
    }

    // MARK: Delivered

    static String delivered(Context context) {
        JSONArray result = new JSONArray();
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        if (manager == null) return result.toString();
        for (StatusBarNotification shown : manager.getActiveNotifications()) {
            if (shown.getId() != NOTIFICATION_ID || shown.getTag() == null) continue;
            String payload = shown.getNotification().extras.getString(KEY_PAYLOAD);
            if (payload != null) result.put(delivery(payload, shown.getPostTime()));
        }
        return result.toString();
    }

    static void removeDelivered(Context context, JSONArray ids) {
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        if (manager == null) return;
        if (ids == null) {
            for (StatusBarNotification shown : manager.getActiveNotifications()) {
                if (shown.getId() == NOTIFICATION_ID && shown.getTag() != null) manager.cancel(shown.getTag(), NOTIFICATION_ID);
            }
            return;
        }
        for (int i = 0; i < ids.length(); i++) manager.cancel(ids.optString(i), NOTIFICATION_ID);
    }
}
