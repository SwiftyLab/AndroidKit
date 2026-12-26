package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.ContentResolver;
import android.content.ContentUris;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.provider.CalendarContract;
import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Date;
import java.util.Locale;
import java.util.TimeZone;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * EventKit's queries and the rest of {@link CalendarContract} (AndroidJNIServices' CalendarEvents.swift calls the
 * static methods): events over a range of time, an event's recurrence, alarms, availability and attendees, changes
 * to one occurrence of a repeating event, and the app's own local calendars. Each method takes the activity and
 * strings and returns a string: JSON, "" for done, or {"error": code}.
 */
public final class CalendarEventsBridge {
    private static final String READ = "android.permission.READ_CALENDAR", WRITE = "android.permission.WRITE_CALENDAR";

    private CalendarEventsBridge() {}

    private static final String[] INSTANCE_COLUMNS = {
        CalendarContract.Instances.EVENT_ID, CalendarContract.Instances.CALENDAR_ID, CalendarContract.Instances.TITLE,
        CalendarContract.Instances.BEGIN, CalendarContract.Instances.END, CalendarContract.Instances.ALL_DAY,
        CalendarContract.Instances.EVENT_TIMEZONE, CalendarContract.Instances.EVENT_LOCATION,
        CalendarContract.Instances.DESCRIPTION, CalendarContract.Instances.RRULE, CalendarContract.Instances.AVAILABILITY,
        CalendarContract.Instances.STATUS, CalendarContract.Instances.ORGANIZER, CalendarContract.Instances.UID_2445,
        CalendarContract.Instances.ORIGINAL_ID,
    };

    private static final String[] EVENT_COLUMNS = {
        CalendarContract.Events._ID, CalendarContract.Events.CALENDAR_ID, CalendarContract.Events.TITLE,
        CalendarContract.Events.DTSTART, CalendarContract.Events.DTEND, CalendarContract.Events.ALL_DAY,
        CalendarContract.Events.EVENT_TIMEZONE, CalendarContract.Events.EVENT_LOCATION,
        CalendarContract.Events.DESCRIPTION, CalendarContract.Events.RRULE, CalendarContract.Events.AVAILABILITY,
        CalendarContract.Events.STATUS, CalendarContract.Events.ORGANIZER, CalendarContract.Events.UID_2445,
        CalendarContract.Events.ORIGINAL_ID, CalendarContract.Events.DURATION,
    };

    private static String text(Cursor c, int i) {
        return c.isNull(i) ? "" : c.getString(i);
    }

    /** The device's midnight of the UTC day {@code utc} starts, as all-day times are kept at UTC midnights. */
    private static long localDay(long utc) {
        Calendar u = Calendar.getInstance(TimeZone.getTimeZone("UTC"));
        u.setTimeInMillis(utc);
        Calendar local = Calendar.getInstance();
        local.clear();
        local.set(u.get(Calendar.YEAR), u.get(Calendar.MONTH), u.get(Calendar.DAY_OF_MONTH));
        return local.getTimeInMillis();
    }

    /** Milliseconds in an RFC 5545 duration such as "P3600S", "PT1H" or "P1D"; 0 when it can't be read. */
    static long durationMillis(String duration) {
        if (duration == null || duration.isEmpty()) return 0;
        long total = 0, number = 0;
        boolean negative = duration.startsWith("-");
        for (char ch : duration.toCharArray()) {
            if (Character.isDigit(ch)) {
                number = number * 10 + (ch - '0');
                continue;
            }
            switch (ch) {
                case 'W': total += number * 7 * 86_400_000L; break;
                case 'D': total += number * 86_400_000L; break;
                case 'H': total += number * 3_600_000L; break;
                case 'M': total += number * 60_000L; break;
                case 'S': total += number * 1000L; break;
                default: break;
            }
            number = 0;
        }
        return negative ? -total : total;
    }

