import Testing
import Foundation
import UIKitPlatform
@testable import AVFoundation
@testable import AVKit
@testable import UIKit

// AVAudioSession's routes and speaker override, and AVKit's Picture in Picture, over fake platform services.

final class FakeAudioRoutes: AudioRouteService {
    static let speaker = AudioDevice(id: 2, kind: .builtInSpeaker, name: "Speaker", isOutput: true)
    static let receiver = AudioDevice(id: 1, kind: .builtInReceiver, name: "Receiver", isOutput: true)
    static let mic = AudioDevice(id: 3, kind: .builtInMic, name: "Microphone", isOutput: false)
    static let headset = AudioDevice(id: 9, kind: .bluetoothA2DP, name: "Headset", isOutput: true, channelCount: 2,
                                    isSpatialized: true)

    var outputs = [speaker]
    var inputs = [mic]
    private(set) var speakerCalls: [Bool] = []
    private(set) var communicationCalls: [Bool] = []
    private(set) var isInCommunicationMode = false
    var onDevicesChanged: ((Bool) -> Void)?

    /// What Android does to a call that plays and records nothing for a few seconds.
    func endCommunicationMode() {
        isInCommunicationMode = false
        outputs = [Self.headset]
    }

    var currentRoute: AudioRoute { AudioRoute(inputs: inputs, outputs: outputs) }
    var availableInputs: [AudioDevice] { inputs }

    func setSpeakerOverride(_ speaker: Bool) -> Bool {
        speakerCalls.append(speaker)
        outputs = [speaker ? Self.speaker : Self.receiver]
        return true
    }

    func setCommunicationMode(_ on: Bool) -> Bool {
        communicationCalls.append(on)
        isInCommunicationMode = on
        if on { outputs = [Self.receiver] }
        return true
    }
}

final class FakePictureInPicture: PictureInPictureService {
    var isSupported = true
    var isAllowed = true
    var isActive = false
    var accepts = true
    private(set) var entered: [(Int, Int)] = []
    private(set) var autoEnter: [Bool] = []
    private(set) var expansions = 0
    var onEvent: ((PictureInPictureEvent) -> Void)?

    func enter(width: Int, height: Int) -> Bool {
        entered.append((width, height))
        return accepts
    }

    func setAutoEnter(_ enabled: Bool, width: Int, height: Int) { autoEnter.append(enabled) }
    func expand() { expansions += 1 }

    func send(_ event: PictureInPictureEvent) {
        isActive = event == .entered
        onEvent?(event)
    }
}

