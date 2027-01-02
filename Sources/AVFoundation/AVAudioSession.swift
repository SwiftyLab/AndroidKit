import Foundation
import UIKitPlatform

public let AVAudioSessionInterruptionTypeKey = "AVAudioSessionInterruptionTypeKey"
public let AVAudioSessionInterruptionOptionKey = "AVAudioSessionInterruptionOptionKey"
public let AVAudioSessionInterruptionReasonKey = "AVAudioSessionInterruptionReasonKey"
public let AVAudioSessionInterruptionWasSuspendedKey = "AVAudioSessionInterruptionWasSuspendedKey"
public let AVAudioSessionRouteChangeReasonKey = "AVAudioSessionRouteChangeReasonKey"
public let AVAudioSessionRouteChangePreviousRouteKey = "AVAudioSessionRouteChangePreviousRouteKey"
public let AVAudioSessionSilenceSecondaryAudioHintTypeKey = "AVAudioSessionSilenceSecondaryAudioHintTypeKey"

/// The app's audio settings. Android has no audio session: the category, mode and options are kept and read back,
/// and activating always succeeds, but they don't change how audio plays or mixes, and no interruption is ever
/// posted. Each player here asks for no audio focus, so it mixes with other apps' audio, as `.ambient` does on iOS.
///
/// Routes are Android's (`AudioManager`'s devices, through AndroidKit's AudioRouteBridge): `currentRoute` and
/// `availableInputs` list them, `routeChangeNotification` is posted when one is connected or disconnected and for an
/// override, and `overrideOutputAudioPort(.speaker)` moves call audio to the speaker. Activating the `.playAndRecord`
/// category in the `.voiceChat` or `.videoChat` mode puts the device in communication mode (a call, which Android
/// routes to the receiver), with the speaker for `.videoChat` or `.defaultToSpeaker`.
open class AVAudioSession: NSObject, @unchecked Sendable {
    public struct Category: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let ambient = Category(rawValue: "AVAudioSessionCategoryAmbient")
        public static let soloAmbient = Category(rawValue: "AVAudioSessionCategorySoloAmbient")
        public static let playback = Category(rawValue: "AVAudioSessionCategoryPlayback")
        public static let record = Category(rawValue: "AVAudioSessionCategoryRecord")
        public static let playAndRecord = Category(rawValue: "AVAudioSessionCategoryPlayAndRecord")
        public static let multiRoute = Category(rawValue: "AVAudioSessionCategoryMultiRoute")
    }

    public struct Mode: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let `default` = Mode(rawValue: "AVAudioSessionModeDefault")
        public static let voiceChat = Mode(rawValue: "AVAudioSessionModeVoiceChat")
        public static let gameChat = Mode(rawValue: "AVAudioSessionModeGameChat")
        public static let videoRecording = Mode(rawValue: "AVAudioSessionModeVideoRecording")
        public static let measurement = Mode(rawValue: "AVAudioSessionModeMeasurement")
        public static let moviePlayback = Mode(rawValue: "AVAudioSessionModeMoviePlayback")
        public static let videoChat = Mode(rawValue: "AVAudioSessionModeVideoChat")
        public static let spokenAudio = Mode(rawValue: "AVAudioSessionModeSpokenAudio")
        public static let voicePrompt = Mode(rawValue: "AVAudioSessionModeVoicePrompt")
    }

    public struct CategoryOptions: OptionSet, Hashable, Sendable {
        public var rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let mixWithOthers = CategoryOptions(rawValue: 0x1)
        public static let duckOthers = CategoryOptions(rawValue: 0x2)
        public static let allowBluetooth = CategoryOptions(rawValue: 0x4)
        public static let defaultToSpeaker = CategoryOptions(rawValue: 0x8)
        public static let interruptSpokenAudioAndMixWithOthers = CategoryOptions(rawValue: 0x11)
        public static let allowBluetoothA2DP = CategoryOptions(rawValue: 0x20)
        public static let allowAirPlay = CategoryOptions(rawValue: 0x40)
        public static let overrideMutedMicrophoneInterruption = CategoryOptions(rawValue: 0x80)
    }

    public struct SetActiveOptions: OptionSet, Hashable, Sendable {
        public var rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let notifyOthersOnDeactivation = SetActiveOptions(rawValue: 1)
    }

    public enum RouteSharingPolicy: UInt, Sendable {
        case `default` = 0, longFormAudio = 1, independent = 2, longFormVideo = 3
    }

    public enum InterruptionType: UInt, Sendable {
        case began = 1
        case ended = 0
    }

    public struct InterruptionOptions: OptionSet, Hashable, Sendable {
        public var rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let shouldResume = InterruptionOptions(rawValue: 1)
    }

    public enum InterruptionReason: UInt, Sendable {
        case `default` = 0, appWasSuspended = 1, builtInMicMuted = 2
    }

    public enum RouteChangeReason: UInt, Sendable {
        case unknown = 0, newDeviceAvailable = 1, oldDeviceUnavailable = 2, categoryChange = 3, override = 4
        case wakeFromSleep = 6, noSuitableRouteForCategory = 7, routeConfigurationChange = 8
    }

    public enum SilenceSecondaryAudioHintType: UInt, Sendable {
        case begin = 1, end = 0
    }

    public enum PortOverride: UInt, Sendable {
        case none = 0
        case speaker = 0x73706B72
    }

    public enum RecordPermission: UInt, Sendable {
        case undetermined = 0x756E6474
        case denied = 0x64656E79
        case granted = 0x67726E74
    }

    public static let interruptionNotification = Notification.Name("AVAudioSessionInterruptionNotification")
    public static let routeChangeNotification = Notification.Name("AVAudioSessionRouteChangeNotification")
    public static let mediaServicesWereLostNotification = Notification.Name("AVAudioSessionMediaServicesWereLostNotification")
    public static let mediaServicesWereResetNotification = Notification.Name("AVAudioSessionMediaServicesWereResetNotification")
    public static let silenceSecondaryAudioHintNotification = Notification.Name("AVAudioSessionSilenceSecondaryAudioHintNotification")

    private static let shared = AVAudioSession()
    private let lock = NSLock()
    private var _category: Category = .soloAmbient
    private var _mode: Mode = .default
    private var _options: CategoryOptions = []
    private var _policy: RouteSharingPolicy = .default
    private var _active = false
    private var _speakerOverride = false
    private var _inCommunication = false
    /// The speaker was turned on for `.videoChat` or `.defaultToSpeaker`, and goes off with communication mode.
    private var _autoSpeaker = false
    /// The route service whose device changes are being posted.
    private weak var _observedRoutes: AnyObject?
    private var _lastRoute: AVAudioSessionRouteDescription?

    open class func sharedInstance() -> AVAudioSession {
        shared._observeRoutes()
        return shared
    }

    open var category: Category { lock.withLock { _category } }
    open var mode: Mode { lock.withLock { _mode } }
    open var categoryOptions: CategoryOptions { lock.withLock { _options } }
    open var routeSharingPolicy: RouteSharingPolicy { lock.withLock { _policy } }
    open var availableCategories: [Category] { [.ambient, .soloAmbient, .playback, .record, .playAndRecord, .multiRoute] }
    open var availableModes: [Mode] {
        [.default, .voiceChat, .gameChat, .videoRecording, .measurement, .moviePlayback, .videoChat, .spokenAudio, .voicePrompt]
    }

    open func setCategory(_ category: Category) throws {
        lock.withLock { _category = category }
        _updateCommunicationMode()
    }

    open func setCategory(_ category: Category, options: CategoryOptions = []) throws {
        lock.withLock { _category = category; _options = options }
        _updateCommunicationMode()
    }

    open func setCategory(_ category: Category, mode: Mode, options: CategoryOptions = []) throws {
        lock.withLock { _category = category; _mode = mode; _options = options }
        _updateCommunicationMode()
    }

    open func setCategory(_ category: Category, mode: Mode, policy: RouteSharingPolicy, options: CategoryOptions = []) throws {
        lock.withLock { _category = category; _mode = mode; _policy = policy; _options = options }
        _updateCommunicationMode()
    }

    open func setMode(_ mode: Mode) throws {
        lock.withLock { _mode = mode }
        _updateCommunicationMode()
    }

    open func setActive(_ active: Bool, options: SetActiveOptions = []) throws {
        lock.withLock { _active = active }
        _updateCommunicationMode()
    }

    /// Moves output to the built-in speaker (`.speaker`), or back to the route Android picks (`.none`). As on iOS, it
    /// takes the `.playAndRecord` category, and otherwise throws (`NSOSStatusErrorDomain`, `'!cat'`). On Android 12
    /// and later it's `AudioManager.setCommunicationDevice`, before that `setSpeakerphoneOn`: both route call audio
    /// (communication mode, see above), not media playing outside a call. Needs the
    /// `android.permission.MODIFY_AUDIO_SETTINGS` permission in the manifest.
    open func overrideOutputAudioPort(_ portOverride: PortOverride) throws {
        guard category == .playAndRecord else {
            throw NSError(domain: NSOSStatusErrorDomain, code: 0x2163_6174) // '!cat'
        }
        let speaker = portOverride == .speaker
        let done = Self._onMain { () -> Bool in
            guard let service = AudioRouteOverride.current else {
                lock.withLock { _speakerOverride = speaker }
                return true
            }
            _restoreCommunicationMode()
            let previous = currentRoute
            guard service.setSpeakerOverride(speaker) else { return false }
            lock.withLock { _speakerOverride = speaker; _autoSpeaker = false }
            _postRouteChange(.override, previous: previous)
            return true
        }
        if !done { throw NSError(domain: NSOSStatusErrorDomain, code: -50) }
    }

    /// The ports audio goes to and comes from now: the built-in speaker and microphone without Android's routes.
    open var currentRoute: AVAudioSessionRouteDescription {
        Self._onMain {
            guard let service = AudioRouteOverride.current else { return .builtIn }
            return AVAudioSessionRouteDescription(service.currentRoute)
        }
    }

    /// The connected inputs. Android lists each of a phone's microphones; as on iOS, they're one built-in
    /// microphone port, the first Android lists.
    open var availableInputs: [AVAudioSessionPortDescription]? {
        Self._onMain {
            guard let service = AudioRouteOverride.current else { return AVAudioSessionRouteDescription.builtIn.inputs }
            var sawBuiltInMic = false
            let inputs = service.availableInputs.filter { device in
                guard device.kind == .builtInMic else { return true }
                defer { sawBuiltInMic = true }
                return !sawBuiltInMic
            }
            return inputs.map(AVAudioSessionPortDescription.init)
        }
    }

    /// Runs on the main queue, where the platform's services run, waiting for it from another thread.
    private static func _onMain<T>(_ body: () -> T) -> T {
        if MediaPlatform.isMainQueue { return body() }
        return DispatchQueue.main.sync(execute: body)
    }

    /// Communication mode while `.playAndRecord` is active in a call mode; the speaker with it when asked for.
    private func _updateCommunicationMode() {
        guard MediaPlatform.isMainQueue else {
            DispatchQueue.main.async { self._updateCommunicationMode() }
            return
        }
        let (wanted, speaker, wasOn, overridden) = lock.withLock { () -> (Bool, Bool, Bool, Bool) in
            let call = _active && _category == .playAndRecord && (_mode == .voiceChat || _mode == .videoChat)
            return (call, _mode == .videoChat || _options.contains(.defaultToSpeaker), _inCommunication, _speakerOverride)
        }
        guard wanted != wasOn else { return }
        guard let service = AudioRouteOverride.current else {
            lock.withLock { _inCommunication = wanted; _autoSpeaker = false }
            return
        }
        let previous = currentRoute
        guard service.setCommunicationMode(wanted) else { return }
        let autoSpeaker = lock.withLock { _autoSpeaker }
        if wanted && speaker && !overridden {
            if service.setSpeakerOverride(true) { lock.withLock { _autoSpeaker = true } }
        } else if !wanted && autoSpeaker {
            _ = service.setSpeakerOverride(false)
            lock.withLock { _autoSpeaker = false }
        }
        lock.withLock { _inCommunication = wanted }
        _postRouteChange(.categoryChange, previous: previous)
    }

    /// Android ends an app's communication mode when it plays and records nothing for a few seconds (iOS keeps a
    /// call's category however long the app waits); while the session is in a call, it's put back before the
    /// speaker is overridden and when audio starts.
    func _restoreCommunicationMode() {
        guard MediaPlatform.isMainQueue else {
            DispatchQueue.main.async { self._restoreCommunicationMode() }
            return
        }
        guard lock.withLock({ _inCommunication }), let service = AudioRouteOverride.current,
              !service.isInCommunicationMode else { return }
        _ = service.setCommunicationMode(true)
    }

    /// Starts posting route changes for the platform's device changes.
    func _observeRoutes() {
        guard MediaPlatform.isMainQueue else { return }
        guard let service = AudioRouteOverride.current, service !== _observedRoutes else { return }
        _observedRoutes = service
        _lastRoute = currentRoute
        service.onDevicesChanged = { [weak self] added in
            guard let self else { return }
            self._postRouteChange(added ? .newDeviceAvailable : .oldDeviceUnavailable, previous: self._lastRoute ?? .builtIn)
        }
    }

    private func _postRouteChange(_ reason: RouteChangeReason, previous: AVAudioSessionRouteDescription) {
        _lastRoute = currentRoute
        NotificationCenter.default.post(name: Self.routeChangeNotification, object: self, userInfo: [
            AVAudioSessionRouteChangeReasonKey: reason.rawValue,
            AVAudioSessionRouteChangePreviousRouteKey: previous,
        ])
    }

    /// The rate output streams opened afterwards ask AAudio for (0 for the device's own).
    open func setPreferredSampleRate(_ sampleRate: Double) throws {
        guard sampleRate >= 0 else { throw Self._badChannelCount }
        _AudioSessionPreferences.shared.set("preferredSampleRate", sampleRate)
    }

    /// Kept and reported by `preferredIOBufferDuration`: AAudio picks its own bursts.
    open func setPreferredIOBufferDuration(_ duration: TimeInterval) throws {
        _AudioSessionPreferences.shared.set("preferredIOBufferDuration", max(0, duration))
    }

    /// 1: Android's media volume isn't read here.
    open var outputVolume: Float { 1 }
    /// False: Android doesn't tell apps whether others play audio.
    open var isOtherAudioPlaying: Bool { false }
    open var secondaryAudioShouldBeSilencedHint: Bool { false }
    open var sampleRate: Double { 48000 }
    open var preferredSampleRate: Double { _AudioSessionPreferences.shared.preferredSampleRate }
    open var ioBufferDuration: TimeInterval { 0.01 }
    open var outputLatency: TimeInterval { 0.02 }
    open var inputLatency: TimeInterval { 0.02 }
    open var isInputAvailable: Bool { true }
    open var outputNumberOfChannels: Int { 2 }
    open var inputNumberOfChannels: Int { 1 }

    /// The microphone permission (`RECORD_AUDIO`).
    open var recordPermission: RecordPermission {
        switch MediaPlatform.status(.microphone) {
        case .notDetermined: return .undetermined
        case .denied: return .denied
        case .authorized, .limited: return .granted
        }
    }

    open func requestRecordPermission(_ response: @escaping @Sendable (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio, completionHandler: response)
    }
}
