package com.soumyamahunt.emulatortests;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.provider.ContactsContract;

/** The picker grants the app access to one row without granting access to the contacts database. */
public final class SelectionProvider extends ContentProvider {
    static final Uri CONTACT = Uri.parse("content://com.soumyamahunt.emulatortests.selection/8");

    @Override public boolean onCreate() { return true; }
    @Override public String getType(Uri uri) { return ContactsContract.Contacts.CONTENT_ITEM_TYPE; }

    @Override public Cursor query(Uri uri, String[] columns, String where, String[] args, String order) {
        if (!CONTACT.equals(uri)) throw new IllegalArgumentException("Unknown selection");
        MatrixCursor result = new MatrixCursor(new String[] {ContactsContract.Contacts._ID,
                ContactsContract.Contacts.LOOKUP_KEY, ContactsContract.Contacts.DISPLAY_NAME});
        result.addRow(new Object[] {8, "pat", "Pat"});
        return result;
    }

    @Override public Uri insert(Uri uri, ContentValues values) { throw new UnsupportedOperationException(); }
    @Override public int update(Uri uri, ContentValues values, String where, String[] args) { throw new UnsupportedOperationException(); }
    @Override public int delete(Uri uri, String where, String[] args) { throw new UnsupportedOperationException(); }
}