final class PiPEvents: NSObject, AVPictureInPictureControllerDelegate {
    var events: [String] = []
    func pictureInPictureControllerWillStartPictureInPicture(_ controller: AVPictureInPictureController) { events.append("willStart") }
    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) { events.append("didStart") }
    func pictureInPictureController(_ controller: AVPictureInPictureController, failedToStartPictureInPictureWithError error: any Error) {
        events.append("failed")
    }
    func pictureInPictureControllerWillStopPictureInPicture(_ controller: AVPictureInPictureController) { events.append("willStop") }
    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) { events.append("didStop") }
    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping @Sendable (Bool) -> Void) {
        events.append("restore")
        completionHandler(true)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AudioRouteAndPictureInPictureTests {
    private func settle() async throws {
        for _ in 0..<5 { try await Task.sleep(for: .milliseconds(20)) }
    }

    private func withRoutes(_ body: (FakeAudioRoutes, AVAudioSession) async throws -> Void) async throws {
        let routes = FakeAudioRoutes()
        AudioRouteOverride.service = routes
        let session = AVAudioSession.sharedInstance()
        defer {
            try? session.setActive(false)
            try? session.setCategory(.soloAmbient, mode: .default, options: [])
            AudioRouteOverride.service = nil
        }
        try session.setCategory(.soloAmbient, mode: .default, options: [])
        try await body(routes, session)
    }

    @Test func routesComeFromThePlatform() async throws {
        let builtIn = AVAudioSession.sharedInstance().currentRoute
        #expect(builtIn.outputs.map(\.portType) == [.builtInSpeaker])
        #expect(builtIn.inputs.map(\.portType) == [.builtInMic])
        // Without the platform's routes the built-in ports still list their channels, as iOS's always do.
        #expect(builtIn.outputs.first?.channels?.count == 2 && builtIn.inputs.first?.channels?.count == 1)
        try await withRoutes { routes, session in
            routes.outputs = [FakeAudioRoutes.headset]
            let route = session.currentRoute
            #expect(route.outputs.map(\.portType) == [.bluetoothA2DP])
            #expect(route.outputs.first?.portName == "Headset" && route.outputs.first?.uid == "9")
            // A device's channel count becomes its channels; with no count (Android's "any"), the port kind's usual
            // count: one for the built-in microphone.
            let channels = try #require(route.outputs.first?.channels)
            #expect(channels.map(\.channelNumber) == [1, 2])
            #expect(channels.map(\.channelName) == ["Headset 1", "Headset 2"])
            #expect(channels.allSatisfy { $0.owningPortUID == "9" && $0.channelLabel == 0xFFFF_FFFF })
            #expect(session.availableInputs?.first?.channels?.map(\.channelName) == ["Microphone 1"])
            #expect(route.outputs.first?.isSpatialAudioEnabled == true)
            #expect(session.availableInputs?.first?.isSpatialAudioEnabled == false)
            #expect(session.availableInputs?.map(\.portType) == [.builtInMic])
            #expect(AVAudioSession.Port.bluetoothA2DP.rawValue == "BluetoothA2DPOutput")
            #expect(AVAudioSession.Port.builtInReceiver.rawValue == "Receiver")
        }
    }

    @Test func thePhonesMicrophonesAreOneInput() async throws {
        try await withRoutes { routes, session in
            // Android lists each of a phone's microphones as a device of its own; iOS has one built-in microphone
            // port, whatever the number of microphones.
            let second = AudioDevice(id: 4, kind: .builtInMic, name: "Microphone", isOutput: false)
            let headset = AudioDevice(id: 10, kind: .bluetoothHFP, name: "Headset", isOutput: false)
            routes.inputs = [FakeAudioRoutes.mic, headset, second]
            #expect(session.availableInputs?.map(\.portType) == [.builtInMic, .bluetoothHFP])
            #expect(session.availableInputs?.first?.uid == "3")
        }
    }

    @Test func aCallKeepsItsRouteAfterAQuietWait() async throws {
        try await withRoutes { routes, session in
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [])
            try session.setActive(true)
            routes.endCommunicationMode()
            var previous: [AVAudioSession.Port] = []
            let observer = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { note in
                let route = note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
                previous = route?.outputs.map(\.portType) ?? []
            }
            try session.overrideOutputAudioPort(.speaker)
            NotificationCenter.default.removeObserver(observer)
            #expect(previous == [.builtInReceiver])
            #expect(routes.communicationCalls == [true, true])
            #expect(session.currentRoute.outputs.map(\.portType) == [.builtInSpeaker])

            routes.endCommunicationMode()
            let engine = AVAudioEngine()
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: nil)
            try engine.start()
            defer { engine.stop() }
            #expect(routes.communicationCalls == [true, true, true])
            #expect(routes.isInCommunicationMode)

            try session.setActive(false)
            #expect(routes.communicationCalls == [true, true, true, false])
        }
    }

    @Test func speakerOverrideTakesPlayAndRecord() async throws {
        try await withRoutes { routes, session in
            #expect(throws: NSError.self) { try session.overrideOutputAudioPort(.speaker) }
            #expect(routes.speakerCalls.isEmpty)

            final class Changes: @unchecked Sendable { var list: [(UInt, [AVAudioSession.Port])] = [] }
            let box = Changes()
            let observer = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { note in
                let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 99
                let previous = note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
                box.list.append((reason, previous?.outputs.map(\.portType) ?? []))
            }
            defer { NotificationCenter.default.removeObserver(observer) }

            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [])
            try session.setActive(true)
            #expect(routes.communicationCalls == [true])
            #expect(session.currentRoute.outputs.map(\.portType) == [.builtInReceiver])
            try session.overrideOutputAudioPort(.speaker)
            #expect(routes.speakerCalls == [true])
            #expect(session.currentRoute.outputs.map(\.portType) == [.builtInSpeaker])
            try session.overrideOutputAudioPort(.none)
            #expect(routes.speakerCalls == [true, false])
            let reasons = box.list.map(\.0)
            #expect(reasons == [AVAudioSession.RouteChangeReason.categoryChange.rawValue,
                                AVAudioSession.RouteChangeReason.override.rawValue,
                                AVAudioSession.RouteChangeReason.override.rawValue])
            #expect(box.list.count == 3 && box.list[1].1 == [.builtInReceiver])

            try session.setActive(false)
            #expect(routes.communicationCalls == [true, false])

            // A device connecting is a route change too.
            box.list = []
            routes.onDevicesChanged?(true)
            #expect(box.list.map(\.0) == [AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue])
        }
    }

    @Test func videoChatDefaultsToTheSpeaker() async throws {
        try await withRoutes { routes, session in
            try session.setCategory(.playAndRecord, mode: .videoChat, options: [])
            try session.setActive(true)
            #expect(routes.communicationCalls == [true])
            #expect(routes.speakerCalls == [true])
            try session.setCategory(.playback)
            #expect(routes.communicationCalls == [true, false])
            #expect(routes.speakerCalls == [true, false])
        }
    }

    private func withPictureInPicture(_ body: (FakePictureInPicture) async throws -> Void) async throws {
        let service = FakePictureInPicture()
        PictureInPictureOverride.service = service
        defer { PictureInPictureOverride.service = nil }
        try await body(service)
    }

    @Test func pictureInPictureFillsTheWindowWithTheVideo() async throws {
        try await withPictureInPicture { service in
            #expect(AVPictureInPictureController.isPictureInPictureSupported())
            let player = AVPlayer(url: URL(string: "https://example.com/v.mp4")!)
            let layer = AVPlayerLayer(player: player)
            let controller = try #require(AVPictureInPictureController(playerLayer: layer))
            let log = PiPEvents()
            controller.delegate = log
            #expect(controller.isPictureInPicturePossible)

            controller.startPictureInPicture()
            try await settle()
            #expect(log.events == ["willStart"])
            #expect(service.entered.count == 1)
            #expect(player._fillsWindow)
            #expect(!controller.isPictureInPicturePossible)
            service.send(.entered)
            #expect(log.events == ["willStart", "didStart"])
            #expect(controller.isPictureInPictureActive)

            controller.stopPictureInPicture()
            try await settle()
            #expect(service.expansions == 1)
            service.send(.expanded)
            try await settle()
            #expect(log.events == ["willStart", "didStart", "willStop", "restore", "didStop"])
            #expect(!controller.isPictureInPictureActive && !player._fillsWindow)

            // Dismissing the small window pauses the video, and asks for nothing to be restored.
            log.events = []
            player.play()
            controller.startPictureInPicture()
            try await settle()
            service.send(.entered)
            service.send(.closed)
            #expect(log.events == ["willStart", "didStart", "willStop", "didStop"])
            #expect(player.rate == 0)
        }
    }

    @Test func pictureInPictureFailsWhenAndroidRefuses() async throws {
        try await withPictureInPicture { service in
            service.accepts = false
            let player = AVPlayer(url: URL(string: "https://example.com/v.mp4")!)
            let controller = AVPictureInPictureController(contentSource: .init(playerLayer: AVPlayerLayer(player: player)))
            let log = PiPEvents()
            controller.delegate = log
            controller.startPictureInPicture()
            try await settle()
            #expect(log.events == ["willStart", "failed"])
            #expect(!player._fillsWindow)

            service.isAllowed = false
            #expect(!controller.isPictureInPicturePossible)
            // Without an item there's nothing to show.
            service.isAllowed = true
            #expect(!AVPictureInPictureController(playerLayer: AVPlayerLayer())!.isPictureInPicturePossible)
        }
    }

    @Test func pictureInPictureStartsOnItsOwnWhilePlaying() async throws {
        try await withPictureInPicture { service in
            let player = AVPlayer(url: URL(string: "https://example.com/v.mp4")!)
            let controller = try #require(AVPictureInPictureController(playerLayer: AVPlayerLayer(player: player)))
            let log = PiPEvents()
            controller.delegate = log
            controller.canStartPictureInPictureAutomaticallyFromInline = true
            try await settle()
            #expect(service.autoEnter.isEmpty)  // not playing
            player.play()
            for _ in 0..<40 where service.autoEnter.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
            #expect(service.autoEnter == [true])
            service.send(.entered)
            #expect(log.events == ["willStart", "didStart"])
            #expect(controller.isPictureInPictureActive && player._fillsWindow)
            service.send(.expanded)
            try await settle()
            #expect(log.events.suffix(3) == ["willStop", "restore", "didStop"])
            controller.canStartPictureInPictureAutomaticallyFromInline = false
            try await settle()
            #expect(service.autoEnter == [true, false])
        }
    }
}
}
