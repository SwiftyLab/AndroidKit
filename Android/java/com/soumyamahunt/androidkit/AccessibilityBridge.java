package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.Context;
import android.os.Bundle;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;

/**
 * Shows AndroidKit's views to TalkBack and other accessibility services.
 *
 * <p>NativeActivity draws the whole app into one surface, so Android sees a single view. Android lets an
 * app describe what's inside such a view only through an {@link AccessibilityNodeProvider}, a Java class:
 * this one reports UIKit's accessibility elements as virtual views of NativeActivity's content view.
 *
 * <p>It only forwards. The element tree, hit testing, focus and actions live in Swift (AndroidJNIServices),
 * which registers the native methods below with {@code RegisterNatives} and calls {@link #install} as UIKit
 * starts. Everything runs on the main thread, which is also UIKit's thread.
 */
public final class AccessibilityBridge extends AccessibilityNodeProvider
        implements View.OnHoverListener, AccessibilityManager.AccessibilityStateChangeListener,
        AccessibilityManager.TouchExplorationStateChangeListener {
    /** No virtual view (an ID Swift never hands out). */
    private static final int NONE = Integer.MIN_VALUE;
    private static AccessibilityBridge current;

    private final View host;
    private final AccessibilityManager manager;
    private final int[] onScreen = new int[2];
    private final int[] inWindow = new int[2];
    private int hovered = NONE;
    private boolean contentChangePending;
    private final Runnable sendContentChange = new Runnable() {
        @Override public void run() {
            contentChangePending = false;
            sendEvent(HOST_VIEW_ID, AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED,
                    AccessibilityEvent.CONTENT_CHANGE_TYPE_SUBTREE, null);
        }
    };

    /** Attaches a bridge to the activity's content view (NativeActivity's), replacing an earlier one. */
    public static AccessibilityBridge install(Activity activity) {
        View content = activity.findViewById(android.R.id.content);
        View host = content;
        if (content instanceof ViewGroup && ((ViewGroup) content).getChildCount() > 0) {
            host = ((ViewGroup) content).getChildAt(0);
        }
        if (current != null) current.detach();
        AccessibilityManager manager =
                (AccessibilityManager) activity.getSystemService(Context.ACCESSIBILITY_SERVICE);
        current = new AccessibilityBridge(host, manager);
        return current;
    }

    private AccessibilityBridge(View host, AccessibilityManager manager) {
        this.host = host;
        this.manager = manager;
        host.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        host.setAccessibilityDelegate(new View.AccessibilityDelegate() {
            @Override public AccessibilityNodeProvider getAccessibilityNodeProvider(View view) {
                return AccessibilityBridge.this;
            }
        });
        // Touch exploration's hover events reach the view when native code leaves them unhandled.
        host.setOnHoverListener(this);
        manager.addAccessibilityStateChangeListener(this);
        manager.addTouchExplorationStateChangeListener(this);
    }

    /** Disconnects from the view and the accessibility manager. */
    public void detach() {
        manager.removeAccessibilityStateChangeListener(this);
        manager.removeTouchExplorationStateChangeListener(this);
        host.removeCallbacks(sendContentChange);
        host.setOnHoverListener(null);
        host.setAccessibilityDelegate(null);
        if (current == this) current = null;
    }

    public View host() {
        return host;
    }

    /**
     * The node with the input focus, for {@link TextInputBridge}: it holds Android's focus while a text
     * input is first responder, and Android asks the focused view's provider for {@code FOCUS_INPUT}.
     */
    static AccessibilityNodeInfo findInputFocus() {
        return current == null ? null : current.findFocus(AccessibilityNodeInfo.FOCUS_INPUT);
    }

    /** Whether an accessibility service is on: TalkBack, Switch Access, or a test reading the screen. */
    public boolean isEnabled() {
        return manager.isEnabled();
    }

    @Override public void onAccessibilityStateChanged(boolean enabled) {
        nativeStateChanged(manager.isEnabled());
    }

    @Override public void onTouchExplorationStateChanged(boolean enabled) {
        nativeStateChanged(manager.isEnabled());
    }

    @Override public AccessibilityNodeInfo createAccessibilityNodeInfo(int id) {
        AccessibilityNodeInfo info;
        if (id == HOST_VIEW_ID) {
            info = new AccessibilityNodeInfo(host);
            host.onInitializeAccessibilityNodeInfo(info);
        } else {
            info = new AccessibilityNodeInfo(host, id);
            info.setPackageName(host.getContext().getPackageName());
        }
        host.getLocationOnScreen(onScreen);
        host.getLocationInWindow(inWindow);
        boolean known = nativeFill(info, id, onScreen[0] - inWindow[0], onScreen[1] - inWindow[1], inWindow[0], inWindow[1]);
        return known || id == HOST_VIEW_ID ? info : null;
    }

    @Override public boolean performAction(int id, int action, Bundle arguments) {
        if (id == HOST_VIEW_ID) return host.performAccessibilityAction(action, arguments);
        return nativePerform(id, action, arguments);
    }

    @Override public AccessibilityNodeInfo findFocus(int focus) {
        int id;
        if (focus == AccessibilityNodeInfo.FOCUS_ACCESSIBILITY) {
            id = nativeFocused();
        } else if (focus == AccessibilityNodeInfo.FOCUS_INPUT) {
            // The text input that is first responder; without one, the host view has the input focus.
            id = nativeInputFocused();
        } else {
            return null;
        }
        return id == NONE ? null : createAccessibilityNodeInfo(id);
    }

    /** Touch exploration: tells the screen reader which element is under the finger. */
    @Override public boolean onHover(View view, MotionEvent event) {
        if (!manager.isTouchExplorationEnabled()) return false;
        int id = NONE;
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_HOVER_ENTER:
            case MotionEvent.ACTION_HOVER_MOVE:
                host.getLocationInWindow(inWindow);
                id = nativeHitTest(event.getX() + inWindow[0], event.getY() + inWindow[1]);
                break;
            case MotionEvent.ACTION_HOVER_EXIT:
                break;
            default:
                return false;
        }
        if (id != hovered) {
            int old = hovered;
            hovered = id;
            if (id != NONE) sendEvent(id, AccessibilityEvent.TYPE_VIEW_HOVER_ENTER, 0, null);
            if (old != NONE) sendEvent(old, AccessibilityEvent.TYPE_VIEW_HOVER_EXIT, 0, null);
        }
        return id != NONE;
    }

    /** Tells the services the elements changed, at most once every 100 ms. Called from Swift. */
    public void notifyContentChanged() {
        if (contentChangePending || !manager.isEnabled()) return;
        contentChangePending = true;
        host.postDelayed(sendContentChange, 100);
    }

    /**
     * Sends an event about a virtual view ({@code HOST_VIEW_ID}: the view itself), with the node's
     * description and, if given, extra text. Called from Swift.
     */
    public void sendEvent(int id, int type, int contentChangeTypes, String text) {
        AccessibilityEvent event = makeEvent(id, type);
        if (event == null) return;
        if (contentChangeTypes != 0) event.setContentChangeTypes(contentChangeTypes);
        if (text != null) event.getText().add(text);
        host.getParent().requestSendAccessibilityEvent(host, event);
    }

    /**
     * Sends {@code TYPE_VIEW_TEXT_CHANGED} for an edit box whose text was {@code before}: {@code removed}
     * characters at {@code from} became {@code added} ones. Called from Swift.
     */
    public void sendTextChanged(int id, String before, int from, int removed, int added) {
        AccessibilityEvent event = makeEvent(id, AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED);
        if (event == null) return;
        event.setBeforeText(before);
        event.setFromIndex(from);
        event.setRemovedCount(removed);
        event.setAddedCount(added);
        host.getParent().requestSendAccessibilityEvent(host, event);
    }

    /** An event about a virtual view, described from its node; null while no service listens. */
    private AccessibilityEvent makeEvent(int id, int type) {
        if (!manager.isEnabled() || host.getParent() == null) return null;
        AccessibilityEvent event = new AccessibilityEvent(type);
        if (id == HOST_VIEW_ID) {
            host.onInitializeAccessibilityEvent(event);
        } else {
            event.setSource(host, id);
            event.setPackageName(host.getContext().getPackageName());
            AccessibilityNodeInfo node = createAccessibilityNodeInfo(id);
            if (node != null) {
                event.setClassName(node.getClassName());
                event.setContentDescription(node.getContentDescription());
                if (node.getText() != null) event.getText().add(node.getText());
                event.setEnabled(node.isEnabled());
                event.setScrollable(node.isScrollable());
                event.setPassword(node.isPassword());
            }
        }
        return event;
    }

    // Implemented in Swift (AndroidJNIServices/AccessibilityBridge.swift), registered with RegisterNatives.
    private static native boolean nativeFill(AccessibilityNodeInfo info, int id, int screenX, int screenY,
            int hostX, int hostY);
    private static native int nativeHitTest(float x, float y);
    private static native boolean nativePerform(int id, int action, Bundle arguments);
    private static native int nativeFocused();
    private static native int nativeInputFocused();
    private static native void nativeStateChanged(boolean enabled);
}
