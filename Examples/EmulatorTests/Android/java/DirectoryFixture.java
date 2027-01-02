package com.soumyamahunt.emulatortests;

import android.content.ContentProvider;
import android.content.ContentUris;
import android.content.ContentValues;
import android.provider.CalendarContract.Events;
import android.provider.CalendarContract.Calendars;
import android.provider.ContactsContract.Groups;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.provider.CalendarContract;
import android.provider.ContactsContract;
import android.provider.MediaStore;
import android.provider.ContactsContract.CommonDataKinds.Email;
import android.provider.ContactsContract.CommonDataKinds.GroupMembership;
import android.provider.ContactsContract.CommonDataKinds.Phone;

/** An in-memory provider. Never registered with the system calendar or backed by a user account. */
final class DirectoryFixture extends ContentProvider {
    @Override public boolean onCreate() { return true; }
    @Override public String getType(Uri uri) { return null; }
    private static final Uri EVENT = ContentUris.withAppendedId(Events.CONTENT_URI, 25);
    private static final Uri CALENDAR = ContentUris.withAppendedId(Calendars.CONTENT_URI, 9);
    private static final Uri GROUP = ContentUris.withAppendedId(Groups.CONTENT_URI, 13);
    private ContentValues event, calendar, group;

    @Override public Uri insert(Uri uri, ContentValues values) {
        if (Events.CONTENT_URI.equals(uri) && event == null && values.getAsLong(Events.CALENDAR_ID) == 7) {
            event = new ContentValues(values);
            return EVENT;
        }
        if (Calendars.CONTENT_URI.equals(uri.buildUpon().clearQuery().build()) && calendar == null
                && CalendarContract.ACCOUNT_TYPE_LOCAL.equals(values.getAsString(Calendars.ACCOUNT_TYPE))) {
            calendar = new ContentValues(values);
            return CALENDAR;
        }
        if (Groups.CONTENT_URI.equals(uri) && group == null
                && "Classes".equals(values.getAsString(Groups.ACCOUNT_NAME))) {
            group = new ContentValues(values);
            return GROUP;
        }
        throw new IllegalArgumentException("Unexpected insert " + uri);
    }

    @Override public int update(Uri uri, ContentValues values, String where, String[] args) {
        Uri target = uri.buildUpon().clearQuery().build();
        ContentValues row = EVENT.equals(target) ? event : CALENDAR.equals(target) ? calendar
                : GROUP.equals(target) ? group : null;
        if (row == null) return 0;
        // The bridge stores UTC midnights, then reads the dates back at device-local midnights.
        if (EVENT.equals(target) && values.getAsInteger(Events.ALL_DAY) == 1
                && (values.getAsLong(Events.DTSTART) != 0 || values.getAsLong(Events.DTEND) != 86400000)) {
            throw new IllegalArgumentException("Unexpected all-day bounds");
        }
        row.putAll(values);
        return 1;
    }

    @Override public int delete(Uri uri, String where, String[] args) {
        Uri target = uri.buildUpon().clearQuery().build();
        if (EVENT.equals(target) && event != null) event = null;
        else if (CALENDAR.equals(target) && calendar != null) calendar = null;
        else if (GROUP.equals(target) && group != null) group = null;
        else return 0;
        return 1;
    }

