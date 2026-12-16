package com.soumyamahunt.androidkit;

import android.content.Context;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.view.inputmethod.InputMethodInfo;
import android.view.inputmethod.InputMethodManager;
import android.view.inputmethod.InputMethodSubtype;
import android.view.textservice.SentenceSuggestionsInfo;
import android.view.textservice.SpellCheckerInfo;
import android.view.textservice.SpellCheckerSession;
import android.view.textservice.SpellCheckerSubtype;
import android.view.textservice.SuggestionsInfo;
import android.view.textservice.TextInfo;
import android.view.textservice.TextServicesManager;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/**
 * The system spell checker and the input method's languages, for UIKit's UITextChecker and UITextInputMode
 * (AndroidJNIServices/TextServices.swift calls it through JNI).
 *
 * <p>The spell checker answers asynchronously, while UITextChecker is synchronous: {@link #check} sends the
 * words and waits for the answer, up to a timeout. The session lives on its own thread (its callbacks come
 * there, or straight on the binder thread from Android 12), so waiting on the main thread can't block them.
 */
public final class TextServicesBridge implements SpellCheckerSession.SpellCheckerSessionListener {
    private final Context context;
    private final TextServicesManager manager;
    private final HandlerThread thread = new HandlerThread("UIKitSpellChecker");
    private final Handler handler;
    private SpellCheckerSession session;
    private String sessionLocale;

    private final Object lock = new Object();
    private CountDownLatch pending;
    private SentenceSuggestionsInfo[] answer;
    /** Numbers each check, so a late answer to one that timed out isn't taken for the next one's. */
    private int requestId;
    private final Object checkLock = new Object();

    public TextServicesBridge(Context context) {
        this.context = context;
        this.manager = (TextServicesManager) context.getSystemService(Context.TEXT_SERVICES_MANAGER_SERVICE);
        thread.start();
        handler = new Handler(thread.getLooper());
    }

    /**
     * Ends the spell checker's session and thread, with the activity: the session is registered with the system,
     * and would keep this object and the activity alive. Nothing is called afterwards.
     */
    public void close() {
        handler.post(new Runnable() {
            @Override public void run() {
                synchronized (TextServicesBridge.this) {
                    if (session != null) session.close();
                    session = null;
                    sessionLocale = null;
                }
            }
        });
        // What's posted already (a session being made) still runs first.
        thread.quitSafely();
    }

    /** Language tags (BCP 47) the current spell checker has dictionaries for; empty without one. */
    public String[] spellCheckerLanguages() {
        SpellCheckerInfo info = currentSpellChecker();
        if (info == null) return new String[0];
        LinkedHashSet<String> tags = new LinkedHashSet<>();
        for (int i = 0; i < info.getSubtypeCount(); i++) {
            String tag = tag(info.getSubtypeAt(i));
            if (!tag.isEmpty()) tags.add(tag);
        }
        return tags.toArray(new String[0]);
    }

    private SpellCheckerInfo currentSpellChecker() {
        if (manager == null) return null;
        if (Build.VERSION.SDK_INT >= 31) {
            if (!manager.isSpellCheckerEnabled()) return null;
            return manager.getCurrentSpellCheckerInfo();
        }
        return null;
    }

    @SuppressWarnings("deprecation")
    private static String tag(SpellCheckerSubtype subtype) {
        String tag = subtype.getLanguageTag();
        if (tag == null || tag.isEmpty()) {
            String locale = subtype.getLocale();
            tag = locale == null ? "" : locale.replace('_', '-');
        }
        return tag;
    }

    /**
     * Checks each word; returns one entry per word, its result attributes and then its suggestions, separated by
     * tabs. Null when there's no spell checker or it didn't answer within {@code timeoutMillis}.
     */
    public String[] check(String languageTag, String[] words, int suggestionLimit, int timeoutMillis) {
        if (manager == null || words.length == 0) return words.length == 0 ? new String[0] : null;
        synchronized (checkLock) {
            return checkLocked(languageTag, words, suggestionLimit, timeoutMillis);
        }
    }

    private String[] checkLocked(String languageTag, String[] words, int suggestionLimit, int timeoutMillis) {
        SpellCheckerSession session = session(languageTag, timeoutMillis);
        if (session == null) return null;
        CountDownLatch latch = new CountDownLatch(1);
        int id;
        synchronized (lock) {
            id = ++requestId;
            pending = latch;
            answer = null;
        }
        TextInfo[] infos = new TextInfo[words.length];
        for (int i = 0; i < words.length; i++) infos[i] = new TextInfo(words[i], id, i);
        session.getSentenceSuggestions(infos, Math.max(1, suggestionLimit));
        SentenceSuggestionsInfo[] results;
        try {
            if (!latch.await(timeoutMillis, TimeUnit.MILLISECONDS)) return null;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return null;
        }
        synchronized (lock) {
            results = answer;
            pending = null;
        }
        if (results == null) return null;
        String[] out = new String[words.length];
        for (int i = 0; i < words.length; i++) out[i] = "0";
        for (SentenceSuggestionsInfo sentence : results) {
            if (sentence == null) continue;
            for (int k = 0; k < sentence.getSuggestionsCount(); k++) {
                SuggestionsInfo info = sentence.getSuggestionsInfoAt(k);
                int index = info.getSequence();
                if (index < 0 || index >= words.length) continue;
                StringBuilder entry = new StringBuilder();
                entry.append(info.getSuggestionsAttributes());
                for (int s = 0; s < info.getSuggestionsCount(); s++) entry.append('\t').append(info.getSuggestionAt(s));
                out[index] = entry.toString();
            }
        }
        return out;
    }

