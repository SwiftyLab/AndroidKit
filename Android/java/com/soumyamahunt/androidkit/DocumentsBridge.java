package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.graphics.pdf.PdfRenderer;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelFileDescriptor;
import android.os.ext.SdkExtensions;
import android.print.PageRange;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintDocumentInfo;
import android.print.PrintJob;
import android.print.PrintManager;
import android.provider.DocumentsContract;
import android.provider.MediaStore;
import android.provider.OpenableColumns;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * The system activities and services behind UIKit's document, media and print APIs (AndroidJNIServices'
 * Documents.swift calls the static methods): the Storage Access Framework's pickers, the photo picker, the
 * camera app, MediaStore, viewing and sharing files through {@link UIKitFileProvider}, and PrintManager.
 *
 * <p>Activities started for a result go through a headless fragment, so the activity needs no changes. Picked
 * files are copied into the folder UIKit names, off the main thread, and each request ends with one call to
 * {@link #nativeResult} on the main thread: its token, a status (0 done, 1 cancelled, 2 failed) and a JSON
 * payload (the files, or why it failed).
 */
public final class DocumentsBridge {
    static final int DONE = 0, CANCELLED = 1, FAILED = 2;
    private static final int OPEN = 1, OPEN_TREE = 2, EXPORT_ONE = 3, EXPORT_TREE = 4, MEDIA = 5, CAPTURE = 6;
    private static final String TAG = "com.soumyamahunt.androidkit.results";

    static native void nativeResult(long token, int status, String payload);

    private static final ExecutorService worker = Executors.newSingleThreadExecutor();
    private static final Handler main = new Handler(Looper.getMainLooper());
    private static final Map<Integer, Request> requests = new HashMap<>();
    private static int nextCode = 0x4B00;

    private DocumentsBridge() {}

    static final class Request {
        long token;
        int kind;
        String directory;
        JSONArray files;
        String outputPath;
        String mimeType;
    }

    /** Calls back on the main thread. */
    static void finish(long token, int status, String payload) {
        main.post(() -> nativeResult(token, status, payload));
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
            Context context = getActivity() != null ? getActivity().getApplicationContext() : null;
            if (resultCode != Activity.RESULT_OK || context == null) {
                finish(request.token, CANCELLED, "");
                return;
            }
            handleResult(context, request, data);
        }

        @Override
        public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
            Request request = requests.remove(requestCode);
            if (request == null) return;
            boolean granted = grantResults.length > 0 && grantResults[0] == PackageManager.PERMISSION_GRANTED;
            finish(request.token, DONE, granted ? "true" : "false");
        }
    }

    @SuppressWarnings("deprecation")
    static ResultFragment fragment(Activity activity) {
        android.app.FragmentManager manager = activity.getFragmentManager();
        android.app.Fragment existing = manager.findFragmentByTag(TAG);
        if (existing instanceof ResultFragment) return (ResultFragment) existing;
        ResultFragment made = new ResultFragment();
        manager.beginTransaction().add(made, TAG).commitNow();
        return made;
    }

    @SuppressWarnings("deprecation")
    private static boolean start(Activity activity, Intent intent, Request request) {
        int code = nextCode++;
        if (nextCode > 0xFFFF) nextCode = 0x4B00;
        requests.put(code, request);
        try {
            fragment(activity).startActivityForResult(intent, code);
            return true;
        } catch (ActivityNotFoundException | IllegalStateException | SecurityException e) {
            requests.remove(code);
            return false;
        }
    }

    /** Asks for a runtime permission; the result's payload is "true" or "false". */
    @SuppressWarnings("deprecation")
    static boolean requestPermission(Activity activity, long token, String permission) {
        int code = nextCode++;
        Request request = new Request();
        request.token = token;
        requests.put(code, request);
        try {
            fragment(activity).requestPermissions(new String[] { permission }, code);
            return true;
        } catch (IllegalStateException e) {
            requests.remove(code);
            return false;
        }
    }

    private static String[] strings(JSONArray array) throws JSONException {
        String[] result = new String[array.length()];
        for (int i = 0; i < result.length; i++) result[i] = array.getString(i);
        return result;
    }

    /** SAF's open picker. {@code json}: mimeTypes, multiple, folders, initialURI, directory. */
    public static boolean openDocuments(Activity activity, long token, String json) {
        try {
            JSONObject o = new JSONObject(json);
            Request request = new Request();
            request.token = token;
            request.directory = o.getString("directory");
            Intent intent;
            if (o.optBoolean("folders")) {
                request.kind = OPEN_TREE;
                intent = new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE);
            } else {
                request.kind = OPEN;
                intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                String[] types = strings(o.getJSONArray("mimeTypes"));
                if (types.length == 1) {
                    intent.setType(types[0]);
                } else {
                    intent.setType("*/*");
                    if (types.length > 1) intent.putExtra(Intent.EXTRA_MIME_TYPES, types);
                }
                intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, o.optBoolean("multiple"));
            }
            String initial = o.optString("initialURI", "");
            if (!initial.isEmpty()) intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(initial));
            return start(activity, intent, request);
        } catch (JSONException e) {
            return false;
        }
    }

    /** Saves copies of files where the user picks. {@code json}: paths, mimeTypes. */
    public static boolean exportDocuments(Activity activity, long token, String json) {
        try {
            JSONObject o = new JSONObject(json);
            JSONArray paths = o.getJSONArray("paths");
            JSONArray types = o.getJSONArray("mimeTypes");
            Request request = new Request();
            request.token = token;
            request.files = new JSONArray();
            for (int i = 0; i < paths.length(); i++) {
                JSONObject f = new JSONObject();
                f.put("path", paths.getString(i));
                f.put("mime", i < types.length() ? types.getString(i) : UIKitFileProvider.mimeType(paths.getString(i)));
                request.files.put(f);
            }
            Intent intent;
            if (paths.length() == 1) {
                request.kind = EXPORT_ONE;
                intent = new Intent(Intent.ACTION_CREATE_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType(request.files.getJSONObject(0).getString("mime"));
                intent.putExtra(Intent.EXTRA_TITLE, new File(paths.getString(0)).getName());
            } else {
                request.kind = EXPORT_TREE;
                intent = new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE);
            }
            return start(activity, intent, request);
        } catch (JSONException e) {
            return false;
        }
    }

    private static boolean hasPhotoPicker() {
        return Build.VERSION.SDK_INT >= 33 || SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2;
    }

    /** The photo picker. {@code json}: images, videos, limit (0 any), directory. */
    public static boolean pickMedia(Activity activity, long token, String json) {
        try {
            JSONObject o = new JSONObject(json);
            boolean images = o.optBoolean("images", true), videos = o.optBoolean("videos", false);
            int limit = o.optInt("limit", 1);
            Request request = new Request();
            request.token = token;
            request.kind = MEDIA;
            request.directory = o.getString("directory");
            Intent intent;
            if (hasPhotoPicker()) {
                intent = new Intent(MediaStore.ACTION_PICK_IMAGES);
                if (images != videos) intent.setType(images ? "image/*" : "video/*");
                int max = MediaStore.getPickImagesMaxLimit();
                if (limit != 1) intent.putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, limit <= 0 ? max : Math.min(limit, max));
            } else {
                intent = new Intent(Intent.ACTION_GET_CONTENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                if (images != videos) {
                    intent.setType(images ? "image/*" : "video/*");
                } else {
                    intent.setType("*/*");
                    intent.putExtra(Intent.EXTRA_MIME_TYPES, new String[] { "image/*", "video/*" });
                }
                intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, limit != 1);
            }
            return start(activity, intent, request);
        } catch (JSONException e) {
            return false;
        }
    }

    /** The camera app, writing a photo or video to {@code outputPath}. */
    public static boolean capture(Activity activity, long token, boolean video, boolean front, double maxDuration, String outputPath) {
        File output = new File(outputPath);
        try {
            File parent = output.getParentFile();
            if (parent != null && !parent.isDirectory() && !parent.mkdirs()) return false;
            if (!output.exists() && !output.createNewFile()) return false;
        } catch (IOException e) {
            return false;
        }
        Uri uri = UIKitFileProvider.uriForFile(activity, output);
        Intent intent = new Intent(video ? MediaStore.ACTION_VIDEO_CAPTURE : MediaStore.ACTION_IMAGE_CAPTURE);
        intent.putExtra(MediaStore.EXTRA_OUTPUT, uri);
        intent.setClipData(ClipData.newRawUri("", uri));
        intent.addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
        // Not part of the platform, but camera apps commonly honour these.
        if (front) {
            intent.putExtra("android.intent.extras.CAMERA_FACING", 1);
            intent.putExtra("android.intent.extras.LENS_FACING_FRONT", 1);
            intent.putExtra("android.intent.extra.USE_FRONT_CAMERA", true);
        }
        if (video && maxDuration > 0) intent.putExtra(MediaStore.EXTRA_DURATION_LIMIT, (int) Math.ceil(maxDuration));
        Request request = new Request();
        request.token = token;
        request.kind = CAPTURE;
        request.outputPath = outputPath;
        request.mimeType = video ? "video/mp4" : "image/jpeg";
        return start(activity, intent, request);
    }

    /** Camera features: 1 any camera, 2 front, 4 rear, 8 flash. */
    public static int cameraFeatures(Activity activity) {
        PackageManager pm = activity.getPackageManager();
        int features = 0;
        if (pm.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)) features |= 1;
        if (pm.hasSystemFeature(PackageManager.FEATURE_CAMERA_FRONT)) features |= 2;
        if (pm.hasSystemFeature(PackageManager.FEATURE_CAMERA)) features |= 4;
        if (pm.hasSystemFeature(PackageManager.FEATURE_CAMERA_FLASH)) features |= 8;
        return features;
    }

    // MARK: Results

    static void handleResult(Context context, Request request, Intent data) {
        List<Uri> uris = new ArrayList<>();
        if (data != null) {
            ClipData clip = data.getClipData();
            if (clip != null) {
                for (int i = 0; i < clip.getItemCount(); i++) {
                    Uri u = clip.getItemAt(i).getUri();
                    if (u != null) uris.add(u);
                }
            }
            if (uris.isEmpty() && data.getData() != null) uris.add(data.getData());
        }
        worker.execute(() -> {
            try {
                JSONArray result = new JSONArray();
                switch (request.kind) {
                    case OPEN:
                    case MEDIA:
                        for (Uri uri : uris) result.put(copyIn(context, uri, new File(request.directory)));
                        break;
                    case OPEN_TREE:
                        for (Uri uri : uris) result.put(copyTree(context, uri, new File(request.directory)));
                        break;
                    case EXPORT_ONE: {
                        if (uris.isEmpty()) throw new IOException("No document");
                        JSONObject f = request.files.getJSONObject(0);
                        copyOut(context, new File(f.getString("path")), uris.get(0));
                        result.put(describe(f.getString("path"), uris.get(0), f.getString("mime")));
                        break;
                    }
                    case EXPORT_TREE: {
                        if (uris.isEmpty()) throw new IOException("No folder");
                        Uri tree = uris.get(0);
                        Uri parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree));
                        for (int i = 0; i < request.files.length(); i++) {
                            JSONObject f = request.files.getJSONObject(i);
                            File file = new File(f.getString("path"));
                            Uri made = DocumentsContract.createDocument(context.getContentResolver(), parent, f.getString("mime"), file.getName());
                            if (made == null) throw new IOException("Couldn't create " + file.getName());
                            copyOut(context, file, made);
                            result.put(describe(file.getPath(), made, f.getString("mime")));
                        }
                        break;
                    }
                    case CAPTURE: {
                        File out = new File(request.outputPath);
                        if (!out.isFile() || out.length() == 0) {
                            // Some camera apps return the item rather than writing EXTRA_OUTPUT.
                            if (uris.isEmpty()) {
                                finish(request.token, CANCELLED, "");
                                return;
                            }
                            copyStream(context.getContentResolver().openInputStream(uris.get(0)), new FileOutputStream(out));
                        }
                        result.put(describe(out.getPath(), null, request.mimeType));
                        break;
                    }
                    default:
                        break;
                }
                finish(request.token, DONE, result.toString());
            } catch (IOException | JSONException | RuntimeException e) {
                finish(request.token, FAILED, String.valueOf(e.getMessage()));
            }
        });
    }

    private static JSONObject describe(String path, Uri uri, String mime) throws JSONException {
        JSONObject o = new JSONObject();
        o.put("path", path);
        o.put("name", new File(path).getName());
        if (mime != null) o.put("mime", mime);
        if (uri != null) o.put("uri", uri.toString());
        return o;
    }

    private static String displayName(ContentResolver resolver, Uri uri) {
        try (Cursor c = resolver.query(uri, new String[] { OpenableColumns.DISPLAY_NAME }, null, null, null)) {
            if (c != null && c.moveToFirst() && !c.isNull(0)) return c.getString(0);
        } catch (RuntimeException ignored) {
            // Fall back to the URI's last segment.
        }
        String last = uri.getLastPathSegment();
        return last != null ? last.replace('/', '_').replace(':', '_') : "Untitled";
    }

    /** A file in {@code directory} named {@code name}, numbered if the name is taken. */
    static File unique(File directory, String name) {
        File file = new File(directory, name);
        if (!file.exists()) return file;
        int dot = name.lastIndexOf('.');
        String base = dot > 0 ? name.substring(0, dot) : name, ext = dot > 0 ? name.substring(dot) : "";
        for (int i = 2; ; i++) {
            file = new File(directory, base + " " + i + ext);
            if (!file.exists()) return file;
        }
    }

    private static void copyStream(InputStream in, OutputStream out) throws IOException {
        if (in == null) throw new IOException("Can't read the item");
        try (InputStream i = in; OutputStream o = out) {
            byte[] buffer = new byte[64 * 1024];
            int n;
            while ((n = i.read(buffer)) > 0) o.write(buffer, 0, n);
        }
    }

    private static JSONObject copyIn(Context context, Uri uri, File directory) throws IOException, JSONException {
        ContentResolver resolver = context.getContentResolver();
        if (!directory.isDirectory() && !directory.mkdirs()) throw new IOException("Can't make " + directory);
        String name = displayName(resolver, uri);
        File out = unique(directory, name);
        copyStream(resolver.openInputStream(uri), new FileOutputStream(out));
        return describe(out.getPath(), uri, resolver.getType(uri));
    }

    private static JSONObject copyTree(Context context, Uri tree, File directory) throws IOException, JSONException {
        String rootId = DocumentsContract.getTreeDocumentId(tree);
        Uri root = DocumentsContract.buildDocumentUriUsingTree(tree, rootId);
        File out = unique(directory, displayName(context.getContentResolver(), root));
        copyFolder(context, tree, rootId, out);
        JSONObject o = describe(out.getPath(), tree, DocumentsContract.Document.MIME_TYPE_DIR);
        o.put("dir", true);
        return o;
    }

    private static void copyFolder(Context context, Uri tree, String documentId, File out) throws IOException {
        if (!out.isDirectory() && !out.mkdirs()) throw new IOException("Can't make " + out);
        ContentResolver resolver = context.getContentResolver();
        Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, documentId);
        String[] columns = { DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE };
        try (Cursor c = resolver.query(children, columns, null, null, null)) {
            while (c != null && c.moveToNext()) {
                String id = c.getString(0), name = c.getString(1), mime = c.getString(2);
                if (name == null) continue;
                if (DocumentsContract.Document.MIME_TYPE_DIR.equals(mime)) {
                    copyFolder(context, tree, id, new File(out, name));
                } else {
                    Uri doc = DocumentsContract.buildDocumentUriUsingTree(tree, id);
                    copyStream(resolver.openInputStream(doc), new FileOutputStream(unique(out, name)));
                }
            }
        }
    }

    private static void copyOut(Context context, File file, Uri uri) throws IOException {
        OutputStream out = context.getContentResolver().openOutputStream(uri, "wt");
        if (out == null) throw new IOException("Can't write the document");
        copyStream(new FileInputStream(file), out);
    }

    // MARK: Photos

    /** Adds a file to the shared Pictures or Movies (no permission needed on API 29 and later). */
    public static boolean saveToPhotos(Activity activity, long token, String path, String mime, boolean video) {
        Context context = activity.getApplicationContext();
        worker.execute(() -> {
            ContentResolver resolver = context.getContentResolver();
            Uri collection = video ? MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                : MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY);
            ContentValues values = new ContentValues();
            File file = new File(path);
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
                OutputStream out = resolver.openOutputStream(item, "w");
                if (out == null) throw new IOException("Can't write the item");
                copyStream(new FileInputStream(file), out);
                values.clear();
                values.put(MediaStore.MediaColumns.IS_PENDING, 0);
                resolver.update(item, values, null, null);
                finish(token, DONE, item.toString());
            } catch (IOException | RuntimeException e) {
                if (item != null) resolver.delete(item, null, null);
                finish(token, FAILED, String.valueOf(e.getMessage()));
            }
        });
        return true;
    }

    // MARK: Viewing and sharing

    /** Opens a file in another app (ACTION_VIEW), through the chooser when there's a title. */
    public static boolean viewFile(Activity activity, String path, String mime, String chooserTitle) {
        Uri uri = UIKitFileProvider.uriForFile(activity, new File(path));
        Intent intent = new Intent(Intent.ACTION_VIEW);
        intent.setDataAndType(uri, mime);
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        Intent shown = chooserTitle != null ? Intent.createChooser(intent, chooserTitle) : intent;
        try {
            activity.startActivity(shown);
            return true;
        } catch (ActivityNotFoundException | SecurityException e) {
            return false;
        }
    }

    /** The share sheet with files: ACTION_SEND for one, ACTION_SEND_MULTIPLE for more. {@code json}: paths, mimeTypes, text, subject, title. */
    public static boolean shareFiles(Activity activity, String json) {
        try {
            JSONObject o = new JSONObject(json);
            JSONArray paths = o.getJSONArray("paths");
            JSONArray types = o.getJSONArray("mimeTypes");
            String title = o.optString("title", "");
            ArrayList<Uri> uris = new ArrayList<>();
            String type = null;
            ClipData clip = null;
            for (int i = 0; i < paths.length(); i++) {
                Uri uri = UIKitFileProvider.uriForFile(activity, new File(paths.getString(i)));
                uris.add(uri);
                // The clip's label is the title the sharesheet's preview shows, as iOS's sheet shows the preview's.
                if (clip == null) clip = ClipData.newRawUri(title, uri);
                else clip.addItem(new ClipData.Item(uri));
                String t = i < types.length() ? types.getString(i) : "*/*";
                if (type == null) type = t;
                else if (!type.equals(t)) {
                    String a = type.split("/")[0], b = t.split("/")[0];
                    type = a.equals(b) ? a + "/*" : "*/*";
                }
            }
            String text = o.optString("text", "");
            Intent intent = new Intent(uris.size() > 1 ? Intent.ACTION_SEND_MULTIPLE : Intent.ACTION_SEND);
            if (uris.isEmpty()) {
                intent.setType("text/plain");
            } else {
                intent.setType(type);
                if (uris.size() > 1) intent.putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris);
                else intent.putExtra(Intent.EXTRA_STREAM, uris.get(0));
                intent.setClipData(clip);
                intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            }
            if (!text.isEmpty()) intent.putExtra(Intent.EXTRA_TEXT, text);
            String subject = o.optString("subject", "");
            if (!subject.isEmpty()) intent.putExtra(Intent.EXTRA_SUBJECT, subject);
            if (!title.isEmpty()) intent.putExtra(Intent.EXTRA_TITLE, title);
            activity.startActivity(Intent.createChooser(intent, title.isEmpty() ? null : title));
            return true;
        } catch (JSONException | ActivityNotFoundException | SecurityException e) {
            return false;
        }
    }

    // MARK: Printing

    /** The paper sizes a PDF's pages are matched with; another size becomes a custom one. */
    private static final PrintAttributes.MediaSize[] PAPERS = {
        PrintAttributes.MediaSize.ISO_A4, PrintAttributes.MediaSize.NA_LETTER, PrintAttributes.MediaSize.NA_LEGAL,
        PrintAttributes.MediaSize.ISO_A5, PrintAttributes.MediaSize.ISO_A3, PrintAttributes.MediaSize.NA_INDEX_4X6,
    };

    /** The paper of a PDF page {@code width} by {@code height} points. */
    private static PrintAttributes.MediaSize mediaSize(int width, int height) {
        boolean landscape = width > height;
        int w = Math.min(width, height), h = Math.max(width, height);
        for (PrintAttributes.MediaSize paper : PAPERS) {
            // Thousandths of an inch to points.
            if (Math.abs(paper.getWidthMils() * 0.072 - w) < 2 && Math.abs(paper.getHeightMils() * 0.072 - h) < 2) {
                return landscape ? paper.asLandscape() : paper.asPortrait();
            }
        }
        return new PrintAttributes.MediaSize("uikit_" + width + "x" + height, width + " \u00d7 " + height + " pt",
                Math.max(1, Math.round(width / 0.072f)), Math.max(1, Math.round(height / 0.072f)));
    }

    /** Prints a PDF with the system's print dialog; the result is DONE when queued, CANCELLED, or FAILED. */
    public static boolean printPDF(Activity activity, long token, String path, String jobName) {
        PrintManager manager = (PrintManager) activity.getSystemService(Context.PRINT_SERVICE);
        if (manager == null) return false;
        File file = new File(path);
        // The dialog starts on the paper the pages were laid out for: on another, they'd sit in its top left corner.
        int count = PrintDocumentInfo.PAGE_COUNT_UNKNOWN;
        PrintAttributes attributes = null;
        try (PdfRenderer pdf = new PdfRenderer(ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY))) {
            count = pdf.getPageCount();
            if (count > 0) {
                try (PdfRenderer.Page page = pdf.openPage(0)) {
                    attributes = new PrintAttributes.Builder().setMediaSize(mediaSize(page.getWidth(), page.getHeight())).build();
                }
            }
        } catch (IOException | RuntimeException ignored) {
            // A PDF Android can't read (encrypted, say) still goes to the printer as it is.
        }
        final int pageCount = count;
        // Saving as PDF suggests the document's name.
        String documentName = (jobName == null || jobName.isEmpty() ? "Document" : jobName).replace('/', '-')
                + (jobName != null && jobName.toLowerCase(Locale.ROOT).endsWith(".pdf") ? "" : ".pdf");
        final PrintJob[] job = new PrintJob[1];
        PrintDocumentAdapter adapter = new PrintDocumentAdapter() {
            @Override
            public void onLayout(PrintAttributes oldAttributes, PrintAttributes newAttributes, CancellationSignal cancel,
                                 LayoutResultCallback callback, Bundle extras) {
                if (cancel.isCanceled()) {
                    callback.onLayoutCancelled();
                    return;
                }
                PrintDocumentInfo info = new PrintDocumentInfo.Builder(documentName)
                    .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                    .setPageCount(pageCount).build();
                callback.onLayoutFinished(info, !newAttributes.equals(oldAttributes));
            }

            @Override
            public void onWrite(PageRange[] pages, ParcelFileDescriptor destination, CancellationSignal cancel, WriteResultCallback callback) {
                try {
                    copyStream(new FileInputStream(file), new FileOutputStream(destination.getFileDescriptor()));
                    callback.onWriteFinished(new PageRange[] { PageRange.ALL_PAGES });
                } catch (IOException e) {
                    callback.onWriteFailed(e.getMessage());
                }
            }

            @Override
            public void onFinish() {
                // The job's state settles just after the dialog goes.
                main.postDelayed(() -> {
                    PrintJob j = job[0];
                    if (j == null || j.isCancelled()) finish(token, CANCELLED, "");
                    else if (j.isFailed()) finish(token, FAILED, "The print job failed");
                    else if (j.isQueued() || j.isStarted() || j.isCompleted() || j.isBlocked()) finish(token, DONE, "");
                    else finish(token, CANCELLED, "");
                }, 300);
            }
        };
        try {
            job[0] = manager.print(jobName, adapter, attributes);
            return true;
        } catch (RuntimeException e) {
            return false;
        }
    }
}
