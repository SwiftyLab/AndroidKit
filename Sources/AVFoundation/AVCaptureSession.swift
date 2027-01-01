import Foundation
import CoreGraphics
import CoreMedia
import QuartzCore
import UIKit
import UIKitPlatform

/// The interface orientation, for capture rotation.
enum _AVInterface {
    static var orientation: AVCaptureVideoOrientation {
        guard MediaPlatform.isMainQueue else { return .portrait }
        return MainActor.assumeIsolated {
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            switch scene?.interfaceOrientation {
            case .portraitUpsideDown?: return .portraitUpsideDown
            case .landscapeLeft?: return .landscapeLeft
            case .landscapeRight?: return .landscapeRight
            default: return .portrait
            }
        }
    }
}

// MARK: - Inputs

/// A source of media for a capture session.
open class AVCaptureInput: NSObject, @unchecked Sendable {
    /// One stream of an input.
    open class Port: NSObject, @unchecked Sendable {
        public static let formatDescriptionDidChangeNotification = NSNotification.Name("AVCaptureInputPortFormatDescriptionDidChangeNotification")

        private unowned let _input: AVCaptureInput
        private let _mediaType: AVMediaType
        private let _type: AVCaptureDevice.DeviceType?
        private let _position: AVCaptureDevice.Position

        init(input: AVCaptureInput, mediaType: AVMediaType, sourceDeviceType: AVCaptureDevice.DeviceType?, position: AVCaptureDevice.Position) {
            _input = input
            _mediaType = mediaType
            _type = sourceDeviceType
            _position = position
            super.init()
        }

        open var input: AVCaptureInput { _input }
        open var mediaType: AVMediaType { _mediaType }
        open var isEnabled: Bool = true
        open var sourceDeviceType: AVCaptureDevice.DeviceType? { _type }
        open var sourceDevicePosition: AVCaptureDevice.Position { _position }

        /// The device's active format's description: YUV 4:2:0 at its size for a camera, linear PCM for the
        /// microphone.
        open var formatDescription: CMFormatDescription? { (_input as? AVCaptureDeviceInput)?.device.activeFormat.formatDescription }
        /// The clock the port's timestamps are on: the system's uptime (host time) clock.
        open var clock: CMClock? { .hostTimeClock }
    }

    var _ports: [Port] = []

    override init() { super.init() }

    open var ports: [AVCaptureInput.Port] { _ports }
}

/// A camera or the microphone as a session's input.
open class AVCaptureDeviceInput: AVCaptureInput, @unchecked Sendable {
    private let _device: AVCaptureDevice

    /// Fails when the app may not use the device (its permission is denied or not asked for yet).
    public init(device: AVCaptureDevice) throws {
        let media: AVMediaType = device.hasMediaType(.audio) ? .audio : .video
        let status = AVCaptureDevice.authorizationStatus(for: media)
        guard status == .authorized else {
            throw AVError(.applicationIsNotAuthorizedToUseDevice, userInfo: [NSLocalizedDescriptionKey: "The app isn't allowed to use \(device.localizedName)"])
        }
        _device = device
        super.init()
        _ports = [Port(input: self, mediaType: media, sourceDeviceType: device.deviceType, position: device.position)]
    }

    open var device: AVCaptureDevice { _device }

    open func ports(for mediaType: AVMediaType?, sourceDeviceType: AVCaptureDevice.DeviceType?, sourceDevicePosition: AVCaptureDevice.Position) -> [AVCaptureInput.Port] {
        _ports.filter { p in
            (mediaType == nil || p.mediaType == mediaType) && (sourceDeviceType == nil || p.sourceDeviceType == sourceDeviceType)
                && (sourceDevicePosition == .unspecified || p.sourceDevicePosition == sourceDevicePosition)
        }
    }

    open var unifiedAutoExposureDefaultsEnabled: Bool = false
    /// Overrides the device's `activeVideoMinFrameDuration` while set (an invalid time gives it back).
    open var videoMinFrameDurationOverride: CMTime = .invalid {
        didSet { _device._setMinFrameDurationOverride(videoMinFrameDurationOverride.isValid ? videoMinFrameDurationOverride : nil) }
    }
    open var isWindNoiseRemovalSupported: Bool { false }
    open var isWindNoiseRemovalEnabled: Bool = false
    open var isAudioZoomSupported: Bool { false }
    /// Whether the active format has a fixed frame rate that `activeLockedVideoFrameDuration` can hold.
    open var isLockedVideoFrameDurationSupported: Bool { _device.minSupportedLockedVideoFrameDuration.isValid }
    open var isExternalSyncSupported: Bool { false }
    open var multichannelAudioMode: AVCaptureMultichannelAudioMode = .none

    open func isMultichannelAudioModeSupported(_ multichannelAudioMode: AVCaptureMultichannelAudioMode) -> Bool { multichannelAudioMode == .none }
}

// MARK: - Outputs and connections

/// Where a session's media goes.
open class AVCaptureOutput: NSObject, @unchecked Sendable {
    public enum DataDroppedReason: Int, @unchecked Sendable {
        case none = 0, lateData = 1, outOfBuffers = 2, discontinuity = 3
    }

    weak var _session: AVCaptureSession?
    var _connections: [AVCaptureConnection] = []

