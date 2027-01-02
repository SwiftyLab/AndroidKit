import Foundation
import CoreGraphics
import CoreMedia
import QuartzCore
import UIKitPlatform

/// A camera or the microphone. The cameras are those Android's `CameraManager` lists (through the `CaptureBridge`
/// Java helper), described from their `CameraCharacteristics`; the microphone is one device, as on iOS. Settings
/// such as focus, exposure, zoom and the torch reach the camera while a running `AVCaptureSession` uses it (the
/// torch also without a session). Without the Java helper, or on hosts, there are no devices.
open class AVCaptureDevice: NSObject, @unchecked Sendable {
    // MARK: Nested types

    public struct DeviceType: RawRepresentable, Hashable, @unchecked Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let builtInWideAngleCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInWideAngleCamera")
        public static let builtInTelephotoCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInTelephotoCamera")
        public static let builtInUltraWideCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInUltraWideCamera")
        public static let builtInOuterUltraWideCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInOuterUltraWideCamera")
        public static let builtInInnerUltraWideCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInInnerUltraWideCamera")
        public static let builtInDualCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInDualCamera")
        public static let builtInDualWideCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInDualWideCamera")
        public static let builtInTripleCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInTripleCamera")
        public static let builtInTrueDepthCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInTrueDepthCamera")
        public static let builtInLiDARDepthCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInLiDARDepthCamera")
        public static let continuityCamera = DeviceType(rawValue: "AVCaptureDeviceTypeContinuityCamera")
        public static let external = DeviceType(rawValue: "AVCaptureDeviceTypeExternal")
        public static let microphone = DeviceType(rawValue: "AVCaptureDeviceTypeMicrophone")
        @available(*, deprecated, renamed: "builtInDualCamera")
        public static let builtInDuoCamera = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInDuoCamera")
        @available(*, deprecated, renamed: "microphone")
        public static let builtInMicrophone = DeviceType(rawValue: "AVCaptureDeviceTypeBuiltInMicrophone")
    }

    public enum Position: Int, @unchecked Sendable {
        case unspecified = 0, back = 1, front = 2
    }

    public enum FocusMode: Int, @unchecked Sendable {
        case locked = 0, autoFocus = 1, continuousAutoFocus = 2
    }

    public enum ExposureMode: Int, @unchecked Sendable {
        case locked = 0, autoExpose = 1, continuousAutoExposure = 2, custom = 3
    }

    public enum TorchMode: Int, @unchecked Sendable {
        case off = 0, on = 1, auto = 2
    }

    public enum FlashMode: Int, @unchecked Sendable {
        case off = 0, on = 1, auto = 2
    }

    public enum WhiteBalanceMode: Int, @unchecked Sendable {
        case locked = 0, autoWhiteBalance = 1, continuousAutoWhiteBalance = 2
    }

    public enum AutoFocusRangeRestriction: Int, @unchecked Sendable {
        case none = 0, near = 1, far = 2
    }

    public enum LensStabilizationStatus: Int, @unchecked Sendable {
        case unsupported = 0, off = 1, active = 2, outOfRange = 3, unavailable = 4
    }

    public enum PrimaryConstituentDeviceSwitchingBehavior: Int, @unchecked Sendable {
        case unsupported = 0, auto = 1, restricted = 2, locked = 3
    }

    public struct PrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions: OptionSet, Hashable, @unchecked Sendable {
        public var rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static var videoZoomChanged: Self { Self(rawValue: 1 << 0) }
        public static var focusModeChanged: Self { Self(rawValue: 1 << 1) }
        public static var exposureModeChanged: Self { Self(rawValue: 1 << 2) }
    }

    /// Red, green and blue gains for white balance.
    public struct WhiteBalanceGains: Equatable, @unchecked Sendable {
        public var redGain: Float
        public var greenGain: Float
        public var blueGain: Float
        public init() { redGain = 1; greenGain = 1; blueGain = 1 }
        public init(redGain: Float, greenGain: Float, blueGain: Float) {
            self.redGain = redGain
            self.greenGain = greenGain
            self.blueGain = blueGain
        }
    }

    /// A white point as CIE 1931 xy chromaticity.
    public struct WhiteBalanceChromaticityValues: Equatable, @unchecked Sendable {
        public var x: Float
        public var y: Float
        public init() { x = 0; y = 0 }
        public init(x: Float, y: Float) {
            self.x = x
            self.y = y
        }
    }

    /// A white point as a color temperature in kelvin and a green–magenta tint.
    public struct WhiteBalanceTemperatureAndTintValues: Equatable, @unchecked Sendable {
        public var temperature: Float
        public var tint: Float
        public init() { temperature = 0; tint = 0 }
        public init(temperature: Float, tint: Float) {
            self.temperature = temperature
            self.tint = tint
        }
        public static var daylight: Self { Self(temperature: 5500, tint: 0) }
        public static var cloudy: Self { Self(temperature: 6500, tint: 0) }
        public static var shadow: Self { Self(temperature: 7500, tint: 0) }
        public static var tungsten: Self { Self(temperature: 3200, tint: 0) }
        public static var fluorescent: Self { Self(temperature: 4000, tint: 0) }
    }

    /// Aspect ratios a camera can be cropped to.
    public struct AspectRatio: RawRepresentable, Hashable, @unchecked Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let ratio16x9 = AspectRatio(rawValue: "16:9")
        public static let ratio9x16 = AspectRatio(rawValue: "9:16")
        public static let ratio4x3 = AspectRatio(rawValue: "4:3")
        public static let ratio3x4 = AspectRatio(rawValue: "3:4")
        public static let ratio1x1 = AspectRatio(rawValue: "1:1")
    }

    /// How hard the device is working. Android reports no thermal state to the camera here: always nominal.
    open class SystemPressureState: NSObject, @unchecked Sendable {
        public struct Level: RawRepresentable, Hashable, @unchecked Sendable {
            public var rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public static let nominal = Level(rawValue: "nominal")
            public static let fair = Level(rawValue: "fair")
            public static let serious = Level(rawValue: "serious")
            public static let critical = Level(rawValue: "critical")
            public static let shutdown = Level(rawValue: "shutdown")
        }

        public struct Factors: OptionSet, Hashable, @unchecked Sendable {
            public var rawValue: UInt
            public init(rawValue: UInt) { self.rawValue = rawValue }
            public static var systemTemperature: Factors { Factors(rawValue: 1 << 0) }
            public static var peakPower: Factors { Factors(rawValue: 1 << 1) }
            public static var depthModuleTemperature: Factors { Factors(rawValue: 1 << 2) }
            public static var cameraTemperature: Factors { Factors(rawValue: 1 << 3) }
            public static var batteryStress: Factors { Factors(rawValue: 1 << 4) }
        }

        override init() { super.init() }

        open var level: AVCaptureDevice.SystemPressureState.Level { .nominal }
        open var factors: AVCaptureDevice.SystemPressureState.Factors { [] }
    }

    // MARK: Notifications and constants

    public static let wasConnectedNotification = NSNotification.Name("AVCaptureDeviceWasConnectedNotification")
    public static let wasDisconnectedNotification = NSNotification.Name("AVCaptureDeviceWasDisconnectedNotification")
    public static let subjectAreaDidChangeNotification = NSNotification.Name("AVCaptureDeviceSubjectAreaDidChangeNotification")

    public static let maxAvailableTorchLevel: Float = .greatestFiniteMagnitude
    public static let currentLensPosition: Float = -1
    public static let currentExposureDuration: CMTime = .invalid
    public static let currentISO: Float = 0
    public static let currentExposureTargetBias: Float = .greatestFiniteMagnitude
    public static let currentLensAperture: Float = 0
    public static let autoExposureDuration: CMTime = .indefinite
    public static let autoISO: Float = 0
    public static let autoLensAperture: Float = 0
    /// Keeps the white balance gains the camera has now.
    public static let currentWhiteBalanceGains = WhiteBalanceGains(redGain: 0, greenGain: 0, blueGain: 0)

    // MARK: Devices

    /// The camera, nil for the microphone.
    let _camera: CameraInfo?
    private let _id: String
    private let lock = NSLock()
    private var _lockedForConfiguration = false
    private var _focusMode: FocusMode
    private var _exposureMode: ExposureMode = .continuousAutoExposure
    private var _whiteBalanceMode: WhiteBalanceMode = .continuousAutoWhiteBalance
    private var _torchMode: TorchMode = .off
    private var _torchLevel: Float = 0
    private var _flashMode: FlashMode = .off
    private var _focusPoint = CGPoint(x: 0.5, y: 0.5)
    private var _exposurePoint = CGPoint(x: 0.5, y: 0.5)
    private var _zoom: CGFloat = 1
    private var _bias: Float = 0
    private var _activeFormat: Format?
    /// The frame durations the app set; nil for the active format's default.
    private var _minFrameDuration: CMTime?
    private var _maxFrameDuration: CMTime?
    /// Whether the app chose `activeFormat` since a session preset was last set (the session is then at
    /// `.inputPriority` and streams at the format's size).
    private var _formatChosen = false
    /// The lens aperture (f-number) set with custom exposure; nil for the camera's.
    private var _customAperture: Float?
    /// A device input's exactly held frame duration (`activeLockedVideoFrameDuration`), and its override of the
    /// shortest frame duration (`videoMinFrameDurationOverride`).
    private var _lockedDuration: CMTime?
    private var _minDurationOverride: CMTime?
    /// Settings of features Android has no control for, kept to be read back.
    let _features = _DeviceFeatureState()
    /// The set exposure time and sensitivity in custom exposure mode.
    private var _customExposure: (duration: CMTime, iso: Float)?
    /// The set focus distance in dioptres while focus is locked at a lens position.
    private var _lensDistance: Double?
    /// The white balance gains while locked with gains.
    private var _lockedGains: WhiteBalanceGains?
    /// What the camera last reported for a frame while a session ran.
    private var _frameState: CameraFrameState?
    /// The completion handlers of settings waiting for a frame that has them.
    private var _settingHandlers: [(CMTime) -> Void] = []
    private var _zoomRamp: DispatchSourceTimer?
    /// The running session that uses this camera, which gets its settings.
    weak var _session: AVCaptureSession?

    init(camera: CameraInfo) {
        _camera = camera
        _id = "camera:\(camera.identifier)"
        _focusMode = camera.hasAutoFocus ? .continuousAutoFocus : .locked
        super.init()
    }

    private init(microphoneID: String) {
        _camera = nil
        _id = microphoneID
        _focusMode = .locked
        super.init()
    }

    nonisolated(unsafe) private static var known: [String: AVCaptureDevice] = [:]
    private static let knownLock = NSLock()
    private static let microphoneID = "microphone"

    /// Every device now, made once per camera so the same camera is always the same object.
    static func _all() -> [AVCaptureDevice] {
        guard let services = CapturePlatform.current else { return [] }
        let cameras = services.cameras()
        let microphone = services.hasMicrophone
        return knownLock.withLock {
            var result: [AVCaptureDevice] = cameras.map { info in
                let id = "camera:\(info.identifier)"
                if let d = known[id], d._camera == info { return d }
                let d = AVCaptureDevice(camera: info)
                known[id] = d
                return d
            }
            if microphone {
                let d = known[microphoneID] ?? AVCaptureDevice(microphoneID: microphoneID)
                known[microphoneID] = d
                result.append(d)
            }
            return result
        }
    }

    /// Forgets the devices made so far (tests).
    static func _forgetDevices() { knownLock.withLock { known = [:]; _userPreferred = nil } }

    /// A new device object for the camera or microphone with the ID, while it's listed.
    public convenience init?(uniqueID deviceUniqueID: String) {
        guard let found = Self._all().first(where: { $0._id == deviceUniqueID }) else { return nil }
        if let camera = found._camera { self.init(camera: camera) } else { self.init(microphoneID: found._id) }
    }

    @available(*, deprecated, message: "Use AVCaptureDevice.DiscoverySession instead")
    open class func devices() -> [AVCaptureDevice] { _all() }

    @available(*, deprecated, message: "Use AVCaptureDevice.DiscoverySession instead")
    open class func devices(for mediaType: AVMediaType) -> [AVCaptureDevice] { _all().filter { $0.hasMediaType(mediaType) } }

    /// The back camera for video (else the first camera), the microphone for audio.
    open class func `default`(for mediaType: AVMediaType) -> AVCaptureDevice? {
        let devices = _all().filter { $0.hasMediaType(mediaType) }
        return devices.first { $0.position == .back } ?? devices.first
    }

    open class func `default`(_ deviceType: AVCaptureDevice.DeviceType, for mediaType: AVMediaType?, position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        DiscoverySession(deviceTypes: [deviceType], mediaType: mediaType, position: position).devices.first
    }

    /// The camera the app last said the user chose, else the back camera.
    open class var systemPreferredCamera: AVCaptureDevice? { userPreferredCamera ?? `default`(for: .video) }

    nonisolated(unsafe) private static var _userPreferred: AVCaptureDevice?

    /// The camera the app last said the user chose (kept for this run of the app).
    open class var userPreferredCamera: AVCaptureDevice? {
        get { knownLock.withLock { _userPreferred } }
        set { knownLock.withLock { _userPreferred = newValue } }
    }

    // MARK: Permissions

    private static func permission(_ mediaType: AVMediaType) -> MediaPermission? {
        switch mediaType {
        case .video: return .camera
        case .audio: return .microphone
        default: return nil
        }
    }

    /// From the `CAMERA` or `RECORD_AUDIO` permission: not determined until the app has asked, then authorized or
    /// denied. Restricted without the Java helper (and for other media types).
    open class func authorizationStatus(for mediaType: AVMediaType) -> AVAuthorizationStatus {
        guard let permission = permission(mediaType), MediaPlatform.current != nil else { return .restricted }
        switch MediaPlatform.status(permission) {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .authorized, .limited: return .authorized
        }
    }

    /// Shows Android's permission dialog if the app hasn't asked yet; the handler gets whether access is granted,
    /// on an arbitrary queue as on iOS (here a global one).
    open class func requestAccess(for mediaType: AVMediaType, completionHandler handler: @escaping (Bool) -> Void) {
        guard let permission = permission(mediaType) else {
            DispatchQueue.global().async { handler(false) }
            return
        }
        MediaPlatform.request(permission) { status in
            let granted = status == .authorized || status == .limited
            DispatchQueue.global().async { handler(granted) }
        }
    }

    open class func requestAccess(for mediaType: AVMediaType) async -> Bool {
        await withCheckedContinuation { continuation in
            requestAccess(for: mediaType) { continuation.resume(returning: $0) }
        }
    }

    // MARK: Identity

    /// `camera:` and Android's camera ID, or `microphone`.
    open var uniqueID: String { _id }
    open var modelID: String { _camera.map { "Camera \($0.identifier)" } ?? "Microphone" }
    open var manufacturer: String { "Android" }

    open var localizedName: String {
        guard let camera = _camera else { return "Microphone" }
        switch camera.facing {
        case .front: return "Front Camera"
        case .back:
            switch deviceType {
            case .builtInUltraWideCamera: return "Back Ultra Wide Camera"
            case .builtInTelephotoCamera: return "Back Telephoto Camera"
            case .builtInDualWideCamera: return "Back Dual Wide Camera"
            case .builtInTripleCamera: return "Back Triple Camera"
            default: return "Back Camera"
            }
        case .external: return "External Camera \(camera.identifier)"
        }
    }

    /// The 35 mm equivalent focal length of the default lens.
    var _equivalentFocalLength: Double {
        guard let c = _camera, let f = c.focalLengths.first, c.sensorWidth > 0, c.sensorHeight > 0 else { return 26 }
        return f * 43.27 / (c.sensorWidth * c.sensorWidth + c.sensorHeight * c.sensorHeight).squareRoot()
    }

    /// From the camera's facing, its physical cameras and its lens's 35 mm equivalent focal length.
    open var deviceType: AVCaptureDevice.DeviceType {
        guard let c = _camera else { return .microphone }
        if c.facing == .external { return .external }
        if c.facing == .back, c.physicalCameras.count >= 3 { return .builtInTripleCamera }
        if c.facing == .back, c.physicalCameras.count == 2 { return .builtInDualWideCamera }
        if c.facing == .back, _equivalentFocalLength < 20 { return .builtInUltraWideCamera }
        if c.facing == .back, _equivalentFocalLength > 55 { return .builtInTelephotoCamera }
        return .builtInWideAngleCamera
    }

    open var position: AVCaptureDevice.Position {
        switch _camera?.facing {
        case .back?: return .back
        case .front?: return .front
        default: return .unspecified
        }
    }

    open func hasMediaType(_ mediaType: AVMediaType) -> Bool {
        _camera == nil ? mediaType == .audio : mediaType == .video
    }

    /// Whether the device is still listed.
    open var isConnected: Bool { Self._all().contains { $0 === self || $0._id == _id } }
    open var isSuspended: Bool { false }
    open var isVirtualDevice: Bool { (_camera?.physicalCameras.count ?? 0) > 1 }
    open var isContinuityCamera: Bool { false }

    /// The physical cameras of a logical multi-camera.
    open var constituentDevices: [AVCaptureDevice] {
        guard let ids = _camera?.physicalCameras, !ids.isEmpty else { return [] }
        let all = Self._all()
        return ids.compactMap { id in all.first { $0._camera?.identifier == id } }
    }

    open func supportsSessionPreset(_ preset: AVCaptureSession.Preset) -> Bool {
        guard let c = _camera else { return preset == .high || preset == .medium || preset == .low }
        guard let size = preset._size else { return true }
        return (c.videoSizes + c.photoSizes).contains { $0.width >= size.width && $0.height >= size.height }
    }

    // MARK: Configuration

    /// Succeeds while the device is listed. As on iOS, changing a setting without holding the lock stops the app
    /// (iOS raises `NSGenericException`).
    open func lockForConfiguration() throws {
        guard isConnected else {
            throw AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: "The device isn't connected"])
        }
        lock.withLock { _lockedForConfiguration = true }
    }

    open func unlockForConfiguration() { lock.withLock { _lockedForConfiguration = false } }

    /// Whether `lockForConfiguration()` is held.
    var _isLockedForConfiguration: Bool { lock.withLock { _lockedForConfiguration } }

    /// Stops the app when a setting changes without the configuration lock, where iOS raises `NSGenericException`.
    func _requireConfigurationLock(_ member: StaticString) {
        precondition(_isLockedForConfiguration,
                     "AVFoundation: AVCaptureDevice.\(member) needs lockForConfiguration() first (NSGenericException)")
    }

    /// Stops the app for an argument iOS raises `NSInvalidArgumentException` for.
    func _requireArgument(_ condition: Bool, _ member: StaticString, _ why: @autoclosure () -> String) {
        precondition(condition, "AVFoundation: AVCaptureDevice.\(member): \(why()) (NSInvalidArgumentException)")
    }

    private func changed() { _session?._deviceSettingsChanged(self) }

    // MARK: Formats

    /// A size the camera can capture at.
    open class Format: NSObject, @unchecked Sendable {
        public enum AutoFocusSystem: Int, @unchecked Sendable {
            case none = 0, contrastDetection = 1, phaseDetection = 2
        }

        let _size: CameraSize
        let _camera: CameraInfo?

        init(size: CameraSize, camera: CameraInfo?) {
            _size = size
            _camera = camera
            super.init()
        }

        open var mediaType: AVMediaType { _camera == nil ? .audio : .video }

        /// The horizontal field of view of the default lens, in degrees.
        open var videoFieldOfView: Float {
            guard let c = _camera, let f = c.focalLengths.first, f > 0, c.sensorWidth > 0 else { return 0 }
            return Float(2 * atan(c.sensorWidth / (2 * f)) * 180 / .pi)
        }

        open var geometricDistortionCorrectedVideoFieldOfView: Float { videoFieldOfView }
        open var isVideoBinned: Bool { false }
        open var videoMaxZoomFactor: CGFloat { CGFloat(_camera?.maxZoom ?? 1) }
        open var videoZoomFactorUpscaleThreshold: CGFloat { 1 }
        open var secondaryNativeResolutionZoomFactors: [CGFloat] { [] }
        open var minExposureDuration: CMTime { CMTime(seconds: _camera?.minExposureDuration ?? 0, preferredTimescale: 1_000_000_000) }
        open var maxExposureDuration: CMTime { CMTime(seconds: _camera?.maxExposureDuration ?? 0, preferredTimescale: 1_000_000_000) }
        open var minISO: Float { Float(_camera?.minISO ?? 0) }
        open var maxISO: Float { Float(_camera?.maxISO ?? 0) }
        open var isVideoHDRSupported: Bool { false }
        open var isGlobalToneMappingSupported: Bool { false }
        open var isAutoVideoFrameRateSupported: Bool { false }
        open var isHighPhotoQualitySupported: Bool { true }
        open var isHighestPhotoQualitySupported: Bool { true }
        open var isMultiCamSupported: Bool { false }
        open var isLowLightVideoNoiseReductionSupported: Bool { false }
        open var isContinuousAutoFocusTrackingSupported: Bool { false }
        open var isCameraLensSmudgeDetectionSupported: Bool { false }
        open var autoFocusSystem: AVCaptureDevice.Format.AutoFocusSystem { _camera?.hasAutoFocus == true ? .contrastDetection : .none }
        open var supportedColorSpaces: [AVCaptureColorSpace] { [.sRGB] }
        open var supportedDepthDataFormats: [AVCaptureDevice.Format] { [] }
        open var unsupportedCaptureOutputClasses: [AnyClass] { [] }
        open var defaultLensAperture: Float { Float(_camera?.apertures.first ?? 0) }
        open var minLensAperture: Float { Float(_camera?.apertures.min() ?? 0) }
        open var maxLensAperture: Float { Float(_camera?.apertures.max() ?? 0) }
        open var recommendedLensApertureStops: [Float] { (_camera?.apertures ?? []).map(Float.init) }

        open func isVideoStabilizationModeSupported(_ videoStabilizationMode: AVCaptureVideoStabilizationMode) -> Bool {
            switch videoStabilizationMode {
            case .off: return true
            case .standard, .auto: return _camera?.hasStabilization == true
            default: return false
            }
        }

        @available(*, deprecated, message: "Use isVideoStabilizationModeSupported(_:) instead")
        open var isVideoStabilizationSupported: Bool { _camera?.hasStabilization == true }

        /// The camera's auto-exposure frame rate ranges, lowest first; 1 through 30 when it lists none.
        open var videoSupportedFrameRateRanges: [AVFrameRateRange] {
            guard let c = _camera else { return [] }
            let ranges = Set(c.frameRateRanges.map { [$0.lowerBound, $0.upperBound] })
                .sorted { ($0[1], $0[0]) < ($1[1], $1[0]) }
            return (ranges.isEmpty ? [[1, 30]] : ranges).map { AVFrameRateRange(minFrameRate: $0[0], maxFrameRate: $0[1]) }
        }

        /// The format's size as a video format description (YUV 4:2:0, as the camera streams); linear PCM for the
        /// microphone.
        open var formatDescription: CMFormatDescription {
            let subType = CMFormatDescription.MediaSubType(string: _camera == nil ? "lpcm" : "420f")
            if _camera == nil, let audio = try? CMFormatDescription(mediaType: .audio, mediaSubType: subType) { return audio }
            if let made = try? CMFormatDescription(videoCodecType: subType, width: _size.width, height: _size.height) { return made }
            // Sizes are never out of range; this only satisfies the compiler.
            return try! CMFormatDescription(mediaType: .video, mediaSubType: subType)
        }

        /// The JPEG sizes the camera takes of the format's aspect ratio (or all of them), smallest first.
        open var supportedMaxPhotoDimensions: [CMVideoDimensions] {
            guard let c = _camera else { return [] }
            let sameShape = c.photoSizes.filter { $0.width * _size.height == $0.height * _size.width }
            let sizes = Set(sameShape.isEmpty ? c.photoSizes : sameShape)
                .sorted { ($0.width * $0.height, $0.width) < ($1.width * $1.height, $1.width) }
            return sizes.map { CMVideoDimensions(width: Int32($0.width), height: Int32($0.height)) }
        }

        @available(*, deprecated, message: "Use supportedMaxPhotoDimensions instead")
        open var highResolutionStillImageDimensions: CMVideoDimensions {
            supportedMaxPhotoDimensions.last ?? CMVideoDimensions(width: Int32(_size.width), height: Int32(_size.height))
        }

        /// The camera's whole zoom range.
        open var systemRecommendedVideoZoomRange: ClosedRange<CGFloat>? {
            guard let c = _camera else { return nil }
            return 1...CGFloat(max(1, c.maxZoom))
        }

        /// The camera's whole exposure compensation range.
        open var systemRecommendedExposureBiasRange: ClosedRange<Float>? {
            guard let c = _camera, c.minExposureBias < c.maxExposureBias else { return nil }
            return Float(c.minExposureBias)...Float(c.maxExposureBias)
        }

        /// The horizontal field of view of the format cropped to the aspect ratio, in degrees.
        open func videoFieldOfView(for aspectRatio: AVCaptureDevice.AspectRatio, geometricDistortionCorrected: Bool) -> Float {
            let full = videoFieldOfView
            let parts = aspectRatio.rawValue.split(separator: ":").compactMap { Double($0) }
            guard full > 0, parts.count == 2, parts[0] > 0, parts[1] > 0, _size.width > 0, _size.height > 0 else { return full }
            let formatRatio = Double(_size.width) / Double(_size.height), wanted = parts[0] / parts[1]
            // A narrower ratio crops the width; a wider one crops the height and keeps it.
            let widthShare = min(1, wanted / formatRatio)
            let half = tan(Double(full) / 2 * .pi / 180) * widthShare
            return Float(2 * atan(half) * 180 / .pi)
        }

        open override var description: String { "<AVCaptureDevice.Format \(_size.width)x\(_size.height)>" }
    }

    /// One format per recording size up to 4K, smallest first (as iOS lists them); the microphone has one.
    open var formats: [AVCaptureDevice.Format] {
        guard let c = _camera else { return [Format(size: CameraSize(width: 0, height: 0), camera: nil)] }
        let sizes = Set(c.videoSizes.filter { $0.width <= 3840 && $0.height <= 2160 })
        let sorted = sizes.sorted { ($0.width * $0.height, $0.width) < ($1.width * $1.height, $1.width) }
        return (sorted.isEmpty ? [CameraSize(width: 1280, height: 720)] : sorted).map { Format(size: $0, camera: c) }
    }

    /// 1080p (or the closest size under it) until set. Setting it (with the configuration lock, to one of
    /// `formats`) puts the session that uses the camera at `.inputPriority`, streaming at the format's size, and
    /// resets the frame durations to the format's default, as on iOS.
    open var activeFormat: AVCaptureDevice.Format {
        get {
            if let f = lock.withLock({ _activeFormat }) { return f }
            let all = formats
            let pick = all.last { $0._size.width * $0._size.height <= 1920 * 1080 } ?? all[0]
            lock.withLock { _activeFormat = pick }
            return pick
        }
        set {
            _requireConfigurationLock("activeFormat")
            _requireArgument(formats.contains { $0._size == newValue._size } && newValue._camera == _camera, "activeFormat",
                             "the format isn't one of the device's formats")
            lock.withLock {
                _activeFormat = newValue
                _minFrameDuration = nil
                _maxFrameDuration = nil
                _formatChosen = true
            }
            _session?._outputSettingsChanged()
        }
    }

    /// Whether the app chose the active format since the session's preset was set.
    var _hasChosenFormat: Bool { lock.withLock { _formatChosen } }

    /// A session preset was set: it decides the size again.
    func _presetChanged() { lock.withLock { _formatChosen = false } }

    /// One frame at the format's default rate: 30 frames per second, or the format's highest rate below that.
    var _defaultFrameDuration: CMTime {
        let top = activeFormat.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30
        return AVFrameRateRange._duration(min(30, top))
    }

    /// Whether a frame duration lies in one of the active format's frame rate ranges.
    func _isSupportedFrameDuration(_ duration: CMTime) -> Bool {
        guard duration.isNumeric, duration.seconds > 0 else { return false }
        let seconds = duration.seconds
        return activeFormat.videoSupportedFrameRateRanges.contains { range in
            seconds >= range.minFrameDuration.seconds * (1 - 1e-6) && seconds <= range.maxFrameDuration.seconds * (1 + 1e-6)
        }
    }

    /// The shortest frame duration (the highest frame rate). It must lie in one of the active format's
    /// `videoSupportedFrameRateRanges` (anything else stops the app, where iOS raises `NSInvalidArgumentException`);
    /// an invalid time goes back to the format's default. The camera keeps its auto-exposure to the narrowest of its
    /// frame rate ranges that holds the rates between this and `activeVideoMaxFrameDuration` (Camera2's
    /// `CONTROL_AE_TARGET_FPS_RANGE`).
    open var activeVideoMinFrameDuration: CMTime {
        get { lock.withLock { _lockedDuration ?? _minDurationOverride ?? _minFrameDuration } ?? _defaultFrameDuration }
        set {
            _requireConfigurationLock("activeVideoMinFrameDuration")
            if newValue.isValid {
                _requireArgument(_isSupportedFrameDuration(newValue), "activeVideoMinFrameDuration",
                                 "\(newValue.seconds) s isn't in the active format's frame rate ranges")
            }
            let fallback = _defaultFrameDuration
            lock.withLock {
                _minFrameDuration = newValue.isValid ? newValue : nil
                // The longest duration can't be shorter than the shortest.
                let low = _minFrameDuration ?? fallback
                if (_maxFrameDuration ?? fallback) < low { _maxFrameDuration = low }
            }
            changed()
        }
    }

    /// The longest frame duration (the lowest frame rate), under the same rules as `activeVideoMinFrameDuration`.
    open var activeVideoMaxFrameDuration: CMTime {
        get { lock.withLock { _lockedDuration ?? _maxFrameDuration } ?? _defaultFrameDuration }
        set {
            _requireConfigurationLock("activeVideoMaxFrameDuration")
            if newValue.isValid {
                _requireArgument(_isSupportedFrameDuration(newValue), "activeVideoMaxFrameDuration",
                                 "\(newValue.seconds) s isn't in the active format's frame rate ranges")
            }
            let fallback = _defaultFrameDuration
            lock.withLock {
                _maxFrameDuration = newValue.isValid ? newValue : nil
                let high = _maxFrameDuration ?? fallback
                if (_minFrameDuration ?? fallback) > high { _minFrameDuration = high }
            }
            changed()
        }
    }

    var _lockedFrameDuration: CMTime? { lock.withLock { _lockedDuration } }

    /// A device input holds the frame duration exactly, or lets go (nil).
    func _setLockedFrameDuration(_ duration: CMTime?) {
        lock.withLock { _lockedDuration = duration }
        changed()
    }

    /// A device input overrides the shortest frame duration (nil: the device's own).
    func _setMinFrameDurationOverride(_ duration: CMTime?) {
        lock.withLock { _minDurationOverride = duration }
        changed()
    }

    /// The frame rate range a session asks the camera for, nil for its default.
    var _frameRateSetting: ClosedRange<Double>? {
        if let locked = _lockedFrameDuration, locked.seconds > 0 { return (1 / locked.seconds)...(1 / locked.seconds) }
        let (set, override, maxDuration) = lock.withLock { (_minFrameDuration, _minDurationOverride, _maxFrameDuration) }
        let minDuration = override ?? set
        guard minDuration != nil || maxDuration != nil else { return nil }
        let fallback = _defaultFrameDuration
        let shortest = (minDuration ?? fallback).seconds, longest = (maxDuration ?? fallback).seconds
        guard shortest > 0, longest > 0 else { return nil }
        let high = 1 / shortest, low = 1 / longest
        return min(low, high)...max(low, high)
    }

    open var activeColorSpace: AVCaptureColorSpace = .sRGB { willSet { _requireConfigurationLock("activeColorSpace") } }
    open var activeMaxExposureDuration: CMTime = .invalid { willSet { _requireConfigurationLock("activeMaxExposureDuration") } }
    /// While a device input holds `activeLockedVideoFrameDuration`.
    open var isVideoFrameDurationLocked: Bool { _lockedFrameDuration != nil }

    // MARK: Flash and torch

    open var hasFlash: Bool { _camera?.hasFlash ?? false }
    open var isFlashAvailable: Bool { hasFlash }
    open var hasTorch: Bool { _camera?.hasFlash ?? false }
    open var isTorchAvailable: Bool { hasTorch }
    open var isTorchActive: Bool { lock.withLock { _torchMode == .on } }
    open var torchLevel: Float { lock.withLock { _torchMode == .on ? (_torchLevel == 0 ? 1 : _torchLevel) : 0 } }

    /// Off, and on with a torch; auto (which iOS turns on in the dark) isn't supported.
    open func isTorchModeSupported(_ torchMode: AVCaptureDevice.TorchMode) -> Bool {
        torchMode == .off || (hasTorch && torchMode == .on)
    }

    open var torchMode: AVCaptureDevice.TorchMode {
        get { lock.withLock { _torchMode } }
        set {
            _requireConfigurationLock("torchMode")
            guard isTorchModeSupported(newValue) else { return }
            lock.withLock {
                _torchMode = newValue
                if newValue == .on, _torchLevel == 0 { _torchLevel = 1 }
            }
            _applyTorch()
        }
    }

    /// Turns the torch on at a level in 0...1 (levels below full need Android 13 and a camera that has them).
    open func setTorchModeOn(level torchLevel: Float) throws {
        _requireConfigurationLock("setTorchModeOn(level:)")
        guard hasTorch else { throw AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: "The device has no torch"]) }
        let level = torchLevel == Self.maxAvailableTorchLevel ? 1 : torchLevel
        guard level > 0, level <= 1 else { throw AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: "The torch level must be in (0, 1]"]) }
        lock.withLock {
            _torchMode = .on
            _torchLevel = level
        }
        _applyTorch()
    }

    private func _applyTorch() {
        if let session = _session {
            session._deviceSettingsChanged(self)
        } else if let camera = _camera, let services = CapturePlatform.current {
            let (on, level) = lock.withLock { (_torchMode == .on, _torchLevel) }
            _onMain { _ = services.setTorch(camera: camera.identifier, on: on, level: level) }
        }
    }

    var _torchSetting: (on: Bool, level: Float) { lock.withLock { (_torchMode == .on, _torchLevel) } }

    @available(*, deprecated, message: "Use AVCapturePhotoSettings.flashMode instead")
    open func isFlashModeSupported(_ flashMode: AVCaptureDevice.FlashMode) -> Bool { hasFlash || flashMode == .off }

    @available(*, deprecated, message: "Use AVCapturePhotoSettings.flashMode instead")
    open var flashMode: AVCaptureDevice.FlashMode {
        get { lock.withLock { _flashMode } }
        set {
            _requireConfigurationLock("flashMode")
            lock.withLock { _flashMode = newValue }
        }
    }

    var _legacyFlashMode: FlashMode { lock.withLock { _flashMode } }

    @available(*, deprecated, message: "Use AVCapturePhotoOutput.isFlashScene instead")
    open var isFlashActive: Bool { hasFlash && lock.withLock { _flashMode == .on } }

    // MARK: Focus

    open func isFocusModeSupported(_ focusMode: AVCaptureDevice.FocusMode) -> Bool {
        focusMode == .locked || _camera?.hasAutoFocus == true
    }

    open var focusMode: AVCaptureDevice.FocusMode {
        get { lock.withLock { _focusMode } }
        set {
            _requireConfigurationLock("focusMode")
            _requireArgument(isFocusModeSupported(newValue), "focusMode", "the device doesn't support focus mode \(newValue.rawValue)")
            lock.withLock {
                _focusMode = newValue
                _lensDistance = nil
            }
            changed()
        }
    }

    open var isFocusPointOfInterestSupported: Bool { _camera?.hasAutoFocus == true }
    open var isFocusRectOfInterestSupported: Bool { false }
    open var minFocusRectOfInterestSize: CGSize { .zero }

    /// (0, 0) top left to (1, 1) bottom right of the sensor's landscape image; applied with the next focus mode set.
    open var focusPointOfInterest: CGPoint {
        get { lock.withLock { _focusPoint } }
        set {
            _requireConfigurationLock("focusPointOfInterest")
            lock.withLock { _focusPoint = newValue }
        }
    }

    open var focusRectOfInterest: CGRect {
        get { defaultRectForFocusPoint(ofInterest: focusPointOfInterest) }
        set { focusPointOfInterest = CGPoint(x: newValue.midX, y: newValue.midY) }
    }

    /// A tenth of the image around the point, as the camera meters it.
    open func defaultRectForFocusPoint(ofInterest pointOfInterest: CGPoint) -> CGRect {
        CGRect(x: min(0.9, max(0, pointOfInterest.x - 0.05)), y: min(0.9, max(0, pointOfInterest.y - 0.05)), width: 0.1, height: 0.1)
    }

    open func defaultRectForExposurePoint(ofInterest pointOfInterest: CGPoint) -> CGRect { defaultRectForFocusPoint(ofInterest: pointOfInterest) }

    var _focusSetting: (CameraControlMode, CGPoint) {
        lock.withLock {
            let mode: CameraControlMode = _focusMode == .continuousAutoFocus ? .continuous : _focusMode == .autoFocus ? .once : .locked
            return (mode, _focusPoint)
        }
    }

    /// While the camera's autofocus scans, from its capture results.
    open var isAdjustingFocus: Bool { lock.withLock { _frameState?.isFocusing ?? false } }
    open var isAutoFocusRangeRestrictionSupported: Bool { false }
    open var autoFocusRangeRestriction: AVCaptureDevice.AutoFocusRangeRestriction = .none { willSet { _requireConfigurationLock("autoFocusRangeRestriction") } }
    open var isSmoothAutoFocusSupported: Bool { false }
    open var isSmoothAutoFocusEnabled: Bool = false { willSet { _requireConfigurationLock("isSmoothAutoFocusEnabled") } }
    open var isFaceDrivenAutoFocusEnabled: Bool = false { willSet { _requireConfigurationLock("isFaceDrivenAutoFocusEnabled") } }
    open var automaticallyAdjustsFaceDrivenAutoFocusEnabled: Bool = true { willSet { _requireConfigurationLock("automaticallyAdjustsFaceDrivenAutoFocusEnabled") } }
    /// With Camera2's manual sensor capability and a lens that focuses.
    open var isLockingFocusWithCustomLensPositionSupported: Bool {
        guard let c = _camera else { return false }
        return c.hasManualSensor && c.minimumFocusDistance > 0
    }

    /// 0 is the closest focus and 1 the farthest (infinity), from the camera's focus distance in its capture results
    /// (dioptres, a share of its closest focus); 1 until a session has run with a lens that focuses.
    open var lensPosition: Float {
        guard let closest = _camera?.minimumFocusDistance, closest > 0 else { return 1 }
        let distance = lock.withLock { _frameState?.focusDistance ?? _lensDistance }
        guard let distance else { return 1 }
        return Float(min(1, max(0, 1 - distance / closest)))
    }

    /// Locks focus at a lens position (0 closest to 1 infinity); `currentLensPosition` keeps the camera's. The
    /// handler gets the timestamp of the first frame with it, on the main queue.
    open func setFocusModeLocked(lensPosition: Float, completionHandler handler: (@Sendable (CMTime) -> Void)? = nil) {
        _requireConfigurationLock("setFocusModeLocked(lensPosition:completionHandler:)")
        guard let closest = _camera?.minimumFocusDistance, isLockingFocusWithCustomLensPositionSupported else {
            focusMode = .locked
            _settingApplied(handler)
            return
        }
        let position = lensPosition == Self.currentLensPosition ? self.lensPosition : min(1, max(0, lensPosition))
        lock.withLock {
            _focusMode = .locked
            _lensDistance = Double(1 - position) * closest
        }
        changed()
        _settingApplied(handler)
    }

    @discardableResult open func setFocusModeLocked(lensPosition: Float) async -> CMTime {
        await withCheckedContinuation { c in setFocusModeLocked(lensPosition: lensPosition) { c.resume(returning: $0) } }
    }

    var _lensDistanceSetting: Double? { lock.withLock { _focusMode == .locked ? _lensDistance : nil } }

    /// The closest focus in millimetres, from the lens's minimum focus distance (0 when it has fixed focus).
    open var minimumFocusDistance: Int {
        guard let d = _camera?.minimumFocusDistance, d > 0 else { return 0 }
        return Int((1000 / d).rounded())
    }

    /// From the camera's capture results while a session runs, else the default lens's.
    open var lensAperture: Float {
        if let a = lock.withLock({ _frameState?.aperture }), a > 0 { return Float(a) }
        return Float(_camera?.apertures.first ?? 0)
    }

    /// The default lens's 35 mm equivalent focal length.
    open var nominalFocalLengthIn35mmFilm: Float { _camera == nil ? 0 : Float(_equivalentFocalLength) }

    open var isSubjectAreaChangeMonitoringEnabled: Bool = false { willSet { _requireConfigurationLock("isSubjectAreaChangeMonitoringEnabled") } }
    open var isGeometricDistortionCorrectionSupported: Bool { false }
    open var isGeometricDistortionCorrectionEnabled: Bool = false { willSet { _requireConfigurationLock("isGeometricDistortionCorrectionEnabled") } }

    // MARK: Exposure

    /// Custom exposure needs Camera2's manual sensor capability.
    open func isExposureModeSupported(_ exposureMode: AVCaptureDevice.ExposureMode) -> Bool {
        guard let c = _camera else { return false }
        return exposureMode != .custom || (c.hasManualSensor && c.maxISO > 0 && c.maxExposureDuration > 0)
    }

    open var exposureMode: AVCaptureDevice.ExposureMode {
        get { lock.withLock { _exposureMode } }
        set {
            _requireConfigurationLock("exposureMode")
            _requireArgument(isExposureModeSupported(newValue), "exposureMode", "the device doesn't support exposure mode \(newValue.rawValue)")
            if newValue == .custom {
                setExposureModeCustom(duration: Self.currentExposureDuration, iso: Self.currentISO)
                return
            }
            lock.withLock {
                _exposureMode = newValue
                _customExposure = nil
                _customAperture = nil
            }
            changed()
        }
    }

    /// Exposes for a set time and sensitivity, clamped to the format's ranges; `currentExposureDuration` and
    /// `currentISO` keep the camera's. The handler gets the timestamp of the first frame with it, on the main queue.
    /// The device must support `.custom` (Camera2's manual sensor capability).
    open func setExposureModeCustom(duration: CMTime, iso ISO: Float, completionHandler handler: (@Sendable (CMTime) -> Void)? = nil) {
        _requireConfigurationLock("setExposureModeCustom(duration:iso:completionHandler:)")
        _setCustomExposure(aperture: nil, duration: duration, iso: ISO, handler)
    }

    @discardableResult open func setExposureModeCustom(duration: CMTime, iso ISO: Float) async -> CMTime {
        await withCheckedContinuation { c in setExposureModeCustom(duration: duration, iso: ISO) { c.resume(returning: $0) } }
    }

    /// Custom exposure with a lens aperture too: one of the active format's `recommendedLensApertureStops`
    /// (Camera2's `LENS_INFO_AVAILABLE_APERTURES`; anything else stops the app, where iOS raises
    /// `NSInvalidArgumentException`), or `currentLensAperture` to keep the lens's.
    open func setExposureModeCustom(lensAperture: Float, duration: CMTime, iso ISO: Float,
                                    completionHandler handler: (@Sendable (CMTime) -> Void)? = nil) {
        _requireConfigurationLock("setExposureModeCustom(lensAperture:duration:iso:completionHandler:)")
        let format = activeFormat
        let aperture: Float? = lensAperture == Self.currentLensAperture ? nil : lensAperture
        if let aperture {
            _requireArgument(format.recommendedLensApertureStops.contains { abs($0 - aperture) < 0.01 },
                             "setExposureModeCustom(lensAperture:duration:iso:completionHandler:)",
                             "f/\(aperture) isn't one of the lens's apertures")
        }
        _setCustomExposure(aperture: aperture, duration: duration, iso: ISO, handler)
    }

    @discardableResult open func setExposureModeCustom(lensAperture: Float, duration: CMTime, iso ISO: Float) async -> CMTime {
        await withCheckedContinuation { c in
            setExposureModeCustom(lensAperture: lensAperture, duration: duration, iso: ISO) { c.resume(returning: $0) }
        }
    }

    private func _setCustomExposure(aperture: Float?, duration: CMTime, iso ISO: Float, _ handler: ((CMTime) -> Void)?) {
        _requireArgument(isExposureModeSupported(.custom), "setExposureModeCustom", "the device doesn't support custom exposure")
        let format = activeFormat
        let time = duration == Self.currentExposureDuration || !duration.isValid ? exposureDuration : duration
        let seconds = min(format.maxExposureDuration.seconds, max(format.minExposureDuration.seconds, time.seconds))
        let sensitivity = min(format.maxISO, max(format.minISO, ISO == Self.currentISO ? iso : ISO))
        lock.withLock {
            _exposureMode = .custom
            _customExposure = (CMTime(seconds: seconds, preferredTimescale: 1_000_000_000), sensitivity)
            _customAperture = aperture
        }
        changed()
        _settingApplied(handler)
    }

    /// Whether the camera picks the lens aperture: always, but in custom exposure with a set aperture (Camera2's
    /// auto-exposure controls `LENS_APERTURE` while it runs).
    open var automaticallyAdjustsLensAperture: Bool { lock.withLock { _exposureMode != .custom || _customAperture == nil } }

    /// The aperture a session asks the camera for, nil for the auto-exposure's.
    var _apertureSetting: Float? { lock.withLock { _exposureMode == .custom ? _customAperture : nil } }

    /// Whether the camera picks the exposure time: in every mode but custom.
    open var automaticallyAdjustsExposureDuration: Bool { exposureMode != .custom }
    /// Whether the camera picks the sensitivity: in every mode but custom.
    open var automaticallyAdjustsISO: Bool { exposureMode != .custom }

    var _customExposureSetting: (duration: Double, iso: Int)? {
        lock.withLock { _customExposure.map { ($0.duration.seconds, Int($0.iso.rounded())) } }
    }

    open var isExposurePointOfInterestSupported: Bool { _camera != nil }
    open var isExposureRectOfInterestSupported: Bool { false }
    open var minExposureRectOfInterestSize: CGSize { .zero }

    open var exposurePointOfInterest: CGPoint {
        get { lock.withLock { _exposurePoint } }
        set {
            _requireConfigurationLock("exposurePointOfInterest")
            lock.withLock { _exposurePoint = newValue }
        }
    }

    open var exposureRectOfInterest: CGRect {
        get { defaultRectForExposurePoint(ofInterest: exposurePointOfInterest) }
        set { exposurePointOfInterest = CGPoint(x: newValue.midX, y: newValue.midY) }
    }

    /// While the camera's auto-exposure searches, from its capture results.
    open var isAdjustingExposure: Bool { lock.withLock { _frameState?.isExposing ?? false } }
    open var minExposureTargetBias: Float { Float(_camera?.minExposureBias ?? 0) }
    open var maxExposureTargetBias: Float { Float(_camera?.maxExposureBias ?? 0) }
    open var exposureTargetBias: Float { lock.withLock { _bias } }
    open var exposureTargetOffset: Float { 0 }
    /// The camera's exposure time from its capture results while a session runs; else the set one in custom mode,
    /// or the format's shortest.
    open var exposureDuration: CMTime {
        let (state, custom) = lock.withLock { (_frameState, _customExposure) }
        if let state, state.exposureDuration > 0 { return CMTime(seconds: state.exposureDuration, preferredTimescale: 1_000_000_000) }
        return custom?.duration ?? activeFormat.minExposureDuration
    }

    /// The camera's sensitivity from its capture results while a session runs; else the set one in custom mode, or
    /// the format's lowest.
    open var iso: Float {
        let (state, custom) = lock.withLock { (_frameState, _customExposure) }
        if let state, state.iso > 0 { return Float(state.iso) }
        return custom?.iso ?? activeFormat.minISO
    }
    open var isFaceDrivenAutoExposureEnabled: Bool = false { willSet { _requireConfigurationLock("isFaceDrivenAutoExposureEnabled") } }
    open var automaticallyAdjustsFaceDrivenAutoExposureEnabled: Bool = true { willSet { _requireConfigurationLock("automaticallyAdjustsFaceDrivenAutoExposureEnabled") } }
    open var isLowLightBoostSupported: Bool { false }
    open var isLowLightBoostEnabled: Bool { false }
    open var automaticallyEnablesLowLightBoostWhenAvailable: Bool = false { willSet { _requireConfigurationLock("automaticallyEnablesLowLightBoostWhenAvailable") } }
    open var isVideoHDREnabled: Bool = false { willSet { _requireConfigurationLock("isVideoHDREnabled") } }
    open var automaticallyAdjustsVideoHDREnabled: Bool = true { willSet { _requireConfigurationLock("automaticallyAdjustsVideoHDREnabled") } }
    open var isGlobalToneMappingEnabled: Bool = false { willSet { _requireConfigurationLock("isGlobalToneMappingEnabled") } }

    /// Sets the compensation (clamped to the camera's range, in its steps); the handler runs on the main queue.
    open func setExposureTargetBias(_ bias: Float, completionHandler handler: (@Sendable (CMTime) -> Void)? = nil) {
        _requireConfigurationLock("setExposureTargetBias(_:completionHandler:)")
        let wanted = bias == Self.currentExposureTargetBias ? exposureTargetBias : bias
        let clamped = min(maxExposureTargetBias, max(minExposureTargetBias, wanted))
        lock.withLock { _bias = clamped }
        changed()
        if let handler {
            DispatchQueue.main.async { handler(CMTime(seconds: ProcessInfo.processInfo.systemUptime, preferredTimescale: 1_000_000_000)) }
        }
    }

    open func setExposureTargetBias(_ bias: Float) async -> CMTime {
        await withCheckedContinuation { c in setExposureTargetBias(bias) { c.resume(returning: $0) } }
    }

    var _exposureSetting: (CameraControlMode, CGPoint, Float) {
        lock.withLock {
            let mode: CameraControlMode = _exposureMode == .continuousAutoExposure ? .continuous : _exposureMode == .autoExpose ? .once : .locked
            return (mode, _exposurePoint, _bias)
        }
    }

    // MARK: White balance

    /// All three modes on a camera: continuous runs Camera2's auto white balance, auto runs it until it settles and
    /// then locks (the mode becomes `.locked`, as on iOS), and locked holds it (`CONTROL_AWB_LOCK`).
    open func isWhiteBalanceModeSupported(_ whiteBalanceMode: AVCaptureDevice.WhiteBalanceMode) -> Bool {
        _camera != nil
    }

    /// Needs the configuration lock, and a mode the device supports (else the app stops, where iOS raises).
    open var whiteBalanceMode: AVCaptureDevice.WhiteBalanceMode {
        get { lock.withLock { _whiteBalanceMode } }
        set {
            _requireConfigurationLock("whiteBalanceMode")
            _requireArgument(isWhiteBalanceModeSupported(newValue), "whiteBalanceMode",
                             "the device doesn't support white balance mode \(newValue.rawValue)")
            lock.withLock {
                _whiteBalanceMode = newValue
                _lockedGains = nil
            }
            changed()
        }
    }

    /// While the camera's auto white balance searches, from its capture results.
    open var isAdjustingWhiteBalance: Bool { lock.withLock { _frameState?.isBalancingWhite ?? false } }
    /// With Camera2's manual post-processing capability.
    open var isLockingWhiteBalanceWithCustomDeviceGainsSupported: Bool { _camera?.hasManualPostProcessing ?? false }
    /// Camera2 doesn't publish a largest gain; 4, about what iOS cameras report.
    open var maxWhiteBalanceGain: Float { 4 }

    /// The camera's gains (green 1) from its capture results while a session runs; else the locked ones, or 1.
    open var deviceWhiteBalanceGains: AVCaptureDevice.WhiteBalanceGains {
        let (state, locked) = lock.withLock { (_frameState, _lockedGains) }
        if let state { return WhiteBalanceGains(redGain: state.redGain, greenGain: state.greenGain, blueGain: state.blueGain) }
        return locked ?? WhiteBalanceGains()
    }

    /// The gains that would make the scene's average grey: while white balance is locked, estimated from the
    /// preview's average colour (about twice a second); while auto white balance runs, the gains it picked.
    open var grayWorldDeviceWhiteBalanceGains: AVCaptureDevice.WhiteBalanceGains {
        if let state = lock.withLock({ _frameState }), state.grayWorldRedGain > 0, state.grayWorldBlueGain > 0 {
            return WhiteBalanceGains(redGain: state.grayWorldRedGain, greenGain: 1, blueGain: state.grayWorldBlueGain)
        }
        return deviceWhiteBalanceGains
    }

    /// Locks white balance at the gains, each 1 through `maxWhiteBalanceGain`; `currentWhiteBalanceGains` locks the
    /// camera's own. Custom gains need `isLockingWhiteBalanceWithCustomDeviceGainsSupported` (Camera2's
    /// `COLOR_CORRECTION_GAINS` with the `TRANSFORM_MATRIX` mode). As on iOS, other gains stop the app (iOS raises
    /// `NSInvalidArgumentException`), and so does calling it without the configuration lock. The handler gets the
    /// timestamp of the first frame with it, on the main queue.
    open func setWhiteBalanceModeLocked(with whiteBalanceGains: AVCaptureDevice.WhiteBalanceGains,
                                        completionHandler handler: (@Sendable (CMTime) -> Void)? = nil) {
        _requireConfigurationLock("setWhiteBalanceModeLocked(with:completionHandler:)")
        let keep = whiteBalanceGains == Self.currentWhiteBalanceGains
        if !keep {
            _requireArgument(isLockingWhiteBalanceWithCustomDeviceGainsSupported, "setWhiteBalanceModeLocked(with:completionHandler:)",
                             "the device doesn't take custom white balance gains")
            let top = maxWhiteBalanceGain
            let gains = [whiteBalanceGains.redGain, whiteBalanceGains.greenGain, whiteBalanceGains.blueGain]
            _requireArgument(gains.allSatisfy { $0 >= 1 && $0 <= top }, "setWhiteBalanceModeLocked(with:completionHandler:)",
                             "each gain must be 1 through maxWhiteBalanceGain (\(top)), not \(gains)")
        }
        lock.withLock {
            _whiteBalanceMode = .locked
            _lockedGains = keep ? nil : whiteBalanceGains
        }
        changed()
        _settingApplied(handler)
    }

    @discardableResult open func setWhiteBalanceModeLocked(with whiteBalanceGains: AVCaptureDevice.WhiteBalanceGains) async -> CMTime {
        await withCheckedContinuation { c in setWhiteBalanceModeLocked(with: whiteBalanceGains) { c.resume(returning: $0) } }
    }

    /// Locks white balance at a temperature and tint, through `deviceWhiteBalanceGains(for:)`, scaled so the
    /// smallest gain is 1 and clamped to `maxWhiteBalanceGain`.
    open func setWhiteBalanceModeLocked(whiteBalanceTemperatureAndTintValues: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues,
                                        handler: ((CMTime) -> Void)? = nil) {
        let gains = deviceWhiteBalanceGains(for: whiteBalanceTemperatureAndTintValues)
        let bottom = min(gains.redGain, gains.greenGain, gains.blueGain)
        let scale = bottom > 0 ? 1 / bottom : 1, top = maxWhiteBalanceGain
        // Clamped both ways: dividing by the smallest gain can land a rounding step under 1.
        func fit(_ g: Float) -> Float { min(top, max(1, g * scale)) }
        let scaled = WhiteBalanceGains(redGain: fit(gains.redGain), greenGain: fit(gains.greenGain), blueGain: fit(gains.blueGain))
        nonisolated(unsafe) let handler = handler
        setWhiteBalanceModeLocked(with: scaled) { time in handler?(time) }
    }

    var _whiteBalanceSetting: CameraWhiteBalance {
        lock.withLock {
            switch _whiteBalanceMode {
            case .continuousAutoWhiteBalance: return .auto
            case .autoWhiteBalance: return .once
            case .locked: return _lockedGains.map { .gains(red: $0.redGain, green: $0.greenGain, blue: $0.blueGain) } ?? .locked
            }
        }
    }

    // MARK: Capture results

    /// Runs a setting's completion handler once a frame has it, or now when no session streams.
    private func _settingApplied(_ handler: ((CMTime) -> Void)?) {
        guard let handler else { return }
        if _session?._isStreaming == true {
            lock.withLock { _settingHandlers.append(handler) }
        } else {
            DispatchQueue.main.async { handler(CMTime(seconds: ProcessInfo.processInfo.systemUptime, preferredTimescale: 1_000_000_000)) }
        }
    }

    /// A session's camera reported a frame's state (main queue).
    func _frameStateChanged(_ state: CameraFrameState?) {
        let handlers = lock.withLock { () -> [(CMTime) -> Void] in
            _frameState = state
            defer { _settingHandlers = [] }
            return _settingHandlers
        }
        let time = CMTime(seconds: state?.timestamp ?? ProcessInfo.processInfo.systemUptime, preferredTimescale: 1_000_000_000)
        for handler in handlers { handler(time) }
    }

    /// A session's camera finished a one-shot focus, exposure or white balance: as on iOS, the mode becomes locked
    /// (main queue).
    func _controlsSettled(focus: Bool, exposure: Bool, whiteBalance: Bool) {
        let changed = lock.withLock { () -> Bool in
            var changed = false
            if focus, _focusMode == .autoFocus { _focusMode = .locked; changed = true }
            if exposure, _exposureMode == .autoExpose { _exposureMode = .locked; changed = true }
            if whiteBalance, _whiteBalanceMode == .autoWhiteBalance { _whiteBalanceMode = .locked; _lockedGains = nil; changed = true }
            return changed
        }
        if changed { self.changed() }
    }

    /// The white point the gains make neutral, through linear sRGB.
    open func chromaticityValues(for whiteBalanceGains: AVCaptureDevice.WhiteBalanceGains) -> AVCaptureDevice.WhiteBalanceChromaticityValues {
        let r = Double(1 / max(0.0001, whiteBalanceGains.redGain)), g = Double(1 / max(0.0001, whiteBalanceGains.greenGain))
        let b = Double(1 / max(0.0001, whiteBalanceGains.blueGain))
        let x = 0.4124 * r + 0.3576 * g + 0.1805 * b, y = 0.2126 * r + 0.7152 * g + 0.0722 * b, z = 0.0193 * r + 0.1192 * g + 0.9505 * b
        let sum = max(0.0001, x + y + z)
        return WhiteBalanceChromaticityValues(x: Float(x / sum), y: Float(y / sum))
    }

    /// The gains that make a white point neutral (the inverse of `chromaticityValues(for:)`), green 1.
    open func deviceWhiteBalanceGains(for chromaticityValues: AVCaptureDevice.WhiteBalanceChromaticityValues) -> AVCaptureDevice.WhiteBalanceGains {
        let x = Double(chromaticityValues.x), y = max(0.0001, Double(chromaticityValues.y))
        let X = x / y, Y = 1.0, Z = (1 - x - y) / y
        let r = 3.2406 * X - 1.5372 * Y - 0.4986 * Z, g = -0.9689 * X + 1.8758 * Y + 0.0415 * Z, b = 0.0557 * X - 0.2040 * Y + 1.0570 * Z
        let gr = Float(max(0.0001, g) / max(0.0001, r)), gb = Float(max(0.0001, g) / max(0.0001, b))
        return WhiteBalanceGains(redGain: gr, greenGain: 1, blueGain: gb)
    }

    /// The correlated colour temperature of the gains' white point (the closest point of the Planckian locus in
    /// CIE 1960 uv), and its tint: the distance from the locus, scaled by 3000 as raw converters do, positive
    /// towards magenta (below the locus) and negative towards green.
    open func temperatureAndTintValues(for whiteBalanceGains: AVCaptureDevice.WhiteBalanceGains) -> AVCaptureDevice.WhiteBalanceTemperatureAndTintValues {
        let c = chromaticityValues(for: whiteBalanceGains)
        let (temperature, tint) = _WhiteBalanceMath.temperatureAndTint(x: Double(c.x), y: Double(c.y))
        return WhiteBalanceTemperatureAndTintValues(temperature: Float(temperature), tint: Float(tint))
    }

    /// The gains for a temperature (1667 through 25000 K) and tint, the inverse of
    /// `temperatureAndTintValues(for:)`.
    open func deviceWhiteBalanceGains(for tempAndTintValues: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues) -> AVCaptureDevice.WhiteBalanceGains {
        let (x, y) = _WhiteBalanceMath.chromaticity(temperature: Double(tempAndTintValues.temperature), tint: Double(tempAndTintValues.tint))
        return deviceWhiteBalanceGains(for: WhiteBalanceChromaticityValues(x: Float(x), y: Float(y)))
    }

    // MARK: Zoom

    open var minAvailableVideoZoomFactor: CGFloat { 1 }
    open var maxAvailableVideoZoomFactor: CGFloat { CGFloat(_camera?.maxZoom ?? 1) }
    open var displayVideoZoomFactorMultiplier: CGFloat { 1 }
    open var virtualDeviceSwitchOverVideoZoomFactors: [NSNumber] { [] }

    @available(*, deprecated, message: "Use virtualDeviceSwitchOverVideoZoomFactors instead")
    open var dualCameraSwitchOverVideoZoomFactor: CGFloat { 1 }

    /// Clamped to 1 through the camera's largest zoom; setting it cancels a ramp.
    open var videoZoomFactor: CGFloat {
        get { lock.withLock { _zoom } }
        set {
            _requireConfigurationLock("videoZoomFactor")
            _cancelRamp()
            _setZoom(newValue)
        }
    }

    private func _setZoom(_ factor: CGFloat) {
        let clamped = min(maxAvailableVideoZoomFactor, max(1, factor))
        lock.withLock { _zoom = clamped }
        changed()
    }

    open var isRampingVideoZoom: Bool { lock.withLock { _zoomRamp != nil } }

    /// Zooms smoothly to the factor at a rate in powers of two per second, in steps on the main queue.
    open func ramp(toVideoZoomFactor factor: CGFloat, withRate rate: Float) {
        _requireConfigurationLock("ramp(toVideoZoomFactor:withRate:)")
        _cancelRamp()
        let target = min(maxAvailableVideoZoomFactor, max(1, factor))
        guard rate > 0 else { _setZoom(target); return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        let step = 1.0 / 30
        let factorPerStep = CGFloat(pow(2, Double(rate) * step))
        timer.schedule(deadline: .now(), repeating: step)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let current = self.videoZoomFactor
            let next = target > current ? min(target, current * factorPerStep) : max(target, current / factorPerStep)
            self._setZoom(next)
            if next == target { self._cancelRamp() }
        }
        lock.withLock { _zoomRamp = timer }
        timer.resume()
    }

    open func cancelVideoZoomRamp() {
        _requireConfigurationLock("cancelVideoZoomRamp()")
        _cancelRamp()
    }

    private func _cancelRamp() {
        let timer = lock.withLock { () -> DispatchSourceTimer? in
            defer { _zoomRamp = nil }
            return _zoomRamp
        }
        timer?.cancel()
    }

    // MARK: Other state

    open var systemPressureState: AVCaptureDevice.SystemPressureState { SystemPressureState() }
    /// `.auto` on a virtual device (Android switches a logical camera's lenses as it zooms), else `.unsupported`.
    open var activePrimaryConstituentDeviceSwitchingBehavior: AVCaptureDevice.PrimaryConstituentDeviceSwitchingBehavior {
        isVirtualDevice ? .auto : .unsupported
    }
    open var primaryConstituentDeviceSwitchingBehavior: AVCaptureDevice.PrimaryConstituentDeviceSwitchingBehavior {
        isVirtualDevice ? .auto : .unsupported
    }
    open var activePrimaryConstituent: AVCaptureDevice? { nil }
    open var supportedFallbackPrimaryConstituentDevices: [AVCaptureDevice] { [] }
    open var fallbackPrimaryConstituentDevices: [AVCaptureDevice] = []
    open var primaryConstituentDeviceRestrictedSwitchingBehaviorConditions: AVCaptureDevice.PrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions { [] }
    open var activePrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions: AVCaptureDevice.PrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions { [] }
    open var isPrimaryConstituentDeviceSwitchingBehaviorLockedWithDeviceSupported: Bool { false }
    open var supportedExposureSignals: Set<AVCaptureDeviceExposureSignal> { [] }
    open var activeExposureSignals: Set<AVCaptureDeviceExposureSignal> { [] }
    open var spatialCaptureDiscomfortReasons: Set<AVSpatialCaptureDiscomfortReason> { [] }
    open var cinematicVideoCaptureSceneMonitoringStatuses: Set<AVCaptureSceneMonitoringStatus> { [] }
    open var isCameraLensSmudgeDetectionEnabled: Bool { false }
    open var cameraLensSmudgeDetectionStatus: AVCaptureCameraLensSmudgeDetectionStatus { .disabled }
    open var cameraLensSmudgeDetectionInterval: CMTime { .invalid }
    open var isAutoVideoFrameRateEnabled: Bool = false { willSet { _requireConfigurationLock("isAutoVideoFrameRateEnabled") } }

    open override var description: String { "<AVCaptureDevice \(localizedName) \(uniqueID)>" }
}

