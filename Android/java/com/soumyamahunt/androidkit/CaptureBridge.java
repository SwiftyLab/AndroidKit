package com.soumyamahunt.androidkit;

import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.ImageFormat;
import android.graphics.Matrix;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.SurfaceTexture;
import android.hardware.camera2.CameraAccessException;
import android.hardware.camera2.CameraCaptureSession;
import android.hardware.camera2.CameraCharacteristics;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.CameraManager;
import android.hardware.camera2.CameraMetadata;
import android.hardware.camera2.CaptureFailure;
import android.hardware.camera2.CaptureRequest;
import android.hardware.camera2.CaptureResult;
import android.hardware.camera2.TotalCaptureResult;
import android.hardware.camera2.params.ColorSpaceTransform;
import android.hardware.camera2.params.MeteringRectangle;
import android.hardware.camera2.params.OutputConfiguration;
import android.hardware.camera2.params.RggbChannelVector;
import android.hardware.camera2.params.SessionConfiguration;
import android.hardware.camera2.params.StreamConfigurationMap;
import android.media.Image;
import android.media.ImageReader;
import android.media.MediaRecorder;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.StatFs;
import android.os.SystemClock;
import android.os.storage.StorageManager;
import android.os.storage.StorageVolume;
import android.util.Range;
import android.util.Rational;
import android.util.Size;
import android.util.SizeF;
import android.view.Display;
import android.view.Gravity;
import android.view.Surface;
import android.view.TextureView;
import android.view.View;
import android.view.WindowManager;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * The cameras for AVFoundation's capture classes (AndroidJNIServices' Capture.swift), through Camera2. The static
 * methods list the cameras and switch the torch; an instance is one session: a camera streaming into a TextureView
 * in a panel window over the activity's window (placed as PlayerBridge places video), a JPEG ImageReader for
 * photos, and a MediaRecorder while recording. Everything runs on the main thread; files are written on a worker.
 *
 * <p>Events go to {@link #nativeEvent} with the instance's id: 0 started (preview width and height), 1 failed
 * (error code, message), 2 disconnected, 3 shutter (token), 4 photo finished (token, 1 if written, else the
 * message), 5 recording started, 6 recording finished (1 if it worked, else the message), 7 the frame state (the
 * focus, exposure and white balance states in bits 0, 1 and 2, the sensitivity, and the exposure time in
 * nanoseconds, focus distance, aperture, red, green and blue gains, timestamp in seconds, and, while white balance
 * is locked, the red and blue gains that would make the preview's average grey, as text), sent when it changes, at
 * most ten times a second, and 8 a one-shot control settled (focus, exposure and white balance in bits 0, 1 and 2).
 */
public final class CaptureBridge implements TextureView.SurfaceTextureListener {
    static native void nativeEvent(long id, int kind, int a, int b, String text);

    private static final ExecutorService worker = Executors.newSingleThreadExecutor();
    private static final Handler main = new Handler(Looper.getMainLooper());

    private final Activity activity;
    private final long id;
    private final CameraManager manager;
    private final TextureView view;
    private final WindowManager.LayoutParams params;
    private boolean added, visible, waitingForWindow, destroyed;
    private int scaling;

    private String cameraId;
    private CameraCharacteristics characteristics;
    private CameraDevice device;
    private CameraCaptureSession session;
    private int generation;
    private Size previewSize;
    private Size photoSize;
    private ImageReader jpegReader;
    private Surface viewSurface;
    private SurfaceTexture offscreen;
    private Surface offscreenSurface;
    private boolean reportedStart;
    private final ArrayDeque<Object[]> pendingPhotos = new ArrayDeque<>();

    private MediaRecorder recorder;
    private boolean recording, recorderStarted;

    private float zoom = 1;
    private boolean torch;
    private int focusMode = 2, exposureMode = 2;
    private float focusX = 0.5f, focusY = 0.5f, exposureX = 0.5f, exposureY = 0.5f, bias;
    private long manualExposureNs;
    private int manualISO;
    private float manualFocus = -1;
    private int whiteBalanceMode = 2;
    private float gainRed = 1, gainGreen = 1, gainBlue = 1;
    private ColorSpaceTransform lastTransform;
    private int fpsMin, fpsMax;
    private float aperture;
    private float recordLatitude, recordLongitude;
    private boolean hasRecordLocation;
    /** One-shot focus, exposure and white balance waiting to settle, and when they started. */
    private boolean focusOnce, exposureOnce, whiteBalanceOnce;
    private int onceResults;
    private long onceStart;
    private long lastGrayTime;
    private float grayRed, grayBlue;
    private int photoWidth, photoHeight;
    private String lastState;
    private long lastStateTime;

    private CaptureBridge(Activity activity, long id) {
        this.activity = activity;
        this.id = id;
        manager = (CameraManager) activity.getSystemService(Context.CAMERA_SERVICE);
        view = new TextureView(activity);
        view.setSurfaceTextureListener(this);
        view.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> applyTransform());
        params = new WindowManager.LayoutParams(1, 1, WindowManager.LayoutParams.TYPE_APPLICATION_PANEL,
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.OPAQUE);
        params.gravity = Gravity.TOP | Gravity.START;
        params.setTitle("AVCaptureVideoPreviewLayer");
    }

    public static CaptureBridge create(Activity activity, long id) {
        return new CaptureBridge(activity, id);
    }

    // MARK: The cameras

    /** Whether the device has a microphone. */
    public static boolean hasMicrophone(Activity activity) {
        return activity.getPackageManager().hasSystemFeature(PackageManager.FEATURE_MICROPHONE);
    }

    private static JSONArray sizes(Size[] sizes) {
        JSONArray array = new JSONArray();
        if (sizes == null) return array;
        Size[] sorted = sizes.clone();
        Arrays.sort(sorted, (a, b) -> Long.compare((long) b.getWidth() * b.getHeight(), (long) a.getWidth() * a.getHeight()));
        for (Size s : sorted) {
            array.put(s.getWidth());
            array.put(s.getHeight());
        }
        return array;
    }

    private static JSONArray floats(float[] values) throws JSONException {
        JSONArray array = new JSONArray();
        if (values != null) for (float v : values) array.put((double) v);
        return array;
    }

    private static boolean contains(int[] values, int value) {
        if (values == null) return false;
        for (int v : values) if (v == value) return true;
        return false;
    }

    /** The cameras as a JSON array of objects; empty when CameraManager fails. */
    public static String cameras(Activity activity) {
        CameraManager manager = (CameraManager) activity.getSystemService(Context.CAMERA_SERVICE);
        JSONArray result = new JSONArray();
        if (manager == null) return result.toString();
        try {
            for (String cid : manager.getCameraIdList()) {
                CameraCharacteristics c = manager.getCameraCharacteristics(cid);
                JSONObject o = new JSONObject();
                o.put("id", cid);
                Integer facing = c.get(CameraCharacteristics.LENS_FACING);
                o.put("facing", facing == null ? 2 : facing == CameraMetadata.LENS_FACING_FRONT ? 1
                    : facing == CameraMetadata.LENS_FACING_BACK ? 0 : 2);
                Integer orientation = c.get(CameraCharacteristics.SENSOR_ORIENTATION);
                o.put("orientation", orientation == null ? 0 : orientation);
                Boolean flash = c.get(CameraCharacteristics.FLASH_INFO_AVAILABLE);
                o.put("flash", flash != null && flash);
                o.put("focal", floats(c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)));
                o.put("apertures", floats(c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_APERTURES)));
                SizeF sensor = c.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE);
                if (sensor != null) {
                    o.put("sensorWidth", (double) sensor.getWidth());
                    o.put("sensorHeight", (double) sensor.getHeight());
                }
                Range<Float> zoomRange = c.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE);
                Float digital = c.get(CameraCharacteristics.SCALER_AVAILABLE_MAX_DIGITAL_ZOOM);
                o.put("maxZoom", zoomRange != null ? (double) zoomRange.getUpper() : digital != null ? (double) digital : 1.0);
                Float focus = c.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE);
                o.put("minFocus", focus == null ? 0.0 : (double) focus);
                int[] af = c.get(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES);
                o.put("autoFocus", contains(af, CameraMetadata.CONTROL_AF_MODE_AUTO));
                Range<Integer> ae = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE);
                Rational step = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP);
                if (ae != null && step != null) {
                    o.put("minBias", ae.getLower() * step.doubleValue());
                    o.put("maxBias", ae.getUpper() * step.doubleValue());
                }
                Range<Integer> iso = c.get(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE);
                if (iso != null) {
                    o.put("minISO", iso.getLower());
                    o.put("maxISO", iso.getUpper());
                }
                Range<Long> exposure = c.get(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE);
                if (exposure != null) {
                    o.put("minExposure", exposure.getLower() / 1e9);
                    o.put("maxExposure", exposure.getUpper() / 1e9);
                }
                StreamConfigurationMap map = c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP);
                if (map != null) {
                    o.put("photo", sizes(map.getOutputSizes(ImageFormat.JPEG)));
                    o.put("video", sizes(map.getOutputSizes(MediaRecorder.class)));
                }
                JSONArray fps = new JSONArray();
                Range<Integer>[] ranges = c.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES);
                if (ranges != null) {
                    for (Range<Integer> r : ranges) {
                        fps.put(r.getLower());
                        fps.put(r.getUpper());
                    }
                }
                o.put("fps", fps);
                int torchLevels = flash != null && flash ? 1 : 0;
                if (torchLevels > 0 && Build.VERSION.SDK_INT >= 33) {
                    Integer max = c.get(CameraCharacteristics.FLASH_INFO_STRENGTH_MAXIMUM_LEVEL);
                    if (max != null && max > 1) torchLevels = max;
                }
                o.put("torchLevels", torchLevels);
                int[] ois = c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION);
                int[] vs = c.get(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES);
                o.put("stabilization", contains(ois, CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_ON)
                    || contains(vs, CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_ON));
                JSONArray physical = new JSONArray();
                for (String p : c.getPhysicalCameraIds()) physical.put(p);
                o.put("physical", physical);
                int[] capabilities = c.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES);
                o.put("manualSensor", contains(capabilities, CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR));
                o.put("manualPostProcessing", contains(capabilities, CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_POST_PROCESSING));
                o.put("poseTranslation", floats(c.get(CameraCharacteristics.LENS_POSE_TRANSLATION)));
                o.put("poseRotation", floats(c.get(CameraCharacteristics.LENS_POSE_ROTATION)));
                result.put(o);
            }
        } catch (CameraAccessException | JSONException | RuntimeException e) {
            // Whatever was listed.
        }
        return result.toString();
    }

    /**
     * The removable storage volumes (SD cards, USB drives) as a JSON array of objects: the volume's UUID, its
     * description, state, the app's own folder on it (writable without a permission) and its free and total bytes.
     */
    public static String storageVolumes(Activity activity) {
        JSONArray result = new JSONArray();
        StorageManager storage = activity.getSystemService(StorageManager.class);
        if (storage == null) return result.toString();
        try {
            for (File dir : activity.getExternalFilesDirs(null)) {
                if (dir == null) continue;
                StorageVolume volume = storage.getStorageVolume(dir);
                if (volume == null || volume.isPrimary() || !volume.isRemovable()) continue;
                JSONObject o = new JSONObject();
                o.put("uuid", volume.getUuid() == null ? "" : volume.getUuid());
                o.put("name", volume.getDescription(activity));
                o.put("state", volume.getState());
                o.put("path", dir.getAbsolutePath());
                StatFs fs = new StatFs(dir.getAbsolutePath());
                o.put("free", fs.getAvailableBytes());
                o.put("total", fs.getTotalBytes());
                result.put(o);
            }
        } catch (JSONException | RuntimeException e) {
            // Whatever was listed.
        }
        return result.toString();
    }

    /** Turns a camera's torch on (at a level in 0...1, Android 13 and later) or off while no app uses the camera. */
    public static boolean setTorchMode(Activity activity, String cid, boolean on, float level) {
        CameraManager manager = (CameraManager) activity.getSystemService(Context.CAMERA_SERVICE);
        if (manager == null) return false;
        try {
            if (on && Build.VERSION.SDK_INT >= 33 && level < 1) {
                Integer max = manager.getCameraCharacteristics(cid).get(CameraCharacteristics.FLASH_INFO_STRENGTH_MAXIMUM_LEVEL);
                if (max != null && max > 1) {
                    manager.turnOnTorchWithStrengthLevel(cid, Math.max(1, Math.round(level * max)));
                    return true;
                }
            }
            manager.setTorchMode(cid, on);
            return true;
        } catch (CameraAccessException | RuntimeException e) {
            return false;
        }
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
        WindowManager windows = activity.getWindowManager();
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
                windows.addView(view, params);
                added = true;
            } catch (WindowManager.BadTokenException e) {
                added = false;
            }
        } else if (!show && added) {
            windows.removeView(view);
            added = false;
        } else if (added) {
            windows.updateViewLayout(view, params);
        }
    }

    /** 0 aspect fit, 1 aspect fill, 2 stretch. */
    public void setScaling(int mode) {
        if (scaling == mode) return;
        scaling = mode;
        applyTransform();
    }

    private int displayRotation() {
        Display display = activity.getDisplay();
        return display == null ? 0 : display.getRotation() * 90;
    }

    /** The texture is stretched to the view after its own rotation for the sensor; undo that and fit or fill. */
    private void applyTransform() {
        int w = view.getWidth(), h = view.getHeight();
        Matrix m = new Matrix();
        if (w > 0 && h > 0 && previewSize != null && characteristics != null) {
            Integer sensor = characteristics.get(CameraCharacteristics.SENSOR_ORIENTATION);
            boolean sideways = sensor != null && sensor % 180 != 0;
            float cw = sideways ? previewSize.getHeight() : previewSize.getWidth();
            float ch = sideways ? previewSize.getWidth() : previewSize.getHeight();
            int rotation = displayRotation();
            float dw = rotation % 180 == 0 ? cw : ch, dh = rotation % 180 == 0 ? ch : cw;
            float cx = w / 2f, cy = h / 2f;
            m.setScale(cw / w, ch / h, cx, cy);
            if (rotation != 0) m.postRotate(-rotation, cx, cy);
            if (scaling == 2) {
                m.postScale(w / dw, h / dh, cx, cy);
            } else {
                float k = scaling == 1 ? Math.max(w / dw, h / dh) : Math.min(w / dw, h / dh);
                m.postScale(k, k, cx, cy);
            }
        }
        view.setTransform(m);
    }

    // MARK: Surfaces

    @Override
    public void onSurfaceTextureAvailable(SurfaceTexture texture, int width, int height) {
        if (previewSize != null) texture.setDefaultBufferSize(previewSize.getWidth(), previewSize.getHeight());
        viewSurface = new Surface(texture);
        applyTransform();
        if (device != null) configure();
    }

    @Override
    public void onSurfaceTextureSizeChanged(SurfaceTexture texture, int width, int height) {
        applyTransform();
    }

    @Override
    public boolean onSurfaceTextureDestroyed(SurfaceTexture texture) {
        Surface old = viewSurface;
        viewSurface = null;
        if (device != null) configure();
        if (old != null) old.release();
        return true;
    }

    @Override
    public void onSurfaceTextureUpdated(SurfaceTexture texture) {}

    private Surface previewSurface() {
        if (viewSurface != null) return viewSurface;
        if (offscreen == null && previewSize != null) {
            offscreen = new SurfaceTexture(false);
            offscreen.setDefaultBufferSize(previewSize.getWidth(), previewSize.getHeight());
            offscreenSurface = new Surface(offscreen);
        }
        return offscreenSurface;
    }

    // MARK: The session

    private static Size choose(Size[] sizes, int width, int height, long maxArea, Size aspect) {
        if (sizes == null || sizes.length == 0) return null;
        Size best = null;
        long target = (long) width * height;
        for (Size s : sizes) {
            long area = (long) s.getWidth() * s.getHeight();
            if (maxArea > 0 && area > maxArea) continue;
            if (aspect != null && (long) s.getWidth() * aspect.getHeight() != (long) s.getHeight() * aspect.getWidth()) continue;
            if (best == null) {
                best = s;
                continue;
            }
            long bestArea = (long) best.getWidth() * best.getHeight();
            if (target > 0 ? Math.abs(area - target) < Math.abs(bestArea - target) : area > bestArea) best = s;
        }
        if (best == null && aspect != null) return choose(sizes, width, height, maxArea, null);
        if (best == null) best = sizes[sizes.length - 1];
        return best;
    }

    /** Opens the camera and streams at about the size (0 for up to 1080p); reports started or failed. */
    public void start(String cid, int width, int height) {
        if (destroyed) return;
        stop();
        try {
            characteristics = manager.getCameraCharacteristics(cid);
        } catch (CameraAccessException | RuntimeException e) {
            nativeEvent(id, 1, -1, 0, "No camera " + cid);
            return;
        }
        cameraId = cid;
        StreamConfigurationMap map = characteristics.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP);
        if (map == null) {
            nativeEvent(id, 1, -1, 0, "The camera has no stream configurations");
            return;
        }
        Size[] previews = map.getOutputSizes(SurfaceTexture.class);
        previewSize = choose(previews, width, height, 1920L * 1080, width > 0 && height > 0 ? new Size(width, height) : new Size(16, 9));
        Size[] jpegs = map.getOutputSizes(ImageFormat.JPEG);
        photoSize = photoWidth > 0 && photoHeight > 0
            ? choose(jpegs, photoWidth, photoHeight, (long) photoWidth * photoHeight, null)
            : choose(jpegs, 0, 0, 0, previewSize);
        if (previewSize == null || photoSize == null) {
            nativeEvent(id, 1, -1, 0, "The camera has no preview or JPEG sizes");
            return;
        }
        SurfaceTexture texture = view.getSurfaceTexture();
        if (texture != null) texture.setDefaultBufferSize(previewSize.getWidth(), previewSize.getHeight());
        applyTransform();
        jpegReader = ImageReader.newInstance(photoSize.getWidth(), photoSize.getHeight(), ImageFormat.JPEG, 2);
        jpegReader.setOnImageAvailableListener(this::photoAvailable, main);
        reportedStart = false;
        final int opening = ++generation;
        try {
            manager.openCamera(cid, new CameraDevice.StateCallback() {
                @Override
                public void onOpened(CameraDevice camera) {
                    if (opening != generation || destroyed) {
                        camera.close();
                        return;
                    }
                    device = camera;
                    configure();
                }

                @Override
                public void onDisconnected(CameraDevice camera) {
                    camera.close();
                    if (opening != generation) return;
                    device = null;
                    session = null;
                    nativeEvent(id, 2, 0, 0, null);
                }

                @Override
                public void onError(CameraDevice camera, int error) {
                    camera.close();
                    if (opening != generation) return;
                    device = null;
                    session = null;
                    nativeEvent(id, 1, error, 0, "Camera error " + error);
                }
            }, main);
        } catch (CameraAccessException | SecurityException | IllegalArgumentException e) {
            nativeEvent(id, 1, -1, 0, String.valueOf(e.getMessage()));
        }
    }

    /** (Re)creates the capture session for the current surfaces. */
    private void configure() {
        if (device == null) return;
        if (session != null) {
            session.close();
            session = null;
        }
        Surface preview = previewSurface();
        List<OutputConfiguration> outputs = new ArrayList<>();
        if (preview != null) outputs.add(new OutputConfiguration(preview));
        if (recording && recorder != null) outputs.add(new OutputConfiguration(recorder.getSurface()));
        else if (jpegReader != null) outputs.add(new OutputConfiguration(jpegReader.getSurface()));
        final CameraDevice camera = device;
        final int configuring = generation;
        try {
            camera.createCaptureSession(new SessionConfiguration(SessionConfiguration.SESSION_REGULAR, outputs,
                activity.getMainExecutor(), new CameraCaptureSession.StateCallback() {
                    @Override
                    public void onConfigured(CameraCaptureSession made) {
                        if (configuring != generation || camera != device) {
                            made.close();
                            return;
                        }
                        session = made;
                        repeat();
                        if (recording && recorder != null && !recorderStarted) {
                            try {
                                recorder.start();
                                recorderStarted = true;
                                nativeEvent(id, 5, 0, 0, null);
                            } catch (RuntimeException e) {
                                finishRecording("Couldn't start recording: " + e.getMessage());
                            }
                        }
                        if (!reportedStart) {
                            reportedStart = true;
                            nativeEvent(id, 0, previewSize.getWidth(), previewSize.getHeight(), null);
                        }
                    }

                    @Override
                    public void onConfigureFailed(CameraCaptureSession made) {
                        if (configuring != generation) return;
                        if (recording) finishRecording("The camera couldn't record at this size");
                        else nativeEvent(id, 1, -1, 0, "The camera couldn't be configured");
                    }
                }));
        } catch (CameraAccessException | RuntimeException e) {
            nativeEvent(id, 1, -1, 0, String.valueOf(e.getMessage()));
        }
    }

    private MeteringRectangle[] region(float x, float y) {
        Rect active = characteristics.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE);
        if (active == null) return null;
        int w = Math.max(1, active.width() / 10), h = Math.max(1, active.height() / 10);
        int cx = active.left + Math.round(Math.max(0, Math.min(1, x)) * active.width());
        int cy = active.top + Math.round(Math.max(0, Math.min(1, y)) * active.height());
        int left = Math.max(active.left, Math.min(active.right - w, cx - w / 2));
        int top = Math.max(active.top, Math.min(active.bottom - h, cy - h / 2));
        return new MeteringRectangle[] { new MeteringRectangle(left, top, w, h, MeteringRectangle.METERING_WEIGHT_MAX - 1) };
    }

    private void apply(CaptureRequest.Builder b, boolean still) {
        b.set(CaptureRequest.CONTROL_MODE, CameraMetadata.CONTROL_MODE_AUTO);
        b.set(CaptureRequest.CONTROL_ZOOM_RATIO, zoom);
        Integer maxAF = characteristics.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AF);
        Integer maxAE = characteristics.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AE);
        int[] af = characteristics.get(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES);
        if (manualFocus >= 0 && contains(af, CameraMetadata.CONTROL_AF_MODE_OFF)) {
            b.set(CaptureRequest.CONTROL_AF_MODE, CameraMetadata.CONTROL_AF_MODE_OFF);
            b.set(CaptureRequest.LENS_FOCUS_DISTANCE, manualFocus);
        } else if (focusMode == 2 && contains(af, recording ? CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_VIDEO : CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_PICTURE)) {
            b.set(CaptureRequest.CONTROL_AF_MODE, recording ? CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_VIDEO : CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_PICTURE);
        } else if (contains(af, CameraMetadata.CONTROL_AF_MODE_AUTO)) {
            b.set(CaptureRequest.CONTROL_AF_MODE, CameraMetadata.CONTROL_AF_MODE_AUTO);
        }
        if (maxAF != null && maxAF > 0 && focusMode != 2) b.set(CaptureRequest.CONTROL_AF_REGIONS, region(focusX, focusY));
        if (maxAE != null && maxAE > 0 && exposureMode != 2) b.set(CaptureRequest.CONTROL_AE_REGIONS, region(exposureX, exposureY));
        b.set(CaptureRequest.CONTROL_AE_LOCK, exposureMode == 0 && !still);
        Rational step = characteristics.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP);
        Range<Integer> range = characteristics.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE);
        if (step != null && range != null && step.doubleValue() > 0) {
            b.set(CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION, range.clamp((int) Math.round(bias / step.doubleValue())));
        }
        if (manualExposureNs > 0 && manualISO > 0) {
            b.set(CaptureRequest.CONTROL_AE_MODE, CameraMetadata.CONTROL_AE_MODE_OFF);
            b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, manualExposureNs);
            b.set(CaptureRequest.SENSOR_SENSITIVITY, manualISO);
            if (aperture > 0) b.set(CaptureRequest.LENS_APERTURE, aperture);
        } else {
            b.set(CaptureRequest.CONTROL_AE_MODE, CameraMetadata.CONTROL_AE_MODE_ON);
        }
        Range<Integer> fps = fpsRange();
        if (fps != null) b.set(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, fps);
        if (whiteBalanceMode == 1) {
            b.set(CaptureRequest.CONTROL_AWB_MODE, CameraMetadata.CONTROL_AWB_MODE_OFF);
            b.set(CaptureRequest.COLOR_CORRECTION_MODE, CameraMetadata.COLOR_CORRECTION_MODE_TRANSFORM_MATRIX);
            b.set(CaptureRequest.COLOR_CORRECTION_GAINS, new RggbChannelVector(gainRed, gainGreen, gainGreen, gainBlue));
            b.set(CaptureRequest.COLOR_CORRECTION_TRANSFORM, lastTransform != null ? lastTransform
                : new ColorSpaceTransform(new int[] { 1, 1, 0, 1, 0, 1, 0, 1, 1, 1, 0, 1, 0, 1, 0, 1, 1, 1 }));
        } else {
            // 0 locked, 2 continuous, 3 until it settles (then 0).
            b.set(CaptureRequest.CONTROL_AWB_MODE, CameraMetadata.CONTROL_AWB_MODE_AUTO);
            b.set(CaptureRequest.CONTROL_AWB_LOCK, whiteBalanceMode == 0);
        }
        b.set(CaptureRequest.FLASH_MODE, torch ? CameraMetadata.FLASH_MODE_TORCH : CameraMetadata.FLASH_MODE_OFF);
    }

    /**
     * The narrowest of the camera's frame rate ranges that holds the one asked for (the auto-exposure then keeps to
     * it), else the closest; null for the camera's default.
     */
    private Range<Integer> fpsRange() {
        if (fpsMax <= 0 || characteristics == null) return null;
        Range<Integer>[] ranges = characteristics.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES);
        if (ranges == null) return null;
        Range<Integer> best = null;
        long bestScore = Long.MAX_VALUE;
        for (Range<Integer> r : ranges) {
            boolean holds = r.getLower() <= fpsMin && r.getUpper() >= fpsMax;
            long score = holds ? (r.getUpper() - r.getLower())
                : 1_000_000L + Math.abs(r.getUpper() - fpsMax) * 4L + Math.abs(r.getLower() - fpsMin);
            if (score < bestScore) {
                best = r;
                bestScore = score;
            }
        }
        return best;
    }

    private final CameraCaptureSession.CaptureCallback results = new CameraCaptureSession.CaptureCallback() {
        @Override
        public void onCaptureCompleted(CameraCaptureSession s, CaptureRequest request, TotalCaptureResult result) {
            frameState(result);
        }
    };

    /** Whether a one-shot control has had time to start: a few results and 100 ms since it was asked for. */
    private boolean onceStarted() {
        return onceResults >= 3 && SystemClock.uptimeMillis() - onceStart >= 100;
    }

    /**
     * Locks a one-shot focus, exposure or white balance once the camera says it settled (or after three seconds),
     * and reports which.
     */
    private void settleOneShots(TotalCaptureResult result) {
        if (!focusOnce && !exposureOnce && !whiteBalanceOnce) return;
        onceResults++;
        if (!onceStarted()) return;
        boolean late = SystemClock.uptimeMillis() - onceStart > 3000;
        int settled = 0;
        Integer af = result.get(CaptureResult.CONTROL_AF_STATE);
        if (focusOnce && (late || af == null || af == CaptureResult.CONTROL_AF_STATE_FOCUSED_LOCKED
            || af == CaptureResult.CONTROL_AF_STATE_NOT_FOCUSED_LOCKED || af == CaptureResult.CONTROL_AF_STATE_INACTIVE)) {
            focusOnce = false;
            focusMode = 0;
            settled |= 1;
        }
        Integer ae = result.get(CaptureResult.CONTROL_AE_STATE);
        if (exposureOnce && (late || ae == null || ae == CaptureResult.CONTROL_AE_STATE_CONVERGED
            || ae == CaptureResult.CONTROL_AE_STATE_FLASH_REQUIRED || ae == CaptureResult.CONTROL_AE_STATE_LOCKED)) {
            exposureOnce = false;
            exposureMode = 0;
            settled |= 2;
        }
        Integer awb = result.get(CaptureResult.CONTROL_AWB_STATE);
        if (whiteBalanceOnce && (late || awb == null || awb == CaptureResult.CONTROL_AWB_STATE_CONVERGED
            || awb == CaptureResult.CONTROL_AWB_STATE_LOCKED)) {
            whiteBalanceOnce = false;
            whiteBalanceMode = 0;
            settled |= 4;
        }
        if (settled == 0) return;
        repeat();
        nativeEvent(id, 8, settled, 0, null);
    }

    /**
     * While white balance is locked, the red and blue gains that would make the preview's average grey: its mean
     * linear red, green and blue (from a small copy of the preview, twice a second) scaled into the current gains.
     */
    private void estimateGrayWorld(RggbChannelVector gains) {
        if (whiteBalanceMode == 2 || whiteBalanceMode == 3 || gains == null || viewSurface == null || !view.isAvailable()) {
            grayRed = 0;
            grayBlue = 0;
            return;
        }
        long now = SystemClock.uptimeMillis();
        if (now - lastGrayTime < 500) return;
        lastGrayTime = now;
        Bitmap small = view.getBitmap(32, 24);
        if (small == null) return;
        double r = 0, g = 0, b = 0;
        int[] pixels = new int[small.getWidth() * small.getHeight()];
        small.getPixels(pixels, 0, small.getWidth(), 0, 0, small.getWidth(), small.getHeight());
        small.recycle();
        for (int p : pixels) {
            r += linear((p >> 16) & 0xff);
            g += linear((p >> 8) & 0xff);
            b += linear(p & 0xff);
        }
        if (r <= 0 || g <= 0 || b <= 0) return;
        float green = Math.max(0.0001f, (gains.getGreenEven() + gains.getGreenOdd()) / 2);
        grayRed = (float) (gains.getRed() / green * (g / r));
        grayBlue = (float) (gains.getBlue() / green * (g / b));
    }

    private static double linear(int value) {
        double c = value / 255.0;
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    }

    /** Reports what the camera did for a frame when it changed, at most ten times a second. */
    private void frameState(TotalCaptureResult result) {
        settleOneShots(result);
        ColorSpaceTransform transform = result.get(CaptureResult.COLOR_CORRECTION_TRANSFORM);
        if (transform != null && whiteBalanceMode != 1) lastTransform = transform;
        Long exposure = result.get(CaptureResult.SENSOR_EXPOSURE_TIME);
        Integer iso = result.get(CaptureResult.SENSOR_SENSITIVITY);
        Float distance = result.get(CaptureResult.LENS_FOCUS_DISTANCE);
        Float lensAperture = result.get(CaptureResult.LENS_APERTURE);
        RggbChannelVector gains = result.get(CaptureResult.COLOR_CORRECTION_GAINS);
        Integer afState = result.get(CaptureResult.CONTROL_AF_STATE);
        Integer aeState = result.get(CaptureResult.CONTROL_AE_STATE);
        Integer awbState = result.get(CaptureResult.CONTROL_AWB_STATE);
        Long timestamp = result.get(CaptureResult.SENSOR_TIMESTAMP);
        int flags = 0;
        if (afState != null && (afState == CaptureResult.CONTROL_AF_STATE_ACTIVE_SCAN
            || afState == CaptureResult.CONTROL_AF_STATE_PASSIVE_SCAN)) flags |= 1;
        if (aeState != null && (aeState == CaptureResult.CONTROL_AE_STATE_SEARCHING
            || aeState == CaptureResult.CONTROL_AE_STATE_PRECAPTURE)) flags |= 2;
        if (awbState != null && awbState == CaptureResult.CONTROL_AWB_STATE_SEARCHING) flags |= 4;
        float green = gains == null ? 1 : Math.max(0.0001f, (gains.getGreenEven() + gains.getGreenOdd()) / 2);
        estimateGrayWorld(gains);
        String state = (exposure == null ? 0 : exposure) + " " + (distance == null ? 0 : distance) + " "
            + (lensAperture == null ? 0 : lensAperture) + " " + (gains == null ? 1 : gains.getRed() / green) + " 1 "
            + (gains == null ? 1 : gains.getBlue() / green);
        String key = flags + " " + (iso == null ? 0 : iso) + " " + state;
        long now = SystemClock.uptimeMillis();
        if (key.equals(lastState) || now - lastStateTime < 100) return;
        lastState = key;
        lastStateTime = now;
        double seconds = timestamp == null ? now / 1000.0 : timestamp / 1e9;
        nativeEvent(id, 7, flags, iso == null ? 0 : iso, state + " " + seconds + " " + grayRed + " " + grayBlue);
    }

    private void repeat() {
        if (session == null || device == null) return;
        try {
            CaptureRequest.Builder b = device.createCaptureRequest(recording ? CameraDevice.TEMPLATE_RECORD : CameraDevice.TEMPLATE_PREVIEW);
            Surface preview = previewSurface();
            if (preview != null) b.addTarget(preview);
            if (recording && recorder != null) b.addTarget(recorder.getSurface());
            apply(b, false);
            session.setRepeatingRequest(b.build(), results, main);
        } catch (CameraAccessException | RuntimeException e) {
            // The session closed meanwhile.
        }
    }

    private void trigger(boolean focus, boolean exposure) {
        if (session == null || device == null) return;
        try {
            CaptureRequest.Builder b = device.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW);
            Surface preview = previewSurface();
            if (preview != null) b.addTarget(preview);
            apply(b, false);
            if (focus) b.set(CaptureRequest.CONTROL_AF_TRIGGER, CameraMetadata.CONTROL_AF_TRIGGER_START);
            if (exposure) b.set(CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER, CameraMetadata.CONTROL_AE_PRECAPTURE_TRIGGER_START);
            session.capture(b.build(), null, main);
        } catch (CameraAccessException | RuntimeException e) {
            // The session closed meanwhile.
        }
    }

    public void stop() {
        generation++;
        if (recording) finishRecording(null);
        lastState = null;
        focusOnce = false;
        exposureOnce = false;
        whiteBalanceOnce = false;
        if (session != null) {
            session.close();
            session = null;
        }
        if (device != null) {
            device.close();
            device = null;
        }
        if (jpegReader != null) {
            jpegReader.close();
            jpegReader = null;
        }
        while (!pendingPhotos.isEmpty()) {
            Object[] p = pendingPhotos.poll();
            nativeEvent(id, 4, (Integer) p[0], 0, "The session stopped");
        }
        if (offscreenSurface != null) {
            offscreenSurface.release();
            offscreenSurface = null;
        }
        if (offscreen != null) {
            offscreen.release();
            offscreen = null;
        }
    }

    // MARK: Controls

    public void setTorch(boolean on, float level) {
        torch = on;
        repeat();
    }

    public void setZoom(float factor) {
        zoom = Math.max(1, factor);
        repeat();
    }

    /** 0 locked, 1 once, 2 continuous; the point in 0...1 of the sensor's image. */
    public void setFocus(int mode, float x, float y) {
        // A one-shot focus already under way at the same point isn't started again.
        boolean start = mode == 1 && (!focusOnce || x != focusX || y != focusY);
        focusMode = mode;
        focusX = x;
        focusY = y;
        if (start) startOneShot();
        focusOnce = mode == 1;
        repeat();
        if (start) trigger(true, false);
    }

    /** A set exposure time and sensitivity (both 0 for automatic exposure). */
    public void setManualExposure(long nanoseconds, int iso) {
        manualExposureNs = nanoseconds;
        manualISO = iso;
        repeat();
    }

    /** A set focus distance in dioptres, or a negative value for the focus mode's. */
    public void setLensFocusDistance(float dioptres) {
        manualFocus = dioptres;
        repeat();
    }

    private void startOneShot() {
        onceResults = 0;
        onceStart = SystemClock.uptimeMillis();
    }

    /** 0 locked, 1 the gains, 2 automatic, 3 automatic until it settles, then locked. */
    public void setWhiteBalance(int mode, float red, float green, float blue) {
        if (mode == 3 && !whiteBalanceOnce) startOneShot();
        whiteBalanceOnce = mode == 3;
        whiteBalanceMode = mode;
        gainRed = red;
        gainGreen = green;
        gainBlue = blue;
        repeat();
    }

    /** The frame rates the auto-exposure keeps to; 0 for the default. */
    public void setFrameRateRange(int min, int max) {
        fpsMin = min;
        fpsMax = max;
        repeat();
    }

    /** The lens aperture (f-number) while exposure is manual; 0 or less for the camera's. */
    /** The place written into the next recording's MP4 (MediaRecorder.setLocation), when set. */
    public void setRecordingLocation(float latitude, float longitude, boolean set) {
        recordLatitude = latitude;
        recordLongitude = longitude;
        hasRecordLocation = set;
    }

    public void setLensAperture(float fNumber) {
        aperture = fNumber;
        repeat();
    }

    /** The largest JPEG size, used from the next start; 0 for the default. */
    public void setPhotoSize(int width, int height) {
        photoWidth = width;
        photoHeight = height;
    }

    public void setExposure(int mode, float x, float y, float compensation) {
        boolean start = mode == 1 && (!exposureOnce || x != exposureX || y != exposureY);
        exposureMode = mode;
        exposureX = x;
        exposureY = y;
        bias = compensation;
        if (start) startOneShot();
        exposureOnce = mode == 1;
        repeat();
        if (start) trigger(false, true);
    }

    private int orientationHint() {
        Integer sensor = characteristics == null ? null : characteristics.get(CameraCharacteristics.SENSOR_ORIENTATION);
        Integer facing = characteristics == null ? null : characteristics.get(CameraCharacteristics.LENS_FACING);
        int deviceDegrees = (360 - displayRotation()) % 360;
        if (facing != null && facing == CameraMetadata.LENS_FACING_FRONT) deviceDegrees = -deviceDegrees;
        return ((sensor == null ? 0 : sensor) + deviceDegrees + 360) % 360;
    }

    // MARK: Photos

    /** Takes a JPEG into the file; flash 0 off, 1 on, 2 auto. */
    public void capturePhoto(String path, int flash, int token) {
        if (session == null || device == null || jpegReader == null || recording) {
            nativeEvent(id, 4, token, 0, recording ? "Can't take photos while recording" : "The session isn't running");
            return;
        }
        try {
            CaptureRequest.Builder b = device.createCaptureRequest(CameraDevice.TEMPLATE_STILL_CAPTURE);
            b.addTarget(jpegReader.getSurface());
            Surface preview = previewSurface();
            if (preview != null) b.addTarget(preview);
            apply(b, true);
            if (!torch && flash == 1) b.set(CaptureRequest.CONTROL_AE_MODE, CameraMetadata.CONTROL_AE_MODE_ON_ALWAYS_FLASH);
            else if (!torch && flash == 2) b.set(CaptureRequest.CONTROL_AE_MODE, CameraMetadata.CONTROL_AE_MODE_ON_AUTO_FLASH);
            b.set(CaptureRequest.JPEG_ORIENTATION, orientationHint());
            b.set(CaptureRequest.JPEG_QUALITY, (byte) 92);
            pendingPhotos.add(new Object[] { token, path });
            session.capture(b.build(), new CameraCaptureSession.CaptureCallback() {
                @Override
                public void onCaptureStarted(CameraCaptureSession s, CaptureRequest request, long timestamp, long frameNumber) {
                    nativeEvent(id, 3, token, 0, null);
                }

                @Override
                public void onCaptureFailed(CameraCaptureSession s, CaptureRequest request, CaptureFailure failure) {
                    for (Object[] p : pendingPhotos) {
                        if ((Integer) p[0] == token) {
                            pendingPhotos.remove(p);
                            break;
                        }
                    }
                    nativeEvent(id, 4, token, 0, "Capture failed (" + failure.getReason() + ")");
                }
            }, main);
        } catch (CameraAccessException | RuntimeException e) {
            nativeEvent(id, 4, token, 0, String.valueOf(e.getMessage()));
        }
    }

    private void photoAvailable(ImageReader reader) {
        Image image;
        try {
            image = reader.acquireNextImage();
        } catch (IllegalStateException e) {
            return;
        }
        if (image == null) return;
        ByteBuffer buffer = image.getPlanes()[0].getBuffer();
        byte[] bytes = new byte[buffer.remaining()];
        buffer.get(bytes);
        image.close();
        Object[] pending = pendingPhotos.poll();
        if (pending == null) return;
        int token = (Integer) pending[0];
        String path = (String) pending[1];
        worker.execute(() -> {
            String error = null;
            try (FileOutputStream out = new FileOutputStream(path)) {
                out.write(bytes);
            } catch (IOException e) {
                error = "Couldn't write the photo: " + e.getMessage();
            }
            final String failure = error;
            main.post(() -> nativeEvent(id, 4, token, failure == null ? 1 : 0, failure));
        });
    }

    // MARK: Movies

    @SuppressWarnings("deprecation")
    private MediaRecorder makeRecorder() {
        return Build.VERSION.SDK_INT >= 31 ? new MediaRecorder(activity) : new MediaRecorder();
    }

    public void startRecording(String path, boolean audio, double maxSeconds, long maxBytes) {
        if (device == null || characteristics == null || recording) {
            nativeEvent(id, 6, 0, 0, recording ? "Already recording" : "The session isn't running");
            return;
        }
        StreamConfigurationMap map = characteristics.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP);
        Size size = map == null ? null : choose(map.getOutputSizes(MediaRecorder.class), 1920, 1080, 1920L * 1080, previewSize);
        if (size == null) {
            nativeEvent(id, 6, 0, 0, "The camera can't record");
            return;
        }
        MediaRecorder made = makeRecorder();
        try {
            if (audio) made.setAudioSource(MediaRecorder.AudioSource.CAMCORDER);
            made.setVideoSource(MediaRecorder.VideoSource.SURFACE);
            made.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4);
            made.setOutputFile(path);
            made.setVideoEncodingBitRate((int) Math.min(20_000_000L, (long) size.getWidth() * size.getHeight() * 5));
            made.setVideoFrameRate(fpsMax > 0 ? fpsMax : 30);
            made.setVideoSize(size.getWidth(), size.getHeight());
            made.setVideoEncoder(MediaRecorder.VideoEncoder.H264);
            if (audio) {
                made.setAudioEncoder(MediaRecorder.AudioEncoder.AAC);
                made.setAudioSamplingRate(44100);
                made.setAudioEncodingBitRate(128_000);
            }
            made.setOrientationHint(orientationHint());
            if (hasRecordLocation) made.setLocation(recordLatitude, recordLongitude);
            if (maxSeconds > 0) made.setMaxDuration((int) Math.min(Integer.MAX_VALUE, Math.round(maxSeconds * 1000)));
            if (maxBytes > 0) made.setMaxFileSize(maxBytes);
            made.setOnInfoListener((mr, what, extra) -> {
                if (mr != recorder) return;
                if (what == MediaRecorder.MEDIA_RECORDER_INFO_MAX_DURATION_REACHED
                    || what == MediaRecorder.MEDIA_RECORDER_INFO_MAX_FILESIZE_REACHED) {
                    main.post(() -> {
                        if (mr == recorder) finishRecording(null);
                    });
                }
            });
            made.setOnErrorListener((mr, what, extra) -> main.post(() -> {
                if (mr == recorder) finishRecording("Recording failed (" + what + ", " + extra + ")");
            }));
            made.prepare();
        } catch (IOException | RuntimeException e) {
            made.release();
            nativeEvent(id, 6, 0, 0, "Couldn't prepare the recording: " + e.getMessage());
            return;
        }
        recorder = made;
        recording = true;
        recorderStarted = false;
        configure();
    }

    private void finishRecording(String error) {
        if (!recording) return;
        String failure = error;
        MediaRecorder r = recorder;
        recorder = null;
        recording = false;
        if (r != null) {
            if (recorderStarted) {
                try {
                    r.stop();
                } catch (RuntimeException e) {
                    if (failure == null) failure = "Nothing was recorded";
                }
            } else if (failure == null) {
                failure = "The recording never started";
            }
            r.release();
        }
        recorderStarted = false;
        nativeEvent(id, 6, failure == null ? 1 : 0, 0, failure);
        if (device != null) configure();
    }

    public void stopRecording() {
        finishRecording(null);
    }

    public void pauseRecording() {
        if (recorder != null && recorderStarted) {
            try {
                recorder.pause();
            } catch (RuntimeException e) {
                // Not recording.
            }
        }
    }

    public void resumeRecording() {
        if (recorder != null && recorderStarted) {
            try {
                recorder.resume();
            } catch (RuntimeException e) {
                // Not paused.
            }
        }
    }

    public void destroy() {
        stop();
        destroyed = true;
        if (added) {
            activity.getWindowManager().removeViewImmediate(view);
            added = false;
        }
        if (viewSurface != null) {
            viewSurface.release();
            viewSurface = null;
        }
    }
}
