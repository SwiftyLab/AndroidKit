@testable import PhotosUI
import CoreText
import Rasterizer
import UniformTypeIdentifiers
import Foundation
import CoreMedia
import CoreGraphics
import Testing
import UIKitPlatform
@testable import AVFoundation
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct MediaStateCallbackFlowTests {
        private final class ProviderCaption: AVMutableCaption, @unchecked Sendable {
            override func textColor(at index: String.Index) -> (CGColor?, Range<String.Index>) { (nil, index..<index) }
            override func backgroundColor(at index: String.Index) -> (CGColor?, Range<String.Index>) { (nil, index..<index) }
            override func fontWeight(at index: String.Index) -> (AVCaption.FontWeight, Range<String.Index>) { (.bold, index..<index) }
            override func fontStyle(at index: String.Index) -> (AVCaption.FontStyle, Range<String.Index>) { (.unknown, index..<index) }
            override func decoration(at index: String.Index) -> (AVCaption.Decoration, Range<String.Index>) { (.underline, index..<index) }
            override func mutableCopy(with zone: NSZone? = nil) -> Any { ProviderCaption(text, timeRange: timeRange) }
            override func copy(with zone: NSZone? = nil) -> Any { NSNull() }
        }

        @Test func incompleteProviderStyleRangesStillRenderAndRoundTheEntireCaption() throws {
            useTestFonts()
            let range = CMTimeRange(start: CMTime(value: 4, timescale: 10), end: CMTime(value: 16, timescale: 10))
            let caption = ProviderCaption("Next stop 🚏", timeRange: range)
            let conformer = AVCaptionFormatConformer(conversionSettings: [.timeCodeFrameDuration: CMTime(value: 1, timescale: 2)])
            let rounded = try conformer.conformedCaption(for: caption)
            #expect(rounded !== caption && rounded is ProviderCaption)
            #expect(rounded.timeRange.start.seconds == 0.5 && rounded.timeRange.end.seconds == 1.5)
            #expect(caption.timeRange == range)
            let text = AVCaptionRenderer.attributed(rounded, fontSize: 20, upTo: rounded.timeRange.end)
            #expect(text.string == caption.text)
            var run = NSRange()
            let value = text.attribute(.underlineStyle, at: text.length - 1, effectiveRange: &run)
            #expect(value as? Int == NSUnderlineStyle.single.rawValue)
            #expect(run == NSRange(location: 0, length: caption.text.utf16.count))
        }

        private func drain() async {
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        }

        @Test func recordedTimeTracksTheActiveIntervalsOfAFakeCameraSession() async throws {
            let original = UIApplication._shared
            let previousMedia = MediaServicesOverride.media
            let previousCapture = CaptureServicesOverride.capture
            let capture = FakeCapture([FakeCapture.back])
            let media = FakeMedia()
            media.grants = [.camera: .granted]
            UIApplication._shared = UIApplication()
            UIApplication.shared._scenes = [UIWindowScene(session: UISceneSession(), connectionOptions: .init())]
            MediaServicesOverride.media = media
            CaptureServicesOverride.capture = capture
            AVCaptureDevice._forgetDevices()
            defer {
                AVCaptureDevice._forgetDevices()
                CaptureServicesOverride.capture = previousCapture
                MediaServicesOverride.media = previousMedia
                UIApplication._shared = original
            }
            let camera = try #require(AVCaptureDevice.default(for: .video))
            let session = AVCaptureSession()
            session.addInput(try AVCaptureDeviceInput(device: camera))
            let output = AVCaptureMovieFileOutput()
            session.addOutput(output)
            session.startRunning()
            defer { session.stopRunning() }
            await drain()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
            defer { try? FileManager.default.removeItem(at: url) }
            let recorder = MovieRecorder()
            #expect(output.recordedDuration == .zero)
            output.startRecording(to: url, recordingDelegate: recorder)
            for _ in 0..<10 where !recorder.events.contains("started") { await drain() }
            try #require(output.isRecording && !output.isRecordingPaused)
            let active = output.recordedDuration
            #expect(active.isNumeric && active.timescale == 600 && active.seconds >= 0)
            output.pauseRecording()
            let paused = output.recordedDuration
            #expect(output.isRecordingPaused && paused.seconds + 0.01 >= active.seconds)
            output.resumeRecording()
            #expect(!output.isRecordingPaused && output.recordedDuration.seconds + 0.01 >= paused.seconds)
            output.stopRecording()
            for _ in 0..<10 where !recorder.events.contains("finished") { await drain() }
            #expect(!output.isRecording)
            #expect(recorder.events.contains("paused") && recorder.events.contains("resumed"))
            #expect(recorder.events.last == "finished" && recorder.error == nil)
        }
    }
}

