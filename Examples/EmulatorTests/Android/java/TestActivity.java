package com.soumyamahunt.emulatortests;

import android.app.Fragment;
import android.app.PendingIntent;
import android.net.Uri;
import android.content.ActivityNotFoundException;
import android.content.ContentResolver;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ShortcutInfo;
import android.content.pm.ShortcutManager;
import android.os.Build;
import android.os.Bundle;
import android.view.KeyEvent;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.ExtractedText;
import android.view.inputmethod.ExtractedTextRequest;
import android.view.inputmethod.InputConnection;
import com.soumyamahunt.androidkit.BridgeEvents;
import com.soumyamahunt.androidkit.TextInputBridge;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import com.soumyamahunt.androidkit.AccessibilityBridge;
import com.soumyamahunt.androidkit.CredentialsBridge;
import com.soumyamahunt.androidkit.UIKitActivity;
import com.soumyamahunt.androidkit.UIKitFileProvider;
import com.soumyamahunt.androidkit.UIKitNotificationReceiver;

/** Exercise Android's missing-handler path without launching other apps or a system chooser. */
@SuppressWarnings("deprecation")
public final class TestActivity extends UIKitActivity {
    private final ThreadLocal<Intent> batterySample = new ThreadLocal<>();
    // The scheduled poll can arrive on a different thread from the initial read.
    private volatile boolean missingBatteryExtras;

    @Override public Intent registerReceiver(android.content.BroadcastReceiver receiver, android.content.IntentFilter filter) {
        if (missingBatteryExtras && receiver == null && filter.hasAction(Intent.ACTION_BATTERY_CHANGED)) {
            return new Intent(Intent.ACTION_BATTERY_CHANGED);
        }
        if (receiver == null && filter.hasAction(Intent.ACTION_BATTERY_CHANGED) && batterySample.get() != null) {
            Intent sample = batterySample.get();
            batterySample.remove();
            return sample;
        }
        return super.registerReceiver(receiver, filter);
    }

    private final ThreadLocal<android.content.res.Resources> adjustedText = new ThreadLocal<>();

    @Override public android.content.res.Resources getResources() {
        android.content.res.Resources sample = adjustedText == null ? null : adjustedText.get();
        if (sample == null) return super.getResources();
        adjustedText.remove();
        return sample;
    }

