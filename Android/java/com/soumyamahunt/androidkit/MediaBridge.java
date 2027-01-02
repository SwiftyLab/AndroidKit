package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.content.pm.PackageManager;
import android.database.ContentObserver;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.graphics.ImageDecoder;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.util.Size;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * The camera, microphone and media permissions, and the shared photo library (MediaStore), for AndroidKit's
 * AVFoundation and Photos (AndroidJNIServices' Media.swift calls the static methods). Permission requests and
 * image loads end with one call to {@link DocumentsBridge#nativeResult} on the main thread, as
 * DocumentsBridge's requests do; library changes call {@link #nativeLibraryChanged}. {@link #permission}, the
 * library queries and {@link #saveNow} only use the ContentResolver and may run on any thread.
 */
public final class MediaBridge {
    static native void nativeLibraryChanged();

    static final int CAMERA = 0, MICROPHONE = 1, PHOTOS = 2;
    static final int NOT_GRANTED = 0, GRANTED = 1, LIMITED = 2;
    private static final String TAG = "com.soumyamahunt.androidkit.permissions";
    private static final ExecutorService worker = Executors.newSingleThreadExecutor();
    private static final Handler main = new Handler(Looper.getMainLooper());
    private static final Map<Integer, long[]> requests = new HashMap<>();
    private static int nextCode = 0x4C00;
    private static ContentObserver observer;

    private MediaBridge() {}

    // MARK: Permissions

    static String[] permissions(int which) {
        switch (which) {
            case CAMERA:
                return new String[] { "android.permission.CAMERA" };
            case MICROPHONE:
                return new String[] { "android.permission.RECORD_AUDIO" };
            default:
                if (Build.VERSION.SDK_INT >= 34) {
                    return new String[] { "android.permission.READ_MEDIA_IMAGES", "android.permission.READ_MEDIA_VIDEO",
                        "android.permission.READ_MEDIA_VISUAL_USER_SELECTED" };
                }
                if (Build.VERSION.SDK_INT >= 33) {
                    return new String[] { "android.permission.READ_MEDIA_IMAGES", "android.permission.READ_MEDIA_VIDEO" };
                }
                return new String[] { "android.permission.READ_EXTERNAL_STORAGE" };
        }
    }

    /** 0 not granted, 1 granted, 2 some photos only (Android 14's selected photos). */
    public static int permission(Activity activity, int which) {
        String[] names = permissions(which);
        if (which == PHOTOS && Build.VERSION.SDK_INT >= 33) {
            boolean images = activity.checkSelfPermission(names[0]) == PackageManager.PERMISSION_GRANTED;
            if (images) return GRANTED;
            if (Build.VERSION.SDK_INT >= 34 && activity.checkSelfPermission(names[2]) == PackageManager.PERMISSION_GRANTED) return LIMITED;
            return NOT_GRANTED;
        }
        return activity.checkSelfPermission(names[0]) == PackageManager.PERMISSION_GRANTED ? GRANTED : NOT_GRANTED;
    }

    /** The headless fragment that asks for permissions. */
    @SuppressWarnings("deprecation")
    public static final class PermissionFragment extends android.app.Fragment {
        public PermissionFragment() {}

        @Override
        public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
            long[] request = requests.remove(requestCode);
            Activity activity = getActivity();
            if (request == null) return;
            int state = activity != null ? permission(activity, (int) request[1]) : NOT_GRANTED;
            DocumentsBridge.finish(request[0], DocumentsBridge.DONE, String.valueOf(state));
        }
    }

    @SuppressWarnings("deprecation")
    private static PermissionFragment fragment(Activity activity) {
        android.app.FragmentManager manager = activity.getFragmentManager();
        android.app.Fragment existing = manager.findFragmentByTag(TAG);
        if (existing instanceof PermissionFragment) return (PermissionFragment) existing;
        PermissionFragment made = new PermissionFragment();
        manager.beginTransaction().add(made, TAG).commitNow();
        return made;
    }

    /** Shows the system's dialog; the result's payload is the new state (see {@link #permission}). */
    @SuppressWarnings("deprecation")
    public static boolean requestPermission(Activity activity, long token, int which) {
        int code = nextCode++;
        if (nextCode > 0x4CFF) nextCode = 0x4C00;
        requests.put(code, new long[] { token, which });
        try {
            fragment(activity).requestPermissions(permissions(which), code);
            return true;
        } catch (IllegalStateException e) {
            requests.remove(code);
            return false;
        }
    }

    // MARK: The library

    private static final String[] COLUMNS = {
        MediaStore.MediaColumns._ID, MediaStore.MediaColumns.MIME_TYPE, MediaStore.MediaColumns.WIDTH,
        MediaStore.MediaColumns.HEIGHT, MediaStore.MediaColumns.DATE_TAKEN, MediaStore.MediaColumns.DATE_ADDED,
        MediaStore.MediaColumns.DATE_MODIFIED, MediaStore.MediaColumns.DURATION, MediaStore.MediaColumns.IS_FAVORITE,
        MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.ORIENTATION, MediaStore.MediaColumns.BUCKET_ID,
        MediaStore.MediaColumns.BUCKET_DISPLAY_NAME, MediaStore.MediaColumns.SIZE,
    };

    private static JSONObject row(Cursor c, Uri uri, boolean video) throws JSONException {
        JSONObject o = new JSONObject();
        o.put("id", uri.toString());
        o.put("video", video);
        int mime = c.getColumnIndex(MediaStore.MediaColumns.MIME_TYPE);
        if (mime >= 0 && !c.isNull(mime)) o.put("mime", c.getString(mime));
        int w = intAt(c, MediaStore.MediaColumns.WIDTH), h = intAt(c, MediaStore.MediaColumns.HEIGHT);
        int orientation = intAt(c, MediaStore.MediaColumns.ORIENTATION);
        // Decoded images come upright, so a turned one's size is swapped.
        boolean turned = orientation == 90 || orientation == 270;
        o.put("width", turned ? h : w);
        o.put("height", turned ? w : h);
        long taken = longAt(c, MediaStore.MediaColumns.DATE_TAKEN);
        long added = longAt(c, MediaStore.MediaColumns.DATE_ADDED);
        if (taken > 0) o.put("created", taken / 1000.0);
        else if (added > 0) o.put("created", (double) added);
        long modified = longAt(c, MediaStore.MediaColumns.DATE_MODIFIED);
        if (modified > 0) o.put("modified", (double) modified);
        o.put("duration", longAt(c, MediaStore.MediaColumns.DURATION) / 1000.0);
        o.put("favorite", intAt(c, MediaStore.MediaColumns.IS_FAVORITE) == 1);
        int name = c.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME);
        if (name >= 0 && !c.isNull(name)) o.put("name", c.getString(name));
        if (added > 0) o.put("added", (double) added);
        int bucket = c.getColumnIndex(MediaStore.MediaColumns.BUCKET_ID);
        if (bucket >= 0 && !c.isNull(bucket)) o.put("album", String.valueOf(c.getLong(bucket)));
        int bucketName = c.getColumnIndex(MediaStore.MediaColumns.BUCKET_DISPLAY_NAME);
        if (bucketName >= 0 && !c.isNull(bucketName)) o.put("albumName", c.getString(bucketName));
        long size = longAt(c, MediaStore.MediaColumns.SIZE);
        if (size > 0) o.put("size", size);
        return o;
    }

    private static int intAt(Cursor c, String column) {
        int i = c.getColumnIndex(column);
        return i >= 0 && !c.isNull(i) ? c.getInt(i) : 0;
    }

    private static long longAt(Cursor c, String column) {
        int i = c.getColumnIndex(column);
        return i >= 0 && !c.isNull(i) ? c.getLong(i) : 0;
    }

    private static void query(ContentResolver resolver, Uri collection, boolean video, List<JSONObject> out) {
        String order = MediaStore.MediaColumns.DATE_TAKEN + " DESC, " + MediaStore.MediaColumns.DATE_ADDED + " DESC";
        try (Cursor c = resolver.query(collection, COLUMNS, null, null, order)) {
            if (c == null) return;
            int id = c.getColumnIndexOrThrow(MediaStore.MediaColumns._ID);
            while (c.moveToNext()) {
                out.add(row(c, Uri.withAppendedPath(collection, String.valueOf(c.getLong(id))), video));
            }
        } catch (RuntimeException | JSONException e) {
            // No permission, or no such collection: nothing.
        }
    }

    private static double created(JSONObject o) {
        return o.optDouble("created", 0);
    }

    /** The library's images and videos, newest first, as a JSON array. */
    public static String assets(Activity activity, boolean images, boolean videos) {
        ContentResolver resolver = activity.getContentResolver();
        List<JSONObject> rows = new ArrayList<>();
        if (images) query(resolver, MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL), false, rows);
        if (videos) query(resolver, MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL), true, rows);
        if (images && videos) rows.sort((a, b) -> Double.compare(created(b), created(a)));
        JSONArray array = new JSONArray();
        for (JSONObject o : rows) array.put(o);
        return array.toString();
    }

    /** The items with these URIs (a JSON array of strings) that exist, as {@link #assets} lists them. */
    public static String assetsWithIdentifiers(Activity activity, String json) {
        ContentResolver resolver = activity.getContentResolver();
        JSONArray result = new JSONArray();
        try {
            JSONArray ids = new JSONArray(json);
            for (int i = 0; i < ids.length(); i++) {
                Uri uri = Uri.parse(ids.getString(i));
                String type = resolver.getType(uri);
                boolean video = type != null && type.startsWith("video/");
                try (Cursor c = resolver.query(uri, null, null, null, null)) {
                    if (c != null && c.moveToFirst()) result.put(row(c, uri, video));
                } catch (RuntimeException e) {
                    // Gone, or not readable.
                }
            }
        } catch (JSONException e) {
            // No identifiers.
        }
        return result.toString();
    }

    /** Starts telling {@link #nativeLibraryChanged} about changes to the shared images and videos. */
    public static void observe(Activity activity) {
        if (observer != null) return;
        observer = new ContentObserver(main) {
            @Override
            public void onChange(boolean selfChange) {
                nativeLibraryChanged();
            }
        };
        ContentResolver resolver = activity.getApplicationContext().getContentResolver();
        resolver.registerContentObserver(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL), true, observer);
        resolver.registerContentObserver(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL), true, observer);
    }

    // MARK: Images

    /**
     * Writes the item's image to {@code path}: decoded upright, scaled to fit {@code maxWidth} x {@code maxHeight}
     * (the full size when either is 0), as JPEG (PNG when it has transparency). A video's is a frame.
     */
    static boolean writeImage(Context context, String uriString, int maxWidth, int maxHeight, String path) {
        ContentResolver resolver = context.getContentResolver();
        Uri uri = Uri.parse(uriString);
        Bitmap bitmap = null;
        try {
            String type = resolver.getType(uri);
            if (type != null && type.startsWith("video/")) {
                int w = maxWidth > 0 ? maxWidth : 1920, h = maxHeight > 0 ? maxHeight : 1920;
                bitmap = resolver.loadThumbnail(uri, new Size(w, h), null);
            } else {
                ImageDecoder.Source source = ImageDecoder.createSource(resolver, uri);
                bitmap = ImageDecoder.decodeBitmap(source, (decoder, info, src) -> {
                    decoder.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
                    Size size = info.getSize();
                    if (maxWidth > 0 && maxHeight > 0 && (size.getWidth() > maxWidth || size.getHeight() > maxHeight)) {
                        double scale = Math.min(maxWidth / (double) size.getWidth(), maxHeight / (double) size.getHeight());
                        decoder.setTargetSize(Math.max(1, (int) Math.round(size.getWidth() * scale)),
                            Math.max(1, (int) Math.round(size.getHeight() * scale)));
                    }
                });
            }
            try (OutputStream out = new FileOutputStream(path)) {
                boolean alpha = bitmap.hasAlpha();
                return bitmap.compress(alpha ? Bitmap.CompressFormat.PNG : Bitmap.CompressFormat.JPEG, alpha ? 100 : 92, out);
            }
        } catch (IOException | RuntimeException e) {
            return false;
        } finally {
            if (bitmap != null) bitmap.recycle();
        }
    }

    /** {@link #writeImage} on the calling thread. */
    public static boolean loadImageNow(Activity activity, String uri, int maxWidth, int maxHeight, String path) {
        return writeImage(activity.getApplicationContext(), uri, maxWidth, maxHeight, path);
    }

    /** {@link #writeImage} off the main thread; the result's status is 0 when the file was written. */
    public static boolean loadImage(Activity activity, long token, String uri, int maxWidth, int maxHeight, String path) {
        Context context = activity.getApplicationContext();
        worker.execute(() -> {
            boolean ok = writeImage(context, uri, maxWidth, maxHeight, path);
            DocumentsBridge.finish(token, ok ? DocumentsBridge.DONE : DocumentsBridge.FAILED, "");
        });
        return true;
    }
    /** Copies the item's file as it is stored to {@code path}, on the calling thread. */
    public static boolean copyOriginal(Activity activity, String uri, String path) {
        ContentResolver resolver = activity.getApplicationContext().getContentResolver();
        try (java.io.InputStream in = resolver.openInputStream(Uri.parse(uri)); OutputStream out = new FileOutputStream(path)) {
            if (in == null) return false;
            byte[] buffer = new byte[65536];
            int n;
            while ((n = in.read(buffer)) > 0) out.write(buffer, 0, n);
            return true;
        } catch (IOException | RuntimeException e) {
            return false;
        }
    }

    /** Copies at most maxLength bytes from the start of the item's file to path: its metadata, without the rest. */
    public static boolean copyOriginalPrefix(Activity activity, String uri, String path, int maxLength) {
        ContentResolver resolver = activity.getApplicationContext().getContentResolver();
        try (java.io.InputStream in = resolver.openInputStream(Uri.parse(uri)); OutputStream out = new FileOutputStream(path)) {
            if (in == null) return false;
            byte[] buffer = new byte[65536];
            int left = Math.max(0, maxLength);
            int n;
            while (left > 0 && (n = in.read(buffer, 0, Math.min(buffer.length, left))) > 0) {
                out.write(buffer, 0, n);
                left -= n;
            }
            return true;
        } catch (IOException | RuntimeException e) {
            return false;
        }
    }

    /**
     * Where the item was taken, "latitude,longitude" from its Exif data, or "" when it has none. Android removes the
     * location from what an app reads unless it holds ACCESS_MEDIA_LOCATION, which asks for the original here.
     */
    public static String location(Activity activity, String uri) {
        Context context = activity.getApplicationContext();
        Uri item = Uri.parse(uri);
        if (context.checkSelfPermission("android.permission.ACCESS_MEDIA_LOCATION") == PackageManager.PERMISSION_GRANTED) {
            try {
                item = MediaStore.setRequireOriginal(item);
            } catch (RuntimeException e) {
                // Not a MediaStore item: read it as it is.
            }
        }
        try (java.io.InputStream in = context.getContentResolver().openInputStream(item)) {
            if (in == null) return "";
            float[] latLong = new float[2];
            if (new android.media.ExifInterface(in).getLatLong(latLong)) return latLong[0] + "," + latLong[1];
        } catch (IOException | RuntimeException e) {
            // No Exif data.
        }
        return "";
    }

    // MARK: Saving

    /**
     * Adds the file to the shared library under Pictures/ (Movies/ for a video) and a folder named after the app,
     * on the calling thread. Returns null when it was added, else why not.
     */
    public static String saveNow(Activity activity, String path, String mime, boolean video) {
        Context context = activity.getApplicationContext();
        ContentResolver resolver = context.getContentResolver();
        Uri collection = video ? MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            : MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY);
        File file = new File(path);
        ContentValues values = new ContentValues();
        values.put(MediaStore.MediaColumns.DISPLAY_NAME, file.getName());
        values.put(MediaStore.MediaColumns.MIME_TYPE, mime);
        CharSequence label = context.getApplicationInfo().loadLabel(context.getPackageManager());
        values.put(MediaStore.MediaColumns.RELATIVE_PATH,
            (video ? Environment.DIRECTORY_MOVIES : Environment.DIRECTORY_PICTURES) + "/" + label.toString().replace('/', '_'));
        values.put(MediaStore.MediaColumns.IS_PENDING, 1);
        Uri item = null;
        try {
            item = resolver.insert(collection, values);
            if (item == null) throw new IOException("MediaStore refused the item");
            try (InputStream in = new FileInputStream(file); OutputStream out = resolver.openOutputStream(item, "w")) {
                if (out == null) throw new IOException("Can't write the item");
                byte[] buffer = new byte[64 * 1024];
                int n;
                while ((n = in.read(buffer)) > 0) out.write(buffer, 0, n);
            }
            values.clear();
            values.put(MediaStore.MediaColumns.IS_PENDING, 0);
            resolver.update(item, values, null, null);
            return null;
        } catch (IOException | RuntimeException e) {
            if (item != null) {
                try {
                    resolver.delete(item, null, null);
                } catch (RuntimeException ignored) {
                    // Already gone.
                }
            }
            return String.valueOf(e.getMessage());
        }
    }
}
