package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.graphics.Bitmap;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMetadataRetriever;
import android.media.MediaMuxer;
import android.net.Uri;
import android.os.Build;
import android.util.Base64;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.HashMap;
import java.util.Iterator;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Media files for AndroidKit's AVFoundation assets (AndroidJNIServices' MediaAssets.swift calls the static methods):
 * a file's tracks and tags ({@link MediaExtractor} and {@link MediaMetadataRetriever}), a video frame as a PNG, and
 * copying samples into a new file without re-encoding ({@link MediaMuxer}). Every method blocks the calling thread,
 * which is a worker thread, never the main one.
 */
public final class AssetBridge {
    private static final Map<Long, Double> progress = new ConcurrentHashMap<>();
    private static final Map<Long, Boolean> cancelled = new ConcurrentHashMap<>();

    private AssetBridge() {}

    private static Map<String, String> headers(String json) {
        Map<String, String> map = new HashMap<>();
        if (json == null || json.isEmpty()) return map;
        try {
            JSONObject o = new JSONObject(json);
            for (Iterator<String> keys = o.keys(); keys.hasNext();) {
                String key = keys.next();
                map.put(key, o.getString(key));
            }
        } catch (JSONException ignored) {
        }
        return map;
    }

    private static boolean isRemote(String url) {
        return url.startsWith("http://") || url.startsWith("https://");
    }

    private static String path(String url) {
        return url.startsWith("file://") ? Uri.parse(url).getPath() : url;
    }

    private static void source(MediaExtractor extractor, Activity activity, String url, Map<String, String> headers) throws IOException {
        if (url.startsWith("content://")) {
            extractor.setDataSource(activity, Uri.parse(url), headers);
        } else if (isRemote(url)) {
            extractor.setDataSource(url, headers);
        } else {
            extractor.setDataSource(path(url));
        }
    }

    private static void source(MediaMetadataRetriever retriever, Activity activity, String url, Map<String, String> headers) {
        if (url.startsWith("content://")) {
            retriever.setDataSource(activity, Uri.parse(url));
        } else if (isRemote(url)) {
            retriever.setDataSource(url, headers);
        } else {
            retriever.setDataSource(path(url));
        }
    }

    private static int intOf(MediaFormat format, String key) {
        try {
            return format.containsKey(key) ? format.getInteger(key) : 0;
        } catch (RuntimeException e) {
            return 0;
        }
    }