    /** One event row as JSON, with its alarms and attendees. */
    private static JSONObject record(ContentResolver resolver, Cursor c, long start, long end) throws JSONException {
        long id = c.getLong(0);
        boolean allDay = !c.isNull(5) && c.getInt(5) == 1;
        JSONObject o = new JSONObject();
        o.put("id", String.valueOf(id));
        o.put("calendar", String.valueOf(c.getLong(1)));
        o.put("title", text(c, 2));
        o.put("start", allDay ? localDay(start) : start);
        o.put("end", allDay ? localDay(end) : end);
        o.put("allDay", allDay);
        o.put("timeZone", text(c, 6));
        o.put("location", text(c, 7));
        o.put("notes", text(c, 8));
        o.put("rrule", text(c, 9));
        o.put("availability", c.isNull(10) ? 0 : c.getInt(10));
        o.put("status", c.isNull(11) ? -1 : c.getInt(11));
        o.put("organizer", text(c, 12));
        o.put("uid", text(c, 13));
        o.put("original", text(c, 14));
        JSONArray alarms = new JSONArray();
        try (Cursor r = CalendarContract.Reminders.query(resolver, id, new String[] { CalendarContract.Reminders.MINUTES })) {
            while (r != null && r.moveToNext()) alarms.put(r.getInt(0));
        }
        o.put("alarms", alarms);
        JSONArray attendees = new JSONArray();
        String[] columns = {
            CalendarContract.Attendees.ATTENDEE_NAME, CalendarContract.Attendees.ATTENDEE_EMAIL,
            CalendarContract.Attendees.ATTENDEE_RELATIONSHIP, CalendarContract.Attendees.ATTENDEE_TYPE,
            CalendarContract.Attendees.ATTENDEE_STATUS,
        };
        try (Cursor a = CalendarContract.Attendees.query(resolver, id, columns)) {
            while (a != null && a.moveToNext()) {
                JSONObject p = new JSONObject();
                p.put("name", text(a, 0));
                p.put("email", text(a, 1));
                p.put("relationship", a.isNull(2) ? 0 : a.getInt(2));
                p.put("type", a.isNull(3) ? 0 : a.getInt(3));
                p.put("status", a.isNull(4) ? 0 : a.getInt(4));
                attendees.put(p);
            }
        }
        o.put("attendees", attendees);
        return o;
    }

    /** The occurrences between {"start", "end"} (ms), in {"calendars"} when given; "[]" without READ_CALENDAR. */
    public static String events(Activity activity, String json) {
        JSONArray result = new JSONArray();
        if (!SystemAppsBridge.granted(activity, READ)) return result.toString();
        try {
            JSONObject o = new JSONObject(json);
            JSONArray calendars = o.optJSONArray("calendars");
            String selection = null;
            if (calendars != null) {
                StringBuilder ids = new StringBuilder();
                for (int i = 0; i < calendars.length(); i++) {
                    if (i > 0) ids.append(',');
                    ids.append(Long.parseLong(calendars.getString(i)));
                }
                selection = CalendarContract.Instances.CALENDAR_ID + " IN (" + ids + ")";
            }
            Uri.Builder uri = CalendarContract.Instances.CONTENT_URI.buildUpon();
            ContentUris.appendId(uri, o.getLong("start"));
            ContentUris.appendId(uri, o.getLong("end"));
            ContentResolver resolver = activity.getContentResolver();
            try (Cursor c = resolver.query(uri.build(), INSTANCE_COLUMNS, selection, null, CalendarContract.Instances.BEGIN + " ASC")) {
                while (c != null && c.moveToNext()) result.put(record(resolver, c, c.getLong(3), c.getLong(4)));
            }
        } catch (JSONException | SecurityException | IllegalArgumentException e) {
            return new JSONArray().toString();
        }
        return result.toString();
    }

    private static String eventsWhere(Activity activity, String selection, String[] args) {
        JSONArray result = new JSONArray();
        if (!SystemAppsBridge.granted(activity, READ)) return result.toString();
        ContentResolver resolver = activity.getContentResolver();
        try (Cursor c = resolver.query(CalendarContract.Events.CONTENT_URI, EVENT_COLUMNS, selection, args, null)) {
            while (c != null && c.moveToNext()) {
                long start = c.getLong(3);
                long end = c.isNull(4) ? start + durationMillis(text(c, 15)) : c.getLong(4);
                result.put(record(resolver, c, start, end));
            }
        } catch (JSONException | SecurityException | IllegalArgumentException e) {
            return new JSONArray().toString();
        }
        return result.toString();
    }

    /** The event with this ID as a one-element array, or "[]". */
    public static String event(Activity activity, String id) {
        return eventsWhere(activity, CalendarContract.Events._ID + " = ? AND " + CalendarContract.Events.DELETED + " = 0",
                           new String[] { id });
    }

    /** The events with this iCalendar UID. */
    public static String eventsWithUID(Activity activity, String uid) {
        return eventsWhere(activity, CalendarContract.Events.UID_2445 + " = ? AND " + CalendarContract.Events.DELETED + " = 0",
                           new String[] { uid });
    }

