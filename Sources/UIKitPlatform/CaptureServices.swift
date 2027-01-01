// The camera services AVFoundation's capture classes use: the cameras Android's `CameraManager` lists, the torch,
// and camera sessions that show a preview, take JPEG photos and record MPEG-4 movies. On Android, AndroidKit's
// `CaptureBridge` Java helper provides them (AndroidJNIServices' `JNICapture`); without it, or in tests, there are
// no cameras, as on a device without one.

import Foundation

/// Which way a camera faces.
public enum CameraFacing: Int, Sendable, Equatable {
    case back = 0
    case front = 1
    /// A USB or other external camera.
    case external = 2
}

/// A size in pixels.
public struct CameraSize: Hashable, Sendable {
    public var width: Int
    public var height: Int
    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

/// A camera, as `CameraCharacteristics` describes it.
public struct CameraInfo: Equatable, Sendable {
    /// Android's camera ID.
    public var identifier: String
    public var facing: CameraFacing
    /// Degrees the sensor's image is turned from the device's natural orientation.
    public var sensorOrientation: Int
    public var hasFlash: Bool
    /// Focal lengths in millimetres, the first the default.
    public var focalLengths: [Double]
    /// f-numbers, the first the default.
    public var apertures: [Double]
    /// The physical sensor's size in millimetres.
    public var sensorWidth: Double
    public var sensorHeight: Double
    /// The largest digital zoom.
    public var maxZoom: Double
    /// The closest focus in dioptres; 0 for a fixed-focus lens.
    public var minimumFocusDistance: Double
    /// Whether the camera focuses automatically.
    public var hasAutoFocus: Bool
    /// The exposure compensation range in EV.
    public var minExposureBias: Double
    public var maxExposureBias: Double
    /// The sensitivity range (ISO); 0 when unknown.
    public var minISO: Int
    public var maxISO: Int
    /// The exposure time range in seconds; 0 when unknown.
    public var minExposureDuration: Double
    public var maxExposureDuration: Double
    /// JPEG sizes, largest first.
    public var photoSizes: [CameraSize]
    /// Sizes a recording can have, largest first.
    public var videoSizes: [CameraSize]
    /// Frame rate ranges the auto-exposure supports (frames per second).
    public var frameRateRanges: [ClosedRange<Double>]
    /// The torch's strength levels (Android 13 and later), 1 when it can only be on or off, 0 without a flash.
    public var torchStrengthLevels: Int
    /// Optical or video stabilization.
    public var hasStabilization: Bool
    /// The cameras a logical multi-camera is made of.
    public var physicalCameras: [String]
    /// Whether the camera takes a set exposure time, sensitivity and focus distance (Camera2's manual sensor
    /// capability).
    public var hasManualSensor: Bool
    /// Whether the camera takes set white balance gains (Camera2's manual post-processing capability).
    public var hasManualPostProcessing: Bool
    /// Where the lens's optical centre is, in metres from Camera2's reference (`LENS_POSE_TRANSLATION`), and the
    /// quaternion (x, y, z, w) that turns the reference's axes into the camera's (`LENS_POSE_ROTATION`); empty when
    /// the camera doesn't say.
    public var poseTranslation: [Double]
    public var poseRotation: [Double]

