import Foundation
import CoreGraphics
import CoreMedia
import UIKitPlatform

// The camera features iOS reports per device and format that Android's Camera2 either has in another form (lens
// poses, fixed frame rates) or doesn't have: depth formats, dynamic aspect ratios, subject tracking, exposure signals
// and external sync. Those report that they aren't supported, and turning one on stops the app as iOS raises for an
// unsupported feature.

extension AVCaptureDevice {
    // MARK: Depth

    /// No depth formats (`activeFormat.supportedDepthDataFormats` is empty), so nil; setting a format stops the app
    /// as iOS raises for one that isn't the active format's.
    public var activeDepthDataFormat: AVCaptureDevice.Format? {
        get { nil }
        set {
            _requireConfigurationLock("activeDepthDataFormat")
            _requireArgument(newValue == nil, "activeDepthDataFormat", "the active format has no depth formats")
        }
    }

    /// Invalid, as there's no depth format; only an invalid time can be set.
    public var activeDepthDataMinFrameDuration: CMTime {
        get { .invalid }
        set {
            _requireConfigurationLock("activeDepthDataMinFrameDuration")
            _requireArgument(!newValue.isValid, "activeDepthDataMinFrameDuration", "the device has no active depth format")
        }
    }

    // MARK: Lens aperture

    /// How fast the auto-exposure may change a variable aperture, in f-stops per second. Kept: Camera2's
    /// auto-exposure picks the aperture itself, at its own pace.
    public var autoExposureLensApertureRateLimit: Float {
        get { _features.withLock { $0.apertureRateLimit } }
        set {
            _requireConfigurationLock("autoExposureLensApertureRateLimit")
            _features.withLock { $0.apertureRateLimit = max(0, newValue) }
        }
    }

    // MARK: Exposure signals

    /// Kept; there are no exposure signals (`supportedExposureSignals` is empty).
    public var automaticallyEnablesExposureSignals: Bool {
        get { _features.withLock { $0.automaticExposureSignals } }
        set {
            _requireConfigurationLock("automaticallyEnablesExposureSignals")
            _features.withLock { $0.automaticExposureSignals = newValue }
        }
    }

    /// Only signals in `supportedExposureSignals` (none here) can be enabled.
    public var enabledExposureSignals: Set<AVCaptureDeviceExposureSignal> {
        get { [] }
        set {
            _requireConfigurationLock("enabledExposureSignals")
            _requireArgument(newValue.isSubset(of: supportedExposureSignals), "enabledExposureSignals",
                             "the device doesn't support these exposure signals")
        }
    }

    // MARK: Subject tracking

    /// Subject-tracking autofocus isn't there (`activeFormat.isContinuousAutoFocusTrackingSupported` is false).
    public var isContinuousAutoFocusTrackingEnabled: Bool {
        get { false }
        set {
            _requireConfigurationLock("isContinuousAutoFocusTrackingEnabled")
            _requireArgument(!newValue || activeFormat.isContinuousAutoFocusTrackingSupported, "isContinuousAutoFocusTrackingEnabled",
                             "the active format doesn't support continuous autofocus tracking")
        }
    }

    public var isContinuousAutoFocusTrackingSubjectAcquired: Bool { false }

    /// 0: there's no subject tracking to bias.
    public var continuousAutoFocusTrackingLensPositionBias: Float {
        get { 0 }
        set {
            _requireConfigurationLock("continuousAutoFocusTrackingLensPositionBias")
            _requireArgument(newValue == 0 || isContinuousAutoFocusTrackingEnabled, "continuousAutoFocusTrackingLensPositionBias",
                             "continuous autofocus tracking isn't on")
        }
    }

    // MARK: Dynamic aspect ratio

    /// Nil: the formats have no dynamic aspect ratios (`supportedDynamicAspectRatios` is empty).
    public var dynamicAspectRatio: AVCaptureDevice.AspectRatio? { nil }

    /// The active format's dimensions, as no dynamic aspect ratio crops them.
    public var dynamicDimensions: CMVideoDimensions {
        let size = activeFormat._size
        return CMVideoDimensions(width: Int32(clamping: size.width), height: Int32(clamping: size.height))
    }

    /// Fails with `AVError.unsupportedDeviceActiveFormat` for an aspect ratio the active format doesn't list (all of
    /// them here); the handler runs on the main queue.
    public func setDynamicAspectRatio(_ dynamicAspectRatio: AVCaptureDevice.AspectRatio,
                                      completionHandler handler: (@Sendable (CMTime, (any Error)?) -> Void)? = nil) {
        _requireConfigurationLock("setDynamicAspectRatio(_:completionHandler:)")
        let supported = activeFormat.supportedDynamicAspectRatios.contains(dynamicAspectRatio)
        guard let handler else { return }
        let name = dynamicAspectRatio.rawValue
        DispatchQueue.main.async {
            let now = CMTime(seconds: ProcessInfo.processInfo.systemUptime, preferredTimescale: 1_000_000_000)
            handler(now, supported ? nil : AVError(.unsupportedDeviceActiveFormat, userInfo: [
                NSLocalizedDescriptionKey: "The active format doesn't support the aspect ratio \(name)"]))
        }
    }