    /** Sets {"rrule", "availability", "alarms": [minutes]} on an event; returns "" or {"error"}. */
    public static String setExtras(Activity activity, String id, String json) {
        if (!SystemAppsBridge.granted(activity, READ, WRITE)) return SystemAppsBridge.error("notAuthorized");
        try {
            JSONObject o = new JSONObject(json);
            long eventId = Long.parseLong(id);
            ContentResolver resolver = activity.getContentResolver();
            Uri uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId);
            long start, end;
            boolean allDay;
            String timeZone;
            String[] columns = {
                CalendarContract.Events.DTSTART, CalendarContract.Events.DTEND, CalendarContract.Events.DURATION,
                CalendarContract.Events.ALL_DAY, CalendarContract.Events.EVENT_TIMEZONE,
            };
            try (Cursor c = resolver.query(uri, columns, null, null, null)) {
                if (c == null || !c.moveToFirst()) return SystemAppsBridge.error("noSuchEvent");
                start = c.getLong(0);
                end = c.isNull(1) ? start + durationMillis(c.isNull(2) ? "" : c.getString(2)) : c.getLong(1);
                allDay = !c.isNull(3) && c.getInt(3) == 1;
                timeZone = c.isNull(4) ? null : c.getString(4);
            }
            ContentValues values = new ContentValues();
            // The provider re-expands an event's instances only when an update carries its start (and time zone):
            // without them, an event that starts repeating keeps the single instance it had.
            values.put(CalendarContract.Events.DTSTART, start);
            if (timeZone != null) values.put(CalendarContract.Events.EVENT_TIMEZONE, timeZone);
            String rrule = o.optString("rrule", "");
            long length = Math.max(0, end - start);
            if (rrule.isEmpty()) {
                // A single event has an end, and no duration.
                values.putNull(CalendarContract.Events.RRULE);
                values.putNull(CalendarContract.Events.DURATION);
                values.put(CalendarContract.Events.DTEND, start + length);
            } else {
                // A repeating one has a duration instead of an end.
                values.put(CalendarContract.Events.RRULE, rrule);
                values.put(CalendarContract.Events.DURATION,
                           allDay ? "P" + Math.max(1, length / 86_400_000L) + "D" : "P" + (length / 1000) + "S");
                values.putNull(CalendarContract.Events.DTEND);
            }
            values.put(CalendarContract.Events.AVAILABILITY, o.optInt("availability", CalendarContract.Events.AVAILABILITY_BUSY));
            if (resolver.update(uri, values, null, null) <= 0) return SystemAppsBridge.error("noSuchEvent");
            if (!rrule.isEmpty()) expandExceptions(resolver, eventId);
            resolver.delete(CalendarContract.Reminders.CONTENT_URI, CalendarContract.Reminders.EVENT_ID + " = ?",
                            new String[] { id });
            JSONArray alarms = o.optJSONArray("alarms");
            if (alarms != null) {
                for (int i = 0; i < alarms.length(); i++) {
                    ContentValues alarm = new ContentValues();
                    alarm.put(CalendarContract.Reminders.EVENT_ID, eventId);
                    alarm.put(CalendarContract.Reminders.MINUTES, alarms.getInt(i));
                    alarm.put(CalendarContract.Reminders.METHOD, CalendarContract.Reminders.METHOD_ALERT);
                    resolver.insert(CalendarContract.Reminders.CONTENT_URI, alarm);
                }
            }
            return "";
        } catch (JSONException | SecurityException | IllegalArgumentException e) {
            return SystemAppsBridge.error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }

