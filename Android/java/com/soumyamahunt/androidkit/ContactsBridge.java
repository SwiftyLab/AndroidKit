package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.ContentProviderOperation;
import android.content.ContentProviderResult;
import android.content.ContentResolver;
import android.content.ContentUris;
import android.content.Context;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.provider.ContactsContract;
import android.provider.ContactsContract.CommonDataKinds.Email;
import android.provider.ContactsContract.CommonDataKinds.Event;
import android.provider.ContactsContract.CommonDataKinds.GroupMembership;
import android.provider.ContactsContract.CommonDataKinds.Im;
import android.provider.ContactsContract.CommonDataKinds.Nickname;
import android.provider.ContactsContract.CommonDataKinds.Note;
import android.provider.ContactsContract.CommonDataKinds.Organization;
import android.provider.ContactsContract.CommonDataKinds.Phone;
import android.provider.ContactsContract.CommonDataKinds.Photo;
import android.provider.ContactsContract.CommonDataKinds.Relation;
import android.provider.ContactsContract.CommonDataKinds.StructuredName;
import android.provider.ContactsContract.CommonDataKinds.StructuredPostal;
import android.provider.ContactsContract.CommonDataKinds.Website;
import android.util.Base64;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * The contacts provider behind Contacts' {@code CNContactStore} (AndroidJNIServices' Contacts.swift calls the static
 * methods): contacts with their details, groups, the accounts they're in, and saving. Every method runs on the
 * calling thread and answers with JSON: the result, or {@code {"error": ...}} ("notAuthorized", "noSuchRecord:<id>",
 * or a message).
 */
// Instant-messaging rows (CommonDataKinds.Im) are deprecated since API 31 but are still the only way to read and
// write the addresses contacts already hold, so the class keeps using them.
@SuppressWarnings("deprecation")
public final class ContactsBridge {
    private static final String READ = "android.permission.READ_CONTACTS";
    private static final String WRITE = "android.permission.WRITE_CONTACTS";
    private static final String LOCAL = "local";

    private ContactsBridge() {}

    private static boolean granted(Context context, String permission) {
        return context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED;
    }

    private static String error(String message) {
        try {
            return new JSONObject().put("error", message).toString();
        } catch (JSONException e) {
            return "{\"error\":\"failed\"}";
        }
    }

    private static String column(Cursor c, String name) {
        int i = c.getColumnIndex(name);
        if (i < 0 || c.isNull(i)) return "";
        String value = c.getString(i);
        return value == null ? "" : value;
    }

    private static int intColumn(Cursor c, String name) {
        int i = c.getColumnIndex(name);
        return i < 0 || c.isNull(i) ? -1 : c.getInt(i);
    }

    private static String container(String type, String name) {
        if (type == null || type.isEmpty()) return LOCAL;
        return type + "/" + (name == null ? "" : name);
    }

    // MARK: Labels

    private static String phoneLabel(int type, String custom) {
        switch (type) {
            case Phone.TYPE_HOME: return "home";
            case Phone.TYPE_WORK: return "work";
            case Phone.TYPE_MOBILE: return "mobile";
            case Phone.TYPE_MAIN: return "main";
            case Phone.TYPE_FAX_HOME: return "homeFax";
            case Phone.TYPE_FAX_WORK: return "workFax";
            case Phone.TYPE_OTHER_FAX: return "otherFax";
            case Phone.TYPE_PAGER: return "pager";
            case Phone.TYPE_CUSTOM: return custom;
            default: return "other";
        }
    }

    private static int phoneType(String label) {
        switch (label) {
            case "home": return Phone.TYPE_HOME;
            case "work": return Phone.TYPE_WORK;
            case "mobile": case "iPhone": return Phone.TYPE_MOBILE;
            case "main": return Phone.TYPE_MAIN;
            case "homeFax": return Phone.TYPE_FAX_HOME;
            case "workFax": return Phone.TYPE_FAX_WORK;
            case "otherFax": return Phone.TYPE_OTHER_FAX;
            case "pager": return Phone.TYPE_PAGER;
            case "other": case "": return Phone.TYPE_OTHER;
            default: return Phone.TYPE_CUSTOM;
        }
    }

    private static String urlLabel(int type, String custom) {
        switch (type) {
            case Website.TYPE_HOMEPAGE: return "homePage";
            case Website.TYPE_HOME: return "home";
            case Website.TYPE_WORK: return "work";
            case Website.TYPE_CUSTOM: return custom;
            default: return "other";
        }
    }

    private static int urlType(String label) {
        switch (label) {
            case "homePage": return Website.TYPE_HOMEPAGE;
            case "home": return Website.TYPE_HOME;
            case "work": return Website.TYPE_WORK;
            case "other": case "": return Website.TYPE_OTHER;
            default: return Website.TYPE_CUSTOM;
        }
    }

    /** Email, StructuredPostal and Im share TYPE_HOME 1, TYPE_WORK 2, TYPE_OTHER 3, TYPE_CUSTOM 0. */
    private static String commonLabel(int type, String custom) {
        switch (type) {
            case 1: return "home";
            case 2: return "work";
            case 0: return custom;
            default: return "other";
        }
    }

