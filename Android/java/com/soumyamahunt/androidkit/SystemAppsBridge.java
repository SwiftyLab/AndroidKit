package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ContentResolver;
import android.content.ContentUris;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.provider.CalendarContract;
import android.provider.ContactsContract;
import java.io.File;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.HashMap;
import java.util.Map;
import java.util.TimeZone;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Other apps' screens and the providers behind MessageUI, ContactsUI, EventKit and EventKitUI (AndroidJNIServices'
 * SystemApps.swift calls the static methods): the mail and SMS composers, the contacts app's picker, the calendar
 * app's event editor, {@link CalendarContract} and runtime permissions.
 *
 * <p>Activities started for a result go through a headless fragment of its own, so the activity needs no changes.
 * Each request ends with one call to {@link DocumentsBridge#nativeResult} on the main thread, as the document
 * pickers' do: its token, a status (0 done, 1 cancelled, 2 failed) and a payload.
 */
public final class SystemAppsBridge {
    private static final int MAIL = 1, MESSAGE = 2, CONTACT = 3, EVENT = 4, PERMISSIONS = 5, CONTACT_EDIT = 6;
    private static final String TAG = "com.soumyamahunt.androidkit.systemapps";

    private static final ExecutorService worker = Executors.newSingleThreadExecutor();
    private static final Map<Integer, Request> requests = new HashMap<>();
    private static int nextCode = 0x5A00;

    private SystemAppsBridge() {}

    static final class Request {
        long token;
        int kind;
        String title;
        long start;
        long lastEventId;
    }

    // MARK: Activities for a result

    /** The headless fragment that starts activities for their result and asks for permissions. */
    @SuppressWarnings("deprecation")
    public static final class ResultFragment extends android.app.Fragment {
        public ResultFragment() {}

        @Override
        public void onActivityResult(int requestCode, int resultCode, Intent data) {
            Request request = requests.remove(requestCode);
            if (request == null) return;
            Activity activity = getActivity();
            Context context = activity != null ? activity.getApplicationContext() : null;
            handleResult(context, request, resultCode, data);
        }

        @Override
        public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
            Request request = requests.remove(requestCode);
            if (request == null) return;
            boolean granted = grantResults.length > 0;
            for (int result : grantResults) granted &= result == PackageManager.PERMISSION_GRANTED;
            DocumentsBridge.finish(request.token, DocumentsBridge.DONE, granted ? "true" : "false");
        }
    }

    @SuppressWarnings("deprecation")
    private static ResultFragment fragment(Activity activity) {
        android.app.FragmentManager manager = activity.getFragmentManager();
        android.app.Fragment existing = manager.findFragmentByTag(TAG);
        if (existing instanceof ResultFragment) return (ResultFragment) existing;
        ResultFragment made = new ResultFragment();
        manager.beginTransaction().add(made, TAG).commitNow();
        return made;
    }

    private static int code(Request request) {
        int code = nextCode++;
        if (nextCode > 0x5AFF) nextCode = 0x5A00;
        requests.put(code, request);
        return code;
    }

    @SuppressWarnings("deprecation")
    private static boolean start(Activity activity, Intent intent, Request request) {
        int code = code(request);
        try {
            fragment(activity).startActivityForResult(intent, code);
            return true;
        } catch (ActivityNotFoundException | IllegalStateException | SecurityException e) {
            requests.remove(code);
            return false;
        }
    }

    private static boolean handles(Activity activity, Intent intent) {
        return intent.resolveActivity(activity.getPackageManager()) != null;
    }

    private static String[] strings(JSONArray array) throws JSONException {
        String[] result = new String[array.length()];
        for (int i = 0; i < result.length; i++) result[i] = array.getString(i);
        return result;
    }

    // MARK: Mail and messages

    private static Intent mailto() {
        return new Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:"));
    }

    /** An app handles {@code mailto:}. */
    public static boolean canComposeMail(Activity activity) {
        return handles(activity, mailto());
    }

    /** An app handles {@code smsto:}. */
    public static boolean canComposeMessage(Activity activity) {
        return handles(activity, new Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:")));
    }

    /** The mail app's compose screen. {@code json}: to, cc, bcc, subject, body, html, attachments [{path, mime, name}]. */
    public static boolean composeMail(Activity activity, long token, String json) {
        try {
            JSONObject o = new JSONObject(json);
            JSONArray attachments = o.optJSONArray("attachments");
            Intent intent;
            if (attachments == null || attachments.length() == 0) {
                intent = mailto();
            } else {
                ArrayList<Uri> uris = new ArrayList<>();
                ClipData clip = null;
                String type = null;
                for (int i = 0; i < attachments.length(); i++) {
                    JSONObject a = attachments.getJSONObject(i);
                    Uri uri = UIKitFileProvider.uriForFile(activity, new File(a.getString("path")));
                    uris.add(uri);
                    if (clip == null) clip = ClipData.newRawUri("", uri);
                    else clip.addItem(new ClipData.Item(uri));
                    String t = a.optString("mime", "application/octet-stream");
                    type = type == null || type.equals(t) ? t : "*/*";
                }
                intent = new Intent(uris.size() > 1 ? Intent.ACTION_SEND_MULTIPLE : Intent.ACTION_SEND);
                intent.setType(type);
                if (uris.size() > 1) intent.putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris);
                else intent.putExtra(Intent.EXTRA_STREAM, uris.get(0));
                intent.setClipData(clip);
                intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            }
            putAddresses(intent, Intent.EXTRA_EMAIL, o.optJSONArray("to"));
            putAddresses(intent, Intent.EXTRA_CC, o.optJSONArray("cc"));
            putAddresses(intent, Intent.EXTRA_BCC, o.optJSONArray("bcc"));
            String subject = o.optString("subject", "");
            if (!subject.isEmpty()) intent.putExtra(Intent.EXTRA_SUBJECT, subject);
            String body = o.optString("body", "");
            if (!body.isEmpty()) {
                intent.putExtra(Intent.EXTRA_TEXT, body);
                if (o.optBoolean("html")) intent.putExtra(Intent.EXTRA_HTML_TEXT, body);
            }
            if (intent.getAction() != null && !intent.getAction().equals(Intent.ACTION_SENDTO)) {
                intent = mailAppsOnly(activity, intent);
                if (intent == null) return false;
            } else if (!handles(activity, intent)) {
                return false;
            }
            Request request = new Request();
            request.token = token;
            request.kind = MAIL;
            return start(activity, intent, request);
        } catch (JSONException e) {
            return false;
        }
    }

    /**
     * {@code send} (a SEND intent, with attachments) for the mail apps only: those that handle {@code mailto:}. A
     * selector can't say that: since Android 14 the activity found through the selector must also match the SEND
     * intent itself, and a mail app's mailto: activity often doesn't, so the start fails. Instead each mail app that
     * takes the SEND intent gets its own copy; with several, a chooser offers them. Null when none takes it.
     */
    private static Intent mailAppsOnly(Activity activity, Intent send) {
        PackageManager pm = activity.getPackageManager();
        ArrayList<Intent> targets = new ArrayList<>();
        ArrayList<String> packages = new ArrayList<>();
        for (android.content.pm.ResolveInfo info : pm.queryIntentActivities(mailto(), 0)) {
            String pkg = info.activityInfo.packageName;
            if (packages.contains(pkg)) continue;
            packages.add(pkg);
            Intent target = new Intent(send);
            target.setPackage(pkg);
            if (handles(activity, target)) targets.add(target);
        }
        if (targets.isEmpty()) return null;
        if (targets.size() == 1) return targets.get(0);
        Intent chooser = Intent.createChooser(targets.remove(0), null);
        chooser.putExtra(Intent.EXTRA_INITIAL_INTENTS, targets.toArray(new Intent[0]));
        chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        return chooser;
    }

    private static void putAddresses(Intent intent, String key, JSONArray addresses) throws JSONException {
        if (addresses != null && addresses.length() > 0) intent.putExtra(key, strings(addresses));
    }

    /** The SMS app's compose screen. {@code json}: recipients, body. */
    public static boolean composeMessage(Activity activity, long token, String json) {
        try {
            JSONObject o = new JSONObject(json);
            JSONArray recipients = o.optJSONArray("recipients");
            StringBuilder to = new StringBuilder();
            if (recipients != null) {
                for (int i = 0; i < recipients.length(); i++) {
                    if (i > 0) to.append(';');
                    to.append(Uri.encode(recipients.getString(i), "+"));
                }
            }
            Intent intent = new Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:" + to));
            String body = o.optString("body", "");
            if (!body.isEmpty()) intent.putExtra("sms_body", body);
            Request request = new Request();
            request.token = token;
            request.kind = MESSAGE;
            return start(activity, intent, request);
        } catch (JSONException e) {
            return false;
        }
    }

    // MARK: Permissions

    /** 0 not determined, 1 denied, 2 granted, for all the permissions in {@code json} together. */
    public static int permissionState(Activity activity, String json) {
        try {
            String[] permissions = strings(new JSONArray(json));
            boolean all = true, refused = false;
            for (String p : permissions) {
                if (activity.checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) {
                    all = false;
                    if (activity.shouldShowRequestPermissionRationale(p)) refused = true;
                }
            }
            return all ? 2 : refused ? 1 : 0;
        } catch (JSONException e) {
            return 0;
        }
    }

    static boolean granted(Context context, String... permissions) {
        if (context == null) return false;
        for (String p : permissions) {
            if (context.checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) return false;
        }
        return true;
    }

    /** Asks for permissions; the result's payload is "true" when all were granted, else "false". */
    @SuppressWarnings("deprecation")
    public static boolean requestPermissions(Activity activity, long token, String json) {
        try {
            String[] permissions = strings(new JSONArray(json));
            if (granted(activity, permissions)) {
                DocumentsBridge.finish(token, DocumentsBridge.DONE, "true");
                return true;
            }
            Request request = new Request();
            request.token = token;
            request.kind = PERMISSIONS;
            int code = code(request);
            try {
                fragment(activity).requestPermissions(permissions, code);
                return true;
            } catch (IllegalStateException e) {
                requests.remove(code);
                return false;
            }
        } catch (JSONException e) {
            return false;
        }
    }

    // MARK: Contacts

    /** The contacts app's picker; the result's payload is the contact's JSON. */
    public static boolean pickContact(Activity activity, long token) {
        Intent intent = new Intent(Intent.ACTION_PICK, ContactsContract.Contacts.CONTENT_URI);
        Request request = new Request();
        request.token = token;
        request.kind = CONTACT;
        return start(activity, intent, request);
    }

    /**
     * The contacts app's editor. {@code json}: mode ("insert", "insertOrEdit" or "edit"), identifier (the lookup key,
     * for "edit") and the contact's fields as {@link #readContact} writes them. The result's payload is the saved
     * contact's JSON, "?" when it was saved but can't be read back, and the request is cancelled otherwise.
     */
    public static boolean editContact(Activity activity, long token, String json) {
        try {
            JSONObject o = new JSONObject(json);
            Intent intent;
            switch (o.optString("mode", "insert")) {
                case "edit": {
                    String key = o.optString("identifier", "");
                    if (key.isEmpty()) return false;
                    intent = new Intent(Intent.ACTION_EDIT, Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_LOOKUP_URI, key));
                    break;
                }
                case "insertOrEdit":
                    intent = new Intent(Intent.ACTION_INSERT_OR_EDIT);
                    intent.setType(ContactsContract.Contacts.CONTENT_ITEM_TYPE);
                    intent.putParcelableArrayListExtra(ContactsContract.Intents.Insert.DATA, contactRows(o));
                    break;
                default:
                    intent = new Intent(Intent.ACTION_INSERT, ContactsContract.Contacts.CONTENT_URI);
                    intent.putParcelableArrayListExtra(ContactsContract.Intents.Insert.DATA, contactRows(o));
                    break;
            }
            // Come back to the app once the contact is saved, rather than showing it in the contacts app.
            intent.putExtra("finishActivityOnSaveCompleted", true);
            Request request = new Request();
            request.token = token;
            request.kind = CONTACT_EDIT;
            return start(activity, intent, request);
        } catch (JSONException e) {
            return false;
        }
    }

    /** The data rows the editor starts with, one per field. */
    private static ArrayList<ContentValues> contactRows(JSONObject o) throws JSONException {
        ArrayList<ContentValues> rows = new ArrayList<>();
        ContentValues name = new ContentValues();
        name.put(ContactsContract.Data.MIMETYPE, ContactsContract.CommonDataKinds.StructuredName.CONTENT_ITEM_TYPE);
        name.put(ContactsContract.CommonDataKinds.StructuredName.PREFIX, o.optString("namePrefix", ""));
        name.put(ContactsContract.CommonDataKinds.StructuredName.GIVEN_NAME, o.optString("givenName", ""));
        name.put(ContactsContract.CommonDataKinds.StructuredName.MIDDLE_NAME, o.optString("middleName", ""));
        name.put(ContactsContract.CommonDataKinds.StructuredName.FAMILY_NAME, o.optString("familyName", ""));
        name.put(ContactsContract.CommonDataKinds.StructuredName.SUFFIX, o.optString("nameSuffix", ""));
        rows.add(name);
        String nickname = o.optString("nickname", "");
        if (!nickname.isEmpty()) {
            ContentValues v = new ContentValues();
            v.put(ContactsContract.Data.MIMETYPE, ContactsContract.CommonDataKinds.Nickname.CONTENT_ITEM_TYPE);
            v.put(ContactsContract.CommonDataKinds.Nickname.NAME, nickname);
            rows.add(v);
        }
        String company = o.optString("organizationName", ""), department = o.optString("departmentName", ""), job = o.optString("jobTitle", "");
        if (!company.isEmpty() || !department.isEmpty() || !job.isEmpty()) {
            ContentValues v = new ContentValues();
            v.put(ContactsContract.Data.MIMETYPE, ContactsContract.CommonDataKinds.Organization.CONTENT_ITEM_TYPE);
            v.put(ContactsContract.CommonDataKinds.Organization.COMPANY, company);
            v.put(ContactsContract.CommonDataKinds.Organization.DEPARTMENT, department);
            v.put(ContactsContract.CommonDataKinds.Organization.TITLE, job);
            rows.add(v);
        }
        JSONArray phones = o.optJSONArray("phoneNumbers");
        for (int i = 0; phones != null && i < phones.length(); i++) {
            JSONObject item = phones.getJSONObject(i);
            ContentValues v = new ContentValues();
            v.put(ContactsContract.Data.MIMETYPE, ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE);
            v.put(ContactsContract.CommonDataKinds.Phone.NUMBER, item.optString("value", ""));
            labelRow(v, phoneType(item.optString("label", "")), item.optString("label", ""));
            rows.add(v);
        }
        JSONArray emails = o.optJSONArray("emailAddresses");
        for (int i = 0; emails != null && i < emails.length(); i++) {
            JSONObject item = emails.getJSONObject(i);
            ContentValues v = new ContentValues();
            v.put(ContactsContract.Data.MIMETYPE, ContactsContract.CommonDataKinds.Email.CONTENT_ITEM_TYPE);
            v.put(ContactsContract.CommonDataKinds.Email.ADDRESS, item.optString("value", ""));
            labelRow(v, commonType(item.optString("label", "")), item.optString("label", ""));
            rows.add(v);
        }
        JSONArray urls = o.optJSONArray("urlAddresses");
        for (int i = 0; urls != null && i < urls.length(); i++) {
            JSONObject item = urls.getJSONObject(i);
            ContentValues v = new ContentValues();
            v.put(ContactsContract.Data.MIMETYPE, ContactsContract.CommonDataKinds.Website.CONTENT_ITEM_TYPE);
            v.put(ContactsContract.CommonDataKinds.Website.URL, item.optString("value", ""));
            labelRow(v, urlType(item.optString("label", "")), item.optString("label", ""));
            rows.add(v);
        }
        JSONArray postal = o.optJSONArray("postalAddresses");
        for (int i = 0; postal != null && i < postal.length(); i++) {
            JSONObject item = postal.getJSONObject(i);
            JSONObject a = item.optJSONObject("value");
            if (a == null) continue;
            ContentValues v = new ContentValues();
            v.put(ContactsContract.Data.MIMETYPE, ContactsContract.CommonDataKinds.StructuredPostal.CONTENT_ITEM_TYPE);
            v.put(ContactsContract.CommonDataKinds.StructuredPostal.STREET, a.optString("street", ""));
            v.put(ContactsContract.CommonDataKinds.StructuredPostal.NEIGHBORHOOD, a.optString("subLocality", ""));
            v.put(ContactsContract.CommonDataKinds.StructuredPostal.CITY, a.optString("city", ""));
            v.put(ContactsContract.CommonDataKinds.StructuredPostal.REGION, a.optString("state", ""));
            v.put(ContactsContract.CommonDataKinds.StructuredPostal.POSTCODE, a.optString("postalCode", ""));
            v.put(ContactsContract.CommonDataKinds.StructuredPostal.COUNTRY, a.optString("country", ""));
            labelRow(v, commonType(item.optString("label", "")), item.optString("label", ""));
            rows.add(v);
        }
        return rows;
    }

    /** A row's type (DATA2), and its label (DATA3) when the type is custom (0). */
    private static void labelRow(ContentValues v, int type, String label) {
        v.put(ContactsContract.Data.DATA2, type);
        if (type == 0) v.put(ContactsContract.Data.DATA3, label);
    }

    /** The reverse of {@link #phoneLabel}. */
    private static int phoneType(String label) {
        switch (label) {
            case "home": return ContactsContract.CommonDataKinds.Phone.TYPE_HOME;
            case "work": return ContactsContract.CommonDataKinds.Phone.TYPE_WORK;
            case "mobile": return ContactsContract.CommonDataKinds.Phone.TYPE_MOBILE;
            case "main": return ContactsContract.CommonDataKinds.Phone.TYPE_MAIN;
            case "homeFax": return ContactsContract.CommonDataKinds.Phone.TYPE_FAX_HOME;
            case "workFax": return ContactsContract.CommonDataKinds.Phone.TYPE_FAX_WORK;
            case "pager": return ContactsContract.CommonDataKinds.Phone.TYPE_PAGER;
            case "":
            case "other": return ContactsContract.CommonDataKinds.Phone.TYPE_OTHER;
            default: return ContactsContract.CommonDataKinds.Phone.TYPE_CUSTOM;
        }
    }

    /** The reverse of {@link #commonLabel}. */
    private static int commonType(String label) {
        switch (label) {
            case "home": return 1;
            case "work": return 2;
            case "":
            case "other": return 3;
            default: return 0;
        }
    }

    /** The reverse of {@link #urlLabel}. */
    private static int urlType(String label) {
        switch (label) {
            case "homePage": return ContactsContract.CommonDataKinds.Website.TYPE_HOMEPAGE;
            case "home": return ContactsContract.CommonDataKinds.Website.TYPE_HOME;
            case "work": return ContactsContract.CommonDataKinds.Website.TYPE_WORK;
            case "":
            case "other": return ContactsContract.CommonDataKinds.Website.TYPE_OTHER;
            default: return ContactsContract.CommonDataKinds.Website.TYPE_CUSTOM;
        }
    }

    private static String column(Cursor c, String name) {
        int i = c.getColumnIndex(name);
        if (i < 0 || c.isNull(i)) return "";
        String value = c.getString(i);
        return value == null ? "" : value;
    }

    private static String phoneLabel(int type, String custom) {
        switch (type) {
            case ContactsContract.CommonDataKinds.Phone.TYPE_HOME: return "home";
            case ContactsContract.CommonDataKinds.Phone.TYPE_WORK: return "work";
            case ContactsContract.CommonDataKinds.Phone.TYPE_MOBILE: return "mobile";
            case ContactsContract.CommonDataKinds.Phone.TYPE_MAIN: return "main";
            case ContactsContract.CommonDataKinds.Phone.TYPE_FAX_HOME: return "homeFax";
            case ContactsContract.CommonDataKinds.Phone.TYPE_FAX_WORK: return "workFax";
            case ContactsContract.CommonDataKinds.Phone.TYPE_PAGER: return "pager";
            case ContactsContract.CommonDataKinds.Phone.TYPE_CUSTOM: return custom;
            default: return "other";
        }
    }

    private static String urlLabel(int type, String custom) {
        // Website numbers its types its own way: HOMEPAGE 1, BLOG 2, PROFILE 3, HOME 4, WORK 5, FTP 6, OTHER 7.
        switch (type) {
            case ContactsContract.CommonDataKinds.Website.TYPE_HOMEPAGE: return "homePage";
            case ContactsContract.CommonDataKinds.Website.TYPE_HOME: return "home";
            case ContactsContract.CommonDataKinds.Website.TYPE_WORK: return "work";
            case ContactsContract.CommonDataKinds.Website.TYPE_CUSTOM: return custom;
            default: return "other";
        }
    }

    private static String commonLabel(int type, String custom) {
        // Email and StructuredPostal share TYPE_HOME 1, TYPE_WORK 2, TYPE_OTHER 3, TYPE_CUSTOM 0.
        switch (type) {
            case 1: return "home";
            case 2: return "work";
            case 0: return custom;
            default: return "other";
        }
    }

    private static int intColumn(Cursor c, String name) {
        int i = c.getColumnIndex(name);
        return i < 0 || c.isNull(i) ? -1 : c.getInt(i);
    }

    private static JSONObject labeled(String label, Object value) throws JSONException {
        JSONObject o = new JSONObject();
        if (label != null && !label.isEmpty()) o.put("label", label);
        o.put("value", value);
        return o;
    }

    /** A picked contact: its name from the granted URI, and its details when the app may read contacts. */
    static JSONObject readContact(Context context, Uri uri) throws JSONException {
        ContentResolver resolver = context.getContentResolver();
        JSONObject contact = new JSONObject();
        long id = -1;
        try (Cursor c = resolver.query(uri, new String[] { ContactsContract.Contacts._ID, ContactsContract.Contacts.LOOKUP_KEY,
                ContactsContract.Contacts.DISPLAY_NAME }, null, null, null)) {
            if (c == null || !c.moveToFirst()) return null;
            id = c.getLong(0);
            contact.put("identifier", c.isNull(1) ? String.valueOf(id) : c.getString(1));
            contact.put("displayName", column(c, ContactsContract.Contacts.DISPLAY_NAME));
        }
        boolean details = granted(context, "android.permission.READ_CONTACTS");
        contact.put("hasDetails", details);
        if (!details) return contact;
        JSONArray phones = new JSONArray(), emails = new JSONArray(), postal = new JSONArray(), urls = new JSONArray();
        try (Cursor c = resolver.query(ContactsContract.Data.CONTENT_URI, null, ContactsContract.Data.CONTACT_ID + " = ?",
                new String[] { String.valueOf(id) }, null)) {
            while (c != null && c.moveToNext()) {
                String mime = column(c, ContactsContract.Data.MIMETYPE);
                int type = intColumn(c, ContactsContract.Data.DATA2);
                String custom = column(c, ContactsContract.Data.DATA3);
                switch (mime) {
                    case ContactsContract.CommonDataKinds.StructuredName.CONTENT_ITEM_TYPE:
                        contact.put("namePrefix", column(c, ContactsContract.CommonDataKinds.StructuredName.PREFIX));
                        contact.put("givenName", column(c, ContactsContract.CommonDataKinds.StructuredName.GIVEN_NAME));
                        contact.put("middleName", column(c, ContactsContract.CommonDataKinds.StructuredName.MIDDLE_NAME));
                        contact.put("familyName", column(c, ContactsContract.CommonDataKinds.StructuredName.FAMILY_NAME));
                        contact.put("nameSuffix", column(c, ContactsContract.CommonDataKinds.StructuredName.SUFFIX));
                        break;
                    case ContactsContract.CommonDataKinds.Nickname.CONTENT_ITEM_TYPE:
                        contact.put("nickname", column(c, ContactsContract.CommonDataKinds.Nickname.NAME));
                        break;
                    case ContactsContract.CommonDataKinds.Organization.CONTENT_ITEM_TYPE:
                        contact.put("organizationName", column(c, ContactsContract.CommonDataKinds.Organization.COMPANY));
                        contact.put("departmentName", column(c, ContactsContract.CommonDataKinds.Organization.DEPARTMENT));
                        contact.put("jobTitle", column(c, ContactsContract.CommonDataKinds.Organization.TITLE));
                        break;
                    case ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE:
                        phones.put(labeled(phoneLabel(type, custom), column(c, ContactsContract.CommonDataKinds.Phone.NUMBER)));
                        break;
                    case ContactsContract.CommonDataKinds.Email.CONTENT_ITEM_TYPE:
                        emails.put(labeled(commonLabel(type, custom), column(c, ContactsContract.CommonDataKinds.Email.ADDRESS)));
                        break;
                    case ContactsContract.CommonDataKinds.Website.CONTENT_ITEM_TYPE:
                        urls.put(labeled(urlLabel(type, custom), column(c, ContactsContract.CommonDataKinds.Website.URL)));
                        break;
                    case ContactsContract.CommonDataKinds.StructuredPostal.CONTENT_ITEM_TYPE: {
                        JSONObject a = new JSONObject();
                        a.put("street", column(c, ContactsContract.CommonDataKinds.StructuredPostal.STREET));
                        a.put("subLocality", column(c, ContactsContract.CommonDataKinds.StructuredPostal.NEIGHBORHOOD));
                        a.put("city", column(c, ContactsContract.CommonDataKinds.StructuredPostal.CITY));
                        a.put("state", column(c, ContactsContract.CommonDataKinds.StructuredPostal.REGION));
                        a.put("postalCode", column(c, ContactsContract.CommonDataKinds.StructuredPostal.POSTCODE));
                        a.put("country", column(c, ContactsContract.CommonDataKinds.StructuredPostal.COUNTRY));
                        postal.put(labeled(commonLabel(type, custom), a));
                        break;
                    }
                    default:
                        break;
                }
            }
        }
        contact.put("phoneNumbers", phones);
        contact.put("emailAddresses", emails);
        contact.put("postalAddresses", postal);
        contact.put("urlAddresses", urls);
        return contact;
    }

    // MARK: Calendar

    private static final String[] CALENDAR_COLUMNS = {
        CalendarContract.Calendars._ID, CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, CalendarContract.Calendars.ACCOUNT_NAME,
        CalendarContract.Calendars.CALENDAR_COLOR, CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL, CalendarContract.Calendars.IS_PRIMARY,
        CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.Calendars.OWNER_ACCOUNT,
    };

    /** The visible calendars as JSON: id, title, account, color, writable, primary, accountType, owner. "[]" without READ_CALENDAR. */
    public static String calendars(Activity activity) {
        return calendarList(activity).toString();
    }

    private static JSONArray calendarList(Context context) {
        JSONArray result = new JSONArray();
        if (!granted(context, "android.permission.READ_CALENDAR")) return result;
        try (Cursor c = context.getContentResolver().query(CalendarContract.Calendars.CONTENT_URI, CALENDAR_COLUMNS,
                CalendarContract.Calendars.VISIBLE + " = 1", null, null)) {
            while (c != null && c.moveToNext()) {
                JSONObject o = new JSONObject();
                o.put("id", String.valueOf(c.getLong(0)));
                o.put("title", c.isNull(1) ? "" : c.getString(1));
                o.put("account", c.isNull(2) ? "" : c.getString(2));
                o.put("color", c.isNull(3) ? 0xFF3F51B5L : (c.getInt(3) & 0xFFFFFFFFL));
                o.put("writable", !c.isNull(4) && c.getInt(4) >= CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR);
                o.put("primary", !c.isNull(5) && c.getInt(5) == 1);
                o.put("accountType", c.isNull(6) ? "" : c.getString(6));
                o.put("owner", c.isNull(7) ? "" : c.getString(7));
                result.put(o);
            }
        } catch (JSONException | SecurityException e) {
            return new JSONArray();
        }
        return result;
    }

    /** The calendar to add to: the one named, else the first writable primary one, else the first writable one. */
    static long calendarFor(Context context, String named) throws JSONException {
        JSONArray all = calendarList(context);
        long fallback = -1;
        for (int i = 0; i < all.length(); i++) {
            JSONObject o = all.getJSONObject(i);
            if (!o.getBoolean("writable")) continue;
            long id = Long.parseLong(o.getString("id"));
            if (named != null && !named.isEmpty()) {
                if (named.equals(o.getString("id"))) return id;
                continue;
            }
            if (o.getBoolean("primary")) return id;
            if (fallback < 0) fallback = id;
        }
        return fallback;
    }

    static ContentValues eventValues(JSONObject o) {
        ContentValues values = new ContentValues();
        boolean allDay = o.optBoolean("allDay");
        String zone = o.optString("timeZone", "");
        long start = o.optLong("start"), end = o.optLong("end");
        if (allDay) {
            // The provider keeps all-day events at UTC midnights, DTEND the midnight after the last day. The event's
            // times are in its own zone (the device's when it has none): move its first and last days to UTC.
            TimeZone local = zone.isEmpty() ? TimeZone.getDefault() : TimeZone.getTimeZone(zone);
            long first = utcMidnight(start, local, 0);
            long last = utcMidnight(Math.max(end - 1, start), local, 1);
            start = first;
            end = Math.max(last, first + 24L * 60 * 60 * 1000);
        }
        values.put(CalendarContract.Events.TITLE, o.optString("title", ""));
        values.put(CalendarContract.Events.DTSTART, start);
        values.put(CalendarContract.Events.DTEND, end);
        values.put(CalendarContract.Events.ALL_DAY, allDay ? 1 : 0);
        values.put(CalendarContract.Events.EVENT_TIMEZONE, allDay ? "UTC" : zone.isEmpty() ? TimeZone.getDefault().getID() : zone);
        values.put(CalendarContract.Events.EVENT_LOCATION, o.optString("location", ""));
        values.put(CalendarContract.Events.DESCRIPTION, description(o));
        return values;
    }

    /** UTC midnight of the day {@code ms} falls on in {@code zone}, {@code days} days later. */
    private static long utcMidnight(long ms, TimeZone zone, int days) {
        Calendar local = Calendar.getInstance(zone);
        local.setTimeInMillis(ms);
        Calendar utc = Calendar.getInstance(TimeZone.getTimeZone("UTC"));
        utc.clear();
        utc.set(local.get(Calendar.YEAR), local.get(Calendar.MONTH), local.get(Calendar.DAY_OF_MONTH));
        utc.add(Calendar.DAY_OF_MONTH, days);
        return utc.getTimeInMillis();
    }

    /** The notes, then the URL on a line of its own: Android's events have no URL field. */
    private static String description(JSONObject o) {
        String notes = o.optString("notes", ""), url = o.optString("url", "");
        if (url.isEmpty()) return notes;
        return notes.isEmpty() ? url : notes + "\n\n" + url;
    }

    static String error(String code) {
        return "{\"error\":\"" + code + "\"}";
    }

    /** Adds an event; returns {"id"} or {"error": "notAuthorized" | "noCalendar" | message}. */
    public static String insertEvent(Activity activity, String json) {
        if (!granted(activity, "android.permission.READ_CALENDAR", "android.permission.WRITE_CALENDAR")) return error("notAuthorized");
        try {
            JSONObject o = new JSONObject(json);
            long calendar = calendarFor(activity, o.optString("calendar", ""));
            if (calendar < 0) return error("noCalendar");
            ContentValues values = eventValues(o);
            values.put(CalendarContract.Events.CALENDAR_ID, calendar);
            Uri uri = activity.getContentResolver().insert(CalendarContract.Events.CONTENT_URI, values);
            if (uri == null) return error("insert failed");
            return new JSONObject().put("id", String.valueOf(ContentUris.parseId(uri))).toString();
        } catch (JSONException | SecurityException | IllegalArgumentException e) {
            return error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }

    /** Changes an event; returns "" or {"error"}. */
    public static String updateEvent(Activity activity, String id, String json) {
        if (!granted(activity, "android.permission.READ_CALENDAR", "android.permission.WRITE_CALENDAR")) return error("notAuthorized");
        try {
            JSONObject o = new JSONObject(json);
            ContentValues values = eventValues(o);
            String named = o.optString("calendar", "");
            if (!named.isEmpty()) {
                long calendar = calendarFor(activity, named);
                if (calendar < 0) return error("noCalendar");
                values.put(CalendarContract.Events.CALENDAR_ID, calendar);
            }
            Uri uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, Long.parseLong(id));
            return activity.getContentResolver().update(uri, values, null, null) > 0 ? "" : error("noSuchEvent");
        } catch (JSONException | SecurityException | IllegalArgumentException e) {
            return error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }

    /** Deletes an event; returns "" or {"error"}. */
    public static String removeEvent(Activity activity, String id) {
        if (!granted(activity, "android.permission.WRITE_CALENDAR")) return error("notAuthorized");
        try {
            Uri uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, Long.parseLong(id));
            return activity.getContentResolver().delete(uri, null, null) > 0 ? "" : error("noSuchEvent");
        } catch (SecurityException | IllegalArgumentException e) {
            return error(String.valueOf(e.getMessage()).replace("\"", "'"));
        }
    }

    /** The highest event ID so far, to find the event an editor adds; -1 without READ_CALENDAR. */
    private static long lastEventId(Context context) {
        if (!granted(context, "android.permission.READ_CALENDAR")) return -1;
        try (Cursor c = context.getContentResolver().query(CalendarContract.Events.CONTENT_URI, new String[] { CalendarContract.Events._ID },
                null, null, CalendarContract.Events._ID + " DESC")) {
            return c != null && c.moveToFirst() ? c.getLong(0) : 0;
        } catch (SecurityException | IllegalArgumentException e) {
            return -1;
        }
    }

    /** The calendar app's editor for a new event. {@code json}: title, start, end (ms), allDay, location, notes, url. */
    public static boolean editEvent(Activity activity, long token, String json) {
        try {
            JSONObject o = new JSONObject(json);
            Intent intent = new Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI);
            intent.putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, o.optLong("start"));
            intent.putExtra(CalendarContract.EXTRA_EVENT_END_TIME, o.optLong("end"));
            intent.putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, o.optBoolean("allDay"));
            intent.putExtra(CalendarContract.Events.TITLE, o.optString("title", ""));
            String location = o.optString("location", "");
            if (!location.isEmpty()) intent.putExtra(CalendarContract.Events.EVENT_LOCATION, location);
            String description = description(o);
            if (!description.isEmpty()) intent.putExtra(CalendarContract.Events.DESCRIPTION, description);
            String zone = o.optString("timeZone", "");
            if (!zone.isEmpty()) intent.putExtra(CalendarContract.Events.EVENT_TIMEZONE, zone);
            // The calendar asked for; calendar apps that don't read it start in their own default.
            String calendar = o.optString("calendar", "");
            if (!calendar.isEmpty()) {
                try {
                    intent.putExtra(CalendarContract.Events.CALENDAR_ID, Long.parseLong(calendar));
                } catch (NumberFormatException e) {
                    // Not a provider calendar ID.
                }
            }
            Request request = new Request();
            request.token = token;
            request.kind = EVENT;
            request.title = o.optString("title", "");
            request.start = o.optLong("start");
            request.lastEventId = lastEventId(activity);
            return start(activity, intent, request);
        } catch (JSONException e) {
            return false;
        }
    }

    /** The event the editor added: one newer than any before it, with the title and start asked for. */
    private static String findAddedEvent(Context context, Request request) {
        if (request.lastEventId < 0 || !granted(context, "android.permission.READ_CALENDAR")) return "?";
        try (Cursor c = context.getContentResolver().query(CalendarContract.Events.CONTENT_URI,
                new String[] { CalendarContract.Events._ID, CalendarContract.Events.TITLE, CalendarContract.Events.DTSTART },
                CalendarContract.Events._ID + " > ? AND " + CalendarContract.Events.DELETED + " = 0",
                new String[] { String.valueOf(request.lastEventId) }, CalendarContract.Events._ID + " DESC")) {
            String newest = "";
            while (c != null && c.moveToNext()) {
                String title = c.isNull(1) ? "" : c.getString(1);
                if (title.equals(request.title) && !c.isNull(2) && c.getLong(2) == request.start) return String.valueOf(c.getLong(0));
                // Edited in the editor: the newest event added since is the one.
                if (newest.isEmpty()) newest = String.valueOf(c.getLong(0));
            }
            return newest;
        } catch (SecurityException | IllegalArgumentException e) {
            return "?";
        }
    }

    // MARK: Results

    static void handleResult(Context context, Request request, int resultCode, Intent data) {
        switch (request.kind) {
            case MAIL:
            case MESSAGE:
                // Mail and SMS apps don't report whether they sent anything.
                DocumentsBridge.finish(request.token, DocumentsBridge.DONE, "");
                return;
            case EVENT:
                if (context == null) {
                    DocumentsBridge.finish(request.token, DocumentsBridge.DONE, "?");
                    return;
                }
                // Calendar apps don't report a result either; look for the event, off the main thread.
                worker.execute(() -> DocumentsBridge.finish(request.token, DocumentsBridge.DONE, findAddedEvent(context, request)));
                return;
            case CONTACT: {
                Uri uri = data != null ? data.getData() : null;
                if (resultCode != Activity.RESULT_OK || uri == null || context == null) {
                    DocumentsBridge.finish(request.token, DocumentsBridge.CANCELLED, "");
                    return;
                }
                worker.execute(() -> {
                    try {
                        JSONObject contact = readContact(context, uri);
                        if (contact == null) DocumentsBridge.finish(request.token, DocumentsBridge.CANCELLED, "");
                        else DocumentsBridge.finish(request.token, DocumentsBridge.DONE, contact.toString());
                    } catch (JSONException | SecurityException | IllegalArgumentException e) {
                        DocumentsBridge.finish(request.token, DocumentsBridge.FAILED, String.valueOf(e.getMessage()));
                    }
                });
                return;
            }
            case CONTACT_EDIT: {
                Uri uri = data != null ? data.getData() : null;
                if (resultCode != Activity.RESULT_OK || context == null) {
                    DocumentsBridge.finish(request.token, DocumentsBridge.CANCELLED, "");
                    return;
                }
                if (uri == null) {
                    DocumentsBridge.finish(request.token, DocumentsBridge.DONE, "?");
                    return;
                }
                worker.execute(() -> {
                    String payload = "?";
                    try {
                        Uri target = uri;
                        // Editors report the raw contact they wrote; its contact is what readContact reads.
                        if (uri.toString().contains("/raw_contacts/")) {
                            Uri lookup = ContactsContract.RawContacts.getContactLookupUri(context.getContentResolver(), uri);
                            if (lookup != null) target = lookup;
                        }
                        JSONObject contact = readContact(context, target);
                        if (contact != null && contact.optBoolean("hasDetails")) payload = contact.toString();
                    } catch (JSONException | SecurityException | IllegalArgumentException e) {
                        // Saved, but the app can't read it back.
                    }
                    DocumentsBridge.finish(request.token, DocumentsBridge.DONE, payload);
                });
                return;
            }
            default:
                DocumentsBridge.finish(request.token, DocumentsBridge.CANCELLED, "");
        }
    }
}