    /** Changes the occurrence that started at {@code originalStart} (ms); returns {"id"} of the exception or {"error"}. */
    public static String saveOccurrence(Activity activity, String id, String originalStart, String json) {
        if (!SystemAppsBridge.granted(activity, READ, WRITE)) return SystemAppsBridge.error("notAuthorized");
        try {
            ContentValues values = SystemAppsBridge.eventValues(new JSONObject(json));
            long original = Long.parseLong(originalStart);
            values.put(CalendarContract.Events.ORIGINAL_INSTANCE_TIME, original);
            // The provider refuses an exception's end ("Exceptions can't overwrite dtend"): it takes a duration,
            // from which it works out the end itself.
            long start = values.getAsLong(CalendarContract.Events.DTSTART);
            long length = Math.max(0, values.getAsLong(CalendarContract.Events.DTEND) - start);
            boolean allDay = values.getAsInteger(CalendarContract.Events.ALL_DAY) == 1;
            values.remove(CalendarContract.Events.DTEND);
            values.put(CalendarContract.Events.DURATION,
                       allDay ? "P" + Math.max(1, length / 86_400_000L) + "D" : "P" + (length / 1000) + "S");
            ContentResolver resolver = activity.getContentResolver();
            Uri uri = Uri.withAppendedPath(CalendarContract.Events.CONTENT_EXCEPTION_URI, id);
            Uri added = resolver.insert(uri, values);
            if (added == null) return SystemAppsBridge.error("noSuchEvent");
            exclude(resolver, Long.parseLong(id), original);
            return new JSONObject().put("id", String.valueOf(ContentUris.parseId(added))).toString();
        } catch (JSONException | SecurityException | IllegalArgumentException e) {
            return SystemAppsBridge.error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }

    /** Cancels the occurrence that started at {@code originalStart} (ms); returns "" or {"error"}. */
    public static String removeOccurrence(Activity activity, String id, String originalStart) {
        if (!SystemAppsBridge.granted(activity, READ, WRITE)) return SystemAppsBridge.error("notAuthorized");
        try {
            return exclude(activity.getContentResolver(), Long.parseLong(id), Long.parseLong(originalStart))
                ? "" : SystemAppsBridge.error("noSuchEvent");
        } catch (SecurityException | IllegalArgumentException e) {
            return SystemAppsBridge.error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }

    /**
     * Leaves the occurrence at {@code original} (ms) out of a series, by its EXDATE. The provider ties an exception to
     * its series through sync IDs, which local events don't have: an exception alone neither hides the occurrence it
     * replaces nor survives the series' instances being worked out again (which drops the rest of the series' too).
     * So the series is expanded again with the date excluded (an update re-expands only when it carries the start,
     * time zone, rule and duration), then its exceptions, so their own instances come back.
     */
    private static boolean exclude(ContentResolver resolver, long series, long original) {
        String[] columns = {
            CalendarContract.Events.DTSTART, CalendarContract.Events.EVENT_TIMEZONE, CalendarContract.Events.RRULE,
            CalendarContract.Events.DURATION, CalendarContract.Events.EXDATE, CalendarContract.Events.ALL_DAY,
        };
        Uri uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, series);
        ContentValues values = new ContentValues();
        try (Cursor c = resolver.query(uri, columns, null, null, null)) {
            if (c == null || !c.moveToFirst() || c.isNull(2)) return false;
            boolean allDay = !c.isNull(5) && c.getInt(5) == 1;
            SimpleDateFormat format = new SimpleDateFormat(allDay ? "yyyyMMdd" : "yyyyMMdd'T'HHmmss'Z'", Locale.US);
            format.setTimeZone(TimeZone.getTimeZone("UTC"));
            String date = format.format(new Date(original));
            String exdate = c.isNull(4) ? "" : c.getString(4);
            values.put(CalendarContract.Events.DTSTART, c.getLong(0));
            if (!c.isNull(1)) values.put(CalendarContract.Events.EVENT_TIMEZONE, c.getString(1));
            values.put(CalendarContract.Events.RRULE, c.getString(2));
            if (!c.isNull(3)) values.put(CalendarContract.Events.DURATION, c.getString(3));
            values.put(CalendarContract.Events.EXDATE, exdate.isEmpty() ? date : exdate.contains(date) ? exdate : exdate + "," + date);
        }
        if (resolver.update(uri, values, null, null) <= 0) return false;
        expandExceptions(resolver, series);
        return true;
    }

    /** Has the provider work out the instances of a series' exceptions again, which expanding the series drops. */
    private static void expandExceptions(ContentResolver resolver, long series) {
        String[] own = { CalendarContract.Events._ID, CalendarContract.Events.DTSTART, CalendarContract.Events.DTEND,
                         CalendarContract.Events.EVENT_TIMEZONE };
        try (Cursor c = resolver.query(CalendarContract.Events.CONTENT_URI, own, CalendarContract.Events.ORIGINAL_ID + " = ? AND "
                + CalendarContract.Events.DELETED + " = 0", new String[] { String.valueOf(series) }, null)) {
            while (c != null && c.moveToNext()) {
                if (c.isNull(1) || c.isNull(2)) continue;
                ContentValues times = new ContentValues();
                times.put(CalendarContract.Events.DTSTART, c.getLong(1));
                times.put(CalendarContract.Events.DTEND, c.getLong(2));
                if (!c.isNull(3)) times.put(CalendarContract.Events.EVENT_TIMEZONE, c.getString(3));
                resolver.update(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, c.getLong(0)), times, null, null);
            }
        }
    }

