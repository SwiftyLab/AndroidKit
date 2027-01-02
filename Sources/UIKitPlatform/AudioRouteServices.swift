// Audio routes: the audio devices AVAudioSession reports and the speaker override. On Android, AndroidKit's
// AudioRouteBridge Java helper provides them over `AudioManager` (AndroidJNIServices' `JNIAudioRoutes`);
// `AudioRouteOverride.service` takes precedence, for fakes in tests.

/// What kind of device an audio port is, in iOS's terms.
public enum AudioDeviceKind: String, Sendable, CaseIterable {
    case builtInSpeaker, builtInReceiver, builtInMic
    case headphones, headsetMic, lineOut, lineIn
    case bluetoothA2DP, bluetoothHFP, bluetoothLE
    case hdmi, usbAudio, carAudio, airPlay

    /// How many channels a port of the kind has when the system doesn't say (Android's `AudioDeviceInfo` gives no
    /// counts for a device that takes any): stereo for speakers, headphones, line, Bluetooth media, HDMI, USB and car
    /// outputs and line inputs; one channel for the receiver, microphones, headset microphones and call audio.
    public func defaultChannelCount(isOutput: Bool) -> Int {
        switch self {
        case .builtInReceiver, .builtInMic, .headsetMic, .bluetoothHFP: return 1
        case .lineIn: return 2
        default: return isOutput ? 2 : 1
        }
    }
}

/// One audio input or output.
public struct AudioDevice: Equatable, Sendable {
    /// The system's identifier for it, stable while it's connected.
    public var id: Int32
    public var kind: AudioDeviceKind
    /// Its name, as the system gives it (a Bluetooth headset's own name, say).
    public var name: String
    public var isOutput: Bool
    /// How many channels it has (the most it supports); 0 when the system doesn't say.
    public var channelCount: Int
    /// Whether audio to it is spatialized (for an output in use: Android's `Spatializer` would spatialize media).
    public var isSpatialized: Bool

    public init(id: Int32, kind: AudioDeviceKind, name: String, isOutput: Bool, channelCount: Int = 0, isSpatialized: Bool = false) {
        self.id = id
        self.kind = kind
        self.name = name
        self.isOutput = isOutput
        self.channelCount = channelCount
        self.isSpatialized = isSpatialized
    }
}

/// Where audio goes now.
public struct AudioRoute: Equatable, Sendable {
    public var inputs: [AudioDevice]
    public var outputs: [AudioDevice]

    public init(inputs: [AudioDevice], outputs: [AudioDevice]) {
        self.inputs = inputs
        self.outputs = outputs
    }
}

/// The audio devices and the routing the app may change. Called, and calling back, on the main thread.
public protocol AudioRouteService: AnyObject {
    /// The devices audio plays to and records from now.
    var currentRoute: AudioRoute { get }
    /// The inputs that are connected.
    var availableInputs: [AudioDevice] { get }
    /// Sends the app's audio to the built-in speaker (`true`) or back to where the system routes it. Whether it could.
    func setSpeakerOverride(_ speaker: Bool) -> Bool
    /// Puts the device in communication mode (a voice or video call, where the receiver is the default output),
    /// or back in normal mode. Whether it could.
    func setCommunicationMode(_ on: Bool) -> Bool
    /// Called when a device is connected (`true`) or disconnected (`false`).
    var onDevicesChanged: ((_ added: Bool) -> Void)? { get set }
    /// Whether the device is in communication mode now: Android ends an app's communication mode when it plays
    /// and records nothing for a few seconds.
    var isInCommunicationMode: Bool { get }
}

extension AudioRouteService {
    /// In communication mode as long as it was put in it, for services whose platform doesn't end it.
    public var isInCommunicationMode: Bool { true }
}

/// A platform with audio routes.
public protocol AudioRouteProviding: AnyObject {
    var audioRoutes: (any AudioRouteService)? { get }
}

/// An audio route service that takes precedence over the platform's, e.g. a fake in tests.
public enum AudioRouteOverride {
    nonisolated(unsafe) public static var service: (any AudioRouteService)?

    /// The override, else the current platform's.
    public static var current: (any AudioRouteService)? {
        service ?? (Platforms.current as? any AudioRouteProviding)?.audioRoutes
    }
}