// MARK: - Discovery

extension AVCaptureDevice {
    /// Finds the devices of some types, for a media type and position.
    open class DiscoverySession: NSObject, @unchecked Sendable {
        private let types: [AVCaptureDevice.DeviceType]
        private let mediaType: AVMediaType?
        private let position: AVCaptureDevice.Position

        public convenience init(deviceTypes: [AVCaptureDevice.DeviceType], mediaType: AVMediaType?, position: AVCaptureDevice.Position) {
            self.init(types: deviceTypes, mediaType: mediaType, position: position)
        }

        private init(types: [AVCaptureDevice.DeviceType], mediaType: AVMediaType?, position: AVCaptureDevice.Position) {
            self.types = types
            self.mediaType = mediaType
            self.position = position
            super.init()
        }

        /// The devices now, in the order of the types asked for.
        open var devices: [AVCaptureDevice] {
            let all = AVCaptureDevice._all().filter { d in
                (mediaType.map { d.hasMediaType($0) } ?? true) && (position == .unspecified || d.position == position)
            }
            return types.flatMap { type in all.filter { $0.deviceType == type } }
        }

        /// Sets of cameras that can run together: none here.
        open var supportedMultiCamDeviceSets: [Set<AVCaptureDevice>] { [] }
    }

    /// The rotation that keeps preview and captured images level with the horizon, from the interface orientation.
    open class RotationCoordinator: NSObject, @unchecked Sendable {
        private weak var _device: AVCaptureDevice?
        private weak var _previewLayer: CALayer?

