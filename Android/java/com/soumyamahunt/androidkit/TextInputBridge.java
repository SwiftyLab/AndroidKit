package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.Context;
import android.os.Bundle;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.ExtractedText;
import android.view.inputmethod.ExtractedTextRequest;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import android.view.inputmethod.SurroundingText;
import android.view.inputmethod.TextAttribute;
import android.view.inputmethod.TextSnapshot;

/**
 * Connects the input method (the soft keyboard) to AndroidKit's text responder.
 *
 * <p>Android gives an input method a proper editing connection (composing text, suggestions, autocorrection,
 * the keyboard's type and action key) only through {@link View#onCreateInputConnection}, a Java method, and
 * NativeActivity's own view has none. So this adds a 1-pixel view that draws nothing, takes focus while a
 * UIKit text responder is first responder, and hands the input method a connection whose calls go to Swift.
 *
 * <p>It only forwards. Swift (AndroidJNIServices/TextInputBridge.swift) registers the native methods below
 * with {@code RegisterNatives}, calls {@link #install} as UIKit starts, and answers every call from the first
 * responder's {@code UITextInput}. Everything runs on the main thread, which is also UIKit's thread: the
 * input method's calls arrive on the view's handler, the main looper.
 */
public final class TextInputBridge extends View {
    private static TextInputBridge current;

    private final InputMethodManager manager;
    /** Whether a UIKit text responder is first responder. */
    private boolean editing;
    /**
     * Counts input sessions (each restart): connections made for an earlier session are dead. The input method
     * manager can ask for a connection again within a session (it does when an accessibility service turns on)
     * while the input method still types into the earlier one, so a new connection doesn't end the others.
     */
    private int generation;

    /**
     * While a text input is first responder this view holds Android's focus, and accessibility services
     * asking for the input focus ({@code findFocus(FOCUS_INPUT)}) get the focused view's answer. So it hands
     * them the text input's node from {@link AccessibilityBridge}, not this hidden view.
     */
    private final AccessibilityNodeProvider inputFocusProvider = new AccessibilityNodeProvider() {
        @Override public AccessibilityNodeInfo createAccessibilityNodeInfo(int id) {
            if (id != HOST_VIEW_ID) return null;
            AccessibilityNodeInfo info = new AccessibilityNodeInfo(TextInputBridge.this);
            onInitializeAccessibilityNodeInfo(info);
            return info;
        }

        @Override public AccessibilityNodeInfo findFocus(int focus) {
            return focus == AccessibilityNodeInfo.FOCUS_INPUT ? AccessibilityBridge.findInputFocus() : null;
        }
    };

    @Override public AccessibilityNodeProvider getAccessibilityNodeProvider() {
        return inputFocusProvider;
    }

    /** Adds a bridge view to the activity's content, replacing an earlier one. */
    public static TextInputBridge install(Activity activity) {
        if (current != null) current.detach();
        TextInputBridge view = new TextInputBridge(activity);
        focusContent(activity);
        activity.addContentView(view, new ViewGroup.LayoutParams(1, 1));
        current = view;
        return view;
    }

    /**
     * Focuses NativeActivity's own view, also in touch mode. With nothing focused, Android spends the first Tab or
     * arrow key after a touch on leaving touch mode, and UIKit never sees it.
     */
    private static void focusContent(Activity activity) {
        View content = activity.findViewById(android.R.id.content);
        if (!(content instanceof ViewGroup) || ((ViewGroup) content).getChildCount() == 0) return;
        View surface = ((ViewGroup) content).getChildAt(0);
        surface.setFocusable(true);
        surface.setFocusableInTouchMode(true);
        surface.setDefaultFocusHighlightEnabled(false);
        surface.requestFocus();
    }

    private TextInputBridge(Context context) {
        super(context);
        manager = (InputMethodManager) context.getSystemService(Context.INPUT_METHOD_SERVICE);
        setFocusable(true);
        setFocusableInTouchMode(true);
        setWillNotDraw(true);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
    }

    public void detach() {
        editing = false;
        generation++;
        ViewGroup parent = (ViewGroup) getParent();
        if (parent != null) parent.removeView(this);
        if (current == this) current = null;
    }

    /** Starts input for the current text responder, or ends it. Called from Swift. */
    public void restart(boolean editing) {
        this.editing = editing;
        generation++;
        if (editing && !hasFocus()) requestFocus();
        manager.restartInput(this);
    }

    /** Shows the keyboard; false until the input method manager serves this view. Called from Swift. */
    public boolean show() {
        if (!hasFocus()) requestFocus();
        return manager.showSoftInput(this, 0);
    }

    /** Called from Swift. */
    public void hide() {
        manager.hideSoftInputFromWindow(getWindowToken(), 0);
    }

    /** The selection or composing region changed outside the input method. Called from Swift. */
    public void updateSelection(int selStart, int selEnd, int composingStart, int composingEnd) {
        manager.updateSelection(this, selStart, selEnd, composingStart, composingEnd);
    }

    @Override public boolean onCheckIsTextEditor() {
        return editing;
    }

    @Override public InputConnection onCreateInputConnection(EditorInfo info) {
        if (!editing) return null;
        int[] config = new int[6];
        String text = nativeStartInput(config);
        if (text == null) return null;
        info.inputType = config[0];
        info.imeOptions = config[1];
        info.initialSelStart = config[2];
        info.initialSelEnd = config[3];
        info.initialCapsMode = config[4];
        info.setInitialSurroundingSubText(text, config[5]);
        return new Connection(generation);
    }

    private static String string(CharSequence text) {
        return text == null ? "" : text.toString();
    }

    /** Forwards the input method's calls while it's the latest connection. */
    private final class Connection extends BaseInputConnection {
        private final int id;