    public init(identifier: String, facing: CameraFacing, sensorOrientation: Int = 90, hasFlash: Bool = false,
                focalLengths: [Double] = [4.0], apertures: [Double] = [1.8], sensorWidth: Double = 5.6, sensorHeight: Double = 4.2,
                maxZoom: Double = 1, minimumFocusDistance: Double = 0, hasAutoFocus: Bool = false,
                minExposureBias: Double = 0, maxExposureBias: Double = 0, minISO: Int = 0, maxISO: Int = 0,
                minExposureDuration: Double = 0, maxExposureDuration: Double = 0,
                photoSizes: [CameraSize] = [], videoSizes: [CameraSize] = [], frameRateRanges: [ClosedRange<Double>] = [],
                torchStrengthLevels: Int = 0, hasStabilization: Bool = false, physicalCameras: [String] = [],
                hasManualSensor: Bool = false, hasManualPostProcessing: Bool = false, poseTranslation: [Double] = [],
                poseRotation: [Double] = []) {
        self.identifier = identifier
        self.facing = facing
        self.sensorOrientation = sensorOrientation
        self.hasFlash = hasFlash
        self.focalLengths = focalLengths
        self.apertures = apertures
        self.sensorWidth = sensorWidth
        self.sensorHeight = sensorHeight
        self.maxZoom = maxZoom
        self.minimumFocusDistance = minimumFocusDistance
        self.hasAutoFocus = hasAutoFocus
        self.minExposureBias = minExposureBias
        self.maxExposureBias = maxExposureBias
        self.minISO = minISO
        self.maxISO = maxISO
        self.minExposureDuration = minExposureDuration
        self.maxExposureDuration = maxExposureDuration
        self.photoSizes = photoSizes
        self.videoSizes = videoSizes
        self.frameRateRanges = frameRateRanges
        self.torchStrengthLevels = torchStrengthLevels
        self.hasStabilization = hasStabilization
        self.physicalCameras = physicalCameras
        self.hasManualSensor = hasManualSensor
        self.hasManualPostProcessing = hasManualPostProcessing
        self.poseTranslation = poseTranslation
        self.poseRotation = poseRotation
    }
}

/// How a session focuses or exposes.
public enum CameraControlMode: Int32, Sendable {
    /// Keep the current setting.
    case locked = 0
    /// Once, at the point of interest, then lock.
    case once = 1
    /// Continuously.
    case continuous = 2
}

/// How a session balances white.
public enum CameraWhiteBalance: Equatable, Sendable {
    /// Continuously.
    case auto
    /// Until it settles, then keep the gains (`controlsSettled` follows).
    case once
    /// Keep the current gains.
    case locked
    /// These red, green and blue gains.
    case gains(red: Float, green: Float, blue: Float)
}

/// What the camera did for a recent frame, from its capture result.
public struct CameraFrameState: Equatable, Sendable {
    /// The exposure time in seconds.
    public var exposureDuration: Double
    /// The sensitivity (ISO).
    public var iso: Int
    /// The focus distance in dioptres (0 is infinity).
    public var focusDistance: Double
    /// The f-number.
    public var aperture: Double
    /// The white balance gains, green 1.
    public var redGain: Float
    public var greenGain: Float
    public var blueGain: Float
    /// Whether focus, exposure or white balance is still settling.
    public var isFocusing: Bool
    public var isExposing: Bool
    public var isBalancingWhite: Bool
    /// The frame's timestamp in seconds of the system's uptime clock.
    public var timestamp: Double
    /// While white balance is locked, the red and blue gains (green 1) that would make the preview's average grey;
    /// 0 when not known.
    public var grayWorldRedGain: Float
    public var grayWorldBlueGain: Float

