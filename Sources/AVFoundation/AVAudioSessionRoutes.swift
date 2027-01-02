import Foundation
import UIKitPlatform

extension AVAudioSession {
    /// A kind of audio port.
    public struct Port: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }

        public static let lineIn = Port(rawValue: "LineIn")
        public static let builtInMic = Port(rawValue: "MicrophoneBuiltIn")
        public static let headsetMic = Port(rawValue: "MicrophoneWired")
        public static let continuityMicrophone = Port(rawValue: "ContinuityMicrophone")
        public static let lineOut = Port(rawValue: "LineOut")
        public static let headphones = Port(rawValue: "Headphones")
        public static let bluetoothA2DP = Port(rawValue: "BluetoothA2DPOutput")
        public static let builtInReceiver = Port(rawValue: "Receiver")
        public static let builtInSpeaker = Port(rawValue: "Speaker")
        public static let HDMI = Port(rawValue: "HDMIOutput")
        public static let airPlay = Port(rawValue: "AirPlay")
        public static let bluetoothLE = Port(rawValue: "BluetoothLE")
        public static let bluetoothHFP = Port(rawValue: "BluetoothHFP")
        public static let usbAudio = Port(rawValue: "USBAudio")
        public static let carAudio = Port(rawValue: "CarAudio")
        public static let virtual = Port(rawValue: "Virtual")
        public static let PCI = Port(rawValue: "PCI")
        public static let fireWire = Port(rawValue: "FireWire")
        public static let displayPort = Port(rawValue: "DisplayPort")
        public static let AVB = Port(rawValue: "AVB")
        public static let thunderbolt = Port(rawValue: "Thunderbolt")

        init(_ kind: AudioDeviceKind) {
            switch kind {
            case .builtInSpeaker: self = .builtInSpeaker
            case .builtInReceiver: self = .builtInReceiver
            case .builtInMic: self = .builtInMic
            case .headphones: self = .headphones
            case .headsetMic: self = .headsetMic
            case .lineOut: self = .lineOut
            case .lineIn: self = .lineIn
            case .bluetoothA2DP: self = .bluetoothA2DP
            case .bluetoothHFP: self = .bluetoothHFP
            case .bluetoothLE: self = .bluetoothLE
            case .hdmi: self = .HDMI
            case .usbAudio: self = .usbAudio
            case .carAudio: self = .carAudio
            case .airPlay: self = .airPlay
            }
        }
    }
}

/// One audio channel of a port.
open class AVAudioSessionChannelDescription: NSObject, @unchecked Sendable {
    open private(set) var channelName: String
    open private(set) var owningPortUID: String
    open private(set) var channelNumber: Int
    /// `kAudioChannelLabel_Unknown` (0xFFFFFFFF): Android doesn't say which channel is which.
    open private(set) var channelLabel: UInt32 = 0xFFFF_FFFF

    init(channelName: String, owningPortUID: String, channelNumber: Int) {
        self.channelName = channelName
        self.owningPortUID = owningPortUID
        self.channelNumber = channelNumber
    }
}

/// An audio input or output: on Android, one of `AudioManager`'s devices.
open class AVAudioSessionPortDescription: NSObject, @unchecked Sendable {
    open private(set) var portType: AVAudioSession.Port
    /// The device's name, as Android gives it (a Bluetooth headset's own name; the phone's model for built-in ones).
    open private(set) var portName: String
    /// Android's device ID, as text: stable while the device stays connected.
    open private(set) var uid: String
    /// Whether the port does echo cancellation itself: true for a Bluetooth headset's call profile.
    open var hasHardwareVoiceCallProcessing: Bool { portType == .bluetoothHFP }
    /// Whether audio to the port is spatialized: for an output, Android's `Spatializer` is on, available on the
    /// current route and would spatialize multichannel media (Android 12L and later; false before).
    open private(set) var isSpatialAudioEnabled = false
    /// The device's channels, as many as `AudioDeviceInfo` says it has (when it gives no count, the usual count for
    /// the kind of port: two for speakers, headphones and other media outputs, one for the receiver, microphones and
    /// call audio), named "<port name> <number>" (Android doesn't name them) with an unknown label.
    open private(set) var channels: [AVAudioSessionChannelDescription]?

    init(_ device: AudioDevice) {
        portType = AVAudioSession.Port(device.kind)
        portName = device.name
        uid = String(device.id)
        isSpatialAudioEnabled = device.isSpatialized
        let count = device.channelCount > 0 ? device.channelCount : device.kind.defaultChannelCount(isOutput: device.isOutput)
        channels = Self.channels(count: count, portName: device.name, uid: uid)
    }

    /// A port made here, with that many channels (none listed for 0).
    init(portType: AVAudioSession.Port, portName: String, uid: String, channelCount: Int = 0) {
        self.portType = portType
        self.portName = portName
        self.uid = uid
        if channelCount > 0 { channels = Self.channels(count: channelCount, portName: portName, uid: uid) }
    }

    private static func channels(count: Int, portName: String, uid: String) -> [AVAudioSessionChannelDescription] {
        (1...max(1, count)).map {
            AVAudioSessionChannelDescription(channelName: "\(portName) \($0)", owningPortUID: uid, channelNumber: $0)
        }
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVAudioSessionPortDescription else { return false }
        return other.uid == uid && other.portType == portType
    }

    open override var hash: Int { uid.hashValue }
}

/// Where audio goes: the ports in use.
open class AVAudioSessionRouteDescription: NSObject, @unchecked Sendable {
    open private(set) var inputs: [AVAudioSessionPortDescription]
    open private(set) var outputs: [AVAudioSessionPortDescription]

    init(inputs: [AVAudioSessionPortDescription], outputs: [AVAudioSessionPortDescription]) {
        self.inputs = inputs
        self.outputs = outputs
    }

    convenience init(_ route: AudioRoute) {
        self.init(inputs: route.inputs.map(AVAudioSessionPortDescription.init), outputs: route.outputs.map(AVAudioSessionPortDescription.init))
    }

    /// Without the platform's audio routes: the built-in speaker and microphone.
    static var builtIn: AVAudioSessionRouteDescription {
        AVAudioSessionRouteDescription(inputs: [AVAudioSessionPortDescription(portType: .builtInMic, portName: "Microphone", uid: "builtInMic",
                                                                               channelCount: 1)],
                                       outputs: [AVAudioSessionPortDescription(portType: .builtInSpeaker, portName: "Speaker", uid: "builtInSpeaker",
                                                                               channelCount: 2)])
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVAudioSessionRouteDescription else { return false }
        return other.inputs == inputs && other.outputs == outputs
    }

    open override var hash: Int { outputs.first?.hash ?? 0 }
}
