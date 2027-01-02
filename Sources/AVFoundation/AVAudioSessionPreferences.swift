import Foundation

// AVAudioSession's preferences and the app-wide microphone state of AVAudioApplication. The preferred input picks
// the device AAudio records from, the preferred sample rate is the rate output streams ask AAudio for, and muting
// the app's input silences every input stream; the rest of the preferences are kept and reported back, as Android
// has nothing that takes them.

/// What makes the session's preferences thread-safe, and what the audio streams read.
final class _AudioSessionPreferences: @unchecked Sendable {
    static let shared = _AudioSessionPreferences()
    private let lock = NSLock()
    private var values: [String: Any] = [:]
    private var muted = false

    func get<T>(_ key: String, _ fallback: T) -> T { lock.withLock { values[key] as? T } ?? fallback }
    func set(_ key: String, _ value: Any?) { lock.withLock { values[key] = value } }

    /// Whether the app's input is muted (read on the audio threads).
    var isInputMuted: Bool {
        get { lock.withLock { muted } }
        set { lock.withLock { muted = newValue } }
    }

    /// The Android device ID of the preferred input, if one was set.
    var preferredInputDeviceID: Int32? { self.get("preferredInput", AVAudioSessionPortDescription?.none).flatMap { Int32($0.uid) } }

    /// The preferred sample rate, 0 for the device's own.
    var preferredSampleRate: Double { self.get("preferredSampleRate", 0.0) }
}