    public init(exposureDuration: Double = 0, iso: Int = 0, focusDistance: Double = 0, aperture: Double = 0, redGain: Float = 1,
                greenGain: Float = 1, blueGain: Float = 1, isFocusing: Bool = false, isExposing: Bool = false,
                isBalancingWhite: Bool = false, timestamp: Double = 0, grayWorldRedGain: Float = 0, grayWorldBlueGain: Float = 0) {
        self.exposureDuration = exposureDuration
        self.iso = iso
        self.focusDistance = focusDistance
        self.aperture = aperture
        self.redGain = redGain
        self.greenGain = greenGain
        self.blueGain = blueGain
        self.isFocusing = isFocusing
        self.isExposing = isExposing
        self.isBalancingWhite = isBalancingWhite
        self.timestamp = timestamp
        self.grayWorldRedGain = grayWorldRedGain
        self.grayWorldBlueGain = grayWorldBlueGain
    }
}

/// What a camera session reports, on the main thread.
public enum CameraSessionEvent: Equatable, Sendable {
    /// The camera is open and streaming; the preview's size in pixels as the sensor delivers it.
    case started(previewWidth: Int, previewHeight: Int)
    /// The camera couldn't be opened or failed; Android's `CameraDevice.StateCallback` error code (or -1) and why.
    case failed(code: Int, message: String)
    /// Another app took the camera, or it was unplugged.
    case disconnected
    /// The shutter fired for the photo with this token.
    case shutter(token: Int)
    /// The photo with this token was written to its file, or failed with this message.
    case photoFinished(token: Int, error: String?)
    case recordingStarted
    /// The recording ended (asked, or at its size or duration limit), with an error message if it failed.
    case recordingFinished(error: String?)
    /// The camera's exposure, focus or white balance changed (at most about ten times a second).
    case frameState(CameraFrameState)
    /// A one-shot focus, exposure or white balance (`CameraControlMode.once`, `CameraWhiteBalance.once`) settled and
    /// is now held.
    case controlsSettled(focus: Bool, exposure: Bool, whiteBalance: Bool)
}

/// One camera streaming into a `TextureView` in a panel window over UIKit's window (placed as a video player is),
/// with a JPEG reader for photos and a `MediaRecorder` while recording. It starts hidden and stopped.
public protocol CameraSessionHandle: AnyObject {
    /// The preview's frame in the window's pixels.
    func setFrame(x: Int, y: Int, width: Int, height: Int)
    func setVisible(_ visible: Bool)
    func setScaling(_ scaling: VideoScaling)
    /// Opens the camera and starts streaming at about this size (0 for the camera's largest 16:9 or 4:3 size up to
    /// 1080p); `started` or `failed` follows.
    func start(camera: String, width: Int, height: Int)
    func stop()
    /// Torch on at a level in 0...1, or off.
    func setTorch(_ on: Bool, level: Float)
    /// Digital zoom, 1 and up.
    func setZoom(_ factor: Double)
    /// Focus mode, at a point of interest in 0...1 of the sensor's landscape image (x right, y down).
    func setFocus(_ mode: CameraControlMode, x: Double, y: Double)
    /// Exposure mode at a point of interest, with a compensation in EV.
    func setExposure(_ mode: CameraControlMode, x: Double, y: Double, bias: Float)
    /// Takes a JPEG photo into the file; flash 0 off, 1 on, 2 auto. `shutter` and `photoFinished` follow.
    func capturePhoto(to path: String, flash: Int, token: Int)
    /// Records an MPEG-4 movie (H.264 and, with `audio`, AAC) into the file, up to the limits (0 for none).
    func startRecording(to path: String, audio: Bool, maxSeconds: Double, maxBytes: Int64)
    func stopRecording()
    /// Pauses or resumes the recording (Android 7 and later).
    func pauseRecording()
    func resumeRecording()
    /// Closes the camera and removes the view.
    func destroy()
    var onEvent: ((CameraSessionEvent) -> Void)? { get set }
    /// A set exposure time (seconds) and sensitivity, both 0 for automatic exposure.
    func setManualExposure(duration: Double, iso: Int)
    /// A set focus distance in dioptres (0 is infinity), nil for the focus mode's.
    func setLensFocusDistance(_ dioptres: Double?)
    func setWhiteBalance(_ whiteBalance: CameraWhiteBalance)
    /// The frame rates the auto-exposure keeps to; 0 for the camera's default.
    func setFrameRateRange(min: Double, max: Double)
    /// The lens aperture (f-number) while exposure is manual, nil for the camera's.
    func setLensAperture(_ fNumber: Double?)
    /// The place written into the next recording (degrees), nil for none; takes effect at the next `startRecording`.
    func setRecordingLocation(latitude: Double, longitude: Double, set: Bool)
    /// The largest JPEG size for photos, 0 for the default (the largest of the preview's aspect ratio); takes
    /// effect at the next `start`.
    func setPhotoSize(width: Int, height: Int)
}

/// Sessions that don't have these controls ignore them.
extension CameraSessionHandle {
    public func setManualExposure(duration: Double, iso: Int) {}
    public func setLensFocusDistance(_ dioptres: Double?) {}
    public func setWhiteBalance(_ whiteBalance: CameraWhiteBalance) {}
    public func setFrameRateRange(min: Double, max: Double) {}
    public func setLensAperture(_ fNumber: Double?) {}
    public func setRecordingLocation(latitude: Double, longitude: Double, set: Bool) {}
    public func setPhotoSize(width: Int, height: Int) {}
}

/// A removable storage volume (an SD card or USB drive) and the app's own folder on it, which the app may write
/// without asking.
public struct StorageVolumeInfo: Equatable, Sendable {
    /// The volume's ID: its file system's UUID or serial number.
    public var identifier: String
    /// What the system calls it, such as "SD card".
    public var name: String
    /// The app's folder on the volume.
    public var path: String
    /// Bytes free and in all.
    public var freeBytes: Int64
    public var totalBytes: Int64
    /// Whether it's mounted for writing.
    public var isMounted: Bool

    public init(identifier: String, name: String, path: String, freeBytes: Int64, totalBytes: Int64, isMounted: Bool = true) {
        self.identifier = identifier
        self.name = name
        self.path = path
        self.freeBytes = freeBytes
        self.totalBytes = totalBytes
        self.isMounted = isMounted
    }
}

/// The system's cameras. `cameras` may be called on any thread; everything else on the main thread.
public protocol CaptureServices: AnyObject {
    func cameras() -> [CameraInfo]
    /// Whether the device has a microphone.
    var hasMicrophone: Bool { get }
    /// Turns the camera's torch on (at a level in 0...1) or off while no session uses it; false if it couldn't.
    func setTorch(camera: String, on: Bool, level: Float) -> Bool
    /// A new camera session, or nil without the Java helper.
    func makeCameraSession() -> (any CameraSessionHandle)?
    /// The removable storage volumes now (any thread).
    func storageVolumes() -> [StorageVolumeInfo]
}

extension CaptureServices {
    /// Services without storage access list none.
    public func storageVolumes() -> [StorageVolumeInfo] { [] }
}

/// A platform with camera services. `NDKPlatform` adopts it.
public protocol CaptureServicesProviding: AnyObject {
    var captureServices: (any CaptureServices)? { get }
}

/// Camera services that take precedence over the platform's, e.g. fakes in tests.
public enum CaptureServicesOverride {
    nonisolated(unsafe) public static var capture: (any CaptureServices)?
}

/// Where AVFoundation finds the camera services.
public enum CapturePlatform {
    public static var current: (any CaptureServices)? {
        CaptureServicesOverride.capture ?? (Platforms.current as? any CaptureServicesProviding)?.captureServices
    }
}