        public init(device: AVCaptureDevice, previewLayer: CALayer?) {
            _device = device
            _previewLayer = previewLayer
            super.init()
        }

        open var device: AVCaptureDevice? { _device }
        open var previewLayer: CALayer? { _previewLayer }

        open var videoRotationAngleForHorizonLevelPreview: CGFloat { videoRotationAngleRelative(toDeviceOrientation: _AVInterface.orientation) }
        open var videoRotationAngleForHorizonLevelCapture: CGFloat { videoRotationAngleRelative(toDeviceOrientation: _AVInterface.orientation) }

        /// 90 for portrait; landscape depends on which way the camera faces.
        open func videoRotationAngleRelative(toDeviceOrientation deviceOrientation: AVCaptureVideoOrientation) -> CGFloat {
            let front = _device?.position == .front
            switch deviceOrientation {
            case .portrait: return 90
            case .portraitUpsideDown: return 270
            case .landscapeRight: return front ? 180 : 0
            case .landscapeLeft: return front ? 0 : 180
            }
        }
    }
}

/// Colour temperature and tint from scratch: the Planckian locus from Kim et al.'s cubic fit in CIE 1931 xy
/// (1667 to 25000 K), its points and normals in CIE 1960 uv, and the closest locus point to a white point.
enum _WhiteBalanceMath {
    static let lowest = 1667.0, highest = 25000.0
    /// How much a uv distance from the locus is scaled by to make a tint.
    static let tintScale = 3000.0