extension AVAudioSession {
    /// Where a microphone is on the device.
    public struct Location: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let upper = Location(rawValue: "Upper")
        public static let lower = Location(rawValue: "Lower")
        @available(*, deprecated, renamed: "AVAudioSession.Orientation.top")
        public static let orientationTop = Location(rawValue: "Top")
        @available(*, deprecated, renamed: "AVAudioSession.Orientation.bottom")
        public static let orientationBottom = Location(rawValue: "Bottom")
        @available(*, deprecated, renamed: "AVAudioSession.Orientation.front")
        public static let orientationFront = Location(rawValue: "Front")
        @available(*, deprecated, renamed: "AVAudioSession.Orientation.back")
        public static let orientationBack = Location(rawValue: "Back")
        @available(*, deprecated, renamed: "AVAudioSession.Orientation.left")
        public static let orientationLeft = Location(rawValue: "Left")
        @available(*, deprecated, renamed: "AVAudioSession.Orientation.right")
        public static let orientationRight = Location(rawValue: "Right")
        @available(*, deprecated, renamed: "AVAudioSession.PolarPattern.omnidirectional")
        public static let polarPatternOmnidirectional = Location(rawValue: "Omnidirectional")
        @available(*, deprecated, renamed: "AVAudioSession.PolarPattern.cardioid")
        public static let polarPatternCardioid = Location(rawValue: "Cardioid")
        @available(*, deprecated, renamed: "AVAudioSession.PolarPattern.subcardioid")
        public static let polarPatternSubcardioid = Location(rawValue: "Subcardioid")
    }

    /// Which way a microphone faces.
    public struct Orientation: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let top = Orientation(rawValue: "Top")
        public static let bottom = Orientation(rawValue: "Bottom")
        public static let front = Orientation(rawValue: "Front")
        public static let back = Orientation(rawValue: "Back")
        public static let left = Orientation(rawValue: "Left")
        public static let right = Orientation(rawValue: "Right")
    }

    /// A microphone's directivity.
    public struct PolarPattern: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let stereo = PolarPattern(rawValue: "Stereo")
        public static let omnidirectional = PolarPattern(rawValue: "Omnidirectional")
        public static let cardioid = PolarPattern(rawValue: "Cardioid")
        public static let subcardioid = PolarPattern(rawValue: "Subcardioid")
    }

    /// How a stereo input's channels are oriented.
    public enum StereoOrientation: Int, Sendable {
        case none = 0, portrait = 1, portraitUpsideDown = 2, landscapeRight = 3, landscapeLeft = 4
    }

    /// How long the app's spoken prompts should be while others use audio.
    public enum PromptStyle: UInt, Sendable {
        case none = 0x6E6F6E65, short = 0x73687274, normal = 0x6E726D6C
    }

    /// How the session's audio is rendered on the route.
    public enum RenderingMode: Int, Sendable {
        case notApplicable = 0, monoStereo = 1, surround = 2, spatialAudio = 3, dolbyAudio = 4, dolbyAtmos = 5
    }

    /// Whether input and output share their I/O.
    public enum IOType: UInt, Sendable {
        case notSpecified = 0, aggregated = 1
    }

    /// How system audio is mixed into the app's input.
    public enum MicrophoneInjectionMode: Int, Sendable {
        case none = 0, spokenAudio = 1
    }

    public static let renderingModeChangeNotification = Notification.Name("AVAudioSessionRenderingModeChangeNotification")
    public static let renderingCapabilitiesChangeNotification = Notification.Name("AVAudioSessionRenderingCapabilitiesChangeNotification")
    public static let spatialPlaybackCapabilitiesChangedNotification = Notification.Name("AVAudioSessionSpatialPlaybackCapabilitiesChangedNotification")
    public static let microphoneInjectionCapabilitiesChangeNotification = Notification.Name("AVAudioSessionMicrophoneInjectionCapabilitiesChangeNotification")

    private var prefs: _AudioSessionPreferences { .shared }

    // MARK: Input

    /// The input the app would rather record from; AAudio streams opened after this use it.
    public var preferredInput: AVAudioSessionPortDescription? { prefs.get("preferredInput", AVAudioSessionPortDescription?.none) }

    /// Prefers one of `availableInputs` (or none, for Android's choice). Streams opened afterwards record from it.
    public func setPreferredInput(_ inPort: AVAudioSessionPortDescription?) throws {
        if let inPort, !(availableInputs ?? []).contains(inPort) {
            throw NSError(domain: NSOSStatusErrorDomain, code: -50, userInfo: [NSLocalizedDescriptionKey: "The port isn't an available input"])
        }
        prefs.set("preferredInput", inPort)
    }

    /// The input gain: 1, as Android doesn't let apps set it.
    public var inputGain: Float { 1 }
    public var isInputGainSettable: Bool { false }

    /// Throws: Android doesn't let apps set the input gain.
    public func setInputGain(_ gain: Float) throws {
        throw NSError(domain: NSOSStatusErrorDomain, code: 0x21706172, userInfo: [NSLocalizedDescriptionKey: "The input gain isn't settable"])
    }

    /// Nil: Android's microphones have no selectable data sources.
    public var inputDataSources: [AVAudioSessionDataSourceDescription]? { nil }
    public var inputDataSource: AVAudioSessionDataSourceDescription? { nil }
    public var outputDataSources: [AVAudioSessionDataSourceDescription]? { nil }
    public var outputDataSource: AVAudioSessionDataSourceDescription? { nil }

    /// Takes only nil, as there are no data sources.
    public func setInputDataSource(_ dataSource: AVAudioSessionDataSourceDescription?) throws {
        guard dataSource == nil else { throw Self._noDataSources }
    }

    public func setOutputDataSource(_ dataSource: AVAudioSessionDataSourceDescription?) throws {
        guard dataSource == nil else { throw Self._noDataSources }
    }

    static var _noDataSources: NSError {
        NSError(domain: NSOSStatusErrorDomain, code: -50, userInfo: [NSLocalizedDescriptionKey: "Android has no audio data sources"])
    }

    /// The input's orientation: none, as Android's inputs aren't stereo-oriented.
    public var inputOrientation: StereoOrientation { .none }
    public var preferredInputOrientation: StereoOrientation { prefs.get("preferredInputOrientation", StereoOrientation.none) }
    public func setPreferredInputOrientation(_ orientation: StereoOrientation) throws { prefs.set("preferredInputOrientation", orientation) }

    /// The most channels the current input or output has.
    public var maximumInputNumberOfChannels: Int { currentRoute.inputs.first?.channels?.count ?? inputNumberOfChannels }
    public var maximumOutputNumberOfChannels: Int { currentRoute.outputs.first?.channels?.count ?? outputNumberOfChannels }

    public var preferredInputNumberOfChannels: Int { prefs.get("preferredInputChannels", 0) }
    public var preferredOutputNumberOfChannels: Int { prefs.get("preferredOutputChannels", 0) }

    /// Keeps a channel count between 1 and the maximum (0 for the device's own), as iOS checks it.
    public func setPreferredInputNumberOfChannels(_ count: Int) throws {
        guard count >= 0, count <= max(1, maximumInputNumberOfChannels) else { throw Self._badChannelCount }
        prefs.set("preferredInputChannels", count)
    }

    public func setPreferredOutputNumberOfChannels(_ count: Int) throws {
        guard count >= 0, count <= max(1, maximumOutputNumberOfChannels) else { throw Self._badChannelCount }
        prefs.set("preferredOutputChannels", count)
    }

    static var _badChannelCount: NSError {
        NSError(domain: NSOSStatusErrorDomain, code: -50, userInfo: [NSLocalizedDescriptionKey: "The channel count is out of range"])
    }

    /// Echo cancellation through AAudio's voice communication preset is the input node's voice processing, not a
    /// session preference: unavailable here.
    public var isEchoCancelledInputAvailable: Bool { false }
    public var isEchoCancelledInputEnabled: Bool { false }
    public var prefersEchoCancelledInput: Bool { prefs.get("prefersEchoCancelledInput", false) }
    public func setPrefersEchoCancelledInput(_ value: Bool) throws { prefs.set("prefersEchoCancelledInput", value) }

    /// Android doesn't mix system audio into an app's input.
    public var isMicrophoneInjectionAvailable: Bool { false }
    public var preferredMicrophoneInjectionMode: MicrophoneInjectionMode { prefs.get("injection", MicrophoneInjectionMode.none) }
    public func setPreferredMicrophoneInjectionMode(_ inValue: MicrophoneInjectionMode) throws { prefs.set("injection", inValue) }

    // MARK: Output and timing

    /// The I/O buffer duration the app asked for (AAudio picks its own bursts; this is kept).
    public var preferredIOBufferDuration: TimeInterval { prefs.get("preferredIOBufferDuration", 0.0) }

    /// Mono or stereo: Android renders apps' audio itself.
    public var renderingMode: RenderingMode { .monoStereo }
    public var supportedOutputChannelLayouts: [AVAudioChannelLayout] { [] }
    /// Normal: Android doesn't say whether other apps' audio is speaking.
    public var promptStyle: PromptStyle { .normal }

    public var supportsMultichannelContent: Bool { prefs.get("multichannel", false) }
    public func setSupportsMultichannelContent(_ inValue: Bool) throws { prefs.set("multichannel", inValue) }
    public func setAggregatedIOPreference(_ inIOType: IOType) throws { prefs.set("aggregated", inIOType) }

    // MARK: Interruption preferences (kept: Android's audio focus isn't followed)

    public var prefersNoInterruptionsFromSystemAlerts: Bool { prefs.get("noAlerts", false) }
    public func setPrefersNoInterruptionsFromSystemAlerts(_ inValue: Bool) throws { prefs.set("noAlerts", inValue) }
    public var prefersInterruptionOnRouteDisconnect: Bool { prefs.get("routeInterrupt", false) }
    public func setPrefersInterruptionOnRouteDisconnect(_ inValue: Bool) throws { prefs.set("routeInterrupt", inValue) }
    public var allowHapticsAndSystemSoundsDuringRecording: Bool { prefs.get("haptics", false) }
    public func setAllowHapticsAndSystemSoundsDuringRecording(_ inValue: Bool) throws { prefs.set("haptics", inValue) }
}

