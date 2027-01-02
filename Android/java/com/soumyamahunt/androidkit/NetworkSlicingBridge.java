package com.soumyamahunt.androidkit;

import android.content.Context;
import android.net.ConnectivityManager;
import android.net.LinkProperties;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.NetworkRequest;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.telephony.TelephonyManager;

/**
 * Network slices for CoreTelephony's CTSlicingManager (AndroidJNIServices' Slicing.swift calls the static methods):
 * a request for a cellular network with {@code NET_CAPABILITY_PRIORITIZE_LATENCY} or
 * {@code NET_CAPABILITY_PRIORITIZE_BANDWIDTH} (Android 13), which the process is bound to once the carrier gives it.
 * On Android 14 and later a latency slice the carrier offers as a premium capability is bought first
 * ({@link TelephonyManager#purchasePremiumCapability}, which shows the carrier's prompt).
 *
 * <p>Requesting the network needs {@code CHANGE_NETWORK_STATE}; on Android 14 and later the app also declares the
 * capability it uses in its manifest ({@code android.net.PROPERTY_SELF_CERTIFIED_NETWORK_CAPABILITIES}), and the
 * purchase needs {@code READ_BASIC_PHONE_STATE}. The outcome goes to {@link #nativeSliceResult} on the main thread.
 */
public final class NetworkSlicingBridge extends ConnectivityManager.NetworkCallback {
    static final int LATENCY = 1, BANDWIDTH = 2;
    static final int OK = 0, UNSUPPORTED = 1, UNAVAILABLE = 2, NOT_PERMITTED = 3, DECLINED = 4;
    /** How long the carrier has to provide the network. */
    static final int TIMEOUT_MS = 10_000;

    static native void nativeSliceResult(long token, int status, String interfaceName);

    private final ConnectivityManager manager;
    private final long token;
    private final Handler main = new Handler(Looper.getMainLooper());
    private boolean reported;
    private boolean stopped;
    private boolean bound;
    private boolean registered;

    private NetworkSlicingBridge(ConnectivityManager manager, long token) {
        this.manager = manager;
        this.token = token;
    }

    /** The slices the carrier offers now, as LATENCY and BANDWIDTH flags; -1 below Android 13. */
    public static int available(Context context) {
        if (Build.VERSION.SDK_INT < 33) return -1;
        int value = 0;
        ConnectivityManager manager = context.getSystemService(ConnectivityManager.class);
        if (manager != null) {
            try {
                Network active = manager.getActiveNetwork();
                NetworkCapabilities c = active == null ? null : manager.getNetworkCapabilities(active);
                if (c != null) value |= Modern.flags(c);
            } catch (SecurityException e) {
                // No ACCESS_NETWORK_STATE: the network isn't known.
            }
        }
        if (Build.VERSION.SDK_INT >= 34 && Premium.available(context)) value |= LATENCY;
        return value;
    }

    /**
     * Asks for a network with the slice (LATENCY or BANDWIDTH) and binds the process to it; the outcome goes to
     * {@link #nativeSliceResult} with {@code token}. The handle to pass to {@link #stop}, or null when the request
     * couldn't be made (also reported).
     */
    public static Object activate(Context context, int slice, long token) {
        Context app = context.getApplicationContext() != null ? context.getApplicationContext() : context;
        ConnectivityManager manager = app.getSystemService(ConnectivityManager.class);
        if (Build.VERSION.SDK_INT < 33 || manager == null) {
            nativeSliceResult(token, UNSUPPORTED, null);
            return null;
        }
        NetworkSlicingBridge bridge = new NetworkSlicingBridge(manager, token);
        bridge.main.post(() -> {
            if (Build.VERSION.SDK_INT >= 34 && slice == LATENCY && Premium.available(app)) {
                Premium.purchase(app, bridge);
            } else {
                bridge.request(slice);
            }
        });
        return bridge;
    }

    /** Lets go of the network and unbinds the process from it. */
    public static void stop(Object handle) {
        if (!(handle instanceof NetworkSlicingBridge)) return;
        NetworkSlicingBridge bridge = (NetworkSlicingBridge) handle;
        bridge.main.post(bridge::release);
    }

