package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.graphics.PixelFormat;
import android.graphics.SurfaceTexture;
import android.view.Gravity;
import android.view.Surface;
import android.view.TextureView;
import android.view.View;
import android.view.WindowManager;

/**
 * The surface a GLKit GLKView shows its OpenGL ES drawing in (AndroidJNIServices' GLSurfaces.swift). NativeActivity
 * draws UIKit into the activity's surface, so the drawing goes to a TextureView in a panel window over the activity's
 * window, at the frame the view gives it, as PlayerBridge places videos. The panel takes no touches, which reach
 * UIKit's views under it. Swift draws into the surface with EGL on the main thread.
 *
 * <p>{@link #nativeSurface} gets the instance's id and the Surface once it exists, and null just before it goes
 * away (the Surface stays valid until that call returns); {@link #nativeSize} gets its size when it changes.
 */
public final class GLSurfaceBridge implements TextureView.SurfaceTextureListener {
    static native void nativeSurface(long id, Surface surface);

    static native void nativeSize(long id, int width, int height);

    private final Activity activity;
    private final long id;
    private final TextureView view;
    private final WindowManager.LayoutParams params;
    private Surface surface;
    private boolean added;
    private boolean visible;
    private boolean waitingForWindow;
    private boolean destroyed;

    private GLSurfaceBridge(Activity activity, long id) {
        this.activity = activity;
        this.id = id;
        view = new TextureView(activity);
        view.setSurfaceTextureListener(this);
        view.setOpaque(false);
        params = new WindowManager.LayoutParams(1, 1, WindowManager.LayoutParams.TYPE_APPLICATION_PANEL,
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.START;
        params.setTitle("GLKView");
    }

    public static GLSurfaceBridge create(Activity activity, long id) {
        return new GLSurfaceBridge(activity, id);
    }

    // MARK: Placement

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
                manager.addView(view, params);
                added = true;
            } catch (WindowManager.BadTokenException e) {
                added = false;
            }
        } else if (!show && added) {
            manager.removeView(view);
            added = false;
        } else if (added) {
            manager.updateViewLayout(view, params);
        }
    }

    // MARK: Surface

    @Override
    public void onSurfaceTextureAvailable(SurfaceTexture texture, int width, int height) {
        if (destroyed) return;
        surface = new Surface(texture);
        nativeSurface(id, surface);
        nativeSize(id, width, height);
    }

    @Override
    public void onSurfaceTextureSizeChanged(SurfaceTexture texture, int width, int height) {
        if (!destroyed) nativeSize(id, width, height);
    }

    @Override
    public boolean onSurfaceTextureDestroyed(SurfaceTexture texture) {
        releaseSurface();
        return true;
    }

    @Override
    public void onSurfaceTextureUpdated(SurfaceTexture texture) {}

    private void releaseSurface() {
        if (surface == null) return;
        if (!destroyed) nativeSurface(id, null);
        surface.release();
        surface = null;
    }

    /** Swift lets go of the surface before it calls this, so no more native calls come. */
    public void destroy() {
        destroyed = true;
        releaseSurface();
        if (added) {
            activity.getWindowManager().removeViewImmediate(view);
            added = false;
        }
    }
}