    @discardableResult public func setDynamicAspectRatio(_ dynamicAspectRatio: AVCaptureDevice.AspectRatio) async throws -> CMTime {
        try await withCheckedThrowingContinuation { continuation in
            setDynamicAspectRatio(dynamicAspectRatio) { time, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: time) }
            }
        }
    }

    // MARK: Sync and locked frame durations

    /// Whether the device follows an external sync device: never (there are none on Android).
    public var isFollowingExternalSyncDevice: Bool { false }
    public var minSupportedExternalSyncFrameDuration: CMTime { .invalid }
    /// Whether the signal compensation delay can change while running: there's no external sync to compensate.
    public var isAdjustingSignalCompensationDelayWhileRunningSupported: Bool { false }

    /// The shortest frame duration the camera can hold exactly: one frame at the highest rate of the active
    /// format's fixed frame rate ranges (those whose lowest and highest rates are the same); invalid without one.
    public var minSupportedLockedVideoFrameDuration: CMTime {
        let fixed = activeFormat.videoSupportedFrameRateRanges.filter { $0.minFrameRate == $0.maxFrameRate }
        guard let top = fixed.map(\.maxFrameRate).max() else { return .invalid }
        return AVFrameRateRange._duration(top)
    }

    /// Whether a duration is one the camera can hold exactly (a fixed frame rate range of the active format).
    func _isLockableFrameDuration(_ duration: CMTime) -> Bool {
        guard duration.isNumeric, duration.seconds > 0 else { return false }
        let rate = 1 / duration.seconds
        return activeFormat.videoSupportedFrameRateRanges.contains {
            $0.minFrameRate == $0.maxFrameRate && abs($0.maxFrameRate - rate) < rate * 1e-4
        }
    }

    // MARK: Virtual devices

    /// A virtual device (a Camera2 logical multi-camera) switches between its cameras as its zoom changes, as
    /// Android decides: only `.auto` can be set, and only on one.
    public func setPrimaryConstituentDeviceSwitchingBehavior(_ switchingBehavior: AVCaptureDevice.PrimaryConstituentDeviceSwitchingBehavior,
                                                             restrictedSwitchingBehaviorConditions: AVCaptureDevice.PrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions) {
        _requireConfigurationLock("setPrimaryConstituentDeviceSwitchingBehavior(_:restrictedSwitchingBehaviorConditions:)")
        _requireArgument(isVirtualDevice && switchingBehavior == .auto && restrictedSwitchingBehaviorConditions.isEmpty,
                         "setPrimaryConstituentDeviceSwitchingBehavior(_:restrictedSwitchingBehaviorConditions:)",
                         "Android switches a logical camera's lenses itself; only .auto is supported, on a virtual device")
    }

    /// Stops the app as iOS raises when `isPrimaryConstituentDeviceSwitchingBehaviorLockedWithDeviceSupported` is
    /// false: Android doesn't let an app pin a logical camera to one of its lenses while it streams.
    public func setPrimaryConstituentDeviceSwitchingBehaviorLockedWith(_ device: AVCaptureDevice) {
        _requireConfigurationLock("setPrimaryConstituentDeviceSwitchingBehaviorLockedWith(_:)")
        _requireArgument(isPrimaryConstituentDeviceSwitchingBehaviorLockedWithDeviceSupported,
                         "setPrimaryConstituentDeviceSwitchingBehaviorLockedWith(_:)", "locking to a constituent device isn't supported")
    }

    // MARK: Lens poses

    /// The transform from one camera's coordinates to another's, from Camera2's lens poses (`LENS_POSE_ROTATION`
    /// and `LENS_POSE_TRANSLATION`, which share a reference): a 3 by 3 rotation and a translation in millimetres, as
    /// four columns of three floats (each padded to four, 64 bytes). Nil when either camera doesn't report its pose.
    @discardableResult public class func extrinsicMatrix(from fromDevice: AVCaptureDevice, to toDevice: AVCaptureDevice) -> Data? {
        guard let a = fromDevice._camera, let b = toDevice._camera else { return nil }
        let columns: [[Float]]
        if a.identifier == b.identifier {
            columns = [[1, 0, 0], [0, 1, 0], [0, 0, 1], [0, 0, 0]]
        } else {
            guard a.poseRotation.count == 4, b.poseRotation.count == 4, a.poseTranslation.count == 3, b.poseTranslation.count == 3
            else { return nil }
            columns = _LensPose.extrinsicColumns(fromRotation: a.poseRotation, translation: a.poseTranslation,
                                                 toRotation: b.poseRotation, translation: b.poseTranslation)
        }
        var data = Data(capacity: 64)
        for column in columns {
            for value in column + [0] { withUnsafeBytes(of: value.bitPattern.littleEndian) { data.append(contentsOf: $0) } }
        }
        return data
    }
}

