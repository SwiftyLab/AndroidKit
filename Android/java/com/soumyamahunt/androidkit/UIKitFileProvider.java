package com.soumyamahunt.androidkit;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import android.webkit.MimeTypeMap;
import java.io.File;
import java.io.FileNotFoundException;
import java.io.IOException;

/**
 * Hands the app's files to other apps as {@code content://} URIs, for UIKit's document interaction controller,
 * share sheet, camera capture and print jobs (Android doesn't let apps pass {@code file://} URIs).
 *
 * <p>Declare it in the manifest with the authority {@code <package>.uikit.files}, not exported, granting URI
 * permissions:
 * <pre>{@code
 * <provider android:name="com.soumyamahunt.androidkit.UIKitFileProvider"
 *     android:authorities="com.example.app.uikit.files"
 *     android:exported="false" android:grantUriPermissions="true" />
 * }</pre>
 * Only files in the app's own data and cache folders are served, read and write as the grant allows.
 */
public final class UIKitFileProvider extends ContentProvider {
    /** The provider's authority for a context's package. */
    public static String authority(Context context) {
        return context.getPackageName() + ".uikit.files";
    }

    /** A URI for a file in the app's storage. */
    public static Uri uriForFile(Context context, File file) {
        return new Uri.Builder().scheme("content").authority(authority(context)).appendPath("f")
            .appendEncodedPath(Uri.encode(file.getAbsolutePath(), "/").replaceFirst("^/", "")).build();
    }

    @Override
    public boolean onCreate() {
        return true;
    }

    private File fileFor(Uri uri) throws FileNotFoundException {
        String path = uri.getPath();
        if (path == null || !path.startsWith("/f/")) throw new FileNotFoundException(String.valueOf(uri));
        Context context = getContext();
        if (context == null) throw new FileNotFoundException("No context");
        File file;
        try {
            file = new File(path.substring(2)).getCanonicalFile();
        } catch (IOException e) {
            throw new FileNotFoundException(e.getMessage());
        }
        String name = file.getPath();
        String[] roots = { context.getDataDir().getPath(), context.getCacheDir().getPath(), context.getFilesDir().getPath() };
        for (String root : roots) {
            try {
                String canonical = new File(root).getCanonicalPath();
                if (name.equals(canonical) || name.startsWith(canonical + "/")) return file;
            } catch (IOException ignored) {
                // Try the next root.
            }
        }
        File external = context.getExternalFilesDir(null);
        if (external != null && name.startsWith(external.getPath())) return file;
        throw new FileNotFoundException("Not an app file: " + name);
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] selectionArgs, String sortOrder) {
        File file;
        try {
            file = fileFor(uri);
        } catch (FileNotFoundException e) {
            return null;
        }
        String[] columns = projection != null ? projection : new String[] { OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE };
        MatrixCursor cursor = new MatrixCursor(columns, 1);
        Object[] row = new Object[columns.length];
        for (int i = 0; i < columns.length; i++) {
            if (OpenableColumns.DISPLAY_NAME.equals(columns[i])) row[i] = file.getName();
            else if (OpenableColumns.SIZE.equals(columns[i])) row[i] = file.length();
        }
        cursor.addRow(row);
        return cursor;
    }

    /** The MIME type for a file name's extension, or {@code application/octet-stream}. */
    static String mimeType(String name) {
        int dot = name.lastIndexOf('.');
        String type = dot >= 0 ? MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substring(dot + 1).toLowerCase(java.util.Locale.ROOT)) : null;
        return type != null ? type : "application/octet-stream";
    }

    @Override
    public String getType(Uri uri) {
        try {
            return mimeType(fileFor(uri).getName());
        } catch (FileNotFoundException e) {
            return null;
        }
    }

    @Override
    public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        return ParcelFileDescriptor.open(fileFor(uri), ParcelFileDescriptor.parseMode(mode));
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        throw new UnsupportedOperationException("read-only provider");
    }

    @Override
    public int delete(Uri uri, String selection, String[] selectionArgs) {
        return 0;
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        return 0;
    }
}