    /** The media's duration, tracks, rotation, tags and artwork as JSON, or null when it can't be read. */
    public static String describe(Activity activity, String url, String headersJson) {
        Map<String, String> headers = headers(headersJson);
        JSONObject out = new JSONObject();
        MediaExtractor extractor = new MediaExtractor();
        try {
            source(extractor, activity, url, headers);
            JSONArray tracks = new JSONArray();
            long longest = 0;
            for (int i = 0; i < extractor.getTrackCount(); i++) {
                MediaFormat f = extractor.getTrackFormat(i);
                JSONObject t = new JSONObject();
                t.put("id", i + 1);
                t.put("mime", f.containsKey(MediaFormat.KEY_MIME) ? f.getString(MediaFormat.KEY_MIME) : "");
                long us = f.containsKey(MediaFormat.KEY_DURATION) ? f.getLong(MediaFormat.KEY_DURATION) : 0;
                longest = Math.max(longest, us);
                t.put("duration", us / 1e6);
                t.put("width", intOf(f, MediaFormat.KEY_WIDTH));
                t.put("height", intOf(f, MediaFormat.KEY_HEIGHT));
                t.put("frameRate", intOf(f, MediaFormat.KEY_FRAME_RATE));
                t.put("bitRate", intOf(f, MediaFormat.KEY_BIT_RATE));
                t.put("sampleRate", intOf(f, MediaFormat.KEY_SAMPLE_RATE));
                t.put("channels", intOf(f, MediaFormat.KEY_CHANNEL_COUNT));
                if (f.containsKey(MediaFormat.KEY_LANGUAGE)) t.put("language", f.getString(MediaFormat.KEY_LANGUAGE));
                tracks.put(t);
            }
            out.put("tracks", tracks);
            out.put("duration", longest > 0 ? longest / 1e6 : -1);
        } catch (IOException | RuntimeException | JSONException e) {
            extractor.release();
            return null;
        }
        extractor.release();
        MediaMetadataRetriever retriever = new MediaMetadataRetriever();
        try {
            source(retriever, activity, url, headers);
            String duration = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION);
            if (duration != null) out.put("duration", Long.parseLong(duration) / 1e3);
            String rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION);
            if (rotation != null) out.put("rotation", Integer.parseInt(rotation));
            JSONObject tags = new JSONObject();
            int[] keys = {
                MediaMetadataRetriever.METADATA_KEY_TITLE, MediaMetadataRetriever.METADATA_KEY_ARTIST,
                MediaMetadataRetriever.METADATA_KEY_ALBUM, MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST,
                MediaMetadataRetriever.METADATA_KEY_AUTHOR, MediaMetadataRetriever.METADATA_KEY_COMPOSER,
                MediaMetadataRetriever.METADATA_KEY_WRITER, MediaMetadataRetriever.METADATA_KEY_GENRE,
                MediaMetadataRetriever.METADATA_KEY_DATE, MediaMetadataRetriever.METADATA_KEY_YEAR,
                MediaMetadataRetriever.METADATA_KEY_LOCATION,
            };
            String[] names = { "title", "artist", "album", "albumartist", "author", "composer", "writer", "genre", "date", "year", "location" };
            for (int i = 0; i < keys.length; i++) {
                String value = retriever.extractMetadata(keys[i]);
                if (value != null) tags.put(names[i], value);
            }
            out.put("tags", tags);
            byte[] picture = retriever.getEmbeddedPicture();
            if (picture != null) out.put("artwork", Base64.encodeToString(picture, Base64.NO_WRAP));
        } catch (RuntimeException | JSONException ignored) {
            // The extractor's description stands without the tags.
        } finally {
            try {
                retriever.release();
            } catch (IOException | RuntimeException ignored) {
            }
        }
        return out.toString();
    }

    /**
     * Writes the frame for the time as a PNG at {@code path}, scaled to fit maxWidth × maxHeight when they aren't 0.
     * Option: 0 previous sync, 1 next sync, 2 closest sync, 3 closest. Returns the time asked for in microseconds, or -1
     * without a frame.
     */
    public static long frame(Activity activity, String url, String headersJson, double seconds, int option, int maxWidth, int maxHeight,
                               String path) {
        MediaMetadataRetriever retriever = new MediaMetadataRetriever();
        try {
            source(retriever, activity, url, headers(headersJson));
            int mode;
            switch (option) {
                case 0: mode = MediaMetadataRetriever.OPTION_PREVIOUS_SYNC; break;
                case 1: mode = MediaMetadataRetriever.OPTION_NEXT_SYNC; break;
                case 2: mode = MediaMetadataRetriever.OPTION_CLOSEST_SYNC; break;
                default: mode = MediaMetadataRetriever.OPTION_CLOSEST; break;
            }
            long us = (long) (seconds * 1e6);
            Bitmap bitmap;
            if (maxWidth > 0 && maxHeight > 0 && Build.VERSION.SDK_INT >= 27) {
                bitmap = retriever.getScaledFrameAtTime(us, mode, maxWidth, maxHeight);
            } else {
                bitmap = retriever.getFrameAtTime(us, mode);
            }
            if (bitmap == null) return -1;
            try (FileOutputStream stream = new FileOutputStream(path)) {
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream);
            }
            bitmap.recycle();
            return us;
        } catch (IOException | RuntimeException e) {
            return -1;
        } finally {
            try {
                retriever.release();
            } catch (IOException | RuntimeException ignored) {
            }
        }
    }

    /**
     * Copies the chosen tracks' samples between the times (seconds; a negative end is the end) into a new file.
     * Container: 0 MPEG-4, 1 WebM, 2 3GPP. Returns null when it worked, else why not.
     */
    public static String remux(Activity activity, String url, String headersJson, String destination, int container, double start, double end,
                               boolean audio, boolean video, long token) {
        progress.put(token, 0.0);
        cancelled.remove(token);
        MediaExtractor extractor = new MediaExtractor();
        MediaMuxer muxer = null;
        boolean started = false;
        try {
            source(extractor, activity, url, headers(headersJson));
            int format;
            switch (container) {
                case 1: format = MediaMuxer.OutputFormat.MUXER_OUTPUT_WEBM; break;
                case 2: format = Build.VERSION.SDK_INT >= 26 ? MediaMuxer.OutputFormat.MUXER_OUTPUT_3GPP : MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4; break;
                default: format = MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4; break;
            }
            muxer = new MediaMuxer(destination, format);
            int count = extractor.getTrackCount();
            int[] map = new int[count];
            int bufferSize = 1 << 20;
            long duration = 0;
            int rotation = 0;
            for (int i = 0; i < count; i++) {
                map[i] = -1;
                MediaFormat f = extractor.getTrackFormat(i);
                String mime = f.containsKey(MediaFormat.KEY_MIME) ? f.getString(MediaFormat.KEY_MIME) : "";
                boolean isAudio = mime.startsWith("audio/"), isVideo = mime.startsWith("video/");
                if ((isAudio && !audio) || (isVideo && !video) || (!isAudio && !isVideo)) continue;
                if (f.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) bufferSize = Math.max(bufferSize, f.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE));
                if (f.containsKey(MediaFormat.KEY_DURATION)) duration = Math.max(duration, f.getLong(MediaFormat.KEY_DURATION));
                if (isVideo && Build.VERSION.SDK_INT >= 23 && f.containsKey(MediaFormat.KEY_ROTATION)) rotation = f.getInteger(MediaFormat.KEY_ROTATION);
                map[i] = muxer.addTrack(f);
                extractor.selectTrack(i);
            }
            boolean any = false;
            for (int m : map) any |= m >= 0;
            if (!any) return "The asset has no tracks to export";
            muxer.setOrientationHint(rotation);
            long startUs = (long) (start * 1e6);
            long endUs = end < 0 ? Long.MAX_VALUE : (long) (end * 1e6);
            if (startUs > 0) extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
            long firstUs = -1;
            long span = Math.max(1, Math.min(endUs, duration > 0 ? duration : endUs) - startUs);
            muxer.start();
            started = true;
            ByteBuffer buffer = ByteBuffer.allocate(bufferSize);
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            while (true) {
                if (cancelled.containsKey(token)) return "cancelled";
                int size = extractor.readSampleData(buffer, 0);
                if (size < 0) break;
                long time = extractor.getSampleTime();
                if (time > endUs) {
                    if (!extractor.advance()) break;
                    continue;
                }
                if (firstUs < 0) firstUs = time;
                int track = extractor.getSampleTrackIndex();
                info.offset = 0;
                info.size = size;
                info.presentationTimeUs = Math.max(0, time - Math.min(firstUs, startUs > 0 ? firstUs : 0));
                info.flags = (extractor.getSampleFlags() & MediaExtractor.SAMPLE_FLAG_SYNC) != 0 ? MediaCodec.BUFFER_FLAG_KEY_FRAME : 0;
                if (track >= 0 && map[track] >= 0) muxer.writeSampleData(map[track], buffer, info);
                progress.put(token, Math.min(1.0, Math.max(0.0, (time - startUs) / (double) span)));
                if (!extractor.advance()) break;
            }
            progress.put(token, 1.0);
            return null;
        } catch (IOException | RuntimeException e) {
            return e.getMessage() != null ? e.getMessage() : e.toString();
        } finally {
            extractor.release();
            if (muxer != null) {
                try {
                    if (started) muxer.stop();
                } catch (RuntimeException ignored) {
                }
                muxer.release();
            }
            cancelled.remove(token);
        }
    }

    /** How far the copy with the token is, in thousandths. */
    public static int remuxProgress(long token) {
        Double value = progress.get(token);
        return value == null ? 0 : (int) Math.round(value * 1000);
    }

    /** Stops the copy with the token. */
    public static void cancelRemux(long token) {
        cancelled.put(token, Boolean.TRUE);
    }
}