    /// The locus's xy at a temperature.
    static func locusXY(_ kelvin: Double) -> (x: Double, y: Double) {
        let t = min(highest, max(lowest, kelvin))
        let x = t <= 4000 ? -0.2661239e9 / (t * t * t) - 0.2343589e6 / (t * t) + 0.8776956e3 / t + 0.179910
            : -3.0258469e9 / (t * t * t) + 2.1070379e6 / (t * t) + 0.2226347e3 / t + 0.240390
        let y: Double
        if t <= 2222 { y = -1.1063814 * x * x * x - 1.34811020 * x * x + 2.18555832 * x - 0.20219683 }
        else if t <= 4000 { y = -0.9549476 * x * x * x - 1.37418593 * x * x + 2.09137015 * x - 0.16748867 }
        else { y = 3.0817580 * x * x * x - 5.87338670 * x * x + 3.75112997 * x - 0.37001483 }
        return (x, y)
    }

    static func uv(x: Double, y: Double) -> (u: Double, v: Double) {
        let d = -2 * x + 12 * y + 3
        return (4 * x / d, 6 * y / d)
    }

    static func xy(u: Double, v: Double) -> (x: Double, y: Double) {
        let d = 2 * u - 8 * v + 4
        return (3 * u / d, 2 * v / d)
    }