    /// Public so that the outputs' subclasses (`AVCaptureVideoDataOutput()` and the rest) can be made.
    public override init() { super.init() }

    open var connections: [AVCaptureConnection] { _session?._lock.withLock { _connections } ?? _connections }

    open func connection(with mediaType: AVMediaType) -> AVCaptureConnection? {
        connections.first { $0.inputPorts.contains { $0.mediaType == mediaType } }
    }

    /// The media types the output takes.
    var _acceptedMediaTypes: [AVMediaType] { [.video] }

    open var isDeferredStartSupported: Bool { false }
    open var isDeferredStartEnabled: Bool = false

    /// The session started or stopped running (main queue): outputs that take media themselves start and stop.
    func _sessionDidStart() {}
    func _sessionDidStop() {}

    /// The size of the output's video, in pixels.
    var _outputSize: CGSize {
        guard let size = _session?._previewSize else { return CGSize(width: 1920, height: 1080) }
        return CGSize(width: size.width, height: size.height)
    }

    /// A rectangle in the output's pixels as a fraction of the image (metadata coordinates).
    open func metadataOutputRectConverted(fromOutputRect rectInOutputCoordinates: CGRect) -> CGRect {
        let size = _outputSize
        guard size.width > 0, size.height > 0 else { return .zero }
        return CGRect(x: rectInOutputCoordinates.minX / size.width, y: rectInOutputCoordinates.minY / size.height,
                      width: rectInOutputCoordinates.width / size.width, height: rectInOutputCoordinates.height / size.height)
    }

    open func outputRectConverted(fromMetadataOutputRect rectInMetadataOutputCoordinates: CGRect) -> CGRect {
        let size = _outputSize
        return CGRect(x: rectInMetadataOutputCoordinates.minX * size.width, y: rectInMetadataOutputCoordinates.minY * size.height,
                      width: rectInMetadataOutputCoordinates.width * size.width, height: rectInMetadataOutputCoordinates.height * size.height)
    }
}

/// An audio channel's level in a connection, in decibels: measured while an `AVCaptureAudioDataOutput` takes the
/// microphone's audio (-160, silence, otherwise). The peak holds for a second.
open class AVCaptureAudioChannel: NSObject, @unchecked Sendable {
    private let _lock = NSLock()
    private var _average: Float = -160
    private var _peak: Float = -160
    private var _peakTime: TimeInterval = 0

    override init() { super.init() }

    open var averagePowerLevel: Float { _lock.withLock { _average } }
    open var peakHoldLevel: Float { _lock.withLock { _peak } }

    /// A buffer's levels (audio thread).
    func _update(average: Float, peak: Float) {
        let now = ProcessInfo.processInfo.systemUptime
        _lock.withLock {
            _average = average
            if peak >= _peak || now - _peakTime > 1 {
                _peak = peak
                _peakTime = now
            }
        }
    }

    func _reset() { _lock.withLock { _average = -160; _peak = -160 } }
}

/// A link from input ports to an output or a preview layer.
open class AVCaptureConnection: NSObject, @unchecked Sendable {
    private let _ports: [AVCaptureInput.Port]
    private weak var _output: AVCaptureOutput?
    private weak var _layer: AVCaptureVideoPreviewLayer?
    private var _rotation: CGFloat = 90
    private var _mirrored = false

    public init(inputPorts ports: [AVCaptureInput.Port], output: AVCaptureOutput) {
        _ports = ports
        _output = output
        super.init()
        _updateMirroring()
    }

    public init(inputPort port: AVCaptureInput.Port, videoPreviewLayer layer: AVCaptureVideoPreviewLayer) {
        _ports = [port]
        _layer = layer
        super.init()
        _updateMirroring()
    }

    open var inputPorts: [AVCaptureInput.Port] { _ports }
    open var output: AVCaptureOutput? { _output }
    open var videoPreviewLayer: AVCaptureVideoPreviewLayer? { _layer }
    open var isEnabled: Bool = true
    open var isActive: Bool { isEnabled && _ports.allSatisfy(\.isEnabled) }
    private lazy var _audioChannels: [AVCaptureAudioChannel] = _ports.contains { $0.mediaType == .audio } ? [AVCaptureAudioChannel()] : []
    /// One channel for a microphone connection (Android captures mono here), none for video.
    open var audioChannels: [AVCaptureAudioChannel] { _audioChannels }

    var _isVideo: Bool { _ports.contains { $0.mediaType == .video } }
    var _isFront: Bool { _ports.contains { $0.sourceDevicePosition == .front } }

    open var isVideoMirroringSupported: Bool { _isVideo }

    /// On for the front camera's preview by default, as on iOS.
    open var automaticallyAdjustsVideoMirroring: Bool = true {
        didSet { _updateMirroring() }
    }

    open var isVideoMirrored: Bool {
        get { _mirrored }
        set { if !automaticallyAdjustsVideoMirroring { _mirrored = newValue } }
    }

    private func _updateMirroring() {
        if automaticallyAdjustsVideoMirroring { _mirrored = _isFront && _layer != nil }
    }

    /// Multiples of 90 degrees.
    open func isVideoRotationAngleSupported(_ videoRotationAngle: CGFloat) -> Bool {
        _isVideo && videoRotationAngle.truncatingRemainder(dividingBy: 90) == 0
    }