extension SharedStateTests.MediaStateCallbackFlowTests {
    private final class DetachingDisplay: AVPlayerLayer, @unchecked Sendable {
        var checksUntilRemoval: Int?
        override var player: AVPlayer? {
            get {
                guard let remaining = checksUntilRemoval else { return super.player }
                if remaining == 0 { return nil }
                checksUntilRemoval = remaining - 1
                return super.player
            }
            set { super.player = newValue }
        }
    }

    @Test func localPlaylistRemainsAFileAndLosingThePlayerResetsDisplayReadiness() throws {
        let old = MediaServicesOverride.media
        let media = FakeMedia()
        MediaServicesOverride.media = media
        defer { MediaServicesOverride.media = old }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m3u8")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\npart.ts\n#EXT-X-ENDLIST\n".utf8).write(to: url)
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        let display = DetachingDisplay()
        display.player = player
        defer { display.checksUntilRemoval = nil; display.player = nil }
        let handle = try #require(media.players.first)
        #expect(item.accessLog()?.events.first?.playbackType == "File")
        handle.onEvent?(.prepared(duration: 4, width: 640, height: 360))
        try #require(display.isReadyForDisplay)
        // Detachment between the status and size queries must clear the old ready state.
        display.checksUntilRemoval = 1
        display._playerStateChanged()
        #expect(!display.isReadyForDisplay)
        display.checksUntilRemoval = nil
        display._playerStateChanged()
        #expect(display.isReadyForDisplay)
    }

    private final class UnavailablePlayer: AVPlayer, @unchecked Sendable {
        override var error: (any Error)? { nil }
    }

    @Test func aFailedPlayerWithNoReportedCausePropagatesContentUnavailable() async throws {
        let old = MediaServicesOverride.media
        let media = FakeMedia()
        media.canMakePlayers = false
        MediaServicesOverride.media = media
        defer { MediaServicesOverride.media = old }
        let item = AVPlayerItem(url: URL(fileURLWithPath: "/missing/clip.mp4"))
        let player = UnavailablePlayer(playerItem: item)
        await drain()
        #expect(player.status == .failed && item.status == .failed)
        #expect((item.error as NSError?)?.code == AVError.contentIsUnavailable.rawValue)
        #expect(media.players.isEmpty)
    }
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct AdditionalControllerPathTests {
        private final class PreviewEncoder: SystemPlatform {
            var system: (any SystemService)? { nil }
            var appearance = SystemAppearance()
            var filesDirectory: String? { nil }
            var sizes = [CGSize]()
            var qualities = [Int]()

            func encodeImage(_ bitmap: Bitmap, format: ImageFileFormat, quality: Int) -> [UInt8]? {
                guard case .jpeg = format else { return nil }
                sizes.append(CGSize(width: bitmap.width, height: bitmap.height))
                qualities.append(quality)
                return [0xff, 0xd8, UInt8(clamping: quality), 0xff, 0xd9]
            }
        }

        @Test func pickedPortraitEncodesTheResizedPreviewAndRejectsCorruptInput() async throws {
            let savedPlatform = Platforms.current
            let savedSystem = SystemPlatforms.override
            let platform = HeadlessPlatform(fontDirectories: ["build/fonts"])
            platform.imageDecoder = { bytes in
                guard bytes.count == 2 else { return nil }
                return Bitmap(width: Int(bytes[0]), height: Int(bytes[1]),
                              pixels: [UInt8](repeating: 255, count: Int(bytes[0]) * Int(bytes[1]) * 4))
            }
            Platforms.current = platform
            let encoder = PreviewEncoder()
            SystemPlatforms.override = encoder
            defer {
                Platforms.current = savedPlatform
                SystemPlatforms.override = savedSystem
            }

            let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            defer { try? FileManager.default.removeItem(at: source) }
            func thumbnail(_ bytes: [UInt8]) async throws -> URL {
                try Data(bytes).write(to: source)
                let provider = try #require(NSItemProvider(contentsOf: source))
                let result = PHPickerResult(itemProvider: provider, assetIdentifier: nil)
                return try await withCheckedThrowingContinuation { continuation in
                    result.requestThumbnailImageURL(preferredSize: .small) { continuation.resume(with: $0) }
                }
            }
            let url = try await thumbnail([120, 240])
            defer { try? FileManager.default.removeItem(at: url) }
            #expect(url.pathExtension == "jpg")
            #expect(encoder.sizes == [CGSize(width: 60, height: 120)])
            let bytes = try Data(contentsOf: url)
            #expect(bytes == Data([0xff, 0xd8, 85, 0xff, 0xd9]))
            do {
                _ = try await thumbnail([1, 2, 3])
                Issue.record("Corrupt image produced a preview")
            } catch let error as CocoaError {
                #expect(error.code == .fileReadCorruptFile)
            }
            #expect(encoder.qualities == [85])
        }

        @MainActor private final class Heights: UITextFormattingViewController.Delegate {
            var values = [Double]()
            func textFormattingViewController(_ viewController: UITextFormattingViewController,
                                              didChangeValue change: UITextFormattingViewController.ChangeValue) {
                if case .lineHeightPointSize(let height) = change { values.append(Double(height)) }
            }
        }

        @Test func lineHeightButtonsUseTheSystemFontWithoutAnAttachedEditor() throws {
            useTestFonts()
            let config = UITextFormattingViewController.Configuration(groups: [
                .group([.component(.formattingStyles, .regular)]),
                .group([.component(.lineHeight, .regular)])
            ])
            config.formattingStyles = nil
            let panel = UITextFormattingViewController(configuration: config)
            let delegate = Heights()
            panel.delegate = delegate
            panel.view.frame = CGRect(x: 0, y: 0, width: 480, height: 600)
            panel.view.layoutIfNeeded()
            func buttons(_ view: UIView) -> [UIButton] {
                if let button = view as? UIButton { return [button] }
                return view.subviews.flatMap { buttons($0) }
            }
            for name in ["Decrease Line Height", "Increase Line Height"] {
                let button = try #require(buttons(panel.view).first { $0.accessibilityLabel == name })
                button.sendActions(for: .touchUpInside)
            }
            let height = Double(UIFont.systemFont(ofSize: 17).lineHeight)
            #expect(delegate.values == [height - 2, height + 2])
        }

        @Test func absentReplacementDeletesOnlyTheMatchedTextAndDismissesTheEditor() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 700))
            window.isHidden = false
            defer { window.isHidden = true }
            let text = UITextView(frame: window.bounds)
            window.addSubview(text)
            text.text = "bag bag bag"
            text.isFindInteractionEnabled = true
            let find = try #require(text.findInteraction)
            find.presentFindNavigator(showingReplace: true)
            defer { find.dismissFindNavigator() }
            let bar = try #require(window.subviews.compactMap { $0 as? _FindNavigator }.first)
            let session = try #require(find.activeFindSession)
            bar.searchField.text = "bag"
            bar.searchField.sendActions(for: .editingChanged)
            #expect(session.resultCount == 3)
            find.setReplacementTextFromField(nil)
            find.replaceCurrent()
            #expect(session.resultCount == 2)
            #expect(text.text.filter { $0 == "b" }.count == 2)
            find.replaceAllResults()
            #expect(text.text == "  ")
            #expect(session.resultCount == 0)
            _ = bar.replaceField.becomeFirstResponder()
            find.dismissFindNavigator()
            #expect(!bar.replaceField.isFirstResponder)
            #expect(find.activeFindSession == nil)
        }
    }
}

