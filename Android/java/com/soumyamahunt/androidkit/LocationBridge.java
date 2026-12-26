package com.soumyamahunt.androidkit;

import android.Manifest;
import android.app.Activity;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.location.Address;
import android.location.Geocoder;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * CoreLocation's Android side (AndroidJNIServices' Location.swift calls the static methods): the location runtime
 * permissions, location updates and single fixes from {@link LocationManager}'s providers, {@link Geocoder}, and
 * region monitoring with {@link LocationManager#addProximityAlert}.
 *
 * <p>Everything reports through {@link #nativeEvent} on the main thread: the request's token, what happened (one of
 * the constants below) and a JSON payload. The app's manifest must declare {@code ACCESS_FINE_LOCATION} and
 * {@code ACCESS_COARSE_LOCATION} (and {@code ACCESS_BACKGROUND_LOCATION} for background use).
 */
public final class LocationBridge {
    static final int LOCATION = 0, ERROR = 1, PERMISSION = 2, GEOCODED = 3, GEOCODE_FAILED = 4, REGION = 5, CURRENT = 6;
    /** Bits of {@link #permissionState}. */
    static final int FINE = 1, COARSE = 2, BACKGROUND = 4, REFUSED = 8, ENABLED = 16;
    private static final String REFUSED_KEY = "refused";

    private static final String PREFERENCES = "com.soumyamahunt.androidkit.location";
    private static final String TAG = "com.soumyamahunt.androidkit.location.permissions";
    private static final String REGION_SCHEME = "androidkit-region";
    private static final int MAX_RESULTS = 5;
    /** A fix this old or newer is reported as soon as updates start. */
    private static final long RECENT_MS = 2 * 60 * 1000;

    static native void nativeEvent(long token, int kind, String payload);

    private static final Handler main = new Handler(Looper.getMainLooper());
    private static final ExecutorService worker = Executors.newSingleThreadExecutor();
    private static final Map<Long, Updates> updates = new HashMap<>();
    private static final Map<Integer, Long> permissionRequests = new HashMap<>();
    private static int nextCode = 0x4C00;
    private static BroadcastReceiver regionReceiver;
    private static long regionToken;

    private LocationBridge() {}

    static void post(long token, int kind, String payload) {
        main.post(() -> nativeEvent(token, kind, payload));
    }

    // MARK: Permissions

    private static boolean granted(Context context, String permission) {
        return context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED;
    }

    private static SharedPreferences preferences(Context context) {
        return context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE);
    }

    /**
     * The permissions granted, whether the user's last answer to the dialog was a refusal ({@link #REFUSED}), and
     * whether location is on for the device. A grant seen here clears the refusal: a one-time grant that expired, or
     * one the user turned back to "Ask every time" in Settings, may be asked for again.
     */
    public static int permissionState(Context context) {
        int state = 0;
        if (granted(context, Manifest.permission.ACCESS_FINE_LOCATION)) state |= FINE;
        if (granted(context, Manifest.permission.ACCESS_COARSE_LOCATION)) state |= COARSE;
        if (granted(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION)) state |= BACKGROUND;
        SharedPreferences preferences = preferences(context);
        if ((state & (FINE | COARSE)) != 0) {
            if (preferences.getBoolean(REFUSED_KEY, false)) preferences.edit().remove(REFUSED_KEY).apply();
        } else if (preferences.getBoolean(REFUSED_KEY, false)) {
            state |= REFUSED;
        }
        LocationManager manager = context.getSystemService(LocationManager.class);
        if (manager != null && manager.isLocationEnabled()) state |= ENABLED;
        return state;
    }

    /** The headless fragment that asks for the permissions. */
    @SuppressWarnings("deprecation")
    public static final class PermissionFragment extends android.app.Fragment {
        public PermissionFragment() {}

        @Override
        public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
            // Recorded even when the request came from an earlier process.
            Activity activity = getActivity();
            if (activity != null) recordAnswer(activity, permissions, grantResults);
            Long token = permissionRequests.remove(requestCode);
            if (token != null) post(token, PERMISSION, "");
        }

        @Override
        public void onDestroy() {
            super.onDestroy();
            // Finishing (not being recreated): no result will come, so answer the requests still waiting.
            Activity activity = getActivity();
            if (activity == null || activity.isFinishing()) {
                for (Long token : permissionRequests.values()) post(token, PERMISSION, "");
                permissionRequests.clear();
            }
        }
    }

    /**
     * Remembers a refusal of foreground location: the user saw the dialog and allowed neither fine nor coarse
     * location. An empty result (the dialog was dismissed by the system) and background requests change nothing.
     */
    static void recordAnswer(Context context, String[] permissions, int[] grantResults) {
        boolean asked = false, allowed = false;
        for (int i = 0; i < permissions.length && i < grantResults.length; i++) {
            String permission = permissions[i];
            if (!Manifest.permission.ACCESS_FINE_LOCATION.equals(permission)
                && !Manifest.permission.ACCESS_COARSE_LOCATION.equals(permission)) continue;
            asked = true;
            if (grantResults[i] == PackageManager.PERMISSION_GRANTED) allowed = true;
        }
        if (!asked) return;
        SharedPreferences.Editor editor = preferences(context).edit();
        if (allowed) editor.remove(REFUSED_KEY); else editor.putBoolean(REFUSED_KEY, true);
        editor.apply();
    }

    /**
     * Asks for fine and coarse location, or for background location once one of those is granted. The result is a
     * {@link #PERMISSION} event; false when the dialog couldn't be shown.
     */
    @SuppressWarnings("deprecation")
    public static boolean requestPermission(Activity activity, long token, boolean background) {
        boolean foreground = granted(activity, Manifest.permission.ACCESS_FINE_LOCATION)
            || granted(activity, Manifest.permission.ACCESS_COARSE_LOCATION);
        String[] wanted;
        if (background && foreground) {
            wanted = new String[] { Manifest.permission.ACCESS_BACKGROUND_LOCATION };
        } else {
            wanted = new String[] { Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION };
        }
        int code = nextCode++;
        if (nextCode > 0x4CFF) nextCode = 0x4C00;
        permissionRequests.put(code, token);
        try {
            android.app.FragmentManager manager = activity.getFragmentManager();
            android.app.Fragment existing = manager.findFragmentByTag(TAG);
            PermissionFragment fragment;
            if (existing instanceof PermissionFragment) {
                fragment = (PermissionFragment) existing;
            } else {
                fragment = new PermissionFragment();
                manager.beginTransaction().add(fragment, TAG).commitNow();
            }
            fragment.requestPermissions(wanted, code);
            return true;
        } catch (IllegalStateException e) {
            permissionRequests.remove(code);
            return false;
        }
    }

    // MARK: Location

    /** The providers for a quality (0 high, 1 balanced, 2 low) the app has permission for, best first. */
    private static List<String> providers(Context context, LocationManager manager, int quality) {
        List<String> names = new ArrayList<>();
        boolean fine = granted(context, Manifest.permission.ACCESS_FINE_LOCATION);
        List<String> all = manager.getAllProviders();
        if (quality == 0 && fine && all.contains(LocationManager.GPS_PROVIDER)) names.add(LocationManager.GPS_PROVIDER);
        if (all.contains(LocationManager.NETWORK_PROVIDER)) names.add(LocationManager.NETWORK_PROVIDER);
        if (quality == 1 && fine && all.contains(LocationManager.GPS_PROVIDER)) names.add(LocationManager.GPS_PROVIDER);
        if (names.isEmpty() && all.contains(LocationManager.PASSIVE_PROVIDER)) names.add(LocationManager.PASSIVE_PROVIDER);
        return names;
    }

    private static boolean anyEnabled(LocationManager manager, List<String> providers) {
        for (String provider : providers) if (manager.isProviderEnabled(provider)) return true;
        return false;
    }

    @SuppressWarnings("deprecation")
    static String json(Location location) {
        JSONObject o = new JSONObject();
        try {
            o.put("lat", location.getLatitude());
            o.put("lon", location.getLongitude());
            o.put("time", location.getTime());
            o.put("provider", location.getProvider());
            o.put("mock", Build.VERSION.SDK_INT >= 31 ? location.isMock() : location.isFromMockProvider());
            if (location.hasAccuracy()) o.put("acc", location.getAccuracy());
            if (location.hasAltitude()) o.put("alt", location.getAltitude());
            if (location.hasVerticalAccuracy()) o.put("vacc", location.getVerticalAccuracyMeters());
            if (location.hasSpeed()) o.put("speed", location.getSpeed());
            if (location.hasSpeedAccuracy()) o.put("sacc", location.getSpeedAccuracyMetersPerSecond());
            if (location.hasBearing()) o.put("course", location.getBearing());
            if (location.hasBearingAccuracy()) o.put("cacc", location.getBearingAccuracyDegrees());
        } catch (JSONException e) {
            return "{}";
        }
        return o.toString();
    }

    /** One request's listener, shared by its providers; it passes on a fix unless a better, newer one came before. */
    static final class Updates implements LocationListener {
        final long token;
        final LocationManager manager;
        final List<String> providers;
        Location last;

        Updates(long token, LocationManager manager, List<String> providers) {
            this.token = token;
            this.manager = manager;
            this.providers = providers;
        }

        boolean better(Location fix) {
            if (last == null) return true;
            long newer = fix.getTime() - last.getTime();
            if (newer > 10_000) return true;
            if (newer < 0) return false;
            return !last.hasAccuracy() || (fix.hasAccuracy() && fix.getAccuracy() <= last.getAccuracy())
                || fix.getProvider() != null && fix.getProvider().equals(last.getProvider());
        }

        @Override
        public void onLocationChanged(Location fix) {
            if (!better(fix)) return;
            last = fix;
            nativeEvent(token, LOCATION, json(fix));
        }

        @Override
        public void onProviderDisabled(String provider) {
            if (!anyEnabled(manager, providers)) nativeEvent(token, ERROR, "unavailable");
        }

        @Override
        public void onProviderEnabled(String provider) {}
    }

    /**
     * Starts updates for a quality, at least {@code minDistance} meters apart. A recent last-known fix is reported
     * at once. False when the app has no location permission.
     */
    public static boolean startUpdates(Context context, long token, int quality, float minDistance) {
        LocationManager manager = context.getSystemService(LocationManager.class);
        if (manager == null) return false;
        List<String> providers = providers(context, manager, quality);
        Updates listener = new Updates(token, manager, providers);
        long interval = quality == 0 ? 1000 : quality == 1 ? 5000 : 30_000;
        boolean started = false;
        Location recent = null;
        for (String provider : providers) {
            try {
                manager.requestLocationUpdates(provider, interval, minDistance, listener, Looper.getMainLooper());
                started = true;
                Location known = manager.getLastKnownLocation(provider);
                if (known != null && System.currentTimeMillis() - known.getTime() < RECENT_MS
                    && (recent == null || known.getTime() > recent.getTime())) recent = known;
            } catch (SecurityException | IllegalArgumentException e) {
                // Not allowed or not on this device: the other providers may still work.
            }
        }
        if (!started) return false;
        updates.put(token, listener);
        Location first = recent;
        main.post(() -> {
            if (updates.get(token) != listener) return;
            if (first != null) listener.onLocationChanged(first);
            else if (!anyEnabled(manager, providers)) nativeEvent(token, ERROR, "unavailable");
        });
        return true;
    }

    public static void stopUpdates(long token) {
        Updates listener = updates.remove(token);
        if (listener != null) listener.manager.removeUpdates(listener);
    }

    /** One current fix, as a {@link #CURRENT} event whose payload is empty when there's none. False without permission. */
    public static boolean requestLocation(Context context, long token, int quality) {
        LocationManager manager = context.getSystemService(LocationManager.class);
        if (manager == null) return false;
        String chosen = null;
        for (String provider : providers(context, manager, quality)) {
            if (manager.isProviderEnabled(provider)) { chosen = provider; break; }
        }
        if (chosen == null) {
            post(token, CURRENT, "");
            return true;
        }
        try {
            manager.getCurrentLocation(chosen, null, context.getMainExecutor(),
                fix -> nativeEvent(token, CURRENT, fix == null ? "" : json(fix)));
            return true;
        } catch (SecurityException | IllegalArgumentException e) {
            return false;
        }
    }

    // MARK: Geocoder

    public static boolean geocoderPresent() {
        return Geocoder.isPresent();
    }

    private static Locale locale(String identifier) {
        if (identifier == null || identifier.isEmpty()) return Locale.getDefault();
        return Locale.forLanguageTag(identifier.replace('_', '-'));
    }

    static String json(List<Address> addresses) {
        JSONArray array = new JSONArray();
        if (addresses == null) return array.toString();
        try {
            for (Address a : addresses) {
                JSONObject o = new JSONObject();
                if (a.hasLatitude() && a.hasLongitude()) {
                    o.put("lat", a.getLatitude());
                    o.put("lon", a.getLongitude());
                }
                o.putOpt("feature", a.getFeatureName());
                o.putOpt("premises", a.getPremises());
                o.putOpt("thoroughfare", a.getThoroughfare());
                o.putOpt("subThoroughfare", a.getSubThoroughfare());
                o.putOpt("locality", a.getLocality());
                o.putOpt("subLocality", a.getSubLocality());
                o.putOpt("adminArea", a.getAdminArea());
                o.putOpt("subAdminArea", a.getSubAdminArea());
                o.putOpt("postalCode", a.getPostalCode());
                o.putOpt("countryCode", a.getCountryCode());
                o.putOpt("countryName", a.getCountryName());
                JSONArray lines = new JSONArray();
                for (int i = 0; i <= a.getMaxAddressLineIndex(); i++) lines.put(a.getAddressLine(i));
                o.put("lines", lines);
                array.put(o);
            }
        } catch (JSONException e) {
            return "[]";
        }
        return array.toString();
    }

    /** Runs a lookup off the main thread; the result is a {@link #GEOCODED} or {@link #GEOCODE_FAILED} event. */
    private interface Lookup { List<Address> run(Geocoder geocoder) throws IOException; }

    private static void lookup(Context context, long token, String locale, Lookup lookup) {
        Context app = context.getApplicationContext();
        worker.execute(() -> {
            try {
                List<Address> found = lookup.run(new Geocoder(app, locale(locale)));
                post(token, GEOCODED, json(found));
            } catch (IOException e) {
                post(token, GEOCODE_FAILED, "network");
            } catch (IllegalArgumentException e) {
                post(token, GEOCODE_FAILED, "noResult");
            }
        });
    }

    @SuppressWarnings("deprecation")
    public static void reverseGeocode(Context context, long token, double latitude, double longitude, String locale) {
        lookup(context, token, locale, geocoder -> geocoder.getFromLocation(latitude, longitude, MAX_RESULTS));
    }

    @SuppressWarnings("deprecation")
    public static void geocode(Context context, long token, String address, String locale, boolean bounded,
                               double south, double west, double north, double east) {
        lookup(context, token, locale, geocoder -> bounded
            ? geocoder.getFromLocationName(address, MAX_RESULTS, south, west, north, east)
            : geocoder.getFromLocationName(address, MAX_RESULTS));
    }

    // MARK: Regions

    private static PendingIntent regionIntent(Context context, String identifier, boolean create) {
        Intent intent = new Intent(context.getPackageName() + ".androidkit.REGION",
            Uri.fromParts(REGION_SCHEME, identifier, null));
        intent.setPackage(context.getPackageName());
        int flags = create ? PendingIntent.FLAG_UPDATE_CURRENT : PendingIntent.FLAG_NO_CREATE;
        // The system adds whether the device entered or left, so the intent must stay mutable.
        if (Build.VERSION.SDK_INT >= 31) flags |= PendingIntent.FLAG_MUTABLE;
        return PendingIntent.getBroadcast(context, 0, intent, flags);
    }

    /**
     * Watches a circle until {@link #removeRegion}; crossings are {@link #REGION} events for {@code token}, with the
     * identifier and whether the device entered. The system keeps the alert after the app's process ends (until
     * {@link #removeRegion}, a reboot or an uninstall), but its crossings reach only a running process. False without
     * fine location.
     */
    public static boolean addRegion(Context context, long token, String identifier, double latitude, double longitude,
                                    float radius) {
        LocationManager manager = context.getSystemService(LocationManager.class);
        if (manager == null) return false;
        Context app = context.getApplicationContext();
        regionToken = token;
        if (regionReceiver == null) {
            regionReceiver = new BroadcastReceiver() {
                @Override
                public void onReceive(Context c, Intent intent) {
                    Uri data = intent.getData();
                    if (data == null) return;
                    JSONObject o = new JSONObject();
                    try {
                        o.put("id", data.getSchemeSpecificPart());
                        o.put("entering", intent.getBooleanExtra(LocationManager.KEY_PROXIMITY_ENTERING, false));
                    } catch (JSONException e) {
                        return;
                    }
                    nativeEvent(regionToken, REGION, o.toString());
                }
            };
            IntentFilter filter = new IntentFilter(app.getPackageName() + ".androidkit.REGION");
            filter.addDataScheme(REGION_SCHEME);
            if (Build.VERSION.SDK_INT >= 33) app.registerReceiver(regionReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
            else app.registerReceiver(regionReceiver, filter);
        }
        try {
            manager.addProximityAlert(latitude, longitude, radius, -1, regionIntent(app, identifier, true));
            return true;
        } catch (SecurityException | IllegalArgumentException e) {
            return false;
        }
    }

    public static void removeRegion(Context context, String identifier) {
        LocationManager manager = context.getSystemService(LocationManager.class);
        Context app = context.getApplicationContext();
        PendingIntent intent = regionIntent(app, identifier, false);
        if (intent == null) return;
        if (manager != null) {
            try {
                manager.removeProximityAlert(intent);
            } catch (SecurityException e) {
                // Lost the permission: the system has dropped the alert.
            }
        }
        intent.cancel();
    }
}
