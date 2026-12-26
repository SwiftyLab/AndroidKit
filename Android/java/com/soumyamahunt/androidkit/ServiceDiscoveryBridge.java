package com.soumyamahunt.androidkit;

import android.content.Context;
import android.net.nsd.NsdManager;
import android.net.nsd.NsdServiceInfo;
import android.os.Build;
import android.provider.Settings;
import android.util.Base64;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.util.ArrayDeque;
import java.util.List;
import java.util.Map;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * DNS-SD for the Network module's NWBrowser, NWListener.service and service endpoints (AndroidJNIServices'
 * ServiceDiscovery.swift calls the static methods): browsing, resolving and advertising with {@link NsdManager}.
 *
 * <p>Everything reports through {@link #nativeEvent}, on NsdManager's thread: the request's token, what happened
 * (one of the constants below) and a JSON payload. Resolves run one at a time, as NsdManager allows only one
 * before Android 14. The app needs {@code android.permission.INTERNET}.
 */
public final class ServiceDiscoveryBridge {
    static final int STARTED = 0, FOUND = 1, LOST = 2, BROWSE_FAILED = 3, RESOLVED = 4, RESOLVE_FAILED = 5,
            REGISTERED = 6, REGISTER_FAILED = 7, UNREGISTERED = 8;

    static native void nativeEvent(long token, int kind, String payload);

    private ServiceDiscoveryBridge() {}

    private static NsdManager manager(Context context) {
        return context.getApplicationContext().getSystemService(NsdManager.class);
    }

    /** A type without the dots NsdManager may put around it ({@code ._http._tcp.} is {@code _http._tcp}). */
    static String trimmed(String type) {
        if (type == null) return "";
        int start = 0, end = type.length();
        while (start < end && type.charAt(start) == '.') start++;
        while (end > start && type.charAt(end - 1) == '.') end--;
        return type.substring(start, end);
    }

    private static String service(NsdServiceInfo info) {
        try {
            return new JSONObject()
                    .put("name", info.getServiceName())
                    .put("type", trimmed(info.getServiceType()))
                    .put("domain", "local.")
                    .toString();
        } catch (JSONException e) {
            return "{}";
        }
    }

    private static String failure(int code) {
        try {
            return new JSONObject().put("code", code).toString();
        } catch (JSONException e) {
            return "{}";
        }
    }

    // MARK: Browsing

    /** Starts browsing for {@code type}; the listener to pass to {@link #stopBrowse}, or null when it can't start. */
    public static Object browse(Context context, long token, String type) {
        NsdManager manager = manager(context);
        if (manager == null) return null;
        NsdManager.DiscoveryListener listener = new NsdManager.DiscoveryListener() {
            @Override public void onDiscoveryStarted(String serviceType) { nativeEvent(token, STARTED, "{}"); }
            @Override public void onDiscoveryStopped(String serviceType) {}
            @Override public void onStartDiscoveryFailed(String serviceType, int errorCode) {
                nativeEvent(token, BROWSE_FAILED, failure(errorCode));
            }
            @Override public void onStopDiscoveryFailed(String serviceType, int errorCode) {}
            @Override public void onServiceFound(NsdServiceInfo info) { nativeEvent(token, FOUND, service(info)); }
            @Override public void onServiceLost(NsdServiceInfo info) { nativeEvent(token, LOST, service(info)); }
        };
        try {
            manager.discoverServices(type, NsdManager.PROTOCOL_DNS_SD, listener);
        } catch (RuntimeException e) {
            return null;
        }
        return listener;
    }

    public static void stopBrowse(Context context, Object listener) {
        NsdManager manager = manager(context);
        if (manager == null || !(listener instanceof NsdManager.DiscoveryListener)) return;
        try {
            manager.stopServiceDiscovery((NsdManager.DiscoveryListener) listener);
        } catch (RuntimeException e) {
            // Not running.
        }
    }

    // MARK: Resolving

    private static final class Pending {
        final long token;
        final NsdServiceInfo info;
        Pending(long token, NsdServiceInfo info) {
            this.token = token;
            this.info = info;
        }
    }

    private static final ArrayDeque<Pending> queue = new ArrayDeque<>();
    private static boolean resolving;

    /** Looks up a service's address, port and TXT record; reports {@link #RESOLVED} or {@link #RESOLVE_FAILED}. */
    public static void resolve(Context context, long token, String name, String type) {
        NsdServiceInfo info = new NsdServiceInfo();
        info.setServiceName(name);
        info.setServiceType(type);
        synchronized (queue) {
            queue.add(new Pending(token, info));
        }
        next(context.getApplicationContext());
    }

    private static void next(Context context) {
        Pending pending;
        synchronized (queue) {
            if (resolving || queue.isEmpty()) return;
            pending = queue.poll();
            resolving = true;
        }
        NsdManager manager = manager(context);
        if (manager == null) {
            finish(context, pending.token, RESOLVE_FAILED, failure(0));
            return;
        }
        try {
            startResolve(manager, pending.info, new NsdManager.ResolveListener() {
                @Override public void onResolveFailed(NsdServiceInfo info, int errorCode) {
                    finish(context, pending.token, RESOLVE_FAILED, failure(errorCode));
                }
                @Override public void onServiceResolved(NsdServiceInfo info) {
                    finish(context, pending.token, RESOLVED, resolved(info));
                }
            });
        } catch (RuntimeException e) {
            finish(context, pending.token, RESOLVE_FAILED, failure(0));
        }
    }

    @SuppressWarnings("deprecation")
    private static void startResolve(NsdManager manager, NsdServiceInfo info, NsdManager.ResolveListener listener) {
        manager.resolveService(info, listener);
    }

    private static void finish(Context context, long token, int kind, String payload) {
        synchronized (queue) {
            resolving = false;
        }
        nativeEvent(token, kind, payload);
        next(context);
    }

    @SuppressWarnings("deprecation")
    private static InetAddress host(NsdServiceInfo info) {
        if (Build.VERSION.SDK_INT >= 34) {
            List<InetAddress> addresses = info.getHostAddresses();
            for (InetAddress address : addresses) {
                if (address instanceof Inet4Address) return address;
            }
            if (!addresses.isEmpty()) return addresses.get(0);
        }
        return info.getHost();
    }

    private static String resolved(NsdServiceInfo info) {
        try {
            JSONObject attributes = new JSONObject();
            for (Map.Entry<String, byte[]> entry : info.getAttributes().entrySet()) {
                byte[] value = entry.getValue();
                attributes.put(entry.getKey(), value == null ? JSONObject.NULL : Base64.encodeToString(value, Base64.NO_WRAP));
            }
            InetAddress address = host(info);
            return new JSONObject()
                    .put("host", address == null ? "" : address.getHostAddress())
                    .put("port", info.getPort())
                    .put("attributes", attributes)
                    .toString();
        } catch (JSONException e) {
            return "{}";
        }
    }

    // MARK: Advertising

    /** The name Android shows for the device: the one the user gave it, else the model. */
    static String deviceName(Context context) {
        String name = Settings.Global.getString(context.getContentResolver(), "device_name");
        return name == null || name.isEmpty() ? Build.MODEL : name;
    }

    /**
     * Advertises a service on {@code port}, with the TXT record's keys and values (a null value is a key alone);
     * the listener to pass to {@link #unregister}, or null when it can't start.
     */
    public static Object register(Context context, long token, String name, String type, int port, String[] keys,
                                  String[] values) {
        NsdManager manager = manager(context);
        if (manager == null) return null;
        NsdServiceInfo info = new NsdServiceInfo();
        info.setServiceName(name == null || name.isEmpty() ? deviceName(context) : name);
        info.setServiceType(type);
        info.setPort(port);
        try {
            for (int i = 0; i < keys.length; i++) info.setAttribute(keys[i], values[i]);
        } catch (IllegalArgumentException e) {
            return null;
        }
        NsdManager.RegistrationListener listener = new NsdManager.RegistrationListener() {
            @Override public void onServiceRegistered(NsdServiceInfo registered) {
                nativeEvent(token, REGISTERED, service(withType(registered, type)));
            }
            @Override public void onRegistrationFailed(NsdServiceInfo failed, int errorCode) {
                nativeEvent(token, REGISTER_FAILED, failure(errorCode));
            }
            @Override public void onServiceUnregistered(NsdServiceInfo unregistered) {
                nativeEvent(token, UNREGISTERED, service(withType(unregistered, type)));
            }
            @Override public void onUnregistrationFailed(NsdServiceInfo failed, int errorCode) {}
        };
        try {
            manager.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener);
        } catch (RuntimeException e) {
            return null;
        }
        return listener;
    }

    /** The info with the type it was registered as, which the callbacks don't always carry. */
    private static NsdServiceInfo withType(NsdServiceInfo info, String type) {
        if (info.getServiceType() == null || info.getServiceType().isEmpty()) info.setServiceType(type);
        return info;
    }

    public static void unregister(Context context, Object listener) {
        NsdManager manager = manager(context);
        if (manager == null || !(listener instanceof NsdManager.RegistrationListener)) return;
        try {
            manager.unregisterService((NsdManager.RegistrationListener) listener);
        } catch (RuntimeException e) {
            // Not registered.
        }
    }
}