extension SharedStateTests.AdditionalControllerPathTests {
    @Test func aStyleBoundaryInsideACombiningSequenceKeepsTheLineWidth() throws {
        useTestFonts()
        let text = NSMutableAttributedString(string: "e\u{301} transit", attributes: [.font: UIFont.systemFont(ofSize: 18)])
        text.addAttribute(.foregroundColor, value: UIColor.systemBlue, range: NSRange(location: 1, length: 1))
        let line = try #require(_UIKitTextEngine.shared.lines(of: text, width: 320).first)
        #expect(line.range == NSRange(location: 0, length: text.length))
        #expect(line.runs.count == 3)
        #expect(line.runs.allSatisfy { $0.width.isFinite && $0.width >= 0 })
        let final = try #require(line.runs.last)
        #expect(abs(final.x + final.width - line.width) < 0.01)
    }

    private func withWindow(_ root: UIViewController, perform: (UIWindow) throws -> Void) rethrows {
        useTestFonts()
        let original = UIApplication._shared
        let animations = UIView.areAnimationsEnabled
        UIApplication._shared = UIApplication()
        UIView.setAnimationsEnabled(false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 1200))
        window.traitOverrides.horizontalSizeClass = .compact
        window.traitOverrides.verticalSizeClass = .regular
        window.rootViewController = root
        window.isHidden = false
        defer {
            root.dismiss(animated: false)
            window.isHidden = true
            window.rootViewController = nil
            UIView.setAnimationsEnabled(animations)
            UIApplication._shared = original
        }
        try perform(window)
    }

    private final class Pull: UIPanGestureRecognizer {
        var distance: CGFloat = 0
        override func location(in view: UIView?) -> CGPoint { CGPoint(x: 90, y: 80) }
        override func translation(in view: UIView?) -> CGPoint { CGPoint(x: 0, y: distance) }
        override func velocity(in view: UIView?) -> CGPoint { CGPoint(x: 0, y: 1010) }
    }

    @Test func shortFlickBelowTheLowestDetentDismissesWithoutADelegate() throws {
        let root = UIViewController()
        try withWindow(root) { window in
            let content = UIViewController()
            content.modalPresentationStyle = .pageSheet
            let sheet = try #require(content.sheetPresentationController)
            sheet.detents = [.medium(), .large()]
            sheet.selectedDetentIdentifier = .medium
            root.present(content, animated: false)
            window.layoutIfNeeded()
            let wrapper = try #require(sheet.presentedView)
            let initial = wrapper.frame.minY
            let pan = Pull(target: nil, action: nil)
            pan.state = .began
            sheet._handlePan(pan)
            pan.distance = 8
            pan.state = .changed
            sheet._handlePan(pan)
            #expect(wrapper.frame.minY > initial)
            #expect(wrapper.frame.minY + 202 < (initial + window.bounds.maxY) / 2)
            pan.state = .ended
            sheet._handlePan(pan)
            content._transitionCoordinator?.completeTransition(true)
            #expect(root.presentedViewController == nil)
            #expect(content.presentingViewController == nil)
        }
    }

    private final class DeferredPresenter: UIViewController {
        var parked = false
        override var viewIfLoaded: UIView? { parked ? nil : super.viewIfLoaded }
    }

    private final class Overlay: UIViewController {
        weak var host: DeferredPresenter?
        override func viewDidLoad() {
            super.viewDidLoad()
            host?.parked = true
        }
    }

    @Test func overlayCanDismissWhileThePresenterHasNoLoadedView() {
        let root = DeferredPresenter()
        withWindow(root) { window in
            let overlay = Overlay()
            overlay.host = root
            overlay.modalPresentationStyle = .overFullScreen
            root.present(overlay, animated: false)
            #expect(root.parked && root.viewIfLoaded == nil)
            #expect(root.presentedViewController === overlay)
            #expect(overlay.view.window === window)
            overlay.dismiss(animated: false)
            root.parked = false
            #expect(root.presentedViewController == nil)
            #expect(root.view.window === window)
        }
    }

    @Test func alertAboveAnEditorPreservesItsResponderAndInputSession() {
        let root = UIViewController()
        withWindow(root) { _ in
            let field = UITextField(frame: CGRect(x: 8, y: 40, width: 270, height: 40))
            root.view.addSubview(field)
            #expect(field.becomeFirstResponder())
            defer { _ = field.resignFirstResponder() }
            let alert = UIAlertController(title: "Keep editing?", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Continue", style: .cancel))
            root.present(alert, animated: false)
            _TextInputSession.shared.presentationDidChange()
            #expect(root.presentedViewController === alert)
            #expect(field.isFirstResponder)
            #expect(_TextInputSession.shared.keyInput === field)
            alert.dismiss(animated: false)
            #expect(field.isFirstResponder)
        }
    }
}