    private static int commonType(String label) {
        switch (label) {
            case "home": return 1;
            case "work": return 2;
            case "other": case "": return 3;
            default: return 0;
        }
    }

    private static final String[] RELATIONS = {
        null, "assistant", "brother", "child", "domesticPartner", "father", "friend", "manager", "mother", "parent",
        "partner", "referredBy", "relative", "sister", "spouse",
    };

    private static String relationLabel(int type, String custom) {
        if (type > 0 && type < RELATIONS.length) return RELATIONS[type];
        return custom;
    }

    private static int relationType(String label) {
        for (int i = 1; i < RELATIONS.length; i++) if (RELATIONS[i].equals(label)) return i;
        return Relation.TYPE_CUSTOM;
    }

    private static final String[] SERVICES = { "AIM", "MSN", "Yahoo", "Skype", "QQ", "GoogleTalk", "ICQ", "Jabber" };

    private static String imService(int protocol, String custom) {
        if (protocol >= 0 && protocol < SERVICES.length) return SERVICES[protocol];
        return custom;
    }

    private static int imProtocol(String service) {
        for (int i = 0; i < SERVICES.length; i++) if (SERVICES[i].equalsIgnoreCase(service)) return i;
        return Im.PROTOCOL_CUSTOM;
    }

    private static String eventLabel(int type, String custom) {
        switch (type) {
            case Event.TYPE_ANNIVERSARY: return "anniversary";
            case Event.TYPE_BIRTHDAY: return "birthday";
            case Event.TYPE_CUSTOM: return custom;
            default: return "other";
        }
    }

    private static JSONObject labeled(String label, Object value) throws JSONException {
        JSONObject o = new JSONObject();
        if (label != null && !label.isEmpty()) o.put("label", label);
        o.put("value", value);
        return o;
    }

    // MARK: Reading

