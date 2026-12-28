import Foundation
import SafariServices
import Testing
@testable import UIKit
import UIKitPlatform
import WebKit

extension SharedStateTests {
    @MainActor @Suite struct ViewLifetimeTests {
        @Test func draggingFromBeyondAnEdgePreservesTheExistingStretch() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 540))
            window.isHidden = false
            defer { window.isHidden = true }
            let scroll = UIScrollView(frame: window.bounds)
            scroll.contentSize = CGSize(width: 320, height: 1080)
            window.addSubview(scroll)
            window.layoutIfNeeded()
            let driver = ScrollTouchDriver(window: window)
            for (start, delta, rest) in [(-40.0, 80.0, 0.0), (580.0, -80.0, 540.0)] {
                scroll.contentOffset = CGPoint(x: 0, y: start)
                let to = CGPoint(x: 120, y: 200 + delta)
                let id = driver.drag(from: CGPoint(x: 120, y: 200), to: to, pause: 0.2, lift: false)
                #expect(scroll.isDragging)
                #expect(abs(scroll.contentOffset.y - CGFloat(rest)) > 40)
                driver.send(id, .ended, to)
                driver.runFrames(scroll)
                #expect(abs(scroll.contentOffset.y - CGFloat(rest)) < 0.01)
            }
        }

        @Test func finiteImageAnimationRestoresTheStillImageAndItsResizableContents() async throws {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            func frame(_ width: CGFloat) -> UIImage {
                UIGraphicsImageRenderer(size: CGSize(width: width, height: 8), format: format).image { context in
                    UIColor.red.setFill()
                    context.fill(CGRect(x: 0, y: 0, width: width, height: 8))
                }
            }
            let still = frame(16).resizableImage(withCapInsets: UIEdgeInsets(top: 1, left: 2, bottom: 1, right: 2))
            let view = UIImageView(frame: CGRect(x: 0, y: 0, width: 72, height: 35))
            view.image = still
            let frames = [frame(18), frame(27)]
            view.animationImages = frames
            view.animationRepeatCount = 2
            view.startAnimating()
            defer { view.stopAnimating() }
            #expect(view.isAnimating && view.intrinsicContentSize == frames[0].size)
            let deadline = ContinuousClock.now + .seconds(5)
            while view.isAnimating && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            #expect(!view.isAnimating && view.intrinsicContentSize == still.size)
            #expect((view.layer.contents as? CGImage)?.width == 72)

            let window = UIWindow(frame: view.frame)
            window.isHidden = false
            defer { view.removeFromSuperview(); window.isHidden = true }
            view.image = UIImage.animatedImage(with: frames, duration: 0.2)
            window.addSubview(view)
            let end = ContinuousClock.now + .seconds(5)
            while view.intrinsicContentSize == frames[0].size && ContinuousClock.now < end {
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(view.intrinsicContentSize == frames[1].size)
        }

        private final class Draft: UIDocument, @unchecked Sendable {
            var canEncode = false
            var failures = [Int]()
            override func contents(forType typeName: String) throws -> Any {
                guard canEncode else { throw CocoaError(.fileWriteUnknown) }
                return Data([4, 2])
            }
            override func finishedHandlingError(_ error: any Error, recovered: Bool) {
                failures.append((error as NSError).code)
            }
        }

        @Test func documentSaveReportsEncodingAndIOFailuresBeforeRetry() async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let draft = Draft(fileURL: url)
            defer { try? FileManager.default.removeItem(at: url) }
            func write(to target: URL) async -> Bool {
                await withCheckedContinuation { result in
                    draft.save(to: target, for: .forCreating) { result.resume(returning: $0) }
                }
            }
            #expect(await write(to: url) == false)
            #expect(draft.failures == [CocoaError.fileWriteUnknown.rawValue])
            draft.canEncode = true
            try Data().write(to: url)
            #expect(await write(to: url.appendingPathComponent("child")) == false)
            #expect(draft.failures.count == 2)
            try FileManager.default.removeItem(at: url)
            #expect(await write(to: url))
            #expect(try Data(contentsOf: url) == Data([4, 2]))
        }
    }
}

extension SharedStateTests.ViewLifetimeTests {
    @MainActor private final class NavigationLog: NSObject, SFSafariViewControllerDelegate {
        var redirects: [URL] = []
        var finished: [Bool] = []
        func safariViewController(_ controller: SFSafariViewController, initialLoadDidRedirectTo url: URL) {
            redirects.append(url)
        }
        func safariViewController(_ controller: SFSafariViewController, didCompleteInitialLoad success: Bool) {
            finished.append(success)
        }
    }

    @Test func redirectedBrowserLoadFailsAfterCommitAndCompletesOnlyOnce() async throws {
        useTestFonts()
        let browser = FakeBrowser()
        browser.opens = false
        let webViews = FakeScriptingWebViews()
        BrowserServiceOverride.browser = browser
        DocumentServicesOverride.webViews = webViews
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 540))
        window.rootViewController = root
        window.isHidden = false
        defer {
            root.dismiss(animated: false)
            window.isHidden = true
            window.rootViewController = nil
            BrowserServiceOverride.browser = nil
            DocumentServicesOverride.webViews = nil
        }
        let first = try #require(URL(string: "https://example.invalid/start"))
        let next = try #require(URL(string: "https://example.invalid/next"))
        let log = NavigationLog()
        let page = SFSafariViewController(url: first)
        page.delegate = log
        root.present(page, animated: false)
        let limit = ContinuousClock.now + .seconds(5)
        while webViews.made.first?.loaded.isEmpty != false && ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }
        let handle = try #require(webViews.made.first)
        #expect(handle.loaded == [first.absoluteString])
        handle.didStartLoad?(first.absoluteString)
        handle.loaded.append(next.absoluteString)
        handle.didStartLoad?(next.absoluteString)
        #expect(log.redirects == [next])
        handle.didCommitLoad?(next.absoluteString)
        handle.didFailLoad?(next.absoluteString, -2, "offline")
        #expect(log.finished == [false])
        handle.didStartLoad?(next.absoluteString)
        handle.didFinishLoad?(next.absoluteString)
        #expect(log.finished == [false] && log.redirects == [next])
    }
}

extension SharedStateTests.ViewLifetimeTests {
    @Test func copiedPaletteRegistrationUnregistersTheSameObserver() throws {
        let view = UIView()
        #expect(_UITraitDeviceColors.name == "deviceColors")
        #expect(_UITraitDeviceColors.identifier == "AndroidKit.DeviceColors")
        view.updateTraitsIfNeeded()
        let initial = view.traitCollection[_UITraitDeviceColors.self]
        var changes = [Int]()
        let registration = view.registerForTraitChanges([_UITraitDeviceColors.self]) { (_: UIView, previous: UITraitCollection) in
            changes.append(previous[_UITraitDeviceColors.self])
        }
        let copy = try #require(registration.copy(with: nil) as? _TraitChangeRegistration)
        view.traitOverrides[_UITraitDeviceColors.self] = initial + 1
        view.updateTraitsIfNeeded()
        #expect(changes == [initial])
        view.unregisterForTraitChanges(copy)
        view.traitOverrides[_UITraitDeviceColors.self] = initial + 2
        view.updateTraitsIfNeeded()
        #expect(changes == [initial])
    }
}
