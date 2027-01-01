import Foundation
import CoreMedia
import UIKitPlatform

/// The older still image output: JPEG stills from the session's camera (the same Camera2 still capture as
/// `AVCapturePhotoOutput`), handed over as sample buffers holding the JPEG.
@available(*, deprecated, message: "Use AVCapturePhotoOutput instead")
open class AVCaptureStillImageOutput: AVCaptureOutput, @unchecked Sendable {
    private var _capturing = false
    private var _settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.jpeg.rawValue]

    public override init() { super.init() }

    /// Only JPEG: `AVVideoCodecKey` with `AVVideoCodecType.jpeg` (and optionally `AVVideoQualityKey`). Anything else
    /// stops the app, as iOS raises.
    open var outputSettings: [String: Any] {
        get { _settings }
        set {
            let codec = newValue[AVVideoCodecKey] as? String ?? (newValue[AVVideoCodecKey] as? AVVideoCodecType)?.rawValue
            precondition(newValue[Self.pixelFormatKey] == nil,
                         "AVFoundation: uncompressed stills aren't available here (NSInvalidArgumentException)")
            precondition(codec == nil || codec == AVVideoCodecType.jpeg.rawValue,
                         "AVFoundation: stills are JPEG here, not \(codec ?? "") (NSInvalidArgumentException)")
            _settings = newValue.isEmpty ? [AVVideoCodecKey: AVVideoCodecType.jpeg.rawValue] : newValue
        }
    }

    /// `kCVPixelBufferPixelFormatTypeKey`, which asks for uncompressed stills.
    private static let pixelFormatKey = "PixelFormatType"

    open var availableImageDataCodecTypes: [AVVideoCodecType] { [.jpeg] }
    /// Stills aren't delivered uncompressed here.
    open var availableImageDataCVPixelFormatTypes: [NSNumber] { [] }
    open var isCapturingStillImage: Bool { _capturing }
    /// Camera2 has no separate still stabilization to turn on: false, and the setting is kept.
    open var isStillImageStabilizationSupported: Bool { false }
    open var isStillImageStabilizationActive: Bool { false }
    open var automaticallyEnablesStillImageStabilizationWhenAvailable: Bool = true
    /// Stills are the camera's largest JPEG of the preview's shape, or the photo output's `maxPhotoDimensions`.
    open var isHighResolutionStillImageOutputEnabled: Bool = false
    open var isCameraSensorOrientationCompensationSupported: Bool { false }
    open var isCameraSensorOrientationCompensationEnabled: Bool = false {
        willSet { precondition(!newValue, "AVFoundation: sensor orientation compensation isn't supported (NSInvalidArgumentException)") }
    }
    /// Brackets are taken one still after another, like `AVCapturePhotoOutput`'s: 3 with a camera.
    open var maxBracketedCaptureStillImageCount: Int { _session?._videoDevice == nil ? 1 : 3 }
    open var isLensStabilizationDuringBracketedCaptureSupported: Bool { false }
    open var isLensStabilizationDuringBracketedCaptureEnabled: Bool = false {
        willSet { precondition(!newValue, "AVFoundation: lens stabilization during brackets isn't supported (NSInvalidArgumentException)") }
    }

    /// The JPEG in a still's sample buffer.
    open class func jpegStillImageNSDataRepresentation(_ jpegSampleBuffer: CMSampleBuffer) -> Data? {
        guard let block = jpegSampleBuffer.dataBuffer, let data = try? block.dataBytes(), data.starts(with: [0xFF, 0xD8]) else { return nil }
        return data
    }

    /// Takes a still; the handler is called on the main queue with a sample buffer holding the JPEG.
    open func captureStillImageAsynchronously(from connection: AVCaptureConnection,
                                              completionHandler handler: @escaping (CMSampleBuffer?, (any Error)?) -> Void) {
        nonisolated(unsafe) let handler = handler
        _onMain { self._take([nil]) { buffer, _, error in handler(buffer, error) } }
    }

    /// Nothing needs preparing: the handler gets true.
    open func prepareToCaptureStillImageBracket(from connection: AVCaptureConnection, withSettingsArray settings: [AVCaptureBracketedStillImageSettings],
                                                completionHandler handler: @escaping (Bool, (any Error)?) -> Void) {
        _checkBracket(settings)
        nonisolated(unsafe) let handler = handler
        DispatchQueue.main.async { handler(true, nil) }
    }

    /// Takes one still per setting, one after another, with the camera's exposure changed for each and put back
    /// afterwards; the handler is called once per still on the main queue.
    open func captureStillImageBracketAsynchronously(from connection: AVCaptureConnection, withSettingsArray settings: [AVCaptureBracketedStillImageSettings],
                                                     completionHandler handler: @escaping (CMSampleBuffer?, AVCaptureBracketedStillImageSettings?, (any Error)?) -> Void) {
        _checkBracket(settings)
        nonisolated(unsafe) let handler = handler
        _onMain { self._take(settings, handler) }
    }

    private func _checkBracket(_ settings: [AVCaptureBracketedStillImageSettings]) {
        precondition(!settings.isEmpty && settings.count <= maxBracketedCaptureStillImageCount,
                     "AVFoundation: a bracket of \(settings.count) isn't 1 through maxBracketedCaptureStillImageCount (NSInvalidArgumentException)")
        if settings.contains(where: { $0 is AVCaptureManualExposureBracketedStillImageSettings }) {
            precondition(_session?._videoDevice?.isExposureModeSupported(.custom) == true,
                         "AVFoundation: manual exposure brackets need a camera with custom exposure (NSInvalidArgumentException)")
        }
    }

    /// Main queue.
    private func _take(_ shots: [AVCaptureBracketedStillImageSettings?],
                       _ handler: @escaping (CMSampleBuffer?, AVCaptureBracketedStillImageSettings?, (any Error)?) -> Void) {
        guard let session = _session, session._isStreaming else {
            handler(nil, nil, AVError(.sessionNotRunning, userInfo: [NSLocalizedDescriptionKey: "The session isn't running"]))
            return
        }
        let device = session._videoDevice
        let flash: Int = device?.hasFlash != true || shots.count > 1 ? 0
            : device?.flashMode == .on ? 1 : device?.flashMode == .auto ? 2 : 0
        let restore = shots.contains { $0 != nil } ? device?._exposureRestorer() : nil
        _capturing = true
        func shoot(_ index: Int) {
            guard index < shots.count else {
                restore?()
                _capturing = false
                return
            }
            let bracket = shots[index]
            AVCaptureDevice._expose(device, for: bracket) { [weak self] in
                guard self != nil else { return }
                let path = FileManager.default.temporaryDirectory.appendingPathComponent("AVCaptureStill-\(UUID().uuidString).jpg").path
                session._capturePhoto(to: path, flash: flash) { event in
                    guard case let .photoFinished(_, message) = event else { return }
                    let data = message == nil ? FileManager.default.contents(atPath: path) : nil
                    try? FileManager.default.removeItem(atPath: path)
                    let time = CMTime(seconds: ProcessInfo.processInfo.systemUptime, preferredTimescale: 1_000_000_000)
                    let buffer = data.flatMap { AVCapturePhoto._jpegSampleBuffer($0, timestamp: time, fallback: CMVideoDimensions(width: 0, height: 0)) }
                    let error: Error? = buffer == nil
                        ? AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: message ?? "The still couldn't be read"]) : nil
                    handler(buffer, bracket, error)
                    shoot(index + 1)
                }
            }
        }
        shoot(0)
    }
}

