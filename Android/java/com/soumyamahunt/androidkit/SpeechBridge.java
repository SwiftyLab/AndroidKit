package com.soumyamahunt.androidkit;

import android.content.Context;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;
import java.io.File;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * AVFoundation's speech synthesizer on {@link TextToSpeech} (AndroidJNIServices' Speech.swift calls the static
 * methods). The engine starts asynchronously; requests made before it is ready wait for it.
 *
 * <p>Everything reports through {@link #nativeEvent} on the main thread: the utterance's token (0 for the engine
 * itself), what happened (one of the constants below), and for RANGE the UTF-16 range about to be spoken, for ERROR
 * the error code in {@code start}.
 */
public final class SpeechBridge {
    static final int STARTED = 0, RANGE = 1, DONE = 2, STOPPED = 3, ERROR = 4, READY = 5;

    static native void nativeEvent(long token, int kind, int start, int end);

    private static final Handler main = new Handler(Looper.getMainLooper());
    private static TextToSpeech engine;
    private static boolean ready;
    private static final List<Runnable> waiting = new ArrayList<>();

    private SpeechBridge() {}

    private static void post(long token, int kind, int start, int end) {
        main.post(() -> nativeEvent(token, kind, start, end));
    }

    /** Starts the engine, once; READY (token 0) follows when it has started, ERROR when it couldn't. */
    public static void start(Context context) {
        if (engine != null) return;
        engine = new TextToSpeech(context.getApplicationContext(), status -> {
            ready = status == TextToSpeech.SUCCESS;
            if (!ready) {
                post(0, ERROR, status, 0);
                return;
            }
            engine.setOnUtteranceProgressListener(new UtteranceProgressListener() {
                @Override public void onStart(String id) { post(Long.parseLong(id), STARTED, 0, 0); }
                @Override public void onDone(String id) { post(Long.parseLong(id), DONE, 0, 0); }
                // Still abstract, so it has to be overridden; newer engines call the two-argument form.
                @SuppressWarnings("deprecation")
                @Override public void onError(String id) { post(Long.parseLong(id), ERROR, -1, 0); }
                @Override public void onError(String id, int code) { post(Long.parseLong(id), ERROR, code, 0); }
                @Override public void onStop(String id, boolean interrupted) { post(Long.parseLong(id), STOPPED, 0, 0); }
                @Override public void onRangeStart(String id, int start, int end, int frame) {
                    post(Long.parseLong(id), RANGE, start, end);
                }
            });
            List<Runnable> run = new ArrayList<>(waiting);
            waiting.clear();
            for (Runnable r : run) r.run();
            post(0, READY, 0, 0);
        });
    }

    private static void whenReady(Runnable r) {
        if (ready) r.run();
        else waiting.add(r);
    }

    /** The voices, as a JSON array of {name, language, quality, network}; "[]" before the engine is ready. */
    public static String voices() {
        JSONArray array = new JSONArray();
        if (!ready) return array.toString();
        Set<Voice> voices;
        try {
            voices = engine.getVoices();
        } catch (RuntimeException e) {
            voices = null;
        }
        if (voices == null) return array.toString();
        try {
            for (Voice v : voices) {
                if (v.getFeatures() != null && v.getFeatures().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)) continue;
                JSONObject o = new JSONObject();
                o.put("name", v.getName());
                o.put("language", v.getLocale().toLanguageTag());
                o.put("quality", v.getQuality());
                o.put("network", v.isNetworkConnectionRequired());
                array.put(o);
            }
        } catch (JSONException e) {
            // Leave out what didn't fit.
        }
        return array.toString();
    }

    /**
     * The user's language as a BCP 47 tag, as iOS reports it. The engine's default voice isn't used: some engines
     * report a voice in another language until the user picks one in the settings.
     */
    public static String defaultLanguage() {
        return Locale.getDefault().toLanguageTag();
    }

    private static void configure(String voice, String language, float rate, float pitch) {
        Voice chosen = null;
        if (voice != null && engine.getVoices() != null) {
            for (Voice v : engine.getVoices()) if (v.getName().equals(voice)) chosen = v;
        }
        if (chosen != null) {
            engine.setVoice(chosen);
        } else if (language != null) {
            engine.setLanguage(Locale.forLanguageTag(language));
        }
        engine.setSpeechRate(rate);
        engine.setPitch(pitch);
    }

    /** Speaks text now, flushing the queue. Returns false when the engine couldn't be started. */
    public static boolean speak(long token, String text, String voice, String language, float rate, float pitch, float volume) {
        if (engine == null) return false;
        whenReady(() -> {
            configure(voice, language, rate, pitch);
            Bundle params = new Bundle();
            params.putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, volume);
            if (engine.speak(text, TextToSpeech.QUEUE_FLUSH, params, Long.toString(token)) != TextToSpeech.SUCCESS) {
                post(token, ERROR, -1, 0);
            }
        });
        return true;
    }

    /** Synthesizes text into a WAVE file instead of speaking it. */
    public static boolean synthesize(long token, String text, String voice, String language, float rate, float pitch, String path) {
        if (engine == null) return false;
        whenReady(() -> {
            configure(voice, language, rate, pitch);
            if (engine.synthesizeToFile(text, new Bundle(), new File(path), Long.toString(token)) != TextToSpeech.SUCCESS) {
                post(token, ERROR, -1, 0);
            }
        });
        return true;
    }

    public static void stop() {
        waiting.clear();
        if (ready) engine.stop();
    }
}
