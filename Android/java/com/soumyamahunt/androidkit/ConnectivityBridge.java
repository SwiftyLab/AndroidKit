package com.soumyamahunt.androidkit;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.net.ConnectivityManager;
import android.net.LinkAddress;
import android.net.LinkProperties;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import java.net.Inet4Address;
import java.net.Inet6Address;
import java.net.InetAddress;

/**
 * The default network for the Network module's NWPathMonitor (AndroidJNIServices' Connectivity.swift): a
 * default network callback on the main thread, plus Data Saver's broadcast, that reports each change to
 * {@link #nativePathChanged} as flags and the interface's name. Needs {@code
 * android.permission.ACCESS_NETWORK_STATE}; without it {@link #start} returns null.
 */
public final class ConnectivityBridge extends ConnectivityManager.NetworkCallback {
    static final int SATISFIED = 1, WIFI = 1 << 1, CELLULAR = 1 << 2, ETHERNET = 1 << 3, OTHER = 1 << 4,
            EXPENSIVE = 1 << 5, CONSTRAINED = 1 << 6, IPV4 = 1 << 7, IPV6 = 1 << 8, DNS = 1 << 9;

    static native void nativePathChanged(int flags, String interfaceName);

    private final Context context;
    private final ConnectivityManager manager;
    private Network network;
    private NetworkCapabilities capabilities;
    private LinkProperties link;
    private final BroadcastReceiver dataSaver = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent intent) { publish(); }
    };

    private ConnectivityBridge(Context context, ConnectivityManager manager) {
        this.context = context;
        this.manager = manager;
    }

    /** Starts watching the default network; null when the system won't let the app (no permission). */
    public static ConnectivityBridge start(Context context) {
        Context app = context.getApplicationContext() != null ? context.getApplicationContext() : context;
        ConnectivityManager manager = app.getSystemService(ConnectivityManager.class);
        if (manager == null) return null;
        ConnectivityBridge bridge = new ConnectivityBridge(app, manager);
        Handler main = new Handler(Looper.getMainLooper());
        try {
            manager.registerDefaultNetworkCallback(bridge, main);
        } catch (SecurityException e) {
            return null;
        }
        IntentFilter filter = new IntentFilter(ConnectivityManager.ACTION_RESTRICT_BACKGROUND_CHANGED);
        if (Build.VERSION.SDK_INT >= 33) {
            app.registerReceiver(bridge.dataSaver, filter, null, main, Context.RECEIVER_NOT_EXPORTED);
        } else {
            app.registerReceiver(bridge.dataSaver, filter, null, main);
        }
        return bridge;
    }

    /** Stops watching. */
    public void stop() {
        try {
            manager.unregisterNetworkCallback(this);
        } catch (IllegalArgumentException e) {
            // Not registered.
        }
        try {
            context.unregisterReceiver(dataSaver);
        } catch (IllegalArgumentException e) {
            // Not registered.
        }
    }

    /** The default network now, as flags; -1 when the system won't say. */
    public static int snapshot(Context context) {
        ConnectivityManager manager = context.getSystemService(ConnectivityManager.class);
        if (manager == null) return -1;
        try {
            Network active = manager.getActiveNetwork();
            if (active == null) return constrained(manager);
            return flags(manager, manager.getNetworkCapabilities(active), manager.getLinkProperties(active));
        } catch (SecurityException e) {
            return -1;
        }
    }

    /** The default network's interface name now, or null. */
    public static String interfaceName(Context context) {
        ConnectivityManager manager = context.getSystemService(ConnectivityManager.class);
        if (manager == null) return null;
        try {
            Network active = manager.getActiveNetwork();
            LinkProperties link = active == null ? null : manager.getLinkProperties(active);
            return link == null ? null : link.getInterfaceName();
        } catch (SecurityException e) {
            return null;
        }
    }

    /**
     * A new default network. Its capabilities and link come in their own callbacks right after (API 26+), so
     * they're read here: publishing with the previous network's (or none) would report a wrong path in between.
     */
    @Override public void onAvailable(Network n) {
        network = n;
        try {
            capabilities = manager.getNetworkCapabilities(n);
            link = manager.getLinkProperties(n);
        } catch (SecurityException e) {
            capabilities = null;
            link = null;
        }
        // The system hasn't described the network yet: its callbacks will.
        if (capabilities == null) return;
        publish();
    }

    @Override public void onCapabilitiesChanged(Network n, NetworkCapabilities c) {
        network = n;
        capabilities = c;
        publish();
    }

    @Override public void onLinkPropertiesChanged(Network n, LinkProperties l) {
        network = n;
        link = l;
        publish();
    }

    @Override public void onLost(Network n) {
        if (n.equals(network)) {
            network = null;
            capabilities = null;
            link = null;
        }
        publish();
    }

    private void publish() {
        int value = network == null ? constrained(manager) : flags(manager, capabilities, link);
        nativePathChanged(value, link == null ? null : link.getInterfaceName());
    }

    private static int constrained(ConnectivityManager manager) {
        return manager.getRestrictBackgroundStatus() == ConnectivityManager.RESTRICT_BACKGROUND_STATUS_ENABLED
                ? CONSTRAINED : 0;
    }

    static int flags(ConnectivityManager manager, NetworkCapabilities c, LinkProperties l) {
        int value = constrained(manager);
        if (c == null) return value;
        boolean internet = c.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                && !c.hasCapability(NetworkCapabilities.NET_CAPABILITY_CAPTIVE_PORTAL);
        if (internet) value |= SATISFIED;
        if (c.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) || c.hasTransport(NetworkCapabilities.TRANSPORT_WIFI_AWARE)) {
            value |= WIFI;
        }
        if (c.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) value |= CELLULAR;
        if (c.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)) value |= ETHERNET;
        if (c.hasTransport(NetworkCapabilities.TRANSPORT_VPN) || c.hasTransport(NetworkCapabilities.TRANSPORT_BLUETOOTH)
                || c.hasTransport(NetworkCapabilities.TRANSPORT_USB)) {
            value |= OTHER;
        }
        boolean unmetered = c.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
                || c.hasCapability(NetworkCapabilities.NET_CAPABILITY_TEMPORARILY_NOT_METERED);
        if (!unmetered) value |= EXPENSIVE;
        if (l != null) {
            for (LinkAddress address : l.getLinkAddresses()) {
                InetAddress a = address.getAddress();
                if (a.isLinkLocalAddress() || a.isLoopbackAddress()) continue;
                if (a instanceof Inet4Address) value |= IPV4;
                if (a instanceof Inet6Address) value |= IPV6;
            }
            if (!l.getDnsServers().isEmpty()) value |= DNS;
        }
        return value;
    }
}