    /// 90 (portrait) until set. Photos and movies are turned for the interface orientation when taken.
    open var videoRotationAngle: CGFloat {
        get { _rotation }
        set { if isVideoRotationAngleSupported(newValue) { _rotation = newValue } }
    }

    @available(*, deprecated, message: "Use isVideoRotationAngleSupported(_:) instead")
    open var isVideoOrientationSupported: Bool { _isVideo }

    @available(*, deprecated, message: "Use videoRotationAngle instead")
    open var videoOrientation: AVCaptureVideoOrientation {
        get { AVCaptureVideoOrientation(_rotationAngle: _rotation) }
        set { _rotation = newValue._rotationAngle }
    }

    open var isVideoStabilizationSupported: Bool {
        guard let device = (_ports.first?.input as? AVCaptureDeviceInput)?.device else { return false }
        return device.activeFormat.isVideoStabilizationModeSupported(.standard)
    }

    open var preferredVideoStabilizationMode: AVCaptureVideoStabilizationMode = .off

    /// The camera's own stabilization when asked for and the camera has it.
    open var activeVideoStabilizationMode: AVCaptureVideoStabilizationMode {
        preferredVideoStabilizationMode != .off && isVideoStabilizationSupported ? .standard : .off
    }

    @available(*, deprecated, message: "Use preferredVideoStabilizationMode instead")
    open var enablesVideoStabilizationWhenAvailable: Bool {
        get { preferredVideoStabilizationMode != .off }
        set { preferredVideoStabilizationMode = newValue ? .auto : .off }
    }

    @available(*, deprecated, message: "Use activeVideoStabilizationMode instead")
    open var isVideoStabilizationEnabled: Bool { activeVideoStabilizationMode != .off }

    open var videoMaxScaleAndCropFactor: CGFloat { 1 }
    open var videoScaleAndCropFactor: CGFloat = 1
    /// Android's camera noise reduction runs in its own modes; this extra low-light reduction isn't offered.
    open var isLowLightVideoNoiseReductionSupported: Bool { false }
    open var isLowLightVideoNoiseReductionEnabled: Bool = false
    open var automaticallyEnablesLowLightVideoNoiseReduction: Bool = true
    open var isCameraIntrinsicMatrixDeliverySupported: Bool { false }
    open var isCameraIntrinsicMatrixDeliveryEnabled: Bool = false
}

// MARK: - Session

/// Runs a camera into its outputs: a preview layer, photos and movies. The camera opens on the main queue after
/// `startRunning()` returns (iOS blocks until it runs), and `didStartRunningNotification` is posted once it streams.
/// It's interrupted while the app is in the background, as on iOS.
open class AVCaptureSession: NSObject, @unchecked Sendable {
    public struct Preset: RawRepresentable, Hashable, @unchecked Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        public static let photo = Preset(rawValue: "AVCaptureSessionPresetPhoto")
        public static let high = Preset(rawValue: "AVCaptureSessionPresetHigh")
        public static let medium = Preset(rawValue: "AVCaptureSessionPresetMedium")
        public static let low = Preset(rawValue: "AVCaptureSessionPresetLow")
        public static let cif352x288 = Preset(rawValue: "AVCaptureSessionPreset352x288")
        public static let vga640x480 = Preset(rawValue: "AVCaptureSessionPreset640x480")
        public static let hd1280x720 = Preset(rawValue: "AVCaptureSessionPreset1280x720")
        public static let hd1920x1080 = Preset(rawValue: "AVCaptureSessionPreset1920x1080")
        public static let hd4K3840x2160 = Preset(rawValue: "AVCaptureSessionPreset3840x2160")
        public static let iFrame960x540 = Preset(rawValue: "AVCaptureSessionPresetiFrame960x540")
        public static let iFrame1280x720 = Preset(rawValue: "AVCaptureSessionPresetiFrame1280x720")
        public static let inputPriority = Preset(rawValue: "AVCaptureSessionPresetInputPriority")

