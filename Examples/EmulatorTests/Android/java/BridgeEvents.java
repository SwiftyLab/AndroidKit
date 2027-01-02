package com.soumyamahunt.androidkit;

import android.content.Context;

/** Deliver deterministic system events through the APK's registered JNI callbacks, on the activity thread. */
public final class BridgeEvents {
    private BridgeEvents() {}

    /** Replay incomplete callbacks from one offline page. No URL is opened. */
    public static boolean incompletePage(long id) {
        if (!WebViewBridge.nativeShouldStart(id, "fixture://notes/1", -1)) return false;
        WebViewBridge.nativeEvent(id, 2, null, -6, null);
        WebViewBridge.nativeMessage(id, "preview", null);
        if (!WebViewBridge.nativeDialog(id, -1, null, null, -1)) return false;
        WebViewBridge.nativeSchemeRequest(id, -2, "fixture://draft", null, null);
        WebViewBridge.nativeSchemeRequest(id, -3, "fixture://archive", "POST", "[");
        return true;
    }

    public static void replay(Context context) {
        AudioRouteBridge.nativeDevicesChanged(true);
        AudioRouteBridge.nativeDevicesChanged(false);
        MediaBridge.nativeLibraryChanged();
        SpeechBridge.nativeEvent(0, SpeechBridge.READY, 0, 0);
        // Telephony callbacks can arrive after the subscription is removed.
        CallStateBridge.nativeCallState(android.telephony.TelephonyManager.CALL_STATE_RINGING);
        CallStateBridge.nativeCallState(android.telephony.TelephonyManager.CALL_STATE_IDLE);
        PictureInPictureBridge.nativeEvent(PictureInPictureBridge.ENTERED);
        PictureInPictureBridge.nativeEvent(PictureInPictureBridge.EXPANDED);
        PictureInPictureBridge.nativeEvent(PictureInPictureBridge.ENTERED);
        PictureInPictureBridge.nativeEvent(PictureInPictureBridge.CLOSED);

        // A closed web surface must never consume the activity's back gesture.
        if (WebViewBridge.nativeBack(-1)) throw new AssertionError("Detached WebView handled back");

        int saved = ConnectivityBridge.snapshot(context);
        String name = ConnectivityBridge.interfaceName(context);
        try {
            int cellular = ConnectivityBridge.SATISFIED | ConnectivityBridge.CELLULAR
                    | ConnectivityBridge.EXPENSIVE | ConnectivityBridge.IPV6;
            ConnectivityBridge.nativePathChanged(cellular, "fixture-cell");
            ConnectivityBridge.nativePathChanged(cellular, "fixture-cell");
            ConnectivityBridge.nativePathChanged(ConnectivityBridge.SATISFIED | ConnectivityBridge.WIFI
                    | ConnectivityBridge.IPV4 | ConnectivityBridge.DNS, "fixture-wifi");
        } finally {
            ConnectivityBridge.nativePathChanged(saved, name);
        }
    }
}