    @Override public Cursor query(Uri uri, String[] columns, String where, String[] args, String order) {
        if (uri.equals(ContactsContract.Data.CONTENT_URI)) {
            MatrixCursor data = new MatrixCursor(new String[] {ContactsContract.Data.CONTACT_ID,
                    ContactsContract.Data.MIMETYPE, ContactsContract.Data.DATA1, ContactsContract.Data.DATA2});
            data.addRow(new Object[] {8, Email.CONTENT_ITEM_TYPE, "pat@example.invalid", Email.TYPE_WORK});
            data.addRow(new Object[] {8, Phone.CONTENT_ITEM_TYPE, "5550102", Phone.TYPE_MOBILE});
            data.addRow(new Object[] {8, GroupMembership.CONTENT_ITEM_TYPE, 12, null});
            return data;
        }
        MatrixCursor cursor = new MatrixCursor(columns);
        if (uri.equals(MediaStore.Images.Media.EXTERNAL_CONTENT_URI)) {
            cursor.addRow(new Object[] {3, "image/jpeg", 24, 32, null, 300, 301, null, 1, "Sketch.jpg", 90, 5, "Art", 912});
        } else if (uri.equals(MediaStore.Video.Media.EXTERNAL_CONTENT_URI)) {
            cursor.addRow(new Object[] {4, "video/mp4", 48, 24, 304500, 305, 305, 1250, 0, "Demo.mp4", 0, 5, "Art", 4100});
        } else if (uri.equals(CalendarContract.Calendars.CONTENT_URI)) {
            cursor.addRow(new Object[] {7, "Classes", "Local", 0xff336688, 700, 1, "LOCAL", "School"});
            if (calendar != null) cursor.addRow(new Object[] {9, calendar.get(Calendars.CALENDAR_DISPLAY_NAME),
                    calendar.get(Calendars.ACCOUNT_NAME), calendar.get(Calendars.CALENDAR_COLOR), 700, 0,
                    calendar.get(Calendars.ACCOUNT_TYPE), calendar.get(Calendars.OWNER_ACCOUNT)});
        } else if (CALENDAR.equals(uri) && calendar != null) {
            cursor.addRow(new Object[] {calendar.get(Calendars.ACCOUNT_NAME), calendar.get(Calendars.ACCOUNT_TYPE)});
        } else if (Events.CONTENT_URI.equals(uri) && args != null && "25".equals(args[0]) && event != null) {
            cursor.addRow(new Object[] {25, 7, event.get(Events.TITLE), event.get(Events.DTSTART), event.get(Events.DTEND),
                    event.get(Events.ALL_DAY), event.get(Events.EVENT_TIMEZONE), event.get(Events.EVENT_LOCATION),
                    event.get(Events.DESCRIPTION), null, 1, 1, null, null, null, null});
        } else if (uri.equals(CalendarContract.Events.CONTENT_URI) && args != null
                   && ("24".equals(args[0]) || "class-24".equals(args[0]))) {
            cursor.addRow(new Object[] {24, 7, "Drawing", 1500, null, 0, "UTC", "Studio", null,
                                        "FREQ=WEEKLY", 1, 1, "teacher@example.invalid", "class-24", null, "PT1H"});
        } else if (uri.toString().equals(CalendarContract.Instances.CONTENT_URI + "/0/4000000")
                   && where != null && where.contains("IN (7)")) {
            cursor.addRow(new Object[] {24, 7, "Drawing", 1500, 3601500, 0, "UTC", "Studio", null,
                                        "FREQ=WEEKLY", 1, 1, "teacher@example.invalid", "class-24", null});
        } else if (uri.equals(CalendarContract.Reminders.CONTENT_URI)) {
            cursor.addRow(new Object[] {15});
            cursor.addRow(new Object[] {45});
        } else if (uri.equals(CalendarContract.Attendees.CONTENT_URI)) {
            cursor.addRow(new Object[] {"Pat", "pat@example.invalid", 1, 2, 1});
        } else if (uri.equals(Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_LOOKUP_URI, "pat"))) {
            cursor.addRow(new Object[] {8});
        } else if (uri.equals(ContactsContract.Contacts.CONTENT_URI)) {
            if (columns.length == 1) cursor.addRow(new Object[] {3100});
            else if ("_id IN (8)".equals(where)) cursor.addRow(new Object[] {8, "pat", "Pat", null});
        } else if (uri.equals(ContactsContract.RawContacts.CONTENT_URI)) {
            if (columns.length == 2) {
                cursor.addRow(new Object[] {"test.exchange", "Clubs"});
                cursor.addRow(new Object[] {"test.carddav", "Classes"});
                cursor.addRow(new Object[] {"test.carddav", "Classes"});
            } else {
                cursor.addRow(new Object[] {101, 8, "test.carddav", "Classes"});
            }
        } else if (uri.equals(ContactsContract.Groups.CONTENT_URI)) {
            cursor.addRow(new Object[] {12, "Art", "test.carddav", "Classes"});
            if (group != null) cursor.addRow(new Object[] {13, group.get(Groups.TITLE),
                    group.get(Groups.ACCOUNT_TYPE), group.get(Groups.ACCOUNT_NAME)});
        }
        return cursor;
    }
}
