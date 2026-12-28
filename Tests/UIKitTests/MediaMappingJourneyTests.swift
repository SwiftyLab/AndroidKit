import Foundation
import Testing
import CoreMedia
import UIKitPlatform
@testable import AVFoundation
@testable import AVKit
import UIKit

private final class OutputPanelEvents: NSObject, AVRoutePickerViewDelegate {
    var events: [String] = []
    func routePickerViewWillBeginPresentingRoutes(_ view: AVRoutePickerView) { events.append("begin") }
    func routePickerViewDidEndPresentingRoutes(_ view: AVRoutePickerView) { events.append("end") }
}

@MainActor private final class InlineEvents: AVPlayerViewControllerDelegate {
    var events: [String] = []
    func playerViewControllerWillStartPictureInPicture(_ controller: AVPlayerViewController) { events.append("starting") }
    func playerViewControllerDidStartPictureInPicture(_ controller: AVPlayerViewController) { events.append("started") }
    func playerViewControllerWillStopPictureInPicture(_ controller: AVPlayerViewController) { events.append("stopping") }
    func playerViewControllerDidStopPictureInPicture(_ controller: AVPlayerViewController) { events.append("stopped") }
    func playerViewController(_ controller: AVPlayerViewController, failedToStartPictureInPictureWithError error: any Error) {
        events.append("failed")
    }
    func playerViewController(_ controller: AVPlayerViewController,
                              restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion: @escaping @Sendable (Bool) -> Void) {
        events.append("restore")
        completion(true)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct MediaMappingJourneyTests {
    private func flushMainQueue() async {
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    }

    @Test func routePickerPresentsOnceAndResetsWhenAppReturns() async throws {
        let system = HeadlessSystem()
        let previous = SystemPlatforms.override
        SystemPlatforms.override = system
        defer { SystemPlatforms.override = previous }
        let picker = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 36, height: 36))
        let log = OutputPanelEvents()
        picker.delegate = log
        picker.activeTintColor = .systemGreen
        picker.prioritizesVideoDevices = true
        let tap = try #require(picker.gestureRecognizers?.first)
        #expect(!picker._canPresent && picker.prioritizesVideoDevices)
        tap.state = .ended
        #expect(log.events.isEmpty)
        system.openableSystemSettings.insert("android.settings.panel.action.VOLUME")
        #expect(picker._canPresent)
        for _ in 0..<2 {
            tap.state = .possible
            tap.state = .ended
        }
        #expect(log.events == ["begin"] && system.openedSystemSettings.count == 1)
        // The picker observes on OperationQueue.main. Post there too, as a MainActor task
        // doesn't necessarily have a current OperationQueue.
        let active = UIApplication.didBecomeActiveNotification
        await withCheckedContinuation { done in
            OperationQueue.main.addOperation {
                NotificationCenter.default.post(name: active, object: nil)
                NotificationCenter.default.post(name: active, object: nil)
                done.resume()
            }
        }
        #expect(log.events == ["begin", "end"])
    }

    @Test func switchingVideoLayersAndReturningFromAutomaticPictureInPicture() async throws {
        let service = FakePictureInPicture()
        let previous = PictureInPictureOverride.service
        PictureInPictureOverride.service = service
        defer { PictureInPictureOverride.service = previous }
        let player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
        let layer = AVPlayerLayer(player: player)
        let pip = try #require(AVPictureInPictureController(playerLayer: layer))
        let empty = AVPlayerLayer()
        pip.contentSource = .init(playerLayer: empty)
        #expect(pip.playerLayer === empty && !pip.isPictureInPicturePossible)
        pip.contentSource = nil
        #expect(pip.playerLayer === layer && pip.isPictureInPicturePossible)
        let controller = AVPlayerViewController()
        let log = InlineEvents()
        controller.delegate = log
        controller.player = player
        controller.loadViewIfNeeded()
        player.volume = 0.35
        player.isMuted = true
        player.volume = 0.65
        player.isMuted = false
        #expect(player.volume == 0.65)
        controller.showsPlaybackControls = false
        controller._togglePlayback()
        #expect(player.rate == 0)
        controller.showsPlaybackControls = true
        controller._togglePlayback()
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        await flushMainQueue()
        #expect(service.autoEnter.last == true)
        service.send(.entered)
        #expect(player._fillsWindow)
        service.send(.expanded)
        await flushMainQueue()
        #expect(log.events == ["starting", "started", "stopping", "restore", "stopped"])
        #expect(!player._fillsWindow)
        controller._togglePlayback()
        #expect(player.rate == 0)
        controller.allowsPictureInPicturePlayback = false
        controller.canStartPictureInPictureAutomaticallyFromInline = false
        controller.player = nil
        let relay = _PictureInPictureRelay(controller)
        relay.pictureInPictureController(pip, failedToStartPictureInPictureWithError: AVError(.unknown))
        #expect(log.events.last == "failed")
    }

    @Test func editsAreTypedAndMovieCopiesKeepIndependentSettings() async throws {
        let movie = try AVMutableMovie(settingsFrom: nil)
        let video = try #require(movie.addMutableTrack(withMediaType: .video, copySettingsFrom: nil))
        video.layer = 2
        video.naturalSize = CGSize(width: 720, height: 480)
        video.cleanApertureDimensions = CGSize(width: 704, height: 480)
        let copy = try #require(movie.mutableCopy(with: nil) as? AVMutableMovie)
        let copied: [AVMutableMovieTrack] = copy.tracks
        let track = try #require(copied.first)
        #expect(track !== video && track.layer == 2 && track.cleanApertureDimensions == video.cleanApertureDimensions)
        track.layer = 5
        #expect(video.layer == 2 && track.naturalSize == video.naturalSize)

        let composition = AVMutableComposition()
        let visual = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: 11))
        composition.addMutableTrack(withMediaType: .audio, preferredTrackID: 12)
        let span = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
        visual.segments = [AVCompositionTrackSegment(timeRange: span)]
        let segments: [AVCompositionTrackSegment]? = visual.segments
        #expect(segments?.first?.isEmpty == true && segments?.first?.timeMapping.target == span)
        let asset: AVComposition = composition
        let pictures: [AVCompositionTrack] = try await asset.loadTracks(withMediaType: .video)
        let sounds: [AVCompositionTrack] = try await asset.loadTracks(withMediaCharacteristic: .audible)
        #expect(pictures.first === visual && sounds.map(\.trackID) == [12])
    }

    @Test func stereoAudioBufferPreservesInterleavedSampleLayout() {
        var samples: [Int16] = [100, -100, 200, -200]
        samples.withUnsafeMutableBufferPointer { memory in
            let audio = AudioBuffer(memory, numberOfChannels: 2)
            let list = AudioBufferList(mNumberBuffers: 1, mBuffers: audio)
            #expect(list.mBuffers.mNumberChannels == 2 && list.mBuffers.mDataByteSize == 8)
            list.mBuffers.mData?.assumingMemoryBound(to: Int16.self)[3] = -150
        }
        #expect(samples == [100, -100, 200, -150])
    }
}
}