/// A microphone's data source on iOS (its location, orientation and polar patterns). Android's microphones have
/// none, so the session and ports never list one.
open class AVAudioSessionDataSourceDescription: NSObject, @unchecked Sendable {
    open private(set) var dataSourceID: NSNumber
    open private(set) var dataSourceName: String
    open private(set) var location: AVAudioSession.Location?
    open private(set) var orientation: AVAudioSession.Orientation?
    open private(set) var supportedPolarPatterns: [AVAudioSession.PolarPattern]?
    open private(set) var selectedPolarPattern: AVAudioSession.PolarPattern?
    open private(set) var preferredPolarPattern: AVAudioSession.PolarPattern?

    init(id: Int, name: String) {
        dataSourceID = NSNumber(value: id)
        dataSourceName = name
        super.init()
    }

    open func setPreferredPolarPattern(_ pattern: AVAudioSession.PolarPattern?) throws {
        guard pattern == nil || supportedPolarPatterns?.contains(pattern!) == true else { throw AVAudioSession._noDataSources }
        preferredPolarPattern = pattern
    }
}

extension AVAudioSessionPortDescription {
    /// Nil: Android's devices have no data sources.
    public var dataSources: [AVAudioSessionDataSourceDescription]? { nil }
    public var selectedDataSource: AVAudioSessionDataSourceDescription? { nil }
    public var preferredDataSource: AVAudioSessionDataSourceDescription? { nil }

