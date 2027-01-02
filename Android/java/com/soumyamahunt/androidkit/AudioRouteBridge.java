package com.soumyamahunt.androidkit;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioDeviceCallback;
import android.media.AudioDeviceInfo;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.Spatializer;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * AVAudioSession's routes on Android (AndroidJNIServices' AudioRoutes.swift calls the static methods): the
 * connected devices, the ones in use, the speaker override and communication mode, over {@link AudioManager}.
 *
 * <p>Devices are JSON arrays of objects with the device's {@code id}, {@code type} (an {@code AudioDeviceInfo.TYPE_*}),
 * {@code name}, {@code out} (whether it's an output), {@code channels} (the most it has; 0 when unknown) and
 * {@code spatial} (for an output, whether media played now is spatialized). Connections and disconnections go to
 * {@link #nativeDevicesChanged}, on the main thread. The speaker override and communication mode need
 * {@code android.permission.MODIFY_AUDIO_SETTINGS}.
 */
public final class AudioRouteBridge {
    static native void nativeDevicesChanged(boolean added);

    private static AudioDeviceCallback callback;
    private static boolean ready;

    private AudioRouteBridge() {}

    private static AudioManager manager(Context context) {
        return context.getSystemService(AudioManager.class);
    }

    /** Starts reporting connections and disconnections; once per process. */
    public static void observe(Context context) {
        AudioManager manager = manager(context);
        if (manager == null || callback != null) return;
        Handler main = new Handler(Looper.getMainLooper());
        callback = new AudioDeviceCallback() {
            @Override
            public void onAudioDevicesAdded(AudioDeviceInfo[] added) {
                if (ready) nativeDevicesChanged(true);
            }

            @Override
            public void onAudioDevicesRemoved(AudioDeviceInfo[] removed) {
                if (ready) nativeDevicesChanged(false);
            }
        };
        manager.registerAudioDeviceCallback(callback, main);
        // Registering reports the devices already connected, which aren't changes: they come before this.
        main.post(() -> ready = true);
    }

    private static JSONObject json(AudioManager manager, AudioDeviceInfo device) throws JSONException {
        JSONObject o = new JSONObject();
        o.put("id", device.getId());
        o.put("type", device.getType());
        CharSequence name = device.getProductName();
        o.put("name", name == null ? "" : name.toString());
        o.put("out", device.isSink());
        // The most channels it supports, from its channel counts or masks (both may be empty: then 0, unknown).
        int channels = 0;
        for (int count : device.getChannelCounts()) channels = Math.max(channels, count);
        for (int mask : device.getChannelMasks()) channels = Math.max(channels, Integer.bitCount(mask));
        o.put("channels", channels);
        o.put("spatial", device.isSink() && spatialized(manager));
        return o;
    }

    /**
     * Whether media played now is spatialized (Android 12L and later): the spatializer is on, available on the
     * current route, and would spatialize multichannel media. Android doesn't say this for a device that isn't in use.
     */
    private static boolean spatialized(AudioManager manager) {
        if (Build.VERSION.SDK_INT < 32) return false;
        Spatializer spatializer = manager.getSpatializer();
        if (!spatializer.isEnabled() || !spatializer.isAvailable()) return false;
        AudioAttributes media = new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build();
        AudioFormat format = new AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setChannelMask(AudioFormat.CHANNEL_OUT_5POINT1).build();
        return spatializer.canBeSpatialized(media, format);
    }

    private static String json(AudioManager manager, List<AudioDeviceInfo> devices) {
        JSONArray array = new JSONArray();
        try {
            for (AudioDeviceInfo device : devices) {
                if (device != null) array.put(json(manager, device));
            }
        } catch (JSONException e) {
            return "[]";
        }
        return array.toString();
    }

    /** The connected inputs ({@code outputs} false) or outputs. */
    public static String devices(Context context, boolean outputs) {
        AudioManager manager = manager(context);
        if (manager == null) return "[]";
        AudioDeviceInfo[] devices = manager.getDevices(outputs ? AudioManager.GET_DEVICES_OUTPUTS : AudioManager.GET_DEVICES_INPUTS);
        return json(manager, java.util.Arrays.asList(devices));
    }

    private static boolean inCall(AudioManager manager) {
        int mode = manager.getMode();
        return mode == AudioManager.MODE_IN_COMMUNICATION || mode == AudioManager.MODE_IN_CALL;
    }

    /**
     * The outputs in use: in a call the communication device (Android 12 and later), else the ones media plays to
     * (Android 13 and later); before those, the connected device Android prefers.
     */
    @SuppressWarnings("deprecation")
    public static String currentOutputs(Context context) {
        AudioManager manager = manager(context);
        if (manager == null) return "[]";
        if (Build.VERSION.SDK_INT >= 31 && inCall(manager)) {
            AudioDeviceInfo device = manager.getCommunicationDevice();
            if (device != null) return json(manager, java.util.Collections.singletonList(device));
        }
        if (Build.VERSION.SDK_INT >= 33) {
            AudioAttributes media = new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build();
            List<AudioDeviceInfo> devices = manager.getAudioDevicesForAttributes(media);
            if (!devices.isEmpty()) return json(manager, devices);
        }
        AudioDeviceInfo[] outputs = manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS);
        int[] preferred = inCall(manager) && manager.isSpeakerphoneOn()
            ? new int[] {AudioDeviceInfo.TYPE_BUILTIN_SPEAKER}
            : new int[] {
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_USB_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                inCall(manager) ? AudioDeviceInfo.TYPE_BUILTIN_EARPIECE : AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
                AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
            };
        return json(manager, java.util.Collections.singletonList(first(outputs, preferred)));
    }

    /**
     * The input in use: in a call, the one that goes with the communication device (Android 12 and later: the
     * receiver and the speaker record from the built-in microphone, a headset from its own); else a headset's
     * microphone when one is connected, else the built-in one.
     */
    public static String currentInputs(Context context) {
        AudioManager manager = manager(context);
        if (manager == null) return "[]";
        AudioDeviceInfo[] inputs = manager.getDevices(AudioManager.GET_DEVICES_INPUTS);
        if (Build.VERSION.SDK_INT >= 31 && inCall(manager)) {
            AudioDeviceInfo output = manager.getCommunicationDevice();
            int type = output == null ? -1 : output.getType();
            int[] matching = null;
            if (type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO) matching = new int[] {AudioDeviceInfo.TYPE_BLUETOOTH_SCO};
            else if (type == AudioDeviceInfo.TYPE_BLE_HEADSET) matching = new int[] {AudioDeviceInfo.TYPE_BLE_HEADSET};
            else if (type == AudioDeviceInfo.TYPE_USB_HEADSET) matching = new int[] {AudioDeviceInfo.TYPE_USB_HEADSET};
            else if (type == AudioDeviceInfo.TYPE_WIRED_HEADSET) matching = new int[] {AudioDeviceInfo.TYPE_WIRED_HEADSET};
            else if (type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE || type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                     || type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES) {
                matching = new int[] {AudioDeviceInfo.TYPE_BUILTIN_MIC};
            }
            if (matching != null) {
                AudioDeviceInfo device = first(inputs, matching);
                if (device != null) return json(manager, java.util.Collections.singletonList(device));
            }
        }
        int[] preferred = inCall(manager)
            ? new int[] {AudioDeviceInfo.TYPE_BLUETOOTH_SCO, AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_USB_HEADSET,
                         AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_BUILTIN_MIC}
            : new int[] {AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_BUILTIN_MIC};
        AudioDeviceInfo device = first(inputs, preferred);
        return device == null ? "[]" : json(manager, java.util.Collections.singletonList(device));
    }

    private static AudioDeviceInfo first(AudioDeviceInfo[] devices, int[] types) {
        for (int type : types) {
            for (AudioDeviceInfo device : devices) {
                if (device.getType() == type) return device;
            }
        }
        return devices.length > 0 ? devices[0] : null;
    }

    /** Sends call audio to the built-in speaker, or back where Android routes it. Whether it could. */
    @SuppressWarnings("deprecation")
    public static boolean setSpeaker(Context context, boolean speaker) {
        AudioManager manager = manager(context);
        if (manager == null) return false;
        try {
            if (Build.VERSION.SDK_INT >= 31) {
                if (!speaker) {
                    manager.clearCommunicationDevice();
                    return true;
                }
                for (AudioDeviceInfo device : manager.getAvailableCommunicationDevices()) {
                    if (device.getType() == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER) return manager.setCommunicationDevice(device);
                }
                return false;
            }
            manager.setSpeakerphoneOn(speaker);
            return true;
        } catch (RuntimeException e) {
            return false;
        }
    }

    /** Whether the device is in communication mode: Android ends an app's after a few seconds without audio. */
    public static boolean isInCommunicationMode(Context context) {
        AudioManager manager = manager(context);
        return manager != null && manager.getMode() == AudioManager.MODE_IN_COMMUNICATION;
    }

    /** Puts the device in communication mode (a voice or video call), or back in normal mode. */
    public static boolean setCommunicationMode(Context context, boolean on) {
        AudioManager manager = manager(context);
        if (manager == null) return false;
        try {
            manager.setMode(on ? AudioManager.MODE_IN_COMMUNICATION : AudioManager.MODE_NORMAL);
            return true;
        } catch (RuntimeException e) {
            return false;
        }
    }
}
