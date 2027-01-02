package com.soumyamahunt.androidkit;

import android.Manifest;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.telephony.PhoneStateListener;
import android.telephony.TelephonyCallback;
import android.telephony.TelephonyManager;

/**
 * The phone's call state for CoreTelephony's CTCallCenter (AndroidJNIServices' CallState.swift calls the static
 * methods): {@link TelephonyManager#getCallState} and its changes, through {@link TelephonyCallback.CallStateListener}
 * on Android 12 and later and {@link PhoneStateListener} before. Android 12 and later let the app read it only with
 * {@code READ_PHONE_STATE}; before, no permission is needed.
 *
 * <p>Each change goes to {@link #nativeCallState} on the main thread, as {@code TelephonyManager.CALL_STATE_*}.
 */
public final class CallStateBridge {
    static native void nativeCallState(int state);

    private CallStateBridge() {}

    private static TelephonyManager manager(Context context) {
        return context.getApplicationContext().getSystemService(TelephonyManager.class);
    }

    static boolean permitted(Context context) {
        return Build.VERSION.SDK_INT < 31
                || context.checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED;
    }

    /** The state now, or -1 when the app may not read it or there's no telephony. */
    @SuppressWarnings("deprecation")
    public static int currentState(Context context) {
        TelephonyManager manager = manager(context);
        if (manager == null || !permitted(context)) return -1;
        try {
            return Build.VERSION.SDK_INT >= 31 ? manager.getCallStateForSubscription() : manager.getCallState();
        } catch (SecurityException e) {
            return -1;
        }
    }

    /** Starts listening, on the main thread; the handle to pass to {@link #stop}, or null when the app may not. */
    public static Object start(Context context) {
        TelephonyManager manager = manager(context);
        if (manager == null || !permitted(context)) return null;
        Object[] handle = new Object[1];
        new Handler(Looper.getMainLooper()).post(() -> {
            synchronized (handle) {
                try {
                    handle[0] = Build.VERSION.SDK_INT >= 31 ? Modern.listen(context, manager) : Legacy.listen(manager);
                } catch (SecurityException e) {
                    handle[0] = null;
                }
            }
        });
        return handle;
    }

    public static void stop(Context context, Object handle) {
        TelephonyManager manager = manager(context);
        if (manager == null || !(handle instanceof Object[])) return;
        Object[] holder = (Object[]) handle;
        new Handler(Looper.getMainLooper()).post(() -> {
            synchronized (holder) {
                Object listener = holder[0];
                holder[0] = null;
                if (Build.VERSION.SDK_INT >= 31) Modern.stop(manager, listener);
                else Legacy.stop(manager, listener);
            }
        });
    }

    /** Android 12 and later. */
    private static final class Modern {
        static Object listen(Context context, TelephonyManager manager) {
            Callback callback = new Callback();
            manager.registerTelephonyCallback(context.getMainExecutor(), callback);
            return callback;
        }

        static void stop(TelephonyManager manager, Object listener) {
            if (listener instanceof Callback) manager.unregisterTelephonyCallback((Callback) listener);
        }

        static final class Callback extends TelephonyCallback implements TelephonyCallback.CallStateListener {
            @Override public void onCallStateChanged(int state) { nativeCallState(state); }
        }
    }

    /** Before Android 12. */
    @SuppressWarnings("deprecation")
    private static final class Legacy {
        static Object listen(TelephonyManager manager) {
            PhoneStateListener listener = new PhoneStateListener() {
                @Override public void onCallStateChanged(int state, String phoneNumber) { nativeCallState(state); }
            };
            manager.listen(listener, PhoneStateListener.LISTEN_CALL_STATE);
            return listener;
        }

        static void stop(TelephonyManager manager, Object listener) {
            if (listener instanceof PhoneStateListener) manager.listen((PhoneStateListener) listener, PhoneStateListener.LISTEN_NONE);
        }
    }
}