    void request(int slice) {
        if (stopped) return;
        NetworkRequest request = new NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_CELLULAR)
                .addCapability(Modern.capability(slice))
                .build();
        try {
            manager.requestNetwork(request, this, main, TIMEOUT_MS);
            registered = true;
        } catch (SecurityException e) {
            report(NOT_PERMITTED, null);
        } catch (IllegalArgumentException e) {
            report(UNAVAILABLE, null);
        }
    }

    void purchased(int status) {
        if (status == OK) return;
        report(status, null);
    }

    private void release() {
        stopped = true;
        if (registered) {
            try {
                manager.unregisterNetworkCallback(this);
            } catch (IllegalArgumentException e) {
                // Not registered.
            }
            registered = false;
        }
        if (bound) {
            manager.bindProcessToNetwork(null);
            bound = false;
        }
        report(UNAVAILABLE, null);
    }

    void report(int status, String interfaceName) {
        if (reported) return;
        reported = true;
        nativeSliceResult(token, status, interfaceName);
    }

    @Override public void onAvailable(Network network) {
        if (stopped) return;
        bound = manager.bindProcessToNetwork(network);
        LinkProperties link = manager.getLinkProperties(network);
        String name = link == null ? null : link.getInterfaceName();
        report(bound ? OK : NOT_PERMITTED, name == null ? "" : name);
    }

    @Override public void onUnavailable() {
        registered = false;
        report(UNAVAILABLE, null);
    }

    @Override public void onLost(Network network) {
        if (bound) {
            manager.bindProcessToNetwork(null);
            bound = false;
        }
    }

    /** Android 13 and later. */
    private static final class Modern {
        static int capability(int slice) {
            return slice == BANDWIDTH ? NetworkCapabilities.NET_CAPABILITY_PRIORITIZE_BANDWIDTH
                    : NetworkCapabilities.NET_CAPABILITY_PRIORITIZE_LATENCY;
        }

        static int flags(NetworkCapabilities c) {
            int value = 0;
            if (c.hasCapability(NetworkCapabilities.NET_CAPABILITY_PRIORITIZE_LATENCY)) value |= LATENCY;
            if (c.hasCapability(NetworkCapabilities.NET_CAPABILITY_PRIORITIZE_BANDWIDTH)) value |= BANDWIDTH;
            return value;
        }
    }

    /** Android 14's premium capabilities. */
    private static final class Premium {
        static boolean available(Context context) {
            TelephonyManager manager = context.getSystemService(TelephonyManager.class);
            if (manager == null) return false;
            try {
                return manager.isPremiumCapabilityAvailableForPurchase(TelephonyManager.PREMIUM_CAPABILITY_PRIORITIZE_LATENCY);
            } catch (SecurityException | IllegalStateException e) {
                return false;
            }
        }

        static void purchase(Context context, NetworkSlicingBridge bridge) {
            TelephonyManager manager = context.getSystemService(TelephonyManager.class);
            if (manager == null) {
                bridge.request(LATENCY);
                return;
            }
            try {
                manager.purchasePremiumCapability(TelephonyManager.PREMIUM_CAPABILITY_PRIORITIZE_LATENCY, bridge.main::post,
                        result -> {
                            switch (result) {
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_SUCCESS:
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_ALREADY_PURCHASED:
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_ALREADY_IN_PROGRESS:
                                    bridge.request(LATENCY);
                                    break;
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_USER_CANCELED:
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_USER_DISABLED:
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_THROTTLED:
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_CARRIER_DISABLED:
                                    bridge.purchased(DECLINED);
                                    break;
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_NOT_FOREGROUND:
                                case TelephonyManager.PURCHASE_PREMIUM_CAPABILITY_RESULT_ENTITLEMENT_CHECK_FAILED:
                                    bridge.purchased(NOT_PERMITTED);
                                    break;
                                default:
                                    bridge.purchased(UNAVAILABLE);
                                    break;
                            }
                        });
            } catch (SecurityException e) {
                // No READ_BASIC_PHONE_STATE: ask for the network as it is.
                bridge.request(LATENCY);
            }
        }
    }
}