        /// The size the preset asks the camera for; nil for the device's active format.
        var _size: CameraSize? {
            switch self {
            case .photo: return CameraSize(width: 1440, height: 1080)
            case .high, .hd1920x1080: return CameraSize(width: 1920, height: 1080)
            case .medium, .vga640x480: return CameraSize(width: 640, height: 480)
            case .low: return CameraSize(width: 320, height: 240)
            case .cif352x288: return CameraSize(width: 352, height: 288)
            case .hd1280x720, .iFrame1280x720: return CameraSize(width: 1280, height: 720)
            case .hd4K3840x2160: return CameraSize(width: 3840, height: 2160)
            case .iFrame960x540: return CameraSize(width: 960, height: 540)
            default: return nil
            }
        }
    }

    public enum InterruptionReason: Int, @unchecked Sendable {
        case videoDeviceNotAvailableInBackground = 1
        case audioDeviceInUseByAnotherClient = 2
        case videoDeviceInUseByAnotherClient = 3
        case videoDeviceNotAvailableWithMultipleForegroundApps = 4
        case videoDeviceNotAvailableDueToSystemPressure = 5
        case sensitiveContentMitigationActivated = 6
    }

    public static let runtimeErrorNotification = NSNotification.Name("AVCaptureSessionRuntimeErrorNotification")
    public static let didStartRunningNotification = NSNotification.Name("AVCaptureSessionDidStartRunningNotification")
    public static let didStopRunningNotification = NSNotification.Name("AVCaptureSessionDidStopRunningNotification")
    public static let wasInterruptedNotification = NSNotification.Name("AVCaptureSessionWasInterruptedNotification")
    public static let interruptionEndedNotification = NSNotification.Name("AVCaptureSessionInterruptionEndedNotification")

    let _lock = NSLock()
    private var _inputs: [AVCaptureInput] = []
    private var _outputs: [AVCaptureOutput] = []
    private var _connections: [AVCaptureConnection] = []
    private var _preset: Preset = .high
    private var _running = false
    private var _interrupted = false
    /// Main queue only from here on.
    private var _handle: (any CameraSessionHandle)?
    private var _camera: AVCaptureDevice?
    private var _streaming = false
    private var _backgroundObservers: [NSObjectProtocol] = []
    weak var _previewLayer: AVCaptureVideoPreviewLayer?
    var _previewSize: CameraSize?
    private var _nextToken = 1
    private var _waiting: [Int: (CameraSessionEvent) -> Void] = [:]
    var _recordingListener: ((CameraSessionEvent) -> Void)?

    public override init() {
        super.init()
        _observeBackground()
    }

    deinit {
        for o in _backgroundObservers { NotificationCenter.default.removeObserver(o) }
        if let handle = _handle { _onMain { handle.destroy() } }
    }

    open var inputs: [AVCaptureInput] { _lock.withLock { _inputs } }
    open var outputs: [AVCaptureOutput] { _lock.withLock { _outputs } }
    open var connections: [AVCaptureConnection] { _lock.withLock { _connections } }
    open var isRunning: Bool { _lock.withLock { _running } }
    open var isInterrupted: Bool { _lock.withLock { _interrupted } }

    open var automaticallyConfiguresApplicationAudioSession: Bool = true
    open var usesApplicationAudioSession: Bool = true
    open var configuresApplicationAudioSessionToMixWithOthers: Bool = false
    open var automaticallyConfiguresCaptureDeviceForWideColor: Bool = true
    open var hardwareCost: Float { 0 }
    open var isMultitaskingCameraAccessSupported: Bool { false }
    /// Has no effect while `isMultitaskingCameraAccessSupported` is false, as on iOS.
    open var isMultitaskingCameraAccessEnabled: Bool = false

    /// The clock the session's timestamps are on: the system's uptime (host time) clock.
    open var synchronizationClock: CMClock? { .hostTimeClock }
    @available(*, deprecated, renamed: "synchronizationClock")
    open var masterClock: CMClock? { synchronizationClock }

    private weak var _deferredStartDelegate: (any AVCaptureSessionDeferredStartDelegate)?
    private var _deferredStartQueue: DispatchQueue?

    open var deferredStartDelegate: (any AVCaptureSessionDeferredStartDelegate)? { _lock.withLock { _deferredStartDelegate } }
    open var deferredStartDelegateCallbackQueue: dispatch_queue_t? { _lock.withLock { _deferredStartQueue } }

    open func setDeferredStartDelegate(_ deferredStartDelegate: (any AVCaptureSessionDeferredStartDelegate)?,
                                       deferredStartDelegateCallbackQueue: dispatch_queue_t?) {
        _lock.withLock {
            _deferredStartDelegate = deferredStartDelegate
            _deferredStartQueue = deferredStartDelegate == nil ? nil : deferredStartDelegateCallbackQueue
        }
    }

    /// No output defers its start here (`isDeferredStartSupported` is false), so the deferred start is done at once:
    /// the delegate hears it will run and did run.
    open func runDeferredStartWhenNeeded() {
        let (delegate, queue) = _lock.withLock { (_deferredStartDelegate, _deferredStartQueue) }
        guard let delegate else { return }
        nonisolated(unsafe) let d = delegate
        (queue ?? .main).async {
            d.sessionWillRunDeferredStart(self)
            d.sessionDidRunDeferredStart(self)
        }
    }
    open var isManualDeferredStartSupported: Bool { false }
    open var automaticallyRunsDeferredStart: Bool = true

    // MARK: Configuration

    /// Changes made between these take effect at `commitConfiguration()`: here, at once.
    open func beginConfiguration() {}

    /// Restarts the camera with the new inputs and preset if the session runs.
    open func commitConfiguration() { _restartIfRunning() }

    /// `.inputPriority` once the app has set a camera input's `activeFormat`, as on iOS; setting a preset makes it
    /// decide the camera's size again.
    open var sessionPreset: AVCaptureSession.Preset {
        get {
            if _deviceInputs().contains(where: { $0.device._hasChosenFormat }) { return .inputPriority }
            return _lock.withLock { _preset }
        }
        set {
            guard canSetSessionPreset(newValue) else { return }
            _lock.withLock { _preset = newValue }
            if newValue != .inputPriority { for input in _deviceInputs() { input.device._presetChanged() } }
            _restartIfRunning()
        }
    }

    open func canSetSessionPreset(_ preset: AVCaptureSession.Preset) -> Bool {
        let devices = inputs.compactMap { ($0 as? AVCaptureDeviceInput)?.device }
        return devices.allSatisfy { $0.supportsSessionPreset(preset) }
    }

    private func _deviceInputs() -> [AVCaptureDeviceInput] { inputs.compactMap { $0 as? AVCaptureDeviceInput } }

    /// One camera and one microphone, each once.
    open func canAddInput(_ input: AVCaptureInput) -> Bool {
        guard let input = input as? AVCaptureDeviceInput else { return false }
        let existing = _deviceInputs()
        if existing.contains(where: { $0 === input }) { return false }
        let audio = input.device.hasMediaType(.audio)
        return !existing.contains { $0.device.hasMediaType(.audio) == audio }
    }

    open func addInput(_ input: AVCaptureInput) {
        guard canAddInput(input) else { return }
        addInputWithNoConnections(input)
        _lock.withLock {
            for output in _outputs { _connect(input, output) }
            if let layer = _previewLayer, layer._connection == nil, let port = input._ports.first(where: { $0.mediaType == .video }) {
                let c = AVCaptureConnection(inputPort: port, videoPreviewLayer: layer)
                layer._connection = c
                _connections.append(c)
            }
        }
        _restartIfRunning()
    }

    open func addInputWithNoConnections(_ input: AVCaptureInput) {
        _lock.withLock { if !_inputs.contains(where: { $0 === input }) { _inputs.append(input) } }
    }

    open func removeInput(_ input: AVCaptureInput) {
        _lock.withLock {
            _inputs.removeAll { $0 === input }
            let gone = _connections.filter { c in c.inputPorts.contains { $0.input === input } }
            _connections.removeAll { c in gone.contains { $0 === c } }
            for output in _outputs { output._connections.removeAll { c in gone.contains { $0 === c } } }
            if let layer = _previewLayer, let c = layer._connection, gone.contains(where: { $0 === c }) { layer._connection = nil }
        }
        _restartIfRunning()
    }

    /// Outputs of a kind once each.
    open func canAddOutput(_ output: AVCaptureOutput) -> Bool {
        let existing = outputs
        return output._session == nil && !existing.contains { $0 === output || type(of: $0) == type(of: output) }
    }

    open func addOutput(_ output: AVCaptureOutput) {
        guard canAddOutput(output) else { return }
        addOutputWithNoConnections(output)
        _lock.withLock { for input in _inputs { _connect(input, output) } }
        _restartIfRunning()
    }

    open func addOutputWithNoConnections(_ output: AVCaptureOutput) {
        _lock.withLock {
            guard !_outputs.contains(where: { $0 === output }) else { return }
            _outputs.append(output)
            output._session = self
        }
    }

    open func removeOutput(_ output: AVCaptureOutput) {
        _onMain { output._sessionDidStop() }
        _lock.withLock {
            _outputs.removeAll { $0 === output }
            _connections.removeAll { c in output._connections.contains { $0 === c } }
            output._connections = []
            output._session = nil
        }
        _restartIfRunning()
    }

    /// Under `_lock`.
    private func _connect(_ input: AVCaptureInput, _ output: AVCaptureOutput) {
        let ports = input._ports.filter { output._acceptedMediaTypes.contains($0.mediaType) }
        guard !ports.isEmpty else { return }
        let c = AVCaptureConnection(inputPorts: ports, output: output)
        output._connections.append(c)
        _connections.append(c)
    }

    open func canAddConnection(_ connection: AVCaptureConnection) -> Bool {
        let known = connections
        guard !known.contains(where: { $0 === connection }) else { return false }
        let inputs = self.inputs
        return connection.inputPorts.allSatisfy { p in inputs.contains { $0 === p.input } }
            && (connection.output.map { o in outputs.contains { $0 === o } } ?? (connection.videoPreviewLayer != nil))
    }

    open func addConnection(_ connection: AVCaptureConnection) {
        guard canAddConnection(connection) else { return }
        _lock.withLock {
            _connections.append(connection)
            connection.output?._connections.append(connection)
            if let layer = connection.videoPreviewLayer { layer._connection = connection }
        }
    }

    open func removeConnection(_ connection: AVCaptureConnection) {
        _lock.withLock {
            _connections.removeAll { $0 === connection }
            connection.output?._connections.removeAll { $0 === connection }
            if let layer = connection.videoPreviewLayer, layer._connection === connection { layer._connection = nil }
        }
    }

    // MARK: Running

    /// The camera the session streams from: its video device input's.
    var _videoDevice: AVCaptureDevice? {
        _deviceInputs().first { $0.device.hasMediaType(.video) && $0.ports.contains { $0.isEnabled } }?.device
    }

    var _hasAudioInput: Bool { _deviceInputs().contains { $0.device.hasMediaType(.audio) } }

    /// Starts the camera; on iOS this blocks until it runs, here it opens on the main queue.
    open func startRunning() {
        let wasRunning = _lock.withLock { () -> Bool in
            defer { _running = true }
            return _running
        }
        guard !wasRunning else { return }
        _onMain { self._start() }
    }

    open func stopRunning() {
        let wasRunning = _lock.withLock { () -> Bool in
            defer { _running = false }
            return _running
        }
        guard wasRunning else { return }
        _onMain {
            self._stopCamera()
            NotificationCenter.default.post(name: Self.didStopRunningNotification, object: self)
        }
    }

    private func _restartIfRunning() {
        guard isRunning else { return }
        _onMain {
            guard self.isRunning, !self.isInterrupted else { return }
            self._stopCamera()
            self._start()
        }
    }

    private func _fail(_ message: String) {
        _lock.withLock { _running = false }
        let error = AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: message])
        NotificationCenter.default.post(name: Self.runtimeErrorNotification, object: self, userInfo: [AVCaptureSessionErrorKey: error])
    }

    /// Main queue.
    private func _start() {
        guard isRunning else { return }
        for output in outputs { output._sessionDidStart() }
        guard let device = _videoDevice, let camera = device._camera else {
            // Audio only, or nothing: running without a camera.
            NotificationCenter.default.post(name: Self.didStartRunningNotification, object: self)
            return
        }
        guard let handle = _handle ?? CapturePlatform.current?.makeCameraSession() else {
            _fail("The camera isn't available")
            return
        }
        if _handle == nil {
            _handle = handle
            handle.onEvent = { [weak self] event in self?._event(event) }
        }
        _camera = device
        device._session = self
        _applySettings(device)
        let photo = outputs.compactMap { $0 as? AVCapturePhotoOutput }.first?._maxPhotoSize
        handle.setPhotoSize(width: photo?.width ?? 0, height: photo?.height ?? 0)
        let size = sessionPreset._size ?? device.activeFormat._size
        handle.setScaling(_previewLayer?.videoGravity.scaling ?? .aspectFill)
        handle.start(camera: camera.identifier, width: size.width, height: size.height)
        _previewLayer?._sync(force: true)
    }

    /// Main queue.
    private func _stopCamera() {
        for output in outputs { output._sessionDidStop() }
        _handle?.stop()
        _handle?.setVisible(false)
        _streaming = false
        _camera?._frameStateChanged(nil)
        if let camera = _camera, camera._session === self { camera._session = nil }
        _camera = nil
        let waiting = _waiting
        _waiting = [:]
        for (token, deliver) in waiting { deliver(.photoFinished(token: token, error: "The session stopped")) }
        _previewLayer?._previewingChanged()
    }

    private func _event(_ event: CameraSessionEvent) {
        switch event {
        case let .started(width, height):
            _previewSize = CameraSize(width: width, height: height)
            let first = !_streaming
            _streaming = true
            _previewLayer?._previewingChanged()
            _previewLayer?._sync(force: true)
            if first { NotificationCenter.default.post(name: Self.didStartRunningNotification, object: self) }
        case let .failed(_, message):
            _stopCamera()
            _fail(message.isEmpty ? "The camera failed" : message)
            NotificationCenter.default.post(name: Self.didStopRunningNotification, object: self)
        case .disconnected:
            _stopCamera()
            _lock.withLock { _interrupted = true }
            NotificationCenter.default.post(name: Self.wasInterruptedNotification, object: self,
                                            userInfo: [AVCaptureSessionInterruptionReasonKey: InterruptionReason.videoDeviceInUseByAnotherClient.rawValue])
        case let .shutter(token):
            _waiting[token]?(event)
        case let .photoFinished(token, _):
            let deliver = _waiting.removeValue(forKey: token)
            deliver?(event)
        case .recordingStarted, .recordingFinished:
            _recordingListener?(event)
        case let .frameState(state):
            _camera?._frameStateChanged(state)
        case let .controlsSettled(focus, exposure, whiteBalance):
            _camera?._controlsSettled(focus: focus, exposure: exposure, whiteBalance: whiteBalance)
        }
    }

    /// Main queue.
    private func _applySettings(_ device: AVCaptureDevice) {
        guard let handle = _handle else { return }
        let torch = device._torchSetting
        handle.setTorch(torch.on, level: torch.level)
        handle.setZoom(Double(device.videoZoomFactor))
        let (focus, focusPoint) = device._focusSetting
        handle.setFocus(focus, x: Double(focusPoint.x), y: Double(focusPoint.y))
        let (exposure, exposurePoint, bias) = device._exposureSetting
        handle.setExposure(exposure, x: Double(exposurePoint.x), y: Double(exposurePoint.y), bias: bias)
        let custom = device._customExposureSetting
        handle.setManualExposure(duration: custom?.duration ?? 0, iso: custom?.iso ?? 0)
        handle.setLensFocusDistance(device._lensDistanceSetting)
        handle.setWhiteBalance(device._whiteBalanceSetting)
        let rates = device._frameRateSetting
        handle.setFrameRateRange(min: rates?.lowerBound ?? 0, max: rates?.upperBound ?? 0)
        handle.setLensAperture(device._apertureSetting.map(Double.init))
    }

    /// Restarts the camera when it runs, for a change it takes only when opened (main queue or not).
    func _outputSettingsChanged() { _restartIfRunning() }

    func _deviceSettingsChanged(_ device: AVCaptureDevice) {
        _onMain {
            guard self._camera === device else { return }
            self._applySettings(device)
        }
    }

    /// Asks the camera for a photo; `deliver` gets the shutter and the result. Main queue.
    func _capturePhoto(to path: String, flash: Int, _ deliver: @escaping (CameraSessionEvent) -> Void) {
        guard let handle = _handle, _streaming else {
            deliver(.photoFinished(token: 0, error: "The session isn't running"))
            return
        }
        let token = _nextToken
        _nextToken += 1
        _waiting[token] = deliver
        handle.capturePhoto(to: path, flash: flash, token: token)
    }

    /// Main queue.
    func _recorder() -> (any CameraSessionHandle)? { _streaming ? _handle : nil }

    // MARK: Preview

    /// Main queue.
    func _placePreview(x: Int, y: Int, width: Int, height: Int, visible: Bool, scaling: VideoScaling) {
        guard let handle = _handle else { return }
        handle.setScaling(scaling)
        handle.setFrame(x: x, y: y, width: width, height: height)
        handle.setVisible(visible && _streaming)
    }

    var _isStreaming: Bool { _streaming }

    // MARK: Background

    private func _observeBackground() {
        let center = NotificationCenter.default
        _backgroundObservers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.isRunning, !self.isInterrupted else { return }
                self._stopCamera()
                self._lock.withLock { self._interrupted = true }
                center.post(name: Self.wasInterruptedNotification, object: self,
                            userInfo: [AVCaptureSessionInterruptionReasonKey: InterruptionReason.videoDeviceNotAvailableInBackground.rawValue])
            },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.isInterrupted else { return }
                self._lock.withLock { self._interrupted = false }
                center.post(name: Self.interruptionEndedNotification, object: self)
                self._start()
            },
        ]
    }
}

