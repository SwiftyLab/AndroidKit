package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.util.ArrayDeque;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * The way into the bridges to Google's Play and Firebase libraries, which are in {@code Android/java-play} and are
 * compiled only into an app whose Gradle dependencies have their library (AndroidKit itself uses no Maven library).
 * AndroidJNIServices' PlayLibraries.swift calls {@link #isAvailable} and {@link #call}, and this class finds the
 * bridge {@code com.soumyamahunt.androidkit.play.<name>} by reflection, so an APK without it still links.
 *
 * <p>A bridge has {@code public static boolean isAvailable(Context)} and, for each operation,
 * {@code public static void <operation>(Activity, long token, JSONObject arguments)}, which runs on the main thread
 * and ends with one {@link #deliver}: the token, a result code and a JSON payload. A bridge reports things nobody
 * asked for (a renewal, a push message) with {@link #event}.
 */
public final class PlayLibraries {
    public static final int SUCCEEDED = 0;
    /** The user cancelled. */
    public static final int CANCELLED = 1;
    /** The library failed: the payload has its {@code code} and {@code message}. */
    public static final int FAILED = 2;
    /** No such bridge or operation in the APK, or its library isn't there. */
    public static final int UNAVAILABLE = 3;

    private static final String PACKAGE = "com.soumyamahunt.androidkit.play.";
    private static final Handler main = new Handler(Looper.getMainLooper());
    /** The most events kept while Swift isn't listening yet; older ones are dropped. */
    private static final int PENDING_LIMIT = 100;
    private static final ArrayDeque<String[]> pending = new ArrayDeque<>();
    private static boolean attached;

    static native void nativeResult(long token, int code, String payload);

    static native void nativeEvent(String bridge, String payload);

    private PlayLibraries() {}

    /** Whether the bridge is in the APK and says its library can be used. */
    public static boolean isAvailable(Context context, String bridge) {
        try {
            Method method = bridgeClass(context, bridge).getMethod("isAvailable", Context.class);
            return Boolean.TRUE.equals(method.invoke(null, context));
        } catch (ReflectiveOperationException | LinkageError | RuntimeException e) {
            return false;
        }
    }

    /** Runs the bridge's operation on the main thread with the JSON arguments; it answers through {@link #deliver}. */
    public static void call(Activity activity, String bridge, String operation, long token, String arguments) {
        main.post(() -> {
            Method method;
            JSONObject parsed;
            try {
                method = bridgeClass(activity, bridge).getMethod(operation, Activity.class, long.class, JSONObject.class);
                parsed = new JSONObject(arguments == null || arguments.isEmpty() ? "{}" : arguments);
            } catch (ReflectiveOperationException | LinkageError | JSONException e) {
                deliver(token, UNAVAILABLE, failure(0, bridge + "." + operation + ": " + e));
                return;
            }
            try {
                method.invoke(null, activity, token, parsed);
            } catch (InvocationTargetException e) {
                Throwable cause = e.getCause() != null ? e.getCause() : e;
                deliver(token, cause instanceof LinkageError ? UNAVAILABLE : FAILED, failure(0, String.valueOf(cause)));
            } catch (ReflectiveOperationException | RuntimeException e) {
                deliver(token, FAILED, failure(0, String.valueOf(e)));
            }
        });
    }

    /** Ends an operation. Any thread. */
    public static void deliver(long token, int code, String payload) {
        nativeResult(token, code, payload == null ? "{}" : payload);
    }

    /** Ends an operation with its JSON result. */
    public static void succeed(long token, JSONObject payload) {
        deliver(token, SUCCEEDED, payload.toString());
    }

    /** Ends an operation with a library's error code and message. */
    public static void fail(long token, int code, String message) {
        deliver(token, FAILED, failure(code, message));
    }

    /**
     * Something that happened without a call. Any thread. Before Swift attaches (a push message can start the
     * process without the activity), events wait, and {@link #attach} delivers them.
     */
    public static void event(String bridge, JSONObject payload) {
        synchronized (pending) {
            if (!attached) {
                if (pending.size() == PENDING_LIMIT) pending.removeFirst();
                pending.addLast(new String[] {bridge, payload.toString()});
                return;
            }
        }
        nativeEvent(bridge, payload.toString());
    }

    /** Swift registered its natives and listens: delivers the events that waited. */
    public static void attach() {
        String[][] waiting;
        synchronized (pending) {
            attached = true;
            waiting = pending.toArray(new String[0][]);
            pending.clear();
        }
        for (String[] event : waiting) nativeEvent(event[0], event[1]);
    }

    /** A failure's payload: {@code {"code": code, "message": message}}. */
    public static String failure(int code, String message) {
        JSONObject object = new JSONObject();
        try {
            object.put("code", code);
            object.put("message", message == null ? "" : message);
        } catch (JSONException e) {
            return "{}";
        }
        return object.toString();
    }

    private static Class<?> bridgeClass(Context context, String bridge) throws ClassNotFoundException {
        return Class.forName(PACKAGE + bridge, true, context.getClassLoader());
    }
}
