import Testing
import Foundation
import UIKitPlatform
@testable import UIKit
@testable import SafariServices
@testable import WebKit

// SafariServices' SFSafariViewController: the browser's in-app tab through a fake browser service, and the in-app
// page when no browser takes it.

@MainActor final class FakeBrowser: BrowserService {
    var requests: [BrowserTabRequest] = []
    var opens = true
    func openTab(_ request: BrowserTabRequest) -> Bool {
        requests.append(request)
        return opens
    }
}

final class BrowserLog: NSObject, SFSafariViewControllerDelegate {
    var finished = 0
    var loads: [Bool] = []
    func safariViewControllerDidFinish(_ controller: SFSafariViewController) { finished += 1 }
    func safariViewController(_ controller: SFSafariViewController, didCompleteInitialLoad didLoadSuccessfully: Bool) {
        loads.append(didLoadSuccessfully)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct SafariServicesTests {
    init() { useTestFonts() }

    private static var kept: [UIWindow] = []

    private func window(_ root: UIViewController) -> UIWindow {
        let w = UIWindow(frame: UIScreen.main.bounds)
        Self.kept.append(w)
        w.rootViewController = root
        w.isHidden = false
        w.layoutIfNeeded()
        return w
    }

    private func wait(_ seconds: Double = 0.1) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    @Test func opensTheBrowsersTabAndFinishesWhenTheUserComesBack() async throws {
        let browser = FakeBrowser()
        BrowserServiceOverride.browser = browser
        defer { BrowserServiceOverride.browser = nil }
        let root = UIViewController()
        _ = window(root)
        let log = BrowserLog()
        let safari = SFSafariViewController(url: URL(string: "https://example.com/menu")!)
        safari.delegate = log
        safari.preferredBarTintColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
        safari.preferredControlTintColor = .white
        #expect(safari.modalPresentationStyle == .overFullScreen)
        root.present(safari, animated: false)
        try await wait()
        let request = try #require(browser.requests.first)
        #expect(request.url == "https://example.com/menu")
        #expect(request.toolbarColor == 0xFFFF_0000)
        #expect(request.showsTitle && request.hidesToolbarOnScroll)
        #expect(root.presentedViewController is SFSafariViewController)

        // Coming back without having left (a focus change) doesn't close it.
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await wait()
        #expect(root.presentedViewController === safari)
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await wait()
        #expect(root.presentedViewController == nil)
        #expect(log.finished == 1)
        #expect(browser.requests.count == 1)
    }

    @Test func showsThePageInTheAppWhenNoBrowserTakesIt() async throws {
        let browser = FakeBrowser()
        browser.opens = false
        BrowserServiceOverride.browser = browser
        let webViews = FakeScriptingWebViews()
        DocumentServicesOverride.webViews = webViews
        defer {
            BrowserServiceOverride.browser = nil
            DocumentServicesOverride.webViews = nil
        }
        let root = UIViewController()
        _ = window(root)
        let log = BrowserLog()
        let configuration = SFSafariViewController.Configuration()
        configuration.barCollapsingEnabled = false
        let safari = SFSafariViewController(url: URL(string: "https://example.com/terms")!, configuration: configuration)
        safari.delegate = log
        safari.dismissButtonStyle = .close
        safari.preferredControlTintColor = .systemRed
        root.present(safari, animated: false)
        try await wait()
        #expect(browser.requests.first?.hidesToolbarOnScroll == false)
        let handle = try #require(webViews.made.first)
        #expect(handle.loaded == ["https://example.com/terms"])
        let web = try #require(safari.view.subviews.first { $0 is WKWebView })
        #expect(web.frame.minY > 0 && web.frame.maxY == safari.view.bounds.maxY)
        let button = try #require(Self.buttons(in: safari.view).first)
        #expect(button.title(for: .normal) == "Close")
        #expect(SFSafariViewController._argb(button.tintColor, safari.traitCollection)
            == SFSafariViewController._argb(.systemRed, safari.traitCollection))

        handle.didStartLoad?("https://example.com/terms")
        handle.didFinishLoad?("https://example.com/terms")
        handle.didStartLoad?("https://example.com/next")
        handle.didFinishLoad?("https://example.com/next")
        #expect(log.loads == [true])
        // Links the web view can't open go to the system.
        #expect(handle.shouldStartLoad?("tel:5550100", .linkClicked) == false)
        #expect(handle.shouldStartLoad?("https://example.com/more", .linkClicked) == true)

        button.sendActions(for: .touchUpInside)
        // Dismissed with the usual animation.
        try await wait(0.8)
        #expect(root.presentedViewController == nil)
        #expect(log.finished == 1)
    }

    @Test func withoutABrowserServiceItPresentsFullScreenAndReportsAFailedLoad() async throws {
        let root = UIViewController()
        _ = window(root)
        let log = BrowserLog()
        let safari = SFSafariViewController(url: URL(string: "http://example.com/")!)
        safari.delegate = log
        #expect(safari.modalPresentationStyle == .fullScreen)
        root.present(safari, animated: false)
        try await wait(0.2)
        #expect(log.loads == [false])
        safari.dismiss(animated: false)
        try await wait()
    }

    @Test func configurationIsCopied() {
        let configuration = SFSafariViewController.Configuration()
        configuration.entersReaderIfAvailable = true
        let safari = SFSafariViewController(url: URL(string: "https://example.com/")!, configuration: configuration)
        configuration.entersReaderIfAvailable = false
        #expect(safari.configuration.entersReaderIfAvailable)
        #expect(safari.configuration !== safari.configuration)
        #expect(safari.dismissButtonStyle == .done)
        #expect(SFSafariViewController._argb(UIColor(white: 0, alpha: 0.5), safari.traitCollection) == 0x8000_0000)
    }

    @Test func errorsBridgeFromNSErrorAndMatchInCatch() {
        let error = NSError(domain: SFErrorDomain, code: 3, userInfo: ["k": "v"])
        let bridged = error as Error as? SFError
        #expect(bridged?.code == .loadingInterrupted)
        #expect(bridged?.userInfo["k"] as? String == "v")
        #expect(NSError(domain: "Other", code: 3) as Error as? SFError == nil)
        do {
            throw SFError(.missingEntitlement)
        } catch SFError.missingEntitlement {
        } catch {
            Issue.record("didn't match the code")
        }
        #expect(SFError.errorDomain == "SFErrorDomain")
        #expect(SSReadingListError(.urlSchemeNotAllowed).errorCode == 1)
        #expect((SSReadingListError(.urlSchemeNotAllowed) as NSError).domain == SSReadingListErrorDomain)
        #expect(SFExtensionMessageKey == "message")
    }

    @Test func prewarmingLooksUpTheHostsUntilInvalidated() {
        let token = SFSafariViewController.prewarmConnections(to: [
            URL(string: "https://localhost/a")!, URL(string: "http://127.0.0.1:8080")!, URL(string: "file:///tmp/x")!,
        ])
        #expect(token.hosts == ["localhost", "127.0.0.1"])
        #expect(token.isValid)
        token.invalidate()
        #expect(!token.isValid)
        // A lookup of a literal address answers without the network.
        SFSafariViewController.PrewarmingToken.resolve(host: "127.0.0.1", port: "443")
    }

    private static func buttons(in view: UIView) -> [UIButton] {
        view.subviews.flatMap { ($0 as? UIButton).map { [$0] } ?? buttons(in: $0) }
    }
}
}