        Connection(int id) {
            super(TextInputBridge.this, true);
            this.id = id;
        }

        private boolean live() {
            return id == generation && editing && current == TextInputBridge.this;
        }

        @Override public boolean beginBatchEdit() { return live() && nativeBatchEdit(true); }
        @Override public boolean endBatchEdit() { return live() && nativeBatchEdit(false); }

        @Override public boolean commitText(CharSequence text, int newCursorPosition) {
            return live() && nativeCommitText(string(text), newCursorPosition);
        }

        @Override public boolean commitText(CharSequence text, int newCursorPosition, TextAttribute attribute) {
            return commitText(text, newCursorPosition);
        }

        @Override public boolean setComposingText(CharSequence text, int newCursorPosition) {
            return live() && nativeSetComposingText(string(text), newCursorPosition);
        }

        @Override public boolean setComposingText(CharSequence text, int newCursorPosition, TextAttribute attribute) {
            return setComposingText(text, newCursorPosition);
        }

        @Override public boolean setComposingRegion(int start, int end) {
            return live() && nativeSetComposingRegion(start, end);
        }

        @Override public boolean setComposingRegion(int start, int end, TextAttribute attribute) {
            return setComposingRegion(start, end);
        }

        @Override public boolean finishComposingText() {
            return live() && nativeFinishComposingText();
        }

        @Override public boolean deleteSurroundingText(int beforeLength, int afterLength) {
            return live() && beforeLength >= 0 && afterLength >= 0 && nativeDeleteSurroundingText(beforeLength, afterLength, false);
        }

        @Override public boolean deleteSurroundingTextInCodePoints(int beforeLength, int afterLength) {
            return live() && beforeLength >= 0 && afterLength >= 0 && nativeDeleteSurroundingText(beforeLength, afterLength, true);
        }

        @Override public boolean replaceText(int start, int end, CharSequence text, int newCursorPosition, TextAttribute attribute) {
            return live() && nativeReplaceText(start, end, string(text), newCursorPosition);
        }

        @Override public CharSequence getTextBeforeCursor(int length, int flags) {
            return live() ? nativeGetText(0, length) : null;
        }

        @Override public CharSequence getTextAfterCursor(int length, int flags) {
            return live() ? nativeGetText(1, length) : null;
        }

        @Override public CharSequence getSelectedText(int flags) {
            return live() ? nativeGetText(2, 0) : null;
        }

        @Override public SurroundingText getSurroundingText(int beforeLength, int afterLength, int flags) {
            if (!live() || beforeLength < 0 || afterLength < 0) return null;
            int[] out = new int[3];
            String text = nativeSurroundingText(beforeLength, afterLength, out);
            return text == null ? null : new SurroundingText(text, out[0], out[1], out[2]);
        }

        @Override public int getCursorCapsMode(int reqModes) {
            return live() ? nativeCursorCapsMode(reqModes) : 0;
        }

        @Override public ExtractedText getExtractedText(ExtractedTextRequest request, int flags) {
            if (!live()) return null;
            int[] out = new int[3];
            String text = nativeExtractedText(out);
            if (text == null) return null;
            ExtractedText extracted = new ExtractedText();
            extracted.text = text;
            extracted.startOffset = 0;
            extracted.partialStartOffset = -1;
            extracted.partialEndOffset = -1;
            extracted.selectionStart = out[0];
            extracted.selectionEnd = out[1];
            extracted.flags = out[2];
            return extracted;
        }

        /** Unsupported: the input method then reads the text with the calls above. */
        @Override public TextSnapshot takeSnapshot() {
            return null;
        }

        @Override public boolean setSelection(int start, int end) {
            return live() && nativeSetSelection(start, end);
        }

        @Override public boolean performEditorAction(int actionCode) {
            return live() && nativePerformEditorAction(actionCode);
        }

        @Override public boolean performContextMenuAction(int id) {
            return live() && nativeContextMenuAction(id);
        }

        /** Keys (Delete, Enter, arrows, digits from some keyboards) go to UIKit at once, like soft keys. */
        @Override public boolean sendKeyEvent(KeyEvent event) {
            if (live() && nativeSendKeyEvent(event)) return true;
            return super.sendKeyEvent(event);
        }

        @Override public boolean performPrivateCommand(String action, Bundle data) {
            return false;
        }
    }

    // Implemented in Swift (AndroidJNIServices/TextInputBridge.swift), registered with RegisterNatives.
    /** Fills inputType, imeOptions, selection start and end, caps mode and the surrounding text's offset. */
    private static native String nativeStartInput(int[] config);
    private static native boolean nativeBatchEdit(boolean begin);
    private static native boolean nativeCommitText(String text, int newCursorPosition);
    private static native boolean nativeSetComposingText(String text, int newCursorPosition);
    private static native boolean nativeSetComposingRegion(int start, int end);
    private static native boolean nativeFinishComposingText();
    private static native boolean nativeDeleteSurroundingText(int before, int after, boolean codePoints);
    private static native boolean nativeReplaceText(int start, int end, String text, int newCursorPosition);
    /** 0: before the cursor, 1: after it, 2: the selection. */
    private static native String nativeGetText(int which, int length);
    /** Fills the selection's start and end within the text, and the text's offset. */
    private static native String nativeSurroundingText(int before, int after, int[] out);
    private static native int nativeCursorCapsMode(int reqModes);
    /** Fills the selection's start and end, and ExtractedText's flags. */
    private static native String nativeExtractedText(int[] out);
    private static native boolean nativeSetSelection(int start, int end);
    private static native boolean nativePerformEditorAction(int action);
    private static native boolean nativeContextMenuAction(int id);
    private static native boolean nativeSendKeyEvent(KeyEvent event);
}