    @Override public int checkSelfPermission(String permission) {
        if ("test.permission.REGION_EVENTS".equals(permission)) {
            // Deliver a queued pair of crossings through the app's own receiver after
            // authorization is lost. The test never requests location permission.
            for (boolean inside : new boolean[] {true, false}) {
                sendBroadcast(new Intent(getPackageName() + ".androidkit.REGION",
                        Uri.fromParts("androidkit-region", "fixture", null))
                        .setPackage(getPackageName())
                        .putExtra(android.location.LocationManager.KEY_PROXIMITY_ENTERING, inside));
            }
            return PackageManager.PERMISSION_GRANTED;
        }
        if ("test.permission.SILENT_INPUT".equals(permission)) {
            return getIntent().getBooleanExtra("silentInput", false)
                    ? super.checkSelfPermission(android.Manifest.permission.RECORD_AUDIO)
                    : PackageManager.PERMISSION_DENIED;
        }
        if ("test.permission.DISCARD_ACTIVITY".equals(permission)) {
            return discard ? PackageManager.PERMISSION_GRANTED : PackageManager.PERMISSION_DENIED;
        }
        if ("test.permission.BOLD_TEXT".equals(permission) && Build.VERSION.SDK_INT >= 31) {
            android.content.res.Configuration config = new android.content.res.Configuration();
            config.fontWeightAdjustment = 300;
            adjustedText.set(createConfigurationContext(config).getResources());
            return PackageManager.PERMISSION_GRANTED;
        }
        if ("test.permission.EMPTY_CLIPBOARD".equals(permission)) {
            if (!getIntent().getBooleanExtra("isolatedClipboard", false) || !hasWindowFocus()) {
                return PackageManager.PERMISSION_DENIED;
            }
            android.content.ClipboardManager manager = getSystemService(android.content.ClipboardManager.class);
            return manager != null && !manager.hasPrimaryClip()
                    ? PackageManager.PERMISSION_GRANTED : PackageManager.PERMISSION_DENIED;
        }
        String page = "test.permission.OFFLINE_PAGE.";
        if (permission.startsWith(page)) {
            return BridgeEvents.incompletePage(Long.parseLong(permission.substring(page.length())))
                    ? PackageManager.PERMISSION_GRANTED : PackageManager.PERMISSION_DENIED;
        }
        if ("test.permission.EDITOR_FOCUS".equals(permission) || "test.permission.RESTORE_FOCUS".equals(permission)) {
            ViewGroup content = findViewById(android.R.id.content);
            AccessibilityBridge bridge = (AccessibilityBridge) content.getChildAt(0).getAccessibilityNodeProvider();
            if ("test.permission.RESTORE_FOCUS".equals(permission)) {
                bridge.onAccessibilityStateChanged(bridge.isEnabled());
                return PackageManager.PERMISSION_GRANTED;
            }
            if (bridge.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) != null) return PackageManager.PERMISSION_DENIED;
            // Toggle only the native bridge for this isolated tree, without changing TalkBack settings.
            try {
                java.lang.reflect.Method changed = AccessibilityBridge.class.getDeclaredMethod("nativeStateChanged", boolean.class);
                changed.setAccessible(true);
                changed.invoke(null, true);
            } catch (ReflectiveOperationException e) {
                throw new AssertionError(e);
            }
            return PackageManager.PERMISSION_GRANTED;
        }
        if ("test.permission.BATTERY_UNPLUGGED".equals(permission)) {
            batterySample.set(new Intent(Intent.ACTION_BATTERY_CHANGED).putExtra("level", 25)
                    .putExtra("scale", 50).putExtra("plugged", 0).putExtra("status", 3));
            return PackageManager.PERMISSION_GRANTED;
        }
        if ("test.permission.BATTERY_UNKNOWN".equals(permission) || "test.permission.BATTERY_RESET".equals(permission)) {
            missingBatteryExtras = permission.endsWith("_UNKNOWN");
            return PackageManager.PERMISSION_GRANTED;
        }
        if ("test.permission.RESTRICTED".equals(permission)) {
            throw new SecurityException("Permission lookup blocked by test policy");
        }
        if (getApplication() instanceof TestApplication && TestApplication.isDirectoryPermission(permission)) {
            return getApplication().checkSelfPermission(permission);
        }
        return super.checkSelfPermission(permission);
    }

    @Override public ContentResolver getContentResolver() {
        return getApplication() == null ? super.getContentResolver() : getApplication().getContentResolver();
    }

    @Override public Object getSystemService(String name) {
        if (PRINT_SERVICE.equals(name) || CREDENTIAL_SERVICE.equals(name) || VIBRATOR_SERVICE.equals(name)) return null;
        return super.getSystemService(name);
    }

    private boolean replacement;
    private boolean discard;
    private boolean destroying;

    // Android normally recreates an activity immediately. To exercise a longer
    // gap, report a system discard to NativeActivity during this teardown only.
    @Override public boolean isFinishing() {
        return !(discard && destroying) && super.isFinishing();
    }

    @Override protected void onDestroy() {
        destroying = true;
        try { super.onDestroy(); }
        finally { destroying = false; }
    }

    @Override protected void onCreate(Bundle state) {
        replacement = "fixture://recreate".equals(getIntent().getDataString());
        if (CredentialsBridge.isAvailable(this)) {
            throw new IllegalStateException("Credential service must be absent from the test activity");
        }
        // Permission tests rely on the system rejecting undeclared runtime permissions.
        // Check the installed manifest before starting Swift so no prompt can be shown.
        try {
            String[] permissions = getPackageManager()
                .getPackageInfo(getPackageName(), PackageManager.GET_PERMISSIONS).requestedPermissions;
            for (String permission : permissions) {
                if (!android.Manifest.permission.ACCESS_NETWORK_STATE.equals(permission)
                        && !android.Manifest.permission.INTERNET.equals(permission)
                        && !android.Manifest.permission.RECORD_AUDIO.equals(permission)) {
                    throw new IllegalStateException("Unexpected test permission " + permission);
                }
            }
        } catch (PackageManager.NameNotFoundException missing) {
            throw new IllegalStateException(missing);
        }
        ((TestApplication) getApplication()).useDirectory = "fixture://renderer".equals(getIntent().getDataString());
        LoopbackPeer.start(getCacheDir());
        super.onCreate(state);
        getWindow().getDecorView().setHapticFeedbackEnabled(false);
    }

    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        if ("fixture://recreate".equals(intent.getDataString())) recreate();
        if ("fixture://discard".equals(intent.getDataString())) {
            discard = true;
            finish();
        }
        if ("fixture://repeat".equals(intent.getDataString())) {
            long now = android.os.SystemClock.uptimeMillis();
            var input = getSystemService(android.view.inputmethod.InputMethodManager.class);
            input.dispatchKeyEventFromInputMethod(getWindow().getDecorView(),
                    new KeyEvent(now, now, KeyEvent.ACTION_MULTIPLE, KeyEvent.KEYCODE_Z, 2));
        }
    }

    @Override protected void onResume() {
        super.onResume();
        if ("fixture://overlap".equals(getIntent().getDataString())) {
            getWindow().getDecorView().post(() -> Log.i("EmulatorTests", "[suite] screen overlapping"));
        }
        if (replacement) {
            getWindow().getDecorView().post(() -> {
                if (!isDestroyed() && !isChangingConfigurations()) {
                    Log.i("EmulatorTests", "[suite] screen reattached");
                }
            });
        }
    }

    private static void check(String step, boolean passed) {
        if (!passed) {
            Log.e("EmulatorTests", "[suite] FAIL " + step);
            throw new IllegalStateException(step);
        }
    }

    private void editDraft(TextInputBridge editor) {
        EditorInfo info = new EditorInfo();
        InputConnection input = editor.onCreateInputConnection(info);
        check("Editor action", input != null && (info.imeOptions & EditorInfo.IME_MASK_ACTION) == EditorInfo.IME_ACTION_DONE);
        check("Select emoji", input.beginBatchEdit() && input.setSelection(1, 3)
                && "A".contentEquals(input.getTextBeforeCursor(1, 0))
                && "🌱".contentEquals(input.getSelectedText(0))
                && "B".contentEquals(input.getTextAfterCursor(1, 0)));
        ExtractedText snapshot = input.getExtractedText(new ExtractedTextRequest(), 0);
        check("UTF-16 selection", snapshot.selectionStart == 1 && snapshot.selectionEnd == 3
                && "A🌱B".contentEquals(snapshot.text));
        if (Build.VERSION.SDK_INT >= 31) {
            android.view.inputmethod.SurroundingText context = input.getSurroundingText(1, 1, 0);
            check("Surrounding text", context.getSelectionStart() == 1 && context.getSelectionEnd() == 3
                    && "A🌱B".contentEquals(context.getText()));
        }
        check("Delete by code point", input.setSelection(3, 3) && input.deleteSurroundingTextInCodePoints(1, 0)
                && "AB".contentEquals(input.getExtractedText(new ExtractedTextRequest(), 0).text));
        check("Delete by code unit", input.deleteSurroundingText(0, 1) && input.setComposingRegion(0, 1)
                && input.setComposingText("Cafe", 1) && input.finishComposingText());
        if (Build.VERSION.SDK_INT >= 34) {
            check("Replace region", input.replaceText(3, 4, "é", 1, null)
                    && "Café".contentEquals(input.getTextBeforeCursor(4, 0)));
        }
        check("Select composition", input.performContextMenuAction(android.R.id.selectAll)
                && input.getSelectedText(0).length() == 4 && input.getCursorCapsMode(0) == 0);
        check("Commit composition", input.commitText("Caf", 1)
                && input.sendKeyEvent(new KeyEvent(1L, "é", -1, 0))
                && input.sendKeyEvent(new KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_4))
                && input.sendKeyEvent(new KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_4))
                && input.sendKeyEvent(new KeyEvent(1L, 2L, KeyEvent.ACTION_MULTIPLE, KeyEvent.KEYCODE_2, 1)));
        // F12 has no text. Repeated down/up pairs must leave the draft untouched.
        check("Nonprinting key", input.sendKeyEvent(new KeyEvent(1L, 2L, KeyEvent.ACTION_MULTIPLE, KeyEvent.KEYCODE_F12, 2))
                && "Café42".contentEquals(input.getExtractedText(new ExtractedTextRequest(), 0).text));
        check("Finish editing", !input.endBatchEdit() && input.performEditorAction(EditorInfo.IME_ACTION_DONE));
    }

    private void checkShortcuts() {
        java.util.List<ShortcutInfo> shortcuts = getSystemService(ShortcutManager.class).getDynamicShortcuts();
        check("Dynamic shortcut count", shortcuts.size() == 2);
        for (ShortcutInfo shortcut : shortcuts) {
            String id = shortcut.getId();
            Intent intent = shortcut.getIntent();
            check("Shortcut intent", getComponentName().equals(intent.getComponent())
                    && id.equals(intent.getStringExtra("com.soumyamahunt.uikit.shortcutType")));
            check("Shortcut label", ("edit".equals(id) ? "Edit: Draft" : "New").contentEquals(shortcut.getLongLabel()));
        }
    }

    // Swift requests app settings with a real text responder or the virtual tree installed.
    private boolean editedDraft;

    // Deliver the pending broadcast ourselves so the test never has to wait for an inexact alarm.
    private void deliverReminder(String data) {
        Intent reminder = new Intent(this, UIKitNotificationReceiver.class)
                .setData(Uri.parse(data));
        PendingIntent scheduled = PendingIntent.getBroadcast(this, 0, reminder,
                PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
        check("Pending " + data, scheduled != null);
        try {
            scheduled.send();
        } catch (PendingIntent.CanceledException cancelled) {
            throw new AssertionError(cancelled);
        }
    }

    private void exerciseEditor() {
        ViewGroup content = findViewById(android.R.id.content);
        for (int i = 0; i < content.getChildCount(); i++) {
            View child = content.getChildAt(i);
            if (!editedDraft && child instanceof TextInputBridge && child.onCheckIsTextEditor()) {
                editedDraft = true;
                editDraft((TextInputBridge) child);
                onConfigurationChanged(new android.content.res.Configuration(getResources().getConfiguration()));
                return;
            }
        }
        deliverReminder("uikit-notification:draft-reminder");
        deliverReminder("uikit-usernotification:draft-review");
        String prefix = "com.soumyamahunt.androidkit.usernotification.";
        sendBroadcast(new Intent(this, UIKitNotificationReceiver.class)
                .putExtra(prefix + "kind", "action")
                .putExtra(prefix + "response", "{\"payload\":\"review-17\",\"action\":\"archive\"}"));
        checkShortcuts();
        BridgeEvents.replay(this);
        View host = content.getChildAt(0);
        AccessibilityNodeProvider provider = host.getAccessibilityNodeProvider();
        check("Virtual provider", provider instanceof AccessibilityBridge);
        // Touch exploration is normally gated by TalkBack. Invoke our own registered callback
        // without changing system accessibility settings on the device.
        try {
            java.lang.reflect.Method hit = AccessibilityBridge.class.getDeclaredMethod("nativeHitTest", float.class, float.class);
            hit.setAccessible(true);
            check("Virtual hit testing", (int) hit.invoke(null, 20f, 10f) == 14
                    && (int) hit.invoke(null, 20f, 90f) == 18
                    && (int) hit.invoke(null, -1f, -1f) == Integer.MIN_VALUE);
        } catch (ReflectiveOperationException e) {
            throw new AssertionError(e);
        }
        AccessibilityNodeInfo button = provider.createAccessibilityNodeInfo(14);
        check("Virtual button", button != null && "Save".contentEquals(button.getText())
                && "android.widget.Button".contentEquals(button.getClassName())
                && button.isSelected() && button.isClickable()
                && provider.createAccessibilityNodeInfo(15) == null
                && !provider.performAction(15, AccessibilityNodeInfo.ACTION_CLICK, null));
        AccessibilityNodeInfo list = provider.createAccessibilityNodeInfo(16);
        check("Virtual collection", list.getChildCount() == 2 && list.getCollectionInfo().getRowCount() == 2
                && list.isScrollable() && !provider.performAction(16, AccessibilityNodeInfo.ACTION_SCROLL_FORWARD, null)
                && provider.performAction(16, AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD, null));
        AccessibilityNodeInfo field = provider.findFocus(AccessibilityNodeInfo.FOCUS_INPUT);
        check("Virtual field", field.isEditable() && "draft.name".equals(field.getViewIdResourceName())
                && "Name, Untitled".contentEquals(field.getHintText()) && field.getText().length() == 0);
        check("Move accessibility focus", provider.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY).isAccessibilityFocused()
                && provider.performAction(17, AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
                && provider.performAction(17, AccessibilityNodeInfo.ACTION_CLEAR_ACCESSIBILITY_FOCUS, null)
                && provider.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY) == null);
        Bundle text = new Bundle();
        text.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, "Café");
        check("Virtual field actions", provider.performAction(17, AccessibilityNodeInfo.ACTION_SET_TEXT, text)
                && provider.performAction(17, AccessibilityNodeInfo.ACTION_SET_TEXT, null)
                && provider.performAction(17, AccessibilityNodeInfo.ACTION_CLEAR_FOCUS, null));
        AccessibilityNodeInfo toggle = provider.createAccessibilityNodeInfo(18);
        check("Virtual toggle", toggle.isChecked() && toggle.getCollectionItemInfo().getRowIndex() == 1);
        for (AccessibilityNodeInfo.AccessibilityAction action : toggle.getActionList()) {
            if ("Archive".equals(action.getLabel())) {
                check("Archive", provider.performAction(18, action.getId(), null));
            }
        }
        provider.performAction(14, AccessibilityNodeInfo.ACTION_CLICK, null);
        AccessibilityBridge bridge = (AccessibilityBridge) provider;
        bridge.onAccessibilityStateChanged(bridge.isEnabled());
    }

    private ActivityNotFoundException unavailable(Intent intent) {
        if (android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS.equals(intent.getAction())
                && ("package:" + getPackageName()).equals(intent.getDataString())) {
            exerciseEditor();
        }
        Log.i("EmulatorTests", "[suite] rejected intent " + intent.getAction());
        return new ActivityNotFoundException("No external activities in the test app");
    }

    @Override public void startActivity(Intent intent) {
        throw unavailable(intent);
    }

    @Override public void startActivity(Intent intent, Bundle options) {
        throw unavailable(intent);
    }

    @Override public void startActivityForResult(Intent intent, int code) {
        throw unavailable(intent);
    }

    @Override public void startActivityForResult(Intent intent, int code, Bundle options) {
        throw unavailable(intent);
    }

    @Override public void startActivityFromFragment(Fragment fragment, Intent intent, int code) {
        startActivityFromFragment(fragment, intent, code, null);
    }

    private int contactPicks;

    @Override public void startActivityFromFragment(Fragment fragment, Intent intent, int code, Bundle options) {
        // Distinguish cancellation after launch from a request that cannot be started.
        String action = intent.getAction();
        if (((TestApplication) getApplication()).useDirectory
                && fragment instanceof com.soumyamahunt.androidkit.SystemAppsBridge.ResultFragment) {
            if (Intent.ACTION_SENDTO.equals(action) && "mailto".equals(intent.getScheme())) {
                check("Local mail", "Studio".equals(intent.getStringExtra(Intent.EXTRA_SUBJECT))
                        && "<b>Sketch</b>".equals(intent.getStringExtra(Intent.EXTRA_HTML_TEXT))
                        && java.util.Arrays.equals(intent.getStringArrayExtra(Intent.EXTRA_EMAIL),
                                new String[] {"pat@example.invalid"}));
            } else if (Intent.ACTION_SENDTO.equals(action)) {
                check("Local message", "smsto:5550101".equals(intent.getDataString())
                        && "Draft".equals(intent.getStringExtra("sms_body")));
                onLowMemory();
            } else if (Intent.ACTION_INSERT_OR_EDIT.equals(action)) {
                check("Contact details", intent.getParcelableArrayListExtra(
                        android.provider.ContactsContract.Intents.Insert.DATA).size() >= 3);
            } else if (Intent.ACTION_INSERT.equals(action)) {
                check("Calendar title", "Sketch".equals(intent.getStringExtra(android.provider.CalendarContract.Events.TITLE)));
            } else {
                check("Local contact picker", Intent.ACTION_PICK.equals(action));
                if (++contactPicks == 2) {
                    Intent result = new Intent().setData(SelectionProvider.CONTACT);
                    getWindow().getDecorView().post(() -> fragment.onActivityResult(code, RESULT_OK, result));
                    return;
                }
            }
            getWindow().getDecorView().post(() -> fragment.onActivityResult(code, RESULT_CANCELED, null));
            return;
        }
        if (Intent.ACTION_OPEN_DOCUMENT.equals(action) && "application/x-androidkit-note".equals(intent.getType())) {
            Intent result = new Intent().setData(UIKitFileProvider.uriForFile(this, new java.io.File(getCacheDir(), "Note.txt")));
            getWindow().getDecorView().post(() -> fragment.onActivityResult(code, RESULT_OK, result));
            return;
        }
        boolean document = "application/x-androidkit-draft".equals(intent.getType())
                && (Intent.ACTION_OPEN_DOCUMENT.equals(action) || Intent.ACTION_CREATE_DOCUMENT.equals(action));
        boolean video = "video/*".equals(intent.getType())
                && (Intent.ACTION_GET_CONTENT.equals(action) || "android.provider.action.PICK_IMAGES".equals(action));
        boolean front = android.provider.MediaStore.ACTION_IMAGE_CAPTURE.equals(action)
                && intent.getBooleanExtra("android.intent.extra.USE_FRONT_CAMERA", false);
        if (document || video || front) {
            getWindow().getDecorView().post(() -> fragment.onActivityResult(code, RESULT_CANCELED, null));
            return;
        }
        throw unavailable(intent);
    }
}