    // MARK: Local calendars

    /** The account the app's own calendars are in: a local one named after the app. */
    private static String accountName(Context context) {
        return context.getPackageName();
    }

    private static Uri asSyncAdapter(Uri uri, String account) {
        return uri.buildUpon()
            .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
            .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_NAME, account)
            .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            .build();
    }

    /** Whether the calendar is one of the app's local ones, which only it may change or remove. */
    private static boolean isOwn(Context context, long id) {
        String[] columns = { CalendarContract.Calendars.ACCOUNT_NAME, CalendarContract.Calendars.ACCOUNT_TYPE };
        Uri uri = ContentUris.withAppendedId(CalendarContract.Calendars.CONTENT_URI, id);
        try (Cursor c = context.getContentResolver().query(uri, columns, null, null, null)) {
            return c != null && c.moveToFirst() && accountName(context).equals(c.getString(0))
                && CalendarContract.ACCOUNT_TYPE_LOCAL.equals(c.getString(1));
        }
    }

    /** Adds a local calendar {"title", "color"}; returns {"id"} or {"error"}. */
    public static String addCalendar(Activity activity, String json) {
        if (!SystemAppsBridge.granted(activity, READ, WRITE)) return SystemAppsBridge.error("notAuthorized");
        try {
            JSONObject o = new JSONObject(json);
            String account = accountName(activity);
            ContentValues values = new ContentValues();
            values.put(CalendarContract.Calendars.ACCOUNT_NAME, account);
            values.put(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL);
            values.put(CalendarContract.Calendars.NAME, o.optString("title", ""));
            values.put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, o.optString("title", ""));
            values.put(CalendarContract.Calendars.CALENDAR_COLOR, (int) o.optLong("color", 0xFF3F51B5L));
            values.put(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL, CalendarContract.Calendars.CAL_ACCESS_OWNER);
            values.put(CalendarContract.Calendars.OWNER_ACCOUNT, account);
            values.put(CalendarContract.Calendars.VISIBLE, 1);
            values.put(CalendarContract.Calendars.SYNC_EVENTS, 1);
            values.put(CalendarContract.Calendars.CALENDAR_TIME_ZONE, TimeZone.getDefault().getID());
            Uri added = activity.getContentResolver().insert(asSyncAdapter(CalendarContract.Calendars.CONTENT_URI, account), values);
            if (added == null) return SystemAppsBridge.error("insert failed");
            return new JSONObject().put("id", String.valueOf(ContentUris.parseId(added))).toString();
        } catch (JSONException | SecurityException | IllegalArgumentException e) {
            return SystemAppsBridge.error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }

    /** Renames or recolors one of the app's local calendars; returns "" or {"error": "immutable" | ...}. */
    public static String updateCalendar(Activity activity, String id, String json) {
        if (!SystemAppsBridge.granted(activity, READ, WRITE)) return SystemAppsBridge.error("notAuthorized");
        try {
            JSONObject o = new JSONObject(json);
            long calendar = Long.parseLong(id);
            if (!isOwn(activity, calendar)) return SystemAppsBridge.error("immutable");
            ContentValues values = new ContentValues();
            values.put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, o.optString("title", ""));
            values.put(CalendarContract.Calendars.CALENDAR_COLOR, (int) o.optLong("color", 0xFF3F51B5L));
            Uri uri = asSyncAdapter(ContentUris.withAppendedId(CalendarContract.Calendars.CONTENT_URI, calendar), accountName(activity));
            return activity.getContentResolver().update(uri, values, null, null) > 0 ? "" : SystemAppsBridge.error("noCalendar");
        } catch (JSONException | SecurityException | IllegalArgumentException e) {
            return SystemAppsBridge.error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }

    /** Deletes one of the app's local calendars; returns "" or {"error": "immutable" | ...}. */
    public static String removeCalendar(Activity activity, String id) {
        if (!SystemAppsBridge.granted(activity, READ, WRITE)) return SystemAppsBridge.error("notAuthorized");
        try {
            long calendar = Long.parseLong(id);
            if (!isOwn(activity, calendar)) return SystemAppsBridge.error("immutable");
            Uri uri = asSyncAdapter(ContentUris.withAppendedId(CalendarContract.Calendars.CONTENT_URI, calendar), accountName(activity));
            return activity.getContentResolver().delete(uri, null, null) > 0 ? "" : SystemAppsBridge.error("noCalendar");
        } catch (SecurityException | IllegalArgumentException e) {
            return SystemAppsBridge.error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }
}
