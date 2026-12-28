package com.soumyamahunt.emulatortests;

import android.app.Application;
import android.content.ContentResolver;
import android.content.pm.PackageManager;

/** ContactsBridge uses the application context, while calendar queries use the activity. */
public final class TestApplication extends Application {
    volatile boolean useDirectory;
    private final ThreadLocal<ContentResolver> calendarRead = new ThreadLocal<>();
    private final ThreadLocal<ContentResolver> directory = new ThreadLocal<>();

    static boolean isDirectoryPermission(String permission) {
        return permission.equals("test.permission.BEGIN_DIRECTORY")
                || permission.equals("test.permission.END_DIRECTORY")
                || android.Manifest.permission.READ_CONTACTS.equals(permission)
                || android.Manifest.permission.WRITE_CONTACTS.equals(permission)
                || android.Manifest.permission.READ_CALENDAR.equals(permission)
                || android.Manifest.permission.WRITE_CALENDAR.equals(permission)
                || android.Manifest.permission.READ_EXTERNAL_STORAGE.equals(permission)
                || "android.permission.READ_MEDIA_IMAGES".equals(permission);
    }

    @Override public int checkSelfPermission(String permission) {
        // Only the synchronous provider checks on the recovery thread see these simulated grants.
        // Keep the same resolver for every lookup and mutation in a multi-step operation.
        if (useDirectory && isDirectoryPermission(permission)) {
            if (permission.equals("test.permission.BEGIN_DIRECTORY")) {
                directory.set(ContentResolver.wrap(new DirectoryFixture()));
            } else if (permission.equals("test.permission.END_DIRECTORY")) {
                directory.remove();
                return PackageManager.PERMISSION_GRANTED;
            }
            if (directory.get() != null) return PackageManager.PERMISSION_GRANTED;
            // The calendar editor checks for an added row on a separate worker after dismissal.
            if (android.Manifest.permission.READ_CALENDAR.equals(permission)) {
                calendarRead.set(ContentResolver.wrap(new DirectoryFixture()));
                return PackageManager.PERMISSION_GRANTED;
            }
        }
        return super.checkSelfPermission(permission);
    }

    @Override public ContentResolver getContentResolver() {
        ContentResolver fixture = directory.get();
        if (fixture != null) return fixture;
        ContentResolver read = calendarRead.get();
        if (read == null) return super.getContentResolver();
        calendarRead.remove();
        return read;
    }
}