extension AVCaptureDevice.Format {
    /// No simulated (cinematic) aperture: 0.
    public var defaultSimulatedAperture: Float { 0 }
    public var minSimulatedAperture: Float { 0 }
    public var maxSimulatedAperture: Float { 0 }
    /// None: Camera2 streams at one size per session.
    public var supportedDynamicAspectRatios: [AVCaptureDevice.AspectRatio] { [] }
    /// None, as the format has no depth.
    public var supportedVideoZoomFactorsForDepthDataDelivery: [CGFloat] { [] }
    public var supportedVideoZoomRangesForDepthDataDelivery: [ClosedRange<CGFloat>] { [] }
    public var videoMinZoomFactorForDepthDataDelivery: CGFloat { 1 }
    public var videoMaxZoomFactorForDepthDataDelivery: CGFloat { 1 }
    public var zoomFactorsOutsideOfVideoZoomRangesForDepthDeliverySupported: Bool { false }

    /// Whether custom exposure with the aperture, duration and ISO is possible: the camera has Camera2's manual
    /// sensor capability, the aperture is one of the lens's (or `currentLensAperture`) and the duration and ISO are
    /// in the format's ranges (or the `current` values).
    @discardableResult public func supportsExposureModeCustom(lensAperture: Float, duration: CMTime, iso ISO: Float) -> Bool {
        guard let c = _camera, c.hasManualSensor, c.maxISO > 0, c.maxExposureDuration > 0 else { return false }
        let apertureOK = lensAperture == AVCaptureDevice.currentLensAperture
            || recommendedLensApertureStops.contains { abs($0 - lensAperture) < 0.01 }
        let durationOK = duration == AVCaptureDevice.currentExposureDuration
            || (duration.isNumeric && duration.seconds >= minExposureDuration.seconds * (1 - 1e-6)
                && duration.seconds <= maxExposureDuration.seconds * (1 + 1e-6))
        let isoOK = ISO == AVCaptureDevice.currentISO || (ISO >= minISO && ISO <= maxISO)
        return apertureOK && durationOK && isoOK
    }
}

extension AVCaptureDeviceInput {
    /// Invalid: the input follows no external sync device.
    public var activeExternalSyncVideoFrameDuration: CMTime { .invalid }

    /// Holds the camera at exactly this frame duration, one of the active format's fixed frame rates (its
    /// `videoSupportedFrameRateRanges` whose lowest and highest rates match, which Camera2 keeps exactly); an invalid
    /// time lets the device's frame durations decide again. Anything else stops the app, where iOS raises.
    public var activeLockedVideoFrameDuration: CMTime {
        get { device._lockedFrameDuration ?? .invalid }
        set {
            device._requireArgument(!newValue.isValid || device._isLockableFrameDuration(newValue), "activeLockedVideoFrameDuration",
                                    "\(newValue.seconds) s isn't one of the active format's fixed frame rates")
            device._setLockedFrameDuration(newValue.isValid ? newValue : nil)
        }
    }

    /// Audio zoom (`isAudioZoomSupported`) isn't there, so it can only be off.
    public var isAudioZoomEnabled: Bool {
        get { false }
        set { device._requireArgument(!newValue || isAudioZoomSupported, "isAudioZoomEnabled", "audio zoom isn't supported") }
    }

    /// No simulated aperture (the formats' `maxSimulatedAperture` is 0): only 0 can be set.
    public var simulatedAperture: Float {
        get { 0 }
        set { device._requireArgument(newValue == 0, "simulatedAperture", "the active format has no simulated aperture") }
    }
}

/// Lens poses in Camera2's convention: a point in the reference's coordinates goes to a camera's as
/// `R * (p - t)`, with `R` from the camera's rotation quaternion and `t` its translation.
enum _LensPose {
    /// The rotation matrix of a quaternion (x, y, z, w), rows first.
    static func matrix(_ q: [Double]) -> [[Double]] {
        let length = max(1e-12, (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).squareRoot())
        let x = q[0] / length, y = q[1] / length, z = q[2] / length, w = q[3] / length
        return [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    }

    /// The columns of `[R | T]` taking camera A's coordinates to camera B's: `R = R_B * R_Aᵀ` and
    /// `T = R_B * (t_A - t_B)`, in millimetres.
    static func extrinsicColumns(fromRotation qa: [Double], translation ta: [Double], toRotation qb: [Double],
                                 translation tb: [Double]) -> [[Float]] {
        let ra = matrix(qa), rb = matrix(qb)
        var r = [[Double]](repeating: [0, 0, 0], count: 3)
        for i in 0..<3 { for j in 0..<3 { r[i][j] = (0..<3).reduce(0) { $0 + rb[i][$1] * ra[j][$1] } } }
        let d = (0..<3).map { ta[$0] - tb[$0] }
        let t = (0..<3).map { i in (0..<3).reduce(0) { $0 + rb[i][$1] * d[$1] } * 1000 }
        return (0..<3).map { j in (0..<3).map { i in Float(r[i][j]) } } + [t.map(Float.init)]
    }
}
