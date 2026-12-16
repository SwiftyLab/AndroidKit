package com.soumyamahunt.androidkit;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.Insets;
import android.graphics.PixelFormat;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.util.HashMap;
import java.util.Iterator;
import java.util.Map;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * An android.webkit.WebView for UIKit's UIWebView (AndroidJNIServices' Documents.swift). NativeActivity
 * draws UIKit into the activity's surface, so the web view lives in a panel window over the activity's window,
 * at the frame UIKit gives it. The panel takes key focus only while the user touches it, so UIKit's own text
 * fields keep the keyboard otherwise.
 *
 * <p>Navigation events go to {@link #nativeShouldStart} and {@link #nativeEvent} (0 started, 1 finished,
 * 2 failed) with the instance's id; script results to {@link #nativeScriptResult}. Back goes to
 * {@link #nativeBack}: keys reach the panel, not the activity, while it has the focus.
 */
public final class WebViewBridge {
    static native boolean nativeShouldStart(long id, String url, int navigationType);
    static native void nativeEvent(long id, int kind, String url, int code, String message);
    static native void nativeScriptResult(long token, String json);
    /** Returns false when the app has nothing to go back to. */
    static native boolean nativeBack(long id);

    private final Activity activity;
    private final long id;
    private final WebView web;
    private final WindowManager.LayoutParams params;
    private boolean added;
    private boolean visible = true;
    /** Waiting for the activity's window to be attached before adding the panel. */
    private boolean waitingForWindow;
    private boolean destroyed;
    /** The current main-frame load failed: WebView still calls onPageFinished for it, which UIKit doesn't report. */
    private boolean loadFailed;
    /** Longer than a swipe from the screen's edge takes. */
    private static final int BACK_GESTURE_MILLIS = 1000;
    private final Runnable giveFocusBack = () -> setFocusable(false);

    @SuppressLint("SetJavaScriptEnabled")
    private WebViewBridge(Activity activity, long id) {
        this.activity = activity;
        this.id = id;
        web = new WebView(activity);
        WebSettings settings = web.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setSupportZoom(true);
        settings.setBuiltInZoomControls(true);
        settings.setDisplayZoomControls(false);
        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                if (!request.isForMainFrame()) return false;
                int type = request.hasGesture() ? 0 : 5; // linkClicked, other
                return !nativeShouldStart(WebViewBridge.this.id, request.getUrl().toString(), type);
            }

            @Override
            public void onPageStarted(WebView view, String url, Bitmap favicon) {
                loadFailed = false;
                nativeEvent(WebViewBridge.this.id, 0, url, 0, null);
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                if (loadFailed) {
                    // Already reported as a failure (UIWebView's delegate gets didFail, not didFinish).
                    loadFailed = false;
                    return;
                }
                nativeEvent(WebViewBridge.this.id, 1, url, 0, null);
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
                if (!request.isForMainFrame()) return;
                loadFailed = true;
                nativeEvent(WebViewBridge.this.id, 2, request.getUrl().toString(), error.getErrorCode(),
                    String.valueOf(error.getDescription()));
            }
        });
        params = new WindowManager.LayoutParams(1, 1, WindowManager.LayoutParams.TYPE_APPLICATION_PANEL,
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.START;
        params.setTitle("UIWebView");
        web.setOnTouchListener(this::onTouch);
        web.setOnKeyListener(this::onKey);
    }

    /** Back does what it does everywhere else in the app, rather than nothing. */
    private boolean onKey(View view, int keyCode, KeyEvent event) {
        if (keyCode != KeyEvent.KEYCODE_BACK) return false;
        if (event.getAction() == KeyEvent.ACTION_UP && !event.isCanceled()) {
            setFocusable(false);
            if (!nativeBack(id)) activity.moveTaskToBack(true);
        }
        return true;
    }

    /** Takes key focus on a touch inside, gives it back on one outside. */
    private boolean onTouch(View view, MotionEvent event) {
        int action = event.getActionMasked();
        if (action == MotionEvent.ACTION_OUTSIDE) {
            // The system's back gesture ends without effect when the focused window changes during it.
            if (isInBackGestureArea(event.getRawX())) web.postDelayed(giveFocusBack, BACK_GESTURE_MILLIS);
            else setFocusable(false);
        } else if (action == MotionEvent.ACTION_DOWN) {
            setFocusable(true);
        }
        return false;
    }

    private boolean isInBackGestureArea(float x) {
        View decor = activity.getWindow().getDecorView();
        WindowInsets insets = decor.getRootWindowInsets();
        if (insets == null) return false;
        Insets gestures = insets.getInsets(WindowInsets.Type.systemGestures());
        return x < gestures.left || x >= decor.getWidth() - gestures.right;
    }

    private void setFocusable(boolean focusable) {
        web.removeCallbacks(giveFocusBack);
        int flags = params.flags;
        if (focusable) params.flags &= ~WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE;
        else params.flags |= WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE;
        if (flags != params.flags && added) activity.getWindowManager().updateViewLayout(web, params);
    }

    public static WebViewBridge create(Activity activity, long id) {
        return new WebViewBridge(activity, id);
    }

    /** Places the panel at a frame in the activity window's pixels. */
    public void setFrame(int x, int y, int width, int height) {
        params.x = x;
        params.y = y;
        params.width = Math.max(1, width);
        params.height = Math.max(1, height);
        update();
    }

    public void setVisible(boolean isVisible) {
        visible = isVisible;
        update();
    }

    private void update() {
        if (destroyed) return;
        WindowManager manager = activity.getWindowManager();
        boolean show = visible && params.width > 1 && params.height > 1;
        if (show && !added) {
            View decor = activity.getWindow().getDecorView();
            if (decor.getWindowToken() == null) {
                // Not attached yet (an early layout): try again once it is, as post() runs after attaching.
                if (!waitingForWindow) {
                    waitingForWindow = true;
                    decor.post(() -> {
                        waitingForWindow = false;
                        update();
                    });
                }
                return;
            }
            params.token = decor.getWindowToken();
            try {
                manager.addView(web, params);
                added = true;
            } catch (WindowManager.BadTokenException e) {
                added = false;
            }
        } else if (!show && added) {
            manager.removeView(web);
            added = false;
        } else if (added) {
            manager.updateViewLayout(web, params);
        }
    }

    /** Loads a URL with extra HTTP headers, given as a JSON object. */
    public void loadURL(String url, String headersJSON) {
        Map<String, String> headers = new HashMap<>();
        try {
            JSONObject o = new JSONObject(headersJSON);
            for (Iterator<String> keys = o.keys(); keys.hasNext(); ) {
                String key = keys.next();
                headers.put(key, o.getString(key));
            }
        } catch (JSONException ignored) {
            // No headers.
        }
        web.loadUrl(url, headers);
    }

    public void loadURL(String url) {
        web.loadUrl(url);
    }

    public void loadHTML(String html, String baseURL, String mimeType, String encoding) {
        web.loadDataWithBaseURL(baseURL, html, mimeType, encoding, null);
    }

    public void goBack() {
        web.goBack();
    }

    public void goForward() {
        web.goForward();
    }

    public void reload() {
        web.reload();
    }

    public void stopLoading() {
        web.stopLoading();
    }

    public boolean canGoBack() {
        return web.canGoBack();
    }

    public boolean canGoForward() {
        return web.canGoForward();
    }

    public String currentURL() {
        return web.getUrl();
    }

    public void evaluate(String script, long token) {
        web.evaluateJavascript(script, value -> nativeScriptResult(token, value));
    }

    public void setScalesPageToFit(boolean scales) {
        WebSettings settings = web.getSettings();
        settings.setLoadWithOverviewMode(scales);
        settings.setUseWideViewPort(scales);
    }

    public void setMediaPlaybackRequiresUserGesture(boolean requires) {
        web.getSettings().setMediaPlaybackRequiresUserGesture(requires);
    }

    public void destroy() {
        destroyed = true;
        if (added) {
            activity.getWindowManager().removeViewImmediate(web);
            added = false;
        }
        web.destroy();
    }
}
