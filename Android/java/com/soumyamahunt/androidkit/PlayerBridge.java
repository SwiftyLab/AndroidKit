package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.graphics.Matrix;
import android.graphics.PixelFormat;
import android.graphics.SurfaceTexture;
import android.media.AudioAttributes;
import android.media.MediaPlayer;
import android.media.PlaybackParams;
import android.net.Uri;
import android.view.Gravity;
import android.view.Surface;
import android.view.TextureView;
import android.view.View;
import android.view.WindowManager;
import java.io.IOException;
import java.util.HashMap;
import java.util.Iterator;
import java.util.Map;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * An android.media.MediaPlayer for AVFoundation's AVPlayer (AndroidJNIServices' Media.swift). NativeActivity draws
 * UIKit into the activity's surface, so the video is a TextureView in a panel window over the activity's window,
 * at the frame the AVPlayerLayer gives it, as WebViewBridge places web views. The panel takes no touches, which
 * reach UIKit's views under it.
 *
 * <p>Events go to {@link #nativeEvent} with the instance's id: 0 prepared (width, height, duration in seconds or
 * -1), 1 video size changed, 2 buffering started, 3 buffering ended, 4 seek completed (the seek's id), 5 played
 * to the end, 6 failed (what, extra). Seeks are made one at a time: one asked for while another is under way waits,
 * replacing any that was waiting, so only the latest one's completion is reported.
 */
public final class PlayerBridge implements TextureView.SurfaceTextureListener {
    static native void nativeEvent(long id, int kind, int a, int b, double seconds);

    private final Activity activity;
    private final long id;
    private final TextureView view;
    private final WindowManager.LayoutParams params;
    private MediaPlayer player;
    private Surface surface;
    private boolean prepared;
    private boolean added;
    private boolean visible;
    private boolean waitingForWindow;
    private boolean destroyed;
    private int videoWidth, videoHeight;
    private int scaling;
    private float volume = 1;
    private float rate = 1;
    /** The seek under way, if seeking, and the one waiting for it. */
    private boolean seeking;
    private int seekID;
    private long waitingSeekMillis = -1;
    private boolean waitingSeekExact;
    private int waitingSeekID;

    private PlayerBridge(Activity activity, long id) {
        this.activity = activity;
        this.id = id;
        view = new TextureView(activity);
        view.setSurfaceTextureListener(this);
        view.setOpaque(false);
        view.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> applyScaling());
        params = new WindowManager.LayoutParams(1, 1, WindowManager.LayoutParams.TYPE_APPLICATION_PANEL,
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.START;
        params.setTitle("AVPlayerLayer");
    }

    public static PlayerBridge create(Activity activity, long id) {
        return new PlayerBridge(activity, id);
    }

    // MARK: Placement

    public void setFrame(int x, int y, int width, int height) {
        params.x = x;
        params.y = y;
        params.width = Math.max(1, width);
        params.height = Math.max(1, height);
        update();
    }

    public void setVisible(boolean isVisible) {
        visible = isVisible;
        update();
    }

    private void update() {
        if (destroyed) return;
        WindowManager manager = activity.getWindowManager();
        boolean show = visible && params.width > 1 && params.height > 1;
        if (show && !added) {
            View decor = activity.getWindow().getDecorView();
            if (decor.getWindowToken() == null) {
                if (!waitingForWindow) {
                    waitingForWindow = true;
                    decor.post(() -> {
                        waitingForWindow = false;
                        update();
                    });
                }
                return;
            }
            params.token = decor.getWindowToken();
            try {
                manager.addView(view, params);
                added = true;
            } catch (WindowManager.BadTokenException e) {
                added = false;
            }
        } else if (!show && added) {
            manager.removeView(view);
            added = false;
        } else if (added) {
            manager.updateViewLayout(view, params);
        }
    }

    /** 0 aspect fit, 1 aspect fill, 2 stretch. */
    public void setScaling(int mode) {
        if (scaling == mode) return;
        scaling = mode;
        applyScaling();
    }

    private void applyScaling() {
        int w = view.getWidth(), h = view.getHeight();
        Matrix m = new Matrix();
        if (w > 0 && h > 0 && videoWidth > 0 && videoHeight > 0 && scaling != 2) {
            // The texture is stretched to the view; scale it back to the video's aspect ratio.
            float sx = (float) videoWidth / w, sy = (float) videoHeight / h;
            float k = scaling == 1 ? Math.max(1 / sx, 1 / sy) : Math.min(1 / sx, 1 / sy);
            m.setScale(sx * k, sy * k, w / 2f, h / 2f);
        }
        view.setTransform(m);
    }

    // MARK: Surface

    @Override
    public void onSurfaceTextureAvailable(SurfaceTexture texture, int width, int height) {
        surface = new Surface(texture);
        if (player != null) player.setSurface(surface);
        applyScaling();
        redrawPausedFrame();
    }

    /** The seek id of a redraw, which no one waits for. */
    private static final int REDRAW_SEEK = -1;

    /**
     * A new texture is empty until the decoder draws into it, which a paused player doesn't do. Moving the player's
     * view (entering or leaving picture in picture) makes a new texture, so draw the current frame into it again,
     * as iOS keeps showing the paused frame.
     */
    private void redrawPausedFrame() {
        if (player == null || !prepared || seeking || player.isPlaying() || videoWidth == 0) return;
        startSeek(player.getCurrentPosition(), true, REDRAW_SEEK);
    }

    @Override
    public void onSurfaceTextureSizeChanged(SurfaceTexture texture, int width, int height) {
        applyScaling();
    }

    @Override
    public boolean onSurfaceTextureDestroyed(SurfaceTexture texture) {
        if (player != null) player.setSurface(null);
        if (surface != null) surface.release();
        surface = null;
        return true;
    }

    @Override
    public void onSurfaceTextureUpdated(SurfaceTexture texture) {}

    // MARK: Playback

    /** Loads a URL with HTTP headers given as a JSON object; null or empty unloads. */
    public void setSource(String url, String headersJSON) {
        if (destroyed) return;
        if (player != null) {
            player.release();
            player = null;
        }
        prepared = false;
        seeking = false;
        waitingSeekMillis = -1;
        videoWidth = 0;
        videoHeight = 0;
        if (url == null || url.isEmpty()) return;
        Map<String, String> headers = new HashMap<>();
        try {
            JSONObject o = new JSONObject(headersJSON == null ? "{}" : headersJSON);
            for (Iterator<String> keys = o.keys(); keys.hasNext(); ) {
                String key = keys.next();
                headers.put(key, o.getString(key));
            }
        } catch (JSONException ignored) {
            // No headers.
        }
        MediaPlayer made = new MediaPlayer();
        player = made;
        made.setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE).build());
        made.setVolume(volume, volume);
        if (surface != null) made.setSurface(surface);
        made.setOnPreparedListener(mp -> {
            if (mp != player) return;
            prepared = true;
            videoWidth = mp.getVideoWidth();
            videoHeight = mp.getVideoHeight();
            applyScaling();
            int duration = mp.getDuration();
            nativeEvent(id, 0, videoWidth, videoHeight, duration > 0 ? duration / 1000.0 : -1);
        });
        made.setOnVideoSizeChangedListener((mp, w, h) -> {
            if (mp != player || (w == videoWidth && h == videoHeight)) return;
            videoWidth = w;
            videoHeight = h;
            applyScaling();
            if (prepared) nativeEvent(id, 1, w, h, 0);
        });
        made.setOnInfoListener((mp, what, extra) -> {
            if (mp != player) return false;
            if (what == MediaPlayer.MEDIA_INFO_BUFFERING_START) nativeEvent(id, 2, 0, 0, 0);
            else if (what == MediaPlayer.MEDIA_INFO_BUFFERING_END) nativeEvent(id, 3, 0, 0, 0);
            return false;
        });
        made.setOnSeekCompleteListener(mp -> {
            if (mp != player) return;
            if (waitingSeekMillis >= 0) {
                long next = waitingSeekMillis;
                waitingSeekMillis = -1;
                startSeek(next, waitingSeekExact, waitingSeekID);
            } else {
                seeking = false;
                if (seekID != REDRAW_SEEK) nativeEvent(id, 4, seekID, 0, 0);
            }
        });
        made.setOnCompletionListener(mp -> {
            if (mp == player) nativeEvent(id, 5, 0, 0, 0);
        });
        made.setOnErrorListener((mp, what, extra) -> {
            if (mp == player) nativeEvent(id, 6, what, extra, 0);
            return true;
        });
        try {
            made.setDataSource(activity.getApplicationContext(), Uri.parse(url), headers);
            made.prepareAsync();
        } catch (IOException | RuntimeException e) {
            view.post(() -> {
                if (made == player) nativeEvent(id, 6, MediaPlayer.MEDIA_ERROR_UNKNOWN, MediaPlayer.MEDIA_ERROR_IO, 0);
            });
        }
    }

    public void play() {
        if (player == null || !prepared) return;
        try {
            player.start();
            if (rate != 1) player.setPlaybackParams(new PlaybackParams().setSpeed(rate));
        } catch (IllegalStateException | IllegalArgumentException e) {
            // Not playable now; the error listener reports why.
        }
    }

    public void pause() {
        if (player == null || !prepared) return;
        try {
            if (player.isPlaying()) player.pause();
        } catch (IllegalStateException e) {
            // Already stopped.
        }
    }

    /** Seeks to the closest frame when {@code exact}, else to the closest sync frame; {@code seek} identifies it. */
    public void seek(double seconds, boolean exact, int seek) {
        if (player == null || !prepared) return;
        long millis = Math.max(0, Math.round(seconds * 1000));
        if (seeking) {
            waitingSeekMillis = millis;
            waitingSeekExact = exact;
            waitingSeekID = seek;
            return;
        }
        startSeek(millis, exact, seek);
    }

    private void startSeek(long millis, boolean exact, int seek) {
        seeking = true;
        seekID = seek;
        try {
            player.seekTo(millis, exact ? MediaPlayer.SEEK_CLOSEST : MediaPlayer.SEEK_CLOSEST_SYNC);
        } catch (IllegalStateException e) {
            seeking = false;
            if (seek != REDRAW_SEEK) nativeEvent(id, 4, seek, 0, 0);
        }
    }

    public void setVolume(float level) {
        volume = level;
        if (player != null) player.setVolume(level, level);
    }

    /** The speed to play at; applied while playing (a non-zero speed would start a paused player). */
    public void setRate(float speed) {
        if (speed <= 0) return;
        rate = speed;
        if (player == null || !prepared) return;
        try {
            if (player.isPlaying()) player.setPlaybackParams(new PlaybackParams().setSpeed(speed));
        } catch (IllegalStateException | IllegalArgumentException e) {
            // Unsupported speed.
        }
    }

    /**
     * The prepared media's tracks as a JSON array of objects with {@code type} (MediaPlayer.TrackInfo's track type),
     * {@code language} and {@code selected}; an empty array before it's prepared.
     */
    public String trackInfo() {
        JSONArray list = new JSONArray();
        if (player == null || !prepared) return list.toString();
        try {
            MediaPlayer.TrackInfo[] tracks = player.getTrackInfo();
            int audio = player.getSelectedTrack(MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_AUDIO);
            int text = player.getSelectedTrack(MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_TIMEDTEXT);
            int subtitle = player.getSelectedTrack(MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_SUBTITLE);
            for (int i = 0; i < tracks.length; i++) {
                JSONObject o = new JSONObject();
                o.put("type", tracks[i].getTrackType());
                o.put("language", tracks[i].getLanguage());
                o.put("selected", i == audio || i == text || i == subtitle);
                list.put(o);
            }
        } catch (RuntimeException | JSONException e) {
            // No tracks to report now.
        }
        return list.toString();
    }

    /** Selects or deselects the track at an index of {@link #trackInfo}; whether the player took it. */
    public boolean selectTrack(int index, boolean select) {
        if (player == null || !prepared) return false;
        try {
            if (select) player.selectTrack(index);
            else player.deselectTrack(index);
            return true;
        } catch (RuntimeException e) {
            return false;
        }
    }

    /** Where playback is, in milliseconds. */
    public long currentMillis() {
        if (player == null || !prepared) return 0;
        try {
            return player.getCurrentPosition();
        } catch (IllegalStateException e) {
            return 0;
        }
    }

    public void destroy() {
        destroyed = true;
        if (player != null) {
            player.release();
            player = null;
        }
        if (added) {
            activity.getWindowManager().removeViewImmediate(view);
            added = false;
        }
        if (surface != null) {
            surface.release();
            surface = null;
        }
    }
}