extension SharedStateTests.SafariServicesTests {
    @Test func hostlessPageRestoresTheOriginalHostAfterNavigation() throws {
        let browser = FakeBrowser()
        browser.opens = false
        let webViews = FakeScriptingWebViews()
        let oldBrowser = BrowserServiceOverride.browser
        let oldWebViews = DocumentServicesOverride.webViews
        BrowserServiceOverride.browser = browser
        DocumentServicesOverride.webViews = webViews
        defer {
            BrowserServiceOverride.browser = oldBrowser
            DocumentServicesOverride.webViews = oldWebViews
        }
        let start = try #require(URL(string: "https://menu.example.invalid/index"))
        let safari = SFSafariViewController(url: start)
        safari.loadViewIfNeeded()
        safari.viewDidAppear(false)
        let handle = try #require(webViews.made.first)
        let title = try #require(safari.view.subviews.flatMap { $0.subviews }.compactMap { $0 as? UILabel }.first)
        handle.didStartLoad?(start.absoluteString)
        handle.didFinishLoad?(start.absoluteString)
        for (url, expectedHost) in [("https://help.example.invalid/help", "help.example.invalid"),
                                    ("about:blank", "menu.example.invalid")] {
            handle.loadURL(url, headers: [:])
            handle.didStartLoad?(url)
            handle.didFinishLoad?(url)
            #expect(title.text == expectedHost)
        }
    }
}