extension AVCaptureDevice {
    /// Sets a camera's exposure for one bracketed still, then calls back on the main queue once a frame has it (at
    /// once without a bracket).
    static func _expose(_ device: AVCaptureDevice?, for bracket: AVCaptureBracketedStillImageSettings?, _ then: @escaping () -> Void) {
        nonisolated(unsafe) let then = then
        guard let bracket, let device, (try? device.lockForConfiguration()) != nil else { return then() }
        defer { device.unlockForConfiguration() }
        let applied: @Sendable (CMTime) -> Void = { _ in DispatchQueue.main.async { then() } }
        if let manual = bracket as? AVCaptureManualExposureBracketedStillImageSettings {
            device.setExposureModeCustom(duration: manual.exposureDuration, iso: manual.iso, completionHandler: applied)
        } else if let auto = bracket as? AVCaptureAutoExposureBracketedStillImageSettings {
            device.setExposureTargetBias(auto.exposureTargetBias, completionHandler: applied)
        } else {
            then()
        }
    }

    /// Puts the camera's exposure back as it is now.
    func _exposureRestorer() -> () -> Void {
        let mode = exposureMode, bias = exposureTargetBias, duration = exposureDuration, iso = iso
        return { [self] in
            guard (try? lockForConfiguration()) != nil else { return }
            defer { unlockForConfiguration() }
            if mode == .custom {
                setExposureModeCustom(duration: duration, iso: iso, completionHandler: nil)
            } else if exposureMode != mode {
                exposureMode = mode
            }
            setExposureTargetBias(bias, completionHandler: nil)
        }
    }
}