    static func locusUV(_ kelvin: Double) -> (u: Double, v: Double) {
        let p = locusXY(kelvin)
        return uv(x: p.x, y: p.y)
    }

    /// The unit normal of the locus at a temperature, pointing to larger v (towards green).
    static func normal(_ kelvin: Double) -> (u: Double, v: Double) {
        let mired = 1e6 / kelvin
        let a = locusUV(1e6 / (mired + 0.5)), b = locusUV(1e6 / max(1, mired - 0.5))
        let du = b.u - a.u, dv = b.v - a.v, length = max(1e-12, (du * du + dv * dv).squareRoot())
        var n = (u: -dv / length, v: du / length)
        if n.v < 0 { n = (-n.u, -n.v) }
        return n
    }

    static func temperatureAndTint(x: Double, y: Double) -> (temperature: Double, tint: Double) {
        let p = uv(x: x, y: y)
        func distance(_ mired: Double) -> Double {
            let q = locusUV(1e6 / mired)
            return (p.u - q.u) * (p.u - q.u) + (p.v - q.v) * (p.v - q.v)
        }
        // A coarse scan over reciprocal temperature, then a golden-section search around the best step.
        let low = 1e6 / highest, high = 1e6 / lowest
        var best = low, bestDistance = Double.greatestFiniteMagnitude
        for step in 0...120 {
            let m = low + (high - low) * Double(step) / 120
            let d = distance(m)
            if d < bestDistance { best = m; bestDistance = d }
        }
        let width = (high - low) / 120
        var a = max(low, best - width), b = min(high, best + width)
        let ratio = (5.0.squareRoot() - 1) / 2
        for _ in 0..<60 {
            let c = b - ratio * (b - a), d = a + ratio * (b - a)
            if distance(c) < distance(d) { b = d } else { a = c }
        }
        let mired = (a + b) / 2, kelvin = 1e6 / mired
        let q = locusUV(kelvin), n = normal(kelvin)
        let offset = (p.u - q.u) * n.u + (p.v - q.v) * n.v
        return (kelvin, -offset * tintScale)
    }

    static func chromaticity(temperature: Double, tint: Double) -> (x: Double, y: Double) {
        let kelvin = min(highest, max(lowest, temperature))
        let q = locusUV(kelvin), n = normal(kelvin)
        let offset = -tint / tintScale
        return xy(u: q.u + n.u * offset, v: q.v + n.v * offset)
    }
}

/// What a device keeps for the features Android has no control for.
final class _DeviceFeatureState: @unchecked Sendable {
    struct Values {
        var apertureRateLimit: Float = 0
        var automaticExposureSignals = true
    }
    private let lock = NSLock()
    private var values = Values()
    func withLock<T>(_ body: (inout Values) -> T) -> T { lock.withLock { body(&values) } }
}