    public func setPreferredDataSource(_ dataSource: AVAudioSessionDataSourceDescription?) throws {
        guard dataSource == nil else { throw AVAudioSession._noDataSources }
    }
}

/// The app's audio state: its microphone permission and whether its input is muted.
public final class AVAudioApplication: NSObject, @unchecked Sendable {
    public enum recordPermission: Int, @unchecked Sendable {
        case undetermined = 0x756E6474
        case denied = 0x64656E79
        case granted = 0x67726E74
    }

    public enum MicrophoneInjectionPermission: Int, @unchecked Sendable {
        case serviceDisabled = 0x73726473
        case undetermined = 0x756E6474
        case denied = 0x64656E79
        case granted = 0x67726E74
    }

    private static let _shared = AVAudioApplication()
    public class var shared: AVAudioApplication { _shared }

    /// Posted (on the main queue) when `setInputMuted(_:)` changes the state, with `muteStateKey`.
    public static let inputMuteStateChangeNotification = Notification.Name("AVAudioApplicationInputMuteStateChangeNotification")
    public static let muteStateKey = "AVAudioApplicationMuteStateKey"

    override init() { super.init() }

    public class func requestRecordPermission(completionHandler response: @escaping @Sendable (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio, completionHandler: response)
    }

    public class func requestRecordPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    /// Whether every input stream of the app records silence.
    public var isInputMuted: Bool { _AudioSessionPreferences.shared.isInputMuted }

    /// Mutes or unmutes the app's audio input: the engine's input node, `AVAudioRecorder` and
    /// `AVCaptureAudioDataOutput` record silence while it's muted (a movie output's sound, which Android's
    /// `MediaRecorder` records, isn't muted).
    public func setInputMuted(_ muted: Bool) throws {
        let prefs = _AudioSessionPreferences.shared
        guard prefs.isInputMuted != muted else { return }
        prefs.isInputMuted = muted
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.inputMuteStateChangeNotification, object: self, userInfo: [Self.muteStateKey: muted])
        }
    }

    /// Android doesn't mix system audio into an app's input.
    public var microphoneInjectionPermission: MicrophoneInjectionPermission { .serviceDisabled }

    public class func requestMicrophoneInjectionPermission(completionHandler response: @escaping @Sendable (MicrophoneInjectionPermission) -> Void) {
        DispatchQueue.main.async { response(.serviceDisabled) }
    }

    public class func requestMicrophoneInjectionPermission() async -> MicrophoneInjectionPermission { .serviceDisabled }
}

extension AVAudioApplication {
    /// The microphone permission (`RECORD_AUDIO`). (Declared here: a type and a property of one name can't share
    /// the class body.)
    public var recordPermission: AVAudioApplication.recordPermission {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .undetermined: return .undetermined
        case .denied: return .denied
        case .granted: return .granted
        }
    }
}