/// A session for several cameras at once. Android can run some cameras together, but AndroidKit runs one camera
/// per session, so `isMultiCamSupported` is false.
open class AVCaptureMultiCamSession: AVCaptureSession, @unchecked Sendable {
    open class var isMultiCamSupported: Bool { false }
    open var systemPressureCost: Float { 0 }
}

// MARK: - Preview layer

/// Shows a session's camera. As with `AVPlayerLayer`, the picture is an Android `TextureView` in a panel window
/// kept over the layer's frame: it's shown while the layer is in a visible window and not covered by a presented
/// view controller, and it's always above UIKit's drawing.
open class AVCaptureVideoPreviewLayer: CALayer, @unchecked Sendable {
    public required init() { super.init() }

    public override init(layer: Any) {
        super.init(layer: layer)
        if let other = layer as? AVCaptureVideoPreviewLayer { videoGravity = other.videoGravity }
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public convenience init(session: AVCaptureSession) {
        self.init()
        self.session = session
    }

    public convenience init(sessionWithNoConnection session: AVCaptureSession) {
        self.init()
        setSessionWithNoConnection(session)
    }

    deinit {
        let timer = _timer
        DispatchQueue.main.async { timer?.cancel() }
    }

    private weak var _session: AVCaptureSession?
    var _connection: AVCaptureConnection?

    /// Setting it connects the session's camera to the layer.
    open var session: AVCaptureSession? {
        get { _session }
        set {
            setSessionWithNoConnection(newValue)
            guard let session = newValue, let input = session.inputs.first(where: { $0._ports.contains { $0.mediaType == .video } }),
                  let port = input._ports.first(where: { $0.mediaType == .video }) else { return }
            session.addConnection(AVCaptureConnection(inputPort: port, videoPreviewLayer: self))
        }
    }

    open func setSessionWithNoConnection(_ session: AVCaptureSession?) {
        if let old = _session, old !== session {
            if let c = _connection { old.removeConnection(c) }
            if old._previewLayer === self { old._previewLayer = nil }
        }
        _session = session
        _connection = nil
        session?._previewLayer = self
        _lastPlacement = nil
        _startTracking()
    }

    open var connection: AVCaptureConnection? { _connection }

    open var videoGravity: AVLayerVideoGravity = .resizeAspect {
        didSet { if oldValue != videoGravity { _lastPlacement = nil; _sync() } }
    }

    /// Whether the camera's picture is coming.
    open private(set) var isPreviewing = false
    open var isDeferredStartSupported: Bool { false }
    open var isDeferredStartEnabled: Bool = false

    func _previewingChanged() { isPreviewing = _session?._isStreaming ?? false }

    // MARK: Coordinates

    /// The picture's size in the layer's orientation (the sensor's image turned by the connection's rotation).
    private var _pictureSize: CGSize {
        let size = _session?._previewSize ?? CameraSize(width: 1920, height: 1080)
        let sideways = Int((_connection?.videoRotationAngle ?? 90).rounded()) % 180 != 0
        return sideways ? CGSize(width: size.height, height: size.width) : CGSize(width: size.width, height: size.height)
    }

    /// Where the picture is drawn in the layer.
    var _pictureRect: CGRect {
        let size = _pictureSize
        guard size.width > 0, size.height > 0 else { return bounds }
        switch videoGravity {
        case .resize: return bounds
        case .resizeAspectFill:
            let scale = max(bounds.width / size.width, bounds.height / size.height)
            let s = CGSize(width: size.width * scale, height: size.height * scale)
            return CGRect(x: bounds.midX - s.width / 2, y: bounds.midY - s.height / 2, width: s.width, height: s.height)
        default: return AVMakeRect(aspectRatio: size, insideRect: bounds)
        }
    }

    /// Turns a point in the picture (0...1, layer orientation) into the sensor's landscape coordinates.
    private func _toDevice(_ p: CGPoint) -> CGPoint {
        var x = p.x
        let y = p.y
        if _connection?.isVideoMirrored == true { x = 1 - x }
        switch Int((_connection?.videoRotationAngle ?? 90).rounded()) % 360 {
        case 0: return CGPoint(x: x, y: y)
        case 180: return CGPoint(x: 1 - x, y: 1 - y)
        case 270: return CGPoint(x: 1 - y, y: x)
        default: return CGPoint(x: y, y: 1 - x)
        }
    }

    private func _fromDevice(_ d: CGPoint) -> CGPoint {
        var p: CGPoint
        switch Int((_connection?.videoRotationAngle ?? 90).rounded()) % 360 {
        case 0: p = d
        case 180: p = CGPoint(x: 1 - d.x, y: 1 - d.y)
        case 270: p = CGPoint(x: d.y, y: 1 - d.x)
        default: p = CGPoint(x: 1 - d.y, y: d.x)
        }
        if _connection?.isVideoMirrored == true { p.x = 1 - p.x }
        return p
    }

    /// A point in the layer as the camera's point of interest.
    open func captureDevicePointConverted(fromLayerPoint pointInLayer: CGPoint) -> CGPoint {
        let r = _pictureRect
        guard r.width > 0, r.height > 0 else { return .zero }
        return _toDevice(CGPoint(x: (pointInLayer.x - r.minX) / r.width, y: (pointInLayer.y - r.minY) / r.height))
    }

    open func layerPointConverted(fromCaptureDevicePoint captureDevicePointOfInterest: CGPoint) -> CGPoint {
        let r = _pictureRect
        let p = _fromDevice(captureDevicePointOfInterest)
        return CGPoint(x: r.minX + p.x * r.width, y: r.minY + p.y * r.height)
    }

    open func metadataOutputRectConverted(fromLayerRect rectInLayerCoordinates: CGRect) -> CGRect {
        let a = captureDevicePointConverted(fromLayerPoint: CGPoint(x: rectInLayerCoordinates.minX, y: rectInLayerCoordinates.minY))
        let b = captureDevicePointConverted(fromLayerPoint: CGPoint(x: rectInLayerCoordinates.maxX, y: rectInLayerCoordinates.maxY))
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    open func layerRectConverted(fromMetadataOutputRect rectInMetadataOutputCoordinates: CGRect) -> CGRect {
        let a = layerPointConverted(fromCaptureDevicePoint: CGPoint(x: rectInMetadataOutputCoordinates.minX, y: rectInMetadataOutputCoordinates.minY))
        let b = layerPointConverted(fromCaptureDevicePoint: CGPoint(x: rectInMetadataOutputCoordinates.maxX, y: rectInMetadataOutputCoordinates.maxY))
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    // MARK: Placement

    private var _timer: DispatchSourceTimer?
    private var _lastPlacement: (x: Int, y: Int, w: Int, h: Int, visible: Bool, scaling: VideoScaling)?

    private func _startTracking() {
        let start = { [weak self] in
            guard let self, self._timer == nil, self._session != nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now(), repeating: .milliseconds(50))
            timer.setEventHandler { [weak self] in
                guard let self else { return }
                if self._session == nil {
                    self._timer?.cancel()
                    self._timer = nil
                    return
                }
                self._sync()
            }
            timer.resume()
            self._timer = timer
        }
        if MediaPlatform.isMainQueue { start() } else { DispatchQueue.main.async(execute: start) }
    }

    @MainActor private var _hostView: UIView? {
        var layer: CALayer? = self
        while let l = layer {
            if let view = l.delegate as? UIView { return view }
            layer = l.superlayer
        }
        return nil
    }

    @MainActor private func _isShown(_ view: UIView) -> Bool {
        guard let window = view.window, !window.isHidden else { return false }
        var layer: CALayer? = self
        while let l = layer {
            if l.isHidden || l.opacity <= 0.01 { return false }
            layer = l.superlayer
        }
        var top = window.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        if let top, top !== window.rootViewController, let topView = top.viewIfLoaded, !view.isDescendant(of: topView) { return false }
        return bounds.width > 0 && bounds.height > 0
    }

    func _sync(force: Bool = false) {
        guard MediaPlatform.isMainQueue else {
            DispatchQueue.main.async { [weak self] in self?._sync(force: force) }
            return
        }
        MainActor.assumeIsolated { _syncOnMain(force: force) }
    }

    @MainActor private func _syncOnMain(force: Bool) {
        guard let session = _session, session._previewLayer === self else { return }
        var placement: (x: Int, y: Int, w: Int, h: Int, visible: Bool, scaling: VideoScaling) = (0, 0, 0, 0, false, videoGravity.scaling)
        if let view = _hostView, let window = view.window, _isShown(view) {
            let scale = window.screen.scale
            let r = convert(bounds, to: window.layer)
            placement = (Int(((r.minX + window.frame.minX) * scale).rounded()), Int(((r.minY + window.frame.minY) * scale).rounded()),
                         Int((r.width * scale).rounded()), Int((r.height * scale).rounded()), true, videoGravity.scaling)
        }
        if !force, let last = _lastPlacement, last == placement { return }
        _lastPlacement = placement
        session._placePreview(x: placement.x, y: placement.y, width: placement.w, height: placement.h, visible: placement.visible,
                              scaling: placement.scaling)
    }
}

/// Hears when a session runs the start of the outputs that defer it.
public protocol AVCaptureSessionDeferredStartDelegate: NSObjectProtocol {
    func sessionWillRunDeferredStart(_ session: AVCaptureSession)
    func sessionDidRunDeferredStart(_ session: AVCaptureSession)
}
