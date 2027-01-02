package com.soumyamahunt.androidkit;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.pdf.PdfDocument;
import android.graphics.Insets;
import android.graphics.PixelFormat;
import android.net.http.SslError;
import android.os.Handler;
import android.os.Looper;
import android.util.Base64;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.webkit.CookieManager;
import android.webkit.JavascriptInterface;
import android.webkit.JsPromptResult;
import android.webkit.JsResult;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.SslErrorHandler;
import android.webkit.WebBackForwardList;
import android.webkit.WebChromeClient;
import android.webkit.WebHistoryItem;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebStorage;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.net.URI;
import java.net.URISyntaxException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicLong;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * An android.webkit.WebView for UIKit's UIWebView (AndroidJNIServices' Documents.swift). NativeActivity
 * draws UIKit into the activity's surface, so the web view lives in a panel window over the activity's window,
 * at the frame UIKit gives it. The panel takes key focus only while the user touches it, so UIKit's own text
 * fields keep the keyboard otherwise.
 *
 * <p>Navigation events go to {@link #nativeShouldStart} and {@link #nativeEvent} (0 started, 1 finished,
 * 2 failed, 3 committed, 4 renderer gone, 5 window.close()) with the instance's id; script results to
 * {@link #nativeScriptResult}. Back goes to {@link #nativeBack}: keys reach the panel, not the activity, while
 * it has the focus.
 *
 * <p>WebKit's WKWebView also calls {@link #enableScripting}: pages then get an object to post messages with
 * ({@link #nativeMessage}), the app's scripts run in each page ({@link #setUserScripts}), and JavaScript dialogs
 * go to {@link #nativeDialog}, answered through {@link #resolveDialog}. Requests for the URL schemes given to
 * {@link #setInterceptedSchemes} go to {@link #nativeSchemeRequest} and wait for
 * {@link #respondToSchemeTask} or {@link #failSchemeTask}.
 */
public final class WebViewBridge {
    static native boolean nativeShouldStart(long id, String url, int navigationType);
    static native void nativeEvent(long id, int kind, String url, int code, String message);
    static native void nativeScriptResult(long token, String json);
    /** Returns false when the app has nothing to go back to. */
    static native boolean nativeBack(long id);
    static native void nativeMessage(long id, String name, String json);
    /** Returns false to let WebView show its own dialog. */
    static native boolean nativeDialog(long id, int kind, String message, String defaultText, long token);
    static native void nativeSchemeRequest(long id, long task, String url, String method, String headersJSON);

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
    /** The main frame's URL being loaded or shown, to tell its certificate errors from its resources'. */
    private String mainURL;
    /**
     * A certificate error is reported as this minus {@link SslError#getPrimaryError()}, apart from the
     * {@code WebViewClient.ERROR_*} codes; Swift maps both to NSURLError codes.
     */
    private static final int CERTIFICATE_ERROR_BASE = -100;
    /** Longer than a swipe from the screen's edge takes. */
    private static final int BACK_GESTURE_MILLIS = 1000;
    private final Runnable giveFocusBack = () -> setFocusable(false);
    /** The app's scripts for the start and the end of each page, run one by one so one that throws doesn't stop the rest. */
    private List<String> startScripts = new ArrayList<>();
    private List<String> endScripts = new ArrayList<>();
    private boolean scripting;
    private final Handler mainThread = new Handler(Looper.getMainLooper());
    /** Whether the navigation script runs in the current document, and the last link or form it reported. */
    private boolean tracking;
    private String activatedURL;
    private int activatedType;
    private final Map<Long, JsResult> dialogs = new HashMap<>();
    /** The schemes the app serves, lowercased; read on WebView's threads. */
    private final Set<String> interceptedSchemes = new HashSet<>();
    /** Requests for them waiting for the app's answer, by token. */
    private final Map<Long, SchemeTask> schemeTasks = new ConcurrentHashMap<>();
    private static final AtomicLong nextSchemeTask = new AtomicLong(1);
    /** How long a request for one of the app's schemes waits for its answer. */
    private static final long SCHEME_TIMEOUT_SECONDS = 60;
    private long nextDialog = 1;
    /**
     * Set in a page once the start scripts ran in it, so they run once per document. WKWebView sets it too in HTML
     * it loads with the start scripts written in.
     */
    private static final String STARTED_FLAG =
        "(function(){var s=!!window.__androidKitStarted;window.__androidKitStarted=true;return s;})()";

    /** Set in a page once the end scripts ran in it. */
    private static final String ENDED_FLAG =
        "(function(){var s=!!window.__androidKitEnded;window.__androidKitEnded=true;return s;})()";
    /**
     * Reports links clicked and forms submitted, so a navigation with a gesture can be told from one a script
     * started in a tap handler.
     */
    private static final String NAVIGATION_SCRIPT =
        "(function(){var m=window.__androidKitMessages;if(!m||window.__androidKitTracking)return;"
            + "window.__androidKitTracking=true;"
            + "document.addEventListener('click',function(e){var t=e.target;"
            + "var a=t&&t.closest?t.closest('a[href]'):null;if(a&&a.href)m.activated(String(a.href),0);},true);"
            + "document.addEventListener('submit',function(e){var f=e.target;"
            + "if(f&&f.action)m.activated(String(f.action),1);},true);m.tracking();})()";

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
                String url = request.getUrl().toString();
                boolean allowed = nativeShouldStart(WebViewBridge.this.id, url, navigationType(request, url));
                if (allowed) mainURL = url;
                return !allowed;
            }

            @Override
            public void onPageStarted(WebView view, String url, Bitmap favicon) {
                loadFailed = false;
                mainURL = url;
                synchronized (WebViewBridge.this) {
                    tracking = false;
                    activatedURL = null;
                }
                nativeEvent(WebViewBridge.this.id, 0, url, 0, null);
                runStartScripts(null);
            }

            @Override
            public void onPageCommitVisible(WebView view, String url) {
                runStartScripts(null);
                if (!loadFailed) nativeEvent(WebViewBridge.this.id, 3, url, 0, null);
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                if (loadFailed) {
                    // Already reported as a failure (UIWebView's delegate gets didFail, not didFinish).
                    loadFailed = false;
                    return;
                }
                // The end scripts run once per document (WebView finishes fragment changes too), before the
                // finish is reported, as WebKit runs them before its delegate hears of it.
                runEndScripts(() -> nativeEvent(WebViewBridge.this.id, 1, url, 0, null));
            }

            @Override
            public boolean onRenderProcessGone(WebView view, RenderProcessGoneDetail detail) {
                if (!scripting) return false;
                // The WebView is dead: take it off the screen; Swift destroys it and makes another.
                setVisible(false);
                nativeEvent(WebViewBridge.this.id, 4, web.getUrl(), 0, null);
                return true;
            }

            /**
             * A certificate the system doesn't trust: the load is cancelled, as without this method, and a main
             * frame's is reported as a failure (WebView reports it nowhere else, so the load never ended).
             */
            @Override
            public void onReceivedSslError(WebView view, SslErrorHandler handler, SslError error) {
                handler.cancel();
                String url = error.getUrl();
                // The error has the URL as the network stack spells it (a path of "/" added, the host lowercased, a
                // default port left out), which may not be how the app spelled the one it loaded.
                if (url == null || mainURL == null || !canonical(url).equals(canonical(mainURL))) return;
                loadFailed = true;
                nativeEvent(WebViewBridge.this.id, 2, url, CERTIFICATE_ERROR_BASE - error.getPrimaryError(),
                    "The certificate for this server is invalid.");
            }

            /** A request for one of the app's schemes: waits on this WebView thread for the app's answer. */
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                String scheme = request.getUrl().getScheme();
                if (scheme == null) return null;
                synchronized (interceptedSchemes) {
                    if (!interceptedSchemes.contains(scheme.toLowerCase(Locale.ROOT))) return null;
                }
                long token = nextSchemeTask.getAndIncrement();
                SchemeTask task = new SchemeTask();
                schemeTasks.put(token, task);
                String url = request.getUrl().toString();
                String method = request.getMethod();
                Map<String, String> requestHeaders = request.getRequestHeaders();
                String headers = new JSONObject(requestHeaders == null ? new HashMap<String, String>() : requestHeaders).toString();
                mainThread.post(() -> {
                    if (destroyed) failSchemeTask(token);
                    else nativeSchemeRequest(id, token, url, method, headers);
                });
                try {
                    task.done.await(SCHEME_TIMEOUT_SECONDS, TimeUnit.SECONDS);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
                schemeTasks.remove(token);
                // Null (failed or timed out): WebView loads it itself, and fails as for any unknown scheme.
                return task.response;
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

    /** What pages post through {@code window.webkit.messageHandlers}; called on a WebView thread. */
    private final class Messages {
        @JavascriptInterface
        public void post(String name, String json) {
            // Not web.post(): a view that isn't attached (a hidden or zero-sized web view) holds its runnables
            // until it is.
            mainThread.post(() -> {
                if (!destroyed) nativeMessage(id, name, json);
            });
        }

        /** The navigation scripts: a click on a link (0) or a form's submission (1) to a URL, before it starts. */
        @JavascriptInterface
        public void activated(String url, int type) {
            synchronized (WebViewBridge.this) {
                activatedURL = url;
                activatedType = type;
            }
        }

        /** The navigation script runs in this document. */
        @JavascriptInterface
        public void tracking() {
            synchronized (WebViewBridge.this) {
                tracking = true;
            }
        }
    }

    /** Messages, the app's scripts, dialogs and window.close() for WKWebView; from the next load on. */
    @SuppressLint({"JavascriptInterface", "AddJavascriptInterface"})
    public void enableScripting() {
        if (scripting) return;
        scripting = true;
        web.addJavascriptInterface(new Messages(), "__androidKitMessages");
        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onJsAlert(WebView view, String url, String message, JsResult result) {
                return dialog(0, message, null, result);
            }

            @Override
            public boolean onJsConfirm(WebView view, String url, String message, JsResult result) {
                return dialog(1, message, null, result);
            }

            @Override
            public boolean onJsPrompt(WebView view, String url, String message, String defaultValue, JsPromptResult result) {
                return dialog(2, message, defaultValue, result);
            }

            @Override
            public void onCloseWindow(WebView window) {
                nativeEvent(id, 5, web.getUrl(), 0, null);
            }
        });
    }

    private boolean dialog(int kind, String message, String defaultText, JsResult result) {
        long token = nextDialog++;
        dialogs.put(token, result);
        if (nativeDialog(id, kind, message, defaultText, token)) return true;
        dialogs.remove(token);
        return false;
    }

    /** Answers a dialog {@link #nativeDialog} took. */
    public void resolveDialog(long token, boolean accepted, String text) {
        JsResult result = dialogs.remove(token);
        if (result == null) return;
        if (!accepted) result.cancel();
        else if (result instanceof JsPromptResult) ((JsPromptResult) result).confirm(text);
        else result.confirm();
    }

    /** A request for one of the app's schemes, waiting for its answer. */
    private static final class SchemeTask {
        final CountDownLatch done = new CountDownLatch(1);
        volatile WebResourceResponse response;
    }

    /** The schemes, a JSON array of lowercased strings, whose requests go to the app. */
    public void setInterceptedSchemes(String schemesJSON) {
        synchronized (interceptedSchemes) {
            interceptedSchemes.clear();
            interceptedSchemes.addAll(scripts(schemesJSON));
        }
    }

    /** Answers a request {@link #nativeSchemeRequest} reported, with the whole body as base64. */
    public void respondToSchemeTask(long token, int status, String mimeType, String encoding, String headersJSON, String bodyBase64) {
        SchemeTask task = schemeTasks.get(token);
        if (task == null) return;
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
        // WebResourceResponse takes neither redirects nor codes out of range.
        if (status < 100 || status > 599 || (status >= 300 && status < 400)) status = 200;
        byte[] body = bodyBase64 == null ? new byte[0] : Base64.decode(bodyBase64, Base64.NO_WRAP);
        task.response = new WebResourceResponse(mimeType, encoding, status, status == 200 ? "OK" : "Status " + status, headers,
            new ByteArrayInputStream(body));
        task.done.countDown();
    }

    /** Fails a request {@link #nativeSchemeRequest} reported. */
    public void failSchemeTask(long token) {
        SchemeTask task = schemeTasks.get(token);
        if (task != null) task.done.countDown();
    }

    /** The history as JSON: the current index and each item's URL, original URL and title. */
    public String history() {
        WebBackForwardList list = web.copyBackForwardList();
        JSONObject o = new JSONObject();
        JSONArray items = new JSONArray();
        try {
            for (int i = 0; i < list.getSize(); i++) {
                WebHistoryItem item = list.getItemAtIndex(i);
                JSONObject entry = new JSONObject();
                entry.put("url", item.getUrl());
                entry.put("original", item.getOriginalUrl());
                if (item.getTitle() != null) entry.put("title", item.getTitle());
                items.put(entry);
            }
            o.put("index", list.getCurrentIndex());
            o.put("items", items);
        } catch (JSONException ignored) {
            // Never thrown for strings and numbers.
        }
        return o.toString();
    }

    public void goBackOrForward(int steps) {
        historyURL(steps);
        web.goBackOrForward(steps);
    }

    /** The page as shown, as a base64 PNG or one-page PDF; null when the web view has no size. */
    public String capture(boolean pdf) {
        if (web.getWidth() <= 0 || web.getHeight() <= 0) {
            // Not in a window (hidden): lay it out at its frame to draw it.
            if (params.width <= 1 || params.height <= 1) return null;
            web.measure(View.MeasureSpec.makeMeasureSpec(params.width, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(params.height, View.MeasureSpec.EXACTLY));
            web.layout(0, 0, params.width, params.height);
        }
        int width = web.getWidth();
        int height = web.getHeight();
        if (width <= 0 || height <= 0) return null;
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        if (pdf) {
            PdfDocument document = new PdfDocument();
            PdfDocument.Page page = document.startPage(new PdfDocument.PageInfo.Builder(width, height, 1).create());
            web.draw(page.getCanvas());
            document.finishPage(page);
            try {
                document.writeTo(out);
            } catch (IOException e) {
                return null;
            } finally {
                document.close();
            }
        } else {
            Bitmap bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
            web.draw(new Canvas(bitmap));
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out);
            bitmap.recycle();
        }
        return Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP);
    }

    /** The cookies WebView sends to a URL, as a Cookie header's value. */
    public static String cookies(String url) {
        return CookieManager.getInstance().getCookie(url);
    }

    /** Stores a cookie given as a Set-Cookie header's value, as if the URL had set it. */
    public static void setCookie(String url, String value) {
        CookieManager manager = CookieManager.getInstance();
        manager.setCookie(url, value);
        manager.flush();
    }

    public static void removeAllCookies() {
        CookieManager manager = CookieManager.getInstance();
        manager.removeAllCookies(null);
        manager.flush();
    }

    public static boolean acceptsCookies() {
        return CookieManager.getInstance().acceptCookie();
    }

    public static void setAcceptsCookies(boolean accepts) {
        CookieManager.getInstance().setAcceptCookie(accepts);
    }

    /** Deletes the web storage of one origin, or of all of them for null. */
    public static void deleteWebStorage(String origin) {
        if (origin == null) WebStorage.getInstance().deleteAllData();
        else WebStorage.getInstance().deleteOrigin(origin);
    }

    /** Empties the HTTP cache all of the app's web views share. */
    public static void clearCache(Activity activity) {
        WebView web = new WebView(activity);
        web.clearCache(true);
        web.destroy();
    }

    /** Sets the scripts, each list a JSON array of strings. */
    public void setUserScripts(String atStartJSON, String atEndJSON) {
        startScripts = scripts(atStartJSON);
        endScripts = scripts(atEndJSON);
    }

    private static List<String> scripts(String json) {
        List<String> list = new ArrayList<>();
        try {
            JSONArray array = new JSONArray(json);
            for (int i = 0; i < array.length(); i++) list.add(array.getString(i));
        } catch (JSONException ignored) {
            // None.
        }
        return list;
    }

    /**
     * linkClicked (0) for a link the user clicked, formSubmitted (1) for a form submitted, other (5) for the rest.
     * Without the navigation script (UIWebView, or a page it hasn't reached yet) every navigation with a gesture
     * is a link clicked.
     */
    private synchronized int navigationType(WebResourceRequest request, String url) {
        if (request.isRedirect() || !request.hasGesture()) return 5;
        if (!scripting || !tracking) return 0;
        String activated = activatedURL;
        if (activated == null) return 5;
        activatedURL = null;
        if (activatedType == 0) return withoutFragment(activated).equals(withoutFragment(url)) ? 0 : 5;
        // A GET form's URL is its action with the form's fields as the query.
        return withoutQuery(activated).equals(withoutQuery(url)) ? 1 : 5;
    }

    private static String withoutFragment(String url) {
        int hash = url.indexOf('#');
        return hash < 0 ? url : url.substring(0, hash);
    }

    /**
     * The URL without its fragment, with its scheme and host lowercased, a default port left out and an empty
     * path made "/", as the network stack reports it; the URL as it is when it isn't a hierarchical one.
     */
    static String canonical(String url) {
        String base = withoutFragment(url);
        try {
            URI uri = new URI(base);
            String scheme = uri.getScheme();
            String host = uri.getHost();
            if (scheme == null || host == null) return base;
            scheme = scheme.toLowerCase(Locale.ROOT);
            int port = uri.getPort();
            if ((port == 443 && scheme.equals("https")) || (port == 80 && scheme.equals("http"))) port = -1;
            String path = uri.getRawPath();
            String query = uri.getRawQuery();
            String user = uri.getRawUserInfo();
            return scheme + "://" + (user == null ? "" : user + "@") + host.toLowerCase(Locale.ROOT)
                + (port < 0 ? "" : ":" + port) + (path == null || path.isEmpty() ? "/" : path)
                + (query == null ? "" : "?" + query);
        } catch (URISyntaxException e) {
            return base;
        }
    }

    private static String withoutQuery(String url) {
        String base = withoutFragment(url);
        int query = base.indexOf('?');
        return query < 0 ? base : base.substring(0, query);
    }

    /** Runs the start scripts if needed, then the end scripts unless they already ran in this document, then {@code then}. */
    private void runEndScripts(Runnable then) {
        runStartScripts(() -> {
            if (endScripts.isEmpty()) {
                then.run();
                return;
            }
            List<String> scripts = endScripts;
            web.evaluateJavascript(ENDED_FLAG, ended -> {
                if (destroyed) return;
                if (!"true".equals(ended)) {
                    for (String script : scripts) web.evaluateJavascript(script, null);
                }
                // Scripts run in order, so this one's result comes once the end scripts ran.
                web.evaluateJavascript("0", done -> {
                    if (!destroyed) then.run();
                });
            });
        });
    }

    /** Runs the start scripts unless they already ran in the current document, then {@code then}. */
    private void runStartScripts(Runnable then) {
        if (destroyed) return;
        if (scripting) web.evaluateJavascript(NAVIGATION_SCRIPT, null);
        if (startScripts.isEmpty()) {
            if (then != null) then.run();
            return;
        }
        List<String> scripts = startScripts;
        web.evaluateJavascript(STARTED_FLAG, started -> {
            if (destroyed) return;
            if (!"true".equals(started)) {
                for (String script : scripts) web.evaluateJavascript(script, null);
            }
            if (then != null) then.run();
        });
    }

    public String title() {
        return web.getTitle();
    }

    public void setUserAgent(String userAgent) {
        web.getSettings().setUserAgentString(userAgent);
    }

    public void setAllowsFileAccess(boolean allows) {
        web.getSettings().setAllowFileAccess(allows);
    }

    /**
     * WKPreferences' and WKWebpagePreferences' page settings: whether pages run JavaScript, the smallest font size
     * in CSS pixels (0 keeps the web view's own minimum), and Safe Browsing's warnings.
     */
    @SuppressLint("SetJavaScriptEnabled")
    public void applySettings(boolean javaScript, int minimumFontSize, boolean safeBrowsing) {
        WebSettings settings = web.getSettings();
        if (settings.getJavaScriptEnabled() != javaScript) settings.setJavaScriptEnabled(javaScript);
        settings.setMinimumFontSize(minimumFontSize > 0 ? minimumFontSize : DEFAULT_MINIMUM_FONT_SIZE);
        settings.setSafeBrowsingEnabled(safeBrowsing);
    }

    /** WebSettings' own minimum font size. */
    private static final int DEFAULT_MINIMUM_FONT_SIZE = 8;

    public static void setInspectable(boolean inspectable) {
        WebView.setWebContentsDebuggingEnabled(inspectable);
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
        mainURL = url;
        web.loadUrl(url, headers);
    }

    public void loadURL(String url) {
        mainURL = url;
        web.loadUrl(url);
    }

    public void loadHTML(String html, String baseURL, String mimeType, String encoding) {
        web.loadDataWithBaseURL(baseURL, html, mimeType, encoding, null);
    }

    public void goBack() {
        historyURL(-1);
        web.goBack();
    }

    public void goForward() {
        historyURL(1);
        web.goForward();
    }

    /** The main frame's URL becomes that of the history item {@code offset} from the current one. */
    private void historyURL(int offset) {
        WebBackForwardList list = web.copyBackForwardList();
        int index = list.getCurrentIndex() + offset;
        if (index < 0 || index >= list.getSize()) return;
        WebHistoryItem item = list.getItemAtIndex(index);
        if (item != null && item.getUrl() != null) mainURL = item.getUrl();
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
        mainThread.removeCallbacksAndMessages(null);
        for (JsResult result : dialogs.values()) result.cancel();
        dialogs.clear();
        for (SchemeTask task : schemeTasks.values()) task.done.countDown();
        if (added) {
            activity.getWindowManager().removeViewImmediate(web);
            added = false;
        }
        web.destroy();
    }
}
