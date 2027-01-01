package com.soumyamahunt.androidkit;

import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.ServiceConnection;
import android.os.IBinder;
import android.os.Looper;
import android.os.Parcel;
import android.os.RemoteException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;

/**
 * The advertising ID from Google Play services, for AdSupport and AppTrackingTransparency (AndroidJNIServices'
 * AdvertisingId.swift calls {@link #fetch}). It binds Play services' advertising ID service and asks it over its
 * binder interface, as Play services' own client library does, so the app needs no Maven dependency. The app's
 * manifest needs the {@code com.google.android.gms.permission.AD_ID} permission (Android 13 and later give all
 * zeros without it) and, for Android 11's package visibility, a {@code <queries>} entry for the service's action.
 */
public final class AdvertisingIdBridge {
    private static final String ACTION = "com.google.android.gms.ads.identifier.service.START";
    private static final String PACKAGE = "com.google.android.gms";
    private static final String DESCRIPTOR = "com.google.android.gms.ads.identifier.internal.IAdvertisingIdService";
    /** The interface's methods: {@code String getId()} and {@code boolean isLimitAdTrackingEnabled(boolean)}. */
    private static final int GET_ID = 1, IS_LIMIT_AD_TRACKING_ENABLED = 2;
    /** How long Play services may take to start and answer. */
    private static final long TIMEOUT_SECONDS = 10;

    private AdvertisingIdBridge() {}

    /**
     * The ID, a newline and {@code 1} when the user opted out of ads personalization (else {@code 0}); null when Play
     * services isn't there, doesn't answer in time, or this is the main thread (which the binding's callback would
     * need). Blocks while Play services answers.
     */
    public static String fetch(Context context) {
        if (Looper.myLooper() == Looper.getMainLooper()) return null;
        Intent intent = new Intent(ACTION).setPackage(PACKAGE);
        LinkedBlockingQueue<IBinder> connected = new LinkedBlockingQueue<>(1);
        ServiceConnection connection = new ServiceConnection() {
            @Override public void onServiceConnected(ComponentName name, IBinder service) { connected.offer(service); }
            @Override public void onServiceDisconnected(ComponentName name) {}
        };
        // The callback comes on this executor, not the main looper, so the main thread needn't be free.
        ExecutorService executor = Executors.newSingleThreadExecutor();
        boolean bound = false;
        try {
            bound = context.bindService(intent, Context.BIND_AUTO_CREATE, executor, connection);
            if (!bound) return null;
            IBinder binder = connected.poll(TIMEOUT_SECONDS, TimeUnit.SECONDS);
            if (binder == null) return null;
            String id = id(binder);
            if (id == null || id.isEmpty()) return null;
            return id + "\n" + (isLimitAdTrackingEnabled(binder) ? "1" : "0");
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return null;
        } catch (RemoteException | RuntimeException e) {
            return null;
        } finally {
            if (bound) {
                try { context.unbindService(connection); } catch (IllegalArgumentException ignored) {}
            }
            executor.shutdown();
        }
    }

    private static String id(IBinder binder) throws RemoteException {
        Parcel data = Parcel.obtain(), reply = Parcel.obtain();
        try {
            data.writeInterfaceToken(DESCRIPTOR);
            binder.transact(GET_ID, data, reply, 0);
            reply.readException();
            return reply.readString();
        } finally {
            data.recycle();
            reply.recycle();
        }
    }

    private static boolean isLimitAdTrackingEnabled(IBinder binder) throws RemoteException {
        Parcel data = Parcel.obtain(), reply = Parcel.obtain();
        try {
            data.writeInterfaceToken(DESCRIPTOR);
            data.writeInt(1);
            binder.transact(IS_LIMIT_AD_TRACKING_ENABLED, data, reply, 0);
            reply.readException();
            return reply.readInt() != 0;
        } finally {
            data.recycle();
            reply.recycle();
        }
    }
}