    private static byte[] read(InputStream in) throws java.io.IOException {
        if (in == null) return null;
        try (InputStream stream = in) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buffer = new byte[16384];
            int n;
            while ((n = stream.read(buffer)) > 0) out.write(buffer, 0, n);
            return out.toByteArray();
        }
    }

    /** The contact IDs a query's filters leave, or null for every contact. */
    private static Set<Long> filter(ContentResolver resolver, JSONObject q) throws JSONException {
        Set<Long> ids = null;
        JSONArray keys = q.optJSONArray("identifiers");
        if (keys != null) {
            Set<Long> found = new LinkedHashSet<>();
            for (int i = 0; i < keys.length(); i++) {
                Uri uri = Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_LOOKUP_URI, keys.getString(i));
                try (Cursor c = resolver.query(uri, new String[] { ContactsContract.Contacts._ID }, null, null, null)) {
                    if (c != null && c.moveToFirst()) found.add(c.getLong(0));
                } catch (RuntimeException e) {
                    // An unknown key: no contact.
                }
            }
            ids = found;
        }
        String name = q.optString("name", "");
        if (!name.isEmpty()) {
            ids = intersect(ids, contactIds(resolver, ContactsContract.Contacts.CONTENT_URI, ContactsContract.Contacts._ID,
                ContactsContract.Contacts.DISPLAY_NAME_PRIMARY + " LIKE ?", new String[] { "%" + name + "%" }));
        }
        String phone = q.optString("phone", "");
        if (!phone.isEmpty()) {
            Uri uri = Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(phone));
            ids = intersect(ids, contactIds(resolver, uri, ContactsContract.PhoneLookup._ID, null, null));
        }
        String email = q.optString("email", "");
        if (!email.isEmpty()) {
            ids = intersect(ids, contactIds(resolver, ContactsContract.Data.CONTENT_URI, ContactsContract.Data.CONTACT_ID,
                ContactsContract.Data.MIMETYPE + " = ? AND " + Email.ADDRESS + " = ? COLLATE NOCASE",
                new String[] { Email.CONTENT_ITEM_TYPE, email }));
        }
        String group = q.optString("group", "");
        if (!group.isEmpty()) {
            ids = intersect(ids, contactIds(resolver, ContactsContract.Data.CONTENT_URI, ContactsContract.Data.CONTACT_ID,
                ContactsContract.Data.MIMETYPE + " = ? AND " + GroupMembership.GROUP_ROW_ID + " = ?",
                new String[] { GroupMembership.CONTENT_ITEM_TYPE, group }));
        }
        String inContainer = q.optString("container", "");
        if (!inContainer.isEmpty()) {
            Set<Long> found = new LinkedHashSet<>();
            try (Cursor c = resolver.query(ContactsContract.RawContacts.CONTENT_URI, new String[] {
                    ContactsContract.RawContacts.CONTACT_ID, ContactsContract.RawContacts.ACCOUNT_TYPE, ContactsContract.RawContacts.ACCOUNT_NAME },
                    ContactsContract.RawContacts.DELETED + " = 0", null, null)) {
                while (c != null && c.moveToNext()) {
                    if (!c.isNull(0) && container(c.getString(1), c.getString(2)).equals(inContainer)) found.add(c.getLong(0));
                }
            }
            ids = intersect(ids, found);
        }
        return ids;
    }

    private static Set<Long> intersect(Set<Long> a, Set<Long> b) {
        if (a == null) return b;
        a.retainAll(b);
        return a;
    }

    private static Set<Long> contactIds(ContentResolver resolver, Uri uri, String column, String selection, String[] args) {
        Set<Long> ids = new LinkedHashSet<>();
        try (Cursor c = resolver.query(uri, new String[] { column }, selection, args, null)) {
            while (c != null && c.moveToNext()) if (!c.isNull(0)) ids.add(c.getLong(0));
        }
        return ids;
    }

    /** The contacts a query (JSON: identifiers, name, phone, email, group, container, images) finds, by display name. */
    public static String contacts(Activity activity, String json) {
        Context context = activity.getApplicationContext();
        if (!granted(context, READ)) return error("notAuthorized");
        ContentResolver resolver = context.getContentResolver();
        try {
            JSONObject q = new JSONObject(json);
            boolean images = q.optBoolean("images");
            Set<Long> wanted = filter(resolver, q);
            Map<Long, JSONObject> contacts = new LinkedHashMap<>();
            String selection = null, dataSelection = null;
            if (wanted != null) {
                if (wanted.isEmpty()) return new JSONArray().toString();
                StringBuilder in = new StringBuilder();
                for (Long id : wanted) in.append(in.length() == 0 ? "" : ",").append(id);
                selection = ContactsContract.Contacts._ID + " IN (" + in + ")";
                dataSelection = ContactsContract.Data.CONTACT_ID + " IN (" + in + ")";
            }
            try (Cursor c = resolver.query(ContactsContract.Contacts.CONTENT_URI, new String[] { ContactsContract.Contacts._ID,
                    ContactsContract.Contacts.LOOKUP_KEY, ContactsContract.Contacts.DISPLAY_NAME_PRIMARY, ContactsContract.Contacts.PHOTO_ID },
                    selection, null, ContactsContract.Contacts.DISPLAY_NAME_PRIMARY + " COLLATE LOCALIZED ASC")) {
                while (c != null && c.moveToNext()) {
                    JSONObject o = new JSONObject();
                    long id = c.getLong(0);
                    o.put("identifier", c.isNull(1) ? String.valueOf(id) : c.getString(1));
                    o.put("displayName", c.isNull(2) ? "" : c.getString(2));
                    o.put("hasImage", !c.isNull(3) && c.getLong(3) > 0);
                    for (String list : new String[] { "phoneNumbers", "emailAddresses", "postalAddresses", "urlAddresses",
                            "instantMessageAddresses", "relations", "dates", "groupIdentifiers" }) {
                        o.put(list, new JSONArray());
                    }
                    contacts.put(id, o);
                }
            }
            if (contacts.isEmpty()) return new JSONArray().toString();
            Map<Long, Long> firstRaw = new HashMap<>();
            try (Cursor c = resolver.query(ContactsContract.RawContacts.CONTENT_URI, new String[] { ContactsContract.RawContacts._ID,
                    ContactsContract.RawContacts.CONTACT_ID, ContactsContract.RawContacts.ACCOUNT_TYPE, ContactsContract.RawContacts.ACCOUNT_NAME },
                    ContactsContract.RawContacts.DELETED + " = 0", null, ContactsContract.RawContacts._ID + " ASC")) {
                while (c != null && c.moveToNext()) {
                    if (c.isNull(1)) continue;
                    JSONObject o = contacts.get(c.getLong(1));
                    if (o == null || o.has("containerIdentifier")) continue;
                    o.put("containerIdentifier", container(c.getString(2), c.getString(3)));
                    firstRaw.put(c.getLong(1), c.getLong(0));
                }
            }
            try (Cursor c = resolver.query(ContactsContract.Data.CONTENT_URI, null, dataSelection, null, ContactsContract.Data._ID + " ASC")) {
                while (c != null && c.moveToNext()) {
                    JSONObject o = contacts.get(c.getLong(c.getColumnIndexOrThrow(ContactsContract.Data.CONTACT_ID)));
                    if (o != null) addData(o, c, images);
                }
            }
            if (images) {
                for (Map.Entry<Long, JSONObject> entry : contacts.entrySet()) {
                    if (!entry.getValue().optBoolean("hasImage")) continue;
                    Uri uri = ContentUris.withAppendedId(ContactsContract.Contacts.CONTENT_URI, entry.getKey());
                    try {
                        byte[] full = read(ContactsContract.Contacts.openContactPhotoInputStream(resolver, uri, true));
                        if (full != null) entry.getValue().put("imageData", Base64.encodeToString(full, Base64.NO_WRAP));
                    } catch (java.io.IOException | RuntimeException e) {
                        // No photo after all.
                    }
                }
            }
            JSONArray result = new JSONArray();
            for (JSONObject o : contacts.values()) result.put(o);
            return result.toString();
        } catch (JSONException | RuntimeException e) {
            return error(e instanceof SecurityException ? "notAuthorized" : String.valueOf(e.getMessage()));
        }
    }

    private static void addData(JSONObject o, Cursor c, boolean images) throws JSONException {
        String mime = column(c, ContactsContract.Data.MIMETYPE);
        int type = intColumn(c, ContactsContract.Data.DATA2);
        String custom = column(c, ContactsContract.Data.DATA3);
        switch (mime) {
            case StructuredName.CONTENT_ITEM_TYPE:
                o.put("namePrefix", column(c, StructuredName.PREFIX));
                o.put("givenName", column(c, StructuredName.GIVEN_NAME));
                o.put("middleName", column(c, StructuredName.MIDDLE_NAME));
                o.put("familyName", column(c, StructuredName.FAMILY_NAME));
                o.put("nameSuffix", column(c, StructuredName.SUFFIX));
                o.put("phoneticGivenName", column(c, StructuredName.PHONETIC_GIVEN_NAME));
                o.put("phoneticMiddleName", column(c, StructuredName.PHONETIC_MIDDLE_NAME));
                o.put("phoneticFamilyName", column(c, StructuredName.PHONETIC_FAMILY_NAME));
                break;
            case Nickname.CONTENT_ITEM_TYPE:
                if (type == Nickname.TYPE_MAIDEN_NAME) o.put("previousFamilyName", column(c, Nickname.NAME));
                else o.put("nickname", column(c, Nickname.NAME));
                break;
            case Organization.CONTENT_ITEM_TYPE:
                o.put("organizationName", column(c, Organization.COMPANY));
                o.put("phoneticOrganizationName", column(c, Organization.PHONETIC_NAME));
                o.put("departmentName", column(c, Organization.DEPARTMENT));
                o.put("jobTitle", column(c, Organization.TITLE));
                break;
            case Note.CONTENT_ITEM_TYPE:
                o.put("note", column(c, Note.NOTE));
                break;
            case Phone.CONTENT_ITEM_TYPE:
                o.getJSONArray("phoneNumbers").put(labeled(phoneLabel(type, custom), column(c, Phone.NUMBER)));
                break;
            case Email.CONTENT_ITEM_TYPE:
                o.getJSONArray("emailAddresses").put(labeled(commonLabel(type, custom), column(c, Email.ADDRESS)));
                break;
            case Website.CONTENT_ITEM_TYPE:
                o.getJSONArray("urlAddresses").put(labeled(urlLabel(type, custom), column(c, Website.URL)));
                break;
            case StructuredPostal.CONTENT_ITEM_TYPE: {
                JSONObject a = new JSONObject();
                a.put("street", column(c, StructuredPostal.STREET));
                a.put("subLocality", column(c, StructuredPostal.NEIGHBORHOOD));
                a.put("city", column(c, StructuredPostal.CITY));
                a.put("state", column(c, StructuredPostal.REGION));
                a.put("postalCode", column(c, StructuredPostal.POSTCODE));
                a.put("country", column(c, StructuredPostal.COUNTRY));
                o.getJSONArray("postalAddresses").put(labeled(commonLabel(type, custom), a));
                break;
            }
            case Im.CONTENT_ITEM_TYPE: {
                JSONObject im = new JSONObject();
                im.put("username", column(c, Im.DATA));
                im.put("service", imService(intColumn(c, Im.PROTOCOL), column(c, Im.CUSTOM_PROTOCOL)));
                o.getJSONArray("instantMessageAddresses").put(labeled(commonLabel(type, custom), im));
                break;
            }
            case Relation.CONTENT_ITEM_TYPE:
                o.getJSONArray("relations").put(labeled(relationLabel(type, custom), column(c, Relation.NAME)));
                break;
            case Event.CONTENT_ITEM_TYPE: {
                String date = column(c, Event.START_DATE);
                if (type == Event.TYPE_BIRTHDAY) o.put("birthday", date);
                else o.getJSONArray("dates").put(labeled(eventLabel(type, custom), date));
                break;
            }
            case GroupMembership.CONTENT_ITEM_TYPE: {
                int i = c.getColumnIndex(GroupMembership.GROUP_ROW_ID);
                if (i >= 0 && !c.isNull(i)) o.getJSONArray("groupIdentifiers").put(String.valueOf(c.getLong(i)));
                break;
            }
            case Photo.CONTENT_ITEM_TYPE: {
                int i = c.getColumnIndex(Photo.PHOTO);
                if (images && i >= 0 && !c.isNull(i)) o.put("thumbnailImageData", Base64.encodeToString(c.getBlob(i), Base64.NO_WRAP));
                break;
            }
            default:
                break;
        }
    }

    /** The groups: id, name, container. */
    public static String groups(Activity activity) {
        Context context = activity.getApplicationContext();
        if (!granted(context, READ)) return error("notAuthorized");
        JSONArray result = new JSONArray();
        try (Cursor c = context.getContentResolver().query(ContactsContract.Groups.CONTENT_URI, new String[] {
                ContactsContract.Groups._ID, ContactsContract.Groups.TITLE, ContactsContract.Groups.ACCOUNT_TYPE,
                ContactsContract.Groups.ACCOUNT_NAME }, ContactsContract.Groups.DELETED + " = 0", null, ContactsContract.Groups.TITLE + " ASC")) {
            while (c != null && c.moveToNext()) {
                JSONObject o = new JSONObject();
                o.put("id", String.valueOf(c.getLong(0)));
                o.put("name", c.isNull(1) ? "" : c.getString(1));
                o.put("container", container(c.getString(2), c.getString(3)));
                result.put(o);
            }
        } catch (JSONException | RuntimeException e) {
            return error(String.valueOf(e.getMessage()));
        }
        return result.toString();
    }

    /** The accounts contacts are in, the device's own first: id, name, type. */
    public static String containers(Activity activity) {
        Context context = activity.getApplicationContext();
        if (!granted(context, READ)) return error("notAuthorized");
        Map<String, JSONObject> found = new LinkedHashMap<>();
        try {
            JSONObject local = new JSONObject();
            local.put("id", LOCAL);
            local.put("name", "Device");
            local.put("type", LOCAL);
            found.put(LOCAL, local);
            try (Cursor c = context.getContentResolver().query(ContactsContract.RawContacts.CONTENT_URI, new String[] {
                    ContactsContract.RawContacts.ACCOUNT_TYPE, ContactsContract.RawContacts.ACCOUNT_NAME }, null, null, null)) {
                while (c != null && c.moveToNext()) {
                    String type = c.getString(0), name = c.getString(1), id = container(type, name);
                    if (found.containsKey(id)) continue;
                    JSONObject o = new JSONObject();
                    o.put("id", id);
                    o.put("name", name == null ? "" : name);
                    o.put("type", type.contains("exchange") || type.contains("eas") ? "exchange"
                        : type.equals("com.google") || type.contains("carddav") ? "cardDAV" : "other");
                    found.put(id, o);
                }
            }
        } catch (JSONException | RuntimeException e) {
            return error(String.valueOf(e.getMessage()));
        }
        JSONArray result = new JSONArray();
        for (JSONObject o : found.values()) result.put(o);
        return result.toString();
    }

    /** The latest change's time in milliseconds and the number of contacts, or "" when unknown. */
    public static String changeStamp(Activity activity) {
        Context context = activity.getApplicationContext();
        if (!granted(context, READ)) return "";
        try (Cursor c = context.getContentResolver().query(ContactsContract.Contacts.CONTENT_URI, new String[] {
                ContactsContract.Contacts.CONTACT_LAST_UPDATED_TIMESTAMP }, null, null,
                ContactsContract.Contacts.CONTACT_LAST_UPDATED_TIMESTAMP + " DESC")) {
            long latest = 0;
            if (c != null && c.moveToFirst() && !c.isNull(0)) latest = c.getLong(0);
            return latest + ":" + (c == null ? 0 : c.getCount());
        } catch (RuntimeException e) {
            return "";
        }
    }

    // MARK: Saving

    private static void insertData(List<ContentProviderOperation> ops, JSONObject contact, int rawIndex, long rawId) throws JSONException {
        List<ContentProviderOperation.Builder> rows = new ArrayList<>();
        rows.add(row(StructuredName.CONTENT_ITEM_TYPE)
            .withValue(StructuredName.PREFIX, contact.optString("namePrefix"))
            .withValue(StructuredName.GIVEN_NAME, contact.optString("givenName"))
            .withValue(StructuredName.MIDDLE_NAME, contact.optString("middleName"))
            .withValue(StructuredName.FAMILY_NAME, contact.optString("familyName"))
            .withValue(StructuredName.SUFFIX, contact.optString("nameSuffix"))
            .withValue(StructuredName.PHONETIC_GIVEN_NAME, contact.optString("phoneticGivenName"))
            .withValue(StructuredName.PHONETIC_MIDDLE_NAME, contact.optString("phoneticMiddleName"))
            .withValue(StructuredName.PHONETIC_FAMILY_NAME, contact.optString("phoneticFamilyName")));
        if (!contact.optString("nickname").isEmpty()) {
            rows.add(row(Nickname.CONTENT_ITEM_TYPE).withValue(Nickname.NAME, contact.optString("nickname"))
                .withValue(Nickname.TYPE, Nickname.TYPE_DEFAULT));
        }
        if (!contact.optString("previousFamilyName").isEmpty()) {
            rows.add(row(Nickname.CONTENT_ITEM_TYPE).withValue(Nickname.NAME, contact.optString("previousFamilyName"))
                .withValue(Nickname.TYPE, Nickname.TYPE_MAIDEN_NAME));
        }
        if (!(contact.optString("organizationName") + contact.optString("departmentName") + contact.optString("jobTitle")
                + contact.optString("phoneticOrganizationName")).isEmpty()) {
            rows.add(row(Organization.CONTENT_ITEM_TYPE)
                .withValue(Organization.COMPANY, contact.optString("organizationName"))
                .withValue(Organization.PHONETIC_NAME, contact.optString("phoneticOrganizationName"))
                .withValue(Organization.DEPARTMENT, contact.optString("departmentName"))
                .withValue(Organization.TITLE, contact.optString("jobTitle")));
        }
        if (!contact.optString("note").isEmpty()) rows.add(row(Note.CONTENT_ITEM_TYPE).withValue(Note.NOTE, contact.optString("note")));
        JSONArray list = contact.optJSONArray("phoneNumbers");
        for (int i = 0; list != null && i < list.length(); i++) {
            JSONObject item = list.getJSONObject(i);
            String label = item.optString("label");
            rows.add(row(Phone.CONTENT_ITEM_TYPE).withValue(Phone.NUMBER, item.optString("value"))
                .withValue(Phone.TYPE, phoneType(label)).withValue(Phone.LABEL, phoneType(label) == Phone.TYPE_CUSTOM ? label : null));
        }
        list = contact.optJSONArray("emailAddresses");
        for (int i = 0; list != null && i < list.length(); i++) {
            JSONObject item = list.getJSONObject(i);
            String label = item.optString("label");
            rows.add(row(Email.CONTENT_ITEM_TYPE).withValue(Email.ADDRESS, item.optString("value"))
                .withValue(Email.TYPE, commonType(label)).withValue(Email.LABEL, commonType(label) == 0 ? label : null));
        }
        list = contact.optJSONArray("urlAddresses");
        for (int i = 0; list != null && i < list.length(); i++) {
            JSONObject item = list.getJSONObject(i);
            String label = item.optString("label");
            rows.add(row(Website.CONTENT_ITEM_TYPE).withValue(Website.URL, item.optString("value"))
                .withValue(Website.TYPE, urlType(label)).withValue(Website.LABEL, urlType(label) == Website.TYPE_CUSTOM ? label : null));
        }
        list = contact.optJSONArray("postalAddresses");
        for (int i = 0; list != null && i < list.length(); i++) {
            JSONObject item = list.getJSONObject(i), a = item.getJSONObject("value");
            String label = item.optString("label");
            rows.add(row(StructuredPostal.CONTENT_ITEM_TYPE)
                .withValue(StructuredPostal.STREET, a.optString("street"))
                .withValue(StructuredPostal.NEIGHBORHOOD, a.optString("subLocality"))
                .withValue(StructuredPostal.CITY, a.optString("city"))
                .withValue(StructuredPostal.REGION, a.optString("state"))
                .withValue(StructuredPostal.POSTCODE, a.optString("postalCode"))
                .withValue(StructuredPostal.COUNTRY, a.optString("country"))
                .withValue(StructuredPostal.TYPE, commonType(label)).withValue(StructuredPostal.LABEL, commonType(label) == 0 ? label : null));
        }
        list = contact.optJSONArray("instantMessageAddresses");
        for (int i = 0; list != null && i < list.length(); i++) {
            JSONObject item = list.getJSONObject(i), im = item.getJSONObject("value");
            String label = item.optString("label"), service = im.optString("service");
            int protocol = imProtocol(service);
            rows.add(row(Im.CONTENT_ITEM_TYPE).withValue(Im.DATA, im.optString("username"))
                .withValue(Im.PROTOCOL, protocol).withValue(Im.CUSTOM_PROTOCOL, protocol == Im.PROTOCOL_CUSTOM ? service : null)
                .withValue(Im.TYPE, commonType(label)).withValue(Im.LABEL, commonType(label) == 0 ? label : null));
        }
        list = contact.optJSONArray("relations");
        for (int i = 0; list != null && i < list.length(); i++) {
            JSONObject item = list.getJSONObject(i);
            String label = item.optString("label");
            int type = relationType(label);
            rows.add(row(Relation.CONTENT_ITEM_TYPE).withValue(Relation.NAME, item.optString("value"))
                .withValue(Relation.TYPE, type).withValue(Relation.LABEL, type == Relation.TYPE_CUSTOM ? label : null));
        }
        if (!contact.optString("birthday").isEmpty()) {
            rows.add(row(Event.CONTENT_ITEM_TYPE).withValue(Event.START_DATE, contact.optString("birthday"))
                .withValue(Event.TYPE, Event.TYPE_BIRTHDAY));
        }
        list = contact.optJSONArray("dates");
        for (int i = 0; list != null && i < list.length(); i++) {
            JSONObject item = list.getJSONObject(i);
            String label = item.optString("label");
            int type = label.equals("anniversary") ? Event.TYPE_ANNIVERSARY : label.equals("other") || label.isEmpty() ? Event.TYPE_OTHER : Event.TYPE_CUSTOM;
            rows.add(row(Event.CONTENT_ITEM_TYPE).withValue(Event.START_DATE, item.optString("value"))
                .withValue(Event.TYPE, type).withValue(Event.LABEL, type == Event.TYPE_CUSTOM ? label : null));
        }
        String image = contact.optString("imageData");
        if (!image.isEmpty()) rows.add(row(Photo.CONTENT_ITEM_TYPE).withValue(Photo.PHOTO, Base64.decode(image, Base64.NO_WRAP)));
        for (ContentProviderOperation.Builder b : rows) {
            if (rawIndex >= 0) b.withValueBackReference(ContactsContract.Data.RAW_CONTACT_ID, rawIndex);
            else b.withValue(ContactsContract.Data.RAW_CONTACT_ID, rawId);
            ops.add(b.build());
        }
    }

    private static ContentProviderOperation.Builder row(String mime) {
        return ContentProviderOperation.newInsert(ContactsContract.Data.CONTENT_URI).withValue(ContactsContract.Data.MIMETYPE, mime);
    }

    private static final String[] OWN_KINDS = {
        StructuredName.CONTENT_ITEM_TYPE, Nickname.CONTENT_ITEM_TYPE, Organization.CONTENT_ITEM_TYPE, Note.CONTENT_ITEM_TYPE,
        Phone.CONTENT_ITEM_TYPE, Email.CONTENT_ITEM_TYPE, Website.CONTENT_ITEM_TYPE, StructuredPostal.CONTENT_ITEM_TYPE,
        Im.CONTENT_ITEM_TYPE, Relation.CONTENT_ITEM_TYPE, Event.CONTENT_ITEM_TYPE,
    };

    private static long contactId(ContentResolver resolver, String key) {
        Uri uri = Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_LOOKUP_URI, key);
        try (Cursor c = resolver.query(uri, new String[] { ContactsContract.Contacts._ID }, null, null, null)) {
            if (c != null && c.moveToFirst()) return c.getLong(0);
        } catch (RuntimeException e) {
            // Unknown.
        }
        return -1;
    }

    private static List<Long> rawIds(ContentResolver resolver, long contact) {
        List<Long> ids = new ArrayList<>();
        try (Cursor c = resolver.query(ContactsContract.RawContacts.CONTENT_URI, new String[] { ContactsContract.RawContacts._ID },
                ContactsContract.RawContacts.CONTACT_ID + " = ? AND " + ContactsContract.RawContacts.DELETED + " = 0",
                new String[] { String.valueOf(contact) }, ContactsContract.RawContacts._ID + " ASC")) {
            while (c != null && c.moveToNext()) ids.add(c.getLong(0));
        }
        return ids;
    }

    private static String[] account(String container) {
        if (container == null || container.isEmpty() || container.equals(LOCAL)) return new String[] { null, null };
        int slash = container.indexOf('/');
        return slash < 0 ? new String[] { container, "" } : new String[] { container.substring(0, slash), container.substring(slash + 1) };
    }

    private static final class Pending {
        final String temporary;
        final int index;
        final boolean group;

        Pending(String temporary, int index, boolean group) {
            this.temporary = temporary;
            this.index = index;
            this.group = group;
        }
    }

    /**
     * Makes the changes (a JSON array of {op, ...}) in one batch. Returns {"ids": {temporary: identifier}} for what
     * was added.
     */
    public static String save(Activity activity, String json) {
        Context context = activity.getApplicationContext();
        if (!granted(context, WRITE) || !granted(context, READ)) return error("notAuthorized");
        ContentResolver resolver = context.getContentResolver();
        ArrayList<ContentProviderOperation> ops = new ArrayList<>();
        List<Pending> pending = new ArrayList<>();
        Map<String, Integer> rawIndexes = new HashMap<>(), groupIndexes = new HashMap<>();
        try {
            JSONArray changes = new JSONArray(json);
            for (int i = 0; i < changes.length(); i++) {
                JSONObject change = changes.getJSONObject(i);
                String op = change.getString("op");
                switch (op) {
                    case "addContact": {
                        String[] account = account(change.optString("container", null));
                        int index = ops.size();
                        ops.add(ContentProviderOperation.newInsert(ContactsContract.RawContacts.CONTENT_URI)
                            .withValue(ContactsContract.RawContacts.ACCOUNT_TYPE, account[0])
                            .withValue(ContactsContract.RawContacts.ACCOUNT_NAME, account[1]).build());
                        insertData(ops, change.getJSONObject("contact"), index, -1);
                        String temporary = change.getString("temporary");
                        rawIndexes.put(temporary, index);
                        pending.add(new Pending(temporary, index, false));
                        break;
                    }
                    case "updateContact": {
                        JSONObject contact = change.getJSONObject("contact");
                        String key = contact.getString("identifier");
                        long id = contactId(resolver, key);
                        List<Long> raws = id < 0 ? new ArrayList<>() : rawIds(resolver, id);
                        if (raws.isEmpty()) return error("noSuchRecord:" + key);
                        StringBuilder kinds = new StringBuilder();
                        for (String kind : OWN_KINDS) kinds.append(kinds.length() == 0 ? "'" : ",'").append(kind).append("'");
                        boolean image = !contact.optString("imageData").isEmpty() || !contact.optBoolean("hasImage");
                        if (image) kinds.append(",'").append(Photo.CONTENT_ITEM_TYPE).append("'");
                        for (Long raw : raws) {
                            ops.add(ContentProviderOperation.newDelete(ContactsContract.Data.CONTENT_URI)
                                .withSelection(ContactsContract.Data.RAW_CONTACT_ID + " = ? AND " + ContactsContract.Data.MIMETYPE
                                    + " IN (" + kinds + ")", new String[] { String.valueOf(raw) }).build());
                        }
                        insertData(ops, contact, -1, raws.get(0));
                        break;
                    }
                    case "deleteContact": {
                        String key = change.getString("id");
                        if (contactId(resolver, key) < 0) return error("noSuchRecord:" + key);
                        ops.add(ContentProviderOperation.newDelete(Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_LOOKUP_URI, key)).build());
                        break;
                    }
                    case "addGroup": {
                        String[] account = account(change.optString("container", null));
                        int index = ops.size();
                        ops.add(ContentProviderOperation.newInsert(ContactsContract.Groups.CONTENT_URI)
                            .withValue(ContactsContract.Groups.TITLE, change.getString("name"))
                            .withValue(ContactsContract.Groups.ACCOUNT_TYPE, account[0])
                            .withValue(ContactsContract.Groups.ACCOUNT_NAME, account[1]).build());
                        String temporary = change.getString("temporary");
                        groupIndexes.put(temporary, index);
                        pending.add(new Pending(temporary, index, true));
                        break;
                    }
                    case "updateGroup":
                        ops.add(ContentProviderOperation.newUpdate(ContentUris.withAppendedId(ContactsContract.Groups.CONTENT_URI,
                            Long.parseLong(change.getString("id")))).withValue(ContactsContract.Groups.TITLE, change.getString("name")).build());
                        break;
                    case "deleteGroup":
                        ops.add(ContentProviderOperation.newDelete(ContentUris.withAppendedId(ContactsContract.Groups.CONTENT_URI,
                            Long.parseLong(change.getString("id")))).build());
                        break;
                    case "addMember": {
                        String contact = change.getString("contact"), group = change.getString("group");
                        ContentProviderOperation.Builder b = row(GroupMembership.CONTENT_ITEM_TYPE);
                        Integer raw = rawIndexes.get(contact);
                        if (raw != null) {
                            b.withValueBackReference(ContactsContract.Data.RAW_CONTACT_ID, raw);
                        } else {
                            long id = contactId(resolver, contact);
                            List<Long> raws = id < 0 ? new ArrayList<>() : rawIds(resolver, id);
                            if (raws.isEmpty()) return error("noSuchRecord:" + contact);
                            b.withValue(ContactsContract.Data.RAW_CONTACT_ID, raws.get(0));
                        }
                        Integer groupIndex = groupIndexes.get(group);
                        if (groupIndex != null) b.withValueBackReference(GroupMembership.GROUP_ROW_ID, groupIndex);
                        else b.withValue(GroupMembership.GROUP_ROW_ID, Long.parseLong(group));
                        ops.add(b.build());
                        break;
                    }
                    case "removeMember": {
                        String contact = change.getString("contact");
                        long id = contactId(resolver, contact);
                        if (id < 0) return error("noSuchRecord:" + contact);
                        ops.add(ContentProviderOperation.newDelete(ContactsContract.Data.CONTENT_URI)
                            .withSelection(ContactsContract.Data.CONTACT_ID + " = ? AND " + ContactsContract.Data.MIMETYPE + " = ? AND "
                                + GroupMembership.GROUP_ROW_ID + " = ?", new String[] { String.valueOf(id), GroupMembership.CONTENT_ITEM_TYPE,
                                change.getString("group") }).build());
                        break;
                    }
                    default:
                        return error("unknown change " + op);
                }
            }
            ContentProviderResult[] results = resolver.applyBatch(ContactsContract.AUTHORITY, ops);
            JSONObject ids = new JSONObject();
            for (Pending p : pending) {
                Uri uri = results[p.index].uri;
                if (uri == null) continue;
                long row = ContentUris.parseId(uri);
                if (p.group) {
                    ids.put(p.temporary, String.valueOf(row));
                    continue;
                }
                try (Cursor c = resolver.query(ContactsContract.RawContacts.CONTENT_URI, new String[] { ContactsContract.RawContacts.CONTACT_ID },
                        ContactsContract.RawContacts._ID + " = ?", new String[] { String.valueOf(row) }, null)) {
                    if (c == null || !c.moveToFirst() || c.isNull(0)) continue;
                    try (Cursor k = resolver.query(ContentUris.withAppendedId(ContactsContract.Contacts.CONTENT_URI, c.getLong(0)),
                            new String[] { ContactsContract.Contacts.LOOKUP_KEY }, null, null, null)) {
                        if (k != null && k.moveToFirst()) ids.put(p.temporary, k.getString(0));
                    }
                }
            }
            return new JSONObject().put("ids", ids).toString();
        } catch (SecurityException e) {
            return error("notAuthorized");
        } catch (Exception e) {
            return error(String.valueOf(e.getMessage()));
        }
    }
}