    /** The session for a language, made (on the checker's thread) when the language changes. */
    private SpellCheckerSession session(final String languageTag, int timeoutMillis) {
        synchronized (this) {
            if (session != null && languageTag.equals(sessionLocale)) return session;
        }
        final Locale locale = Locale.forLanguageTag(languageTag);
        final SpellCheckerSession[] made = new SpellCheckerSession[1];
        // Set when the caller stopped waiting: a session made after that is closed rather than leaked.
        final boolean[] abandoned = new boolean[1];
        final CountDownLatch created = new CountDownLatch(1);
        handler.post(new Runnable() {
            @Override public void run() {
                SpellCheckerSession s = newSession(locale);
                synchronized (made) {
                    if (abandoned[0]) {
                        if (s != null) s.close();
                        return;
                    }
                    made[0] = s;
                }
                created.countDown();
            }
        });
        boolean done;
        try {
            done = created.await(timeoutMillis, TimeUnit.MILLISECONDS);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            done = false;
        }
        synchronized (made) {
            if (!done && made[0] == null) {
                abandoned[0] = true;
                return null;
            }
        }
        synchronized (this) {
            if (session != null) session.close();
            session = made[0];
            sessionLocale = made[0] == null ? null : languageTag;
            return session;
        }
    }

    private SpellCheckerSession newSession(Locale locale) {
        if (Build.VERSION.SDK_INT >= 31) {
            SpellCheckerSession.SpellCheckerSessionParams params = new SpellCheckerSession.SpellCheckerSessionParams.Builder()
                .setLocale(locale)
                .setShouldReferToSpellCheckerLanguageSettings(false)
                .setSupportedAttributes(SuggestionsInfo.RESULT_ATTR_IN_THE_DICTIONARY
                    | SuggestionsInfo.RESULT_ATTR_LOOKS_LIKE_TYPO | SuggestionsInfo.RESULT_ATTR_HAS_RECOMMENDED_SUGGESTIONS)
                .build();
            return manager.newSpellCheckerSession(params, Runnable::run, this);
        }
        return legacySession(locale);
    }

    @SuppressWarnings("deprecation")
    private SpellCheckerSession legacySession(Locale locale) {
        return manager.newSpellCheckerSession(null, locale, this, false);
    }

    @Override public void onGetSuggestions(SuggestionsInfo[] results) {}

    @Override public void onGetSentenceSuggestions(SentenceSuggestionsInfo[] results) {
        synchronized (lock) {
            if (pending == null || !isAnswerTo(results, requestId)) return;
            answer = results;
            pending.countDown();
        }
    }

    private static boolean isAnswerTo(SentenceSuggestionsInfo[] results, int id) {
        if (results == null) return true;
        for (SentenceSuggestionsInfo sentence : results) {
            if (sentence == null) continue;
            for (int k = 0; k < sentence.getSuggestionsCount(); k++) {
                if (sentence.getSuggestionsInfoAt(k).getCookie() != id) return false;
            }
        }
        return true;
    }

    /** The current input method subtype's language first, then its other enabled subtypes' languages. */
    public String[] inputLanguages() {
        InputMethodManager imm = (InputMethodManager) context.getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm == null) return new String[0];
        LinkedHashSet<String> tags = new LinkedHashSet<>();
        InputMethodSubtype current = imm.getCurrentInputMethodSubtype();
        if (current != null) addTag(tags, current);
        InputMethodInfo info = null;
        if (Build.VERSION.SDK_INT >= 34) info = imm.getCurrentInputMethodInfo();
        List<InputMethodInfo> methods = new ArrayList<>();
        if (info != null) methods.add(info); else methods.addAll(imm.getEnabledInputMethodList());
        for (InputMethodInfo method : methods) {
            for (InputMethodSubtype subtype : imm.getEnabledInputMethodSubtypeList(method, true)) addTag(tags, subtype);
        }
        return tags.toArray(new String[0]);
    }

    @SuppressWarnings("deprecation")
    private static void addTag(LinkedHashSet<String> tags, InputMethodSubtype subtype) {
        if (!"keyboard".equals(subtype.getMode())) return;
        String tag = subtype.getLanguageTag();
        if (tag == null || tag.isEmpty()) {
            String locale = subtype.getLocale();
            tag = locale == null ? "" : locale.replace('_', '-');
        }
        if (!tag.isEmpty()) tags.add(tag);
    }
}
