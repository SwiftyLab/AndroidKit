import Foundation
import FoundationNetworking
import GLKit
import SwiftUI
import UIKit
import UIKitThemes
import UIKitPlatform
import WebKit
#if EMULATOR_COVERAGE
import NDKPlatform

/// The recovery activity reattaches with only the NDK keyboard layout.
private final class RecoveryPad: UIControl {
    override var canBecomeFirstResponder: Bool { true }
    private var typed = ""

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let key = presses.first?.key else { return }
        switch key.keyCode {
        case .keyboardZ:
            if key.characters == "z", key.charactersIgnoringModifiers == "z" { typed += key.characters }
        case .keyboardF1:
            guard let host = Platforms.current as? NDKPlatform, host.services == nil,
                  typed == "zz", key.characters.isEmpty, key.charactersIgnoringModifiers.isEmpty else {
                report("FAIL Native keyboard input (received \(typed.count) letters)")
                return
            }
            report("PASS Native keyboard input")
            report("screen keyboard")
        default:
            super.pressesEnded(presses, with: event)
        }
    }
}
#endif

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var memoryWarnings = 0
    private let graphics = GLKViewController()
    private let manualGraphics = GLKViewController()

    func applicationDidReceiveMemoryWarning(_ application: UIApplication) {
        memoryWarnings += 1
    }

    /// Only the restore journey keeps state between launches, so the suite always starts fresh.
    static var savesState = false

    func application(_ application: UIApplication, shouldSaveSecureApplicationState coder: NSCoder) -> Bool { Self.savesState }

    func application(_ application: UIApplication, shouldRestoreSecureApplicationState coder: NSCoder) -> Bool { Self.savesState }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Observe Android's real application notifications while the controllers are offscreen.
        graphics.isPaused = true
        manualGraphics.resumeOnDidBecomeActive = false
        manualGraphics.pauseOnWillResignActive = false
        manualGraphics.isPaused = true
        let window = UIWindow(frame: UIScreen.main.bounds)
        self.window = window
        // fixture://environment and fixture://restore run one journey of their own instead of the suite.
        let fixture = (options?[.url] as? URL).flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
            .flatMap { $0.scheme == "fixture" ? $0 : nil }
        let query = Dictionary((fixture?.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { $1 }
        let controller: UIViewController
        if fixture?.host == "restore" {
            Self.savesState = true
            controller = RestoreJourneyController(step: query["step"] ?? "pick")
        } else {
            controller = UIViewController()
        }
        window.rootViewController = controller
        window.makeKeyAndVisible()
        report("start")
        Task { @MainActor in
            do {
                // NativeActivity can deliver its first display after didFinishLaunching.
                for _ in 0..<100 {
                    if window.bounds.size == CGSize(width: 360, height: 640) && UIScreen.main.scale == 2 { break }
                    try await Task.sleep(nanoseconds: 50_000_000)
                }
                report("window \(window.bounds) @\(UIScreen.main.scale)x, key \(window.isKeyWindow)")
                if fixture?.host == "environment" {
                    try runEnvironmentChecks(query["variant"] ?? "", in: window)
                    return
                }
                if fixture?.host == "restore" { return }
                try testWindow(window)
                try check("GLKit foreground", !graphics.isPaused && manualGraphics.isPaused)
                manualGraphics.isPaused = false
                #if EMULATOR_COVERAGE
                if (options?[.url] as? URL)?.absoluteString == "fixture://renderer" {
                    // Ask from a worker first, before any main-thread connectivity lookup.
                    let workerID = await Task.detached {
                        NetworkServices.connectivity.map { ObjectIdentifier($0) }
                    }.value
                    try check("Background connectivity service", workerID != nil &&
                              workerID == NetworkServices.connectivity.map { ObjectIdentifier($0) })
                    try testRestoredKeys()
                    try testDirectoryProviders()
                    let before = memoryWarnings
                    try await testCancelledEditors()
                    try testIsolatedClipboard()
                    try await testSilentAudioInput()
                    try check("Activity memory warning", memoryWarnings > before)
                    let pad = RecoveryPad(frame: controller.view.bounds)
                    let services = NDKPlatform.servicesFactory
                    pad.backgroundColor = UIColor(red: 0, green: 0, blue: 1, alpha: 1)
                    let panel = try recoverySurface(in: pad.bounds)
                    pad.addSubview(panel)
                    pad.addAction(UIAction { [weak panel, weak pad] _ in
                        if let panel, panel.frame.minX > 0 {
                            panel.frame = panel.superview?.bounds ?? panel.frame
                            panel.setNeedsDisplay()
                            report("screen expanded")
                            return
                        }
                        if let panel, panel.superview != nil {
                            panel.removeFromSuperview()
                            // The activity keeps its existing services until Android recreates it.
                            NDKPlatform.servicesFactory = nil
                            report("screen recovered")
                            return
                        }
                        guard let pad else { return }
                        NDKPlatform.servicesFactory = services
                        guard pad.becomeFirstResponder() else { report("FAIL Keyboard focus"); return }
                        pad.backgroundColor = UIColor(red: 0, green: 1, blue: 0, alpha: 1)
                        let scroll = UIScrollView(frame: pad.bounds)
                        scroll.contentInsetAdjustmentBehavior = .never
                        scroll.showsVerticalScrollIndicator = false
                        scroll.contentSize = CGSize(width: pad.bounds.width, height: pad.bounds.height + 192)
                        let stripe = UIView(frame: CGRect(x: 0, y: 420, width: pad.bounds.width, height: 160))
                        stripe.backgroundColor = UIColor(red: 0, green: 0, blue: 1, alpha: 1)
                        scroll.addSubview(stripe)
                        pad.addSubview(scroll)
                        Self.readyToExit = true
                        report("screen resumed")
                    }, for: .touchUpInside)
                    controller.view.addSubview(pad)
                    try testSurfaceTransfer(panel)
                    report("screen recovery")
                    return
                }
                #endif
                try testDocumentDirectoryRecovery()
                try await testCore()
                try await testServices()
                #if os(Android)
                try await testActivityStorage()
                try testUnavailableIntents()
                try await testActivityFallbacks()
                try await testUnavailableServices()
                try await testUndeclaredPermissions()
                try await testActivityBridges(in: controller.view)
                #endif
                try await testWebView(in: controller.view)
                try await testUIKitFlows(in: window)
                try testUIKitControllers(in: window)
                try testFrameworkControllers()
                #if os(Android)
                try await showTextureFrames(in: window)
                #endif
                await showBackdrop(in: window)
                window.rootViewController = UIHostingController(rootView: Welcome { [weak window = window] in
                    // Wait until SwiftUI has processed the state change before replacing its host.
                    DispatchQueue.main.async {
                        report("PASS SwiftUI")
                        guard let window else { return }
                        showUIKitControls(in: window) { [weak window] in
                            guard let window else { return }
                            showSwiftUIControls(in: window) { [weak window] in
                                if let window { StudioTabs().start(in: window) }
                            }
                        }
                    }
                })
                try check("Controllers.UIHostingController", window.rootViewController is UIHostingController<Welcome>
                          && window.rootViewController?.view.window === window)
            } catch {
                report("FAIL \(error)")
            }
        }
        return true
    }

    #if EMULATOR_COVERAGE
    static var readyToExit = false

    func applicationDidEnterBackground(_ application: UIApplication) {
        if !Self.readyToExit, let host = Platforms.current as? NDKPlatform,
           host.systemApps?.permissionState(["test.permission.DISCARD_ACTIVITY"]) == .granted {
            // Leave an inset refresh outstanding while Android discards the activity.
            host.setSoftKeyboardVisible(false)
            Task { @MainActor in
                for _ in 0..<200 {
                    if host.activity == nil { break }
                    try await Task.sleep(nanoseconds: 50_000_000)
                }
                guard host.activity == nil, host.services == nil, host.display == nil else {
                    report("FAIL Detached activity retained its window or services")
                    return
                }
                host.requestFrame()
                report("PASS Detached activity")
                report("screen detached")
            }
        }
        if Self.readyToExit {
            if graphics.isPaused && !manualGraphics.isPaused && graphics.framesDisplayed == 0 {
                report("PASS GLKit background")
            } else {
                report("FAIL GLKit background")
            }
            Platforms.current?.finish()
        }
    }

    func applicationWillTerminate(_ application: UIApplication) {
        guard Self.readyToExit else { return }
        do {
            try saveAppCoverage()
        } catch { report("FAIL \(error)") }
    }
    #endif

    // Use a high-contrast edge so the host can compare the rendered transition on either side
    // of the blur without requiring a GPU-specific reference image.
    private func showBackdrop(in window: UIWindow) async {
        let scene = UIViewController()
        window.rootViewController = scene
        let bounds = window.bounds
        scene.view.backgroundColor = .black
        let light = UIView(frame: CGRect(x: bounds.midX, y: 0, width: bounds.midX, height: bounds.height))
        light.backgroundColor = .white
        scene.view.addSubview(light)
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .light))
        blur.frame = bounds.insetBy(dx: 24, dy: 160)
        scene.view.addSubview(blur)
        let advance = UIControl(frame: bounds)
        scene.view.addSubview(advance)
        await withCheckedContinuation { done in
            advance.addAction(UIAction { [weak advance] _ in
                advance?.isEnabled = false
                done.resume()
            }, for: .touchUpInside)
            report("screen backdrop")
        }
    }

    private func testWindow(_ window: UIWindow) throws {
        try check("UIKit", window.isKeyWindow && window.bounds.size == CGSize(width: 360, height: 640)
                  && UIScreen.main.scale == 2)
        // Resolve a linked preset through the Android shared library's exported lookup.
        guard let preset = UITheme.named("oNeUi"), UITheme.named("Absent preset") == nil else {
            throw CheckFailure(module: "Linked theme lookup")
        }
        UITheme.current = preset.withoutDeviceColors()
        try check("UIKitThemes", window.traitCollection.theme.name == "One UI")

        let card = UIView(frame: CGRect(x: 20, y: 40, width: 96, height: 80))
        window.addSubview(card)
        defer { card.removeFromSuperview() }
        try check("QuartzCore", card.layer.convert(CGPoint(x: 8, y: 4), to: window.layer) == CGPoint(x: 28, y: 44))
        let path = UIBezierPath(ovalIn: card.bounds)
        try check("CoreGraphics", path.contains(CGPoint(x: 48, y: 40)) && !path.contains(.zero))
        final class Place: NSObject { let name = "West pier" }
        try check("UIKitFoundationShims", Place().value(forKey: "name") as? String == "West pier")
    }

    private func testWebView(in parent: UIView) async throws {
        let delegate = Navigation()
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(delegate, forURLScheme: "draft")
        configuration.userContentController.add(delegate, name: "editor")
        let web = WKWebView(frame: parent.bounds, configuration: configuration)
        parent.addSubview(web)
        defer { web.removeFromSuperview() }
        web.navigationDelegate = delegate
        web.uiDelegate = delegate
        defer { withExtendedLifetime(delegate) {} }
        let loaded = await withCheckedContinuation { continuation in
            delegate.finished = continuation
            _ = web.loadHTMLString("""
                <script src="draft://local/quantity.js"></script>
                <img src="draft://local/missing.png" alt="missing">
                <p id="count">7</p>
                """, baseURL: nil)
        }
        guard loaded else { throw CheckFailure(module: "WebKit") }
        let result = try await web.evaluateJavaScript("String(document.getElementById('count').textContent * 6)")
        try check("WebKit", result as? String == "42")
        let quantity = try await web.evaluateJavaScript("window.quantity")
        try check("WebKit scheme responses", quantity as? Int == 6 && delegate.paths == ["/quantity.js", "/missing.png"])
        let answer = try await web.evaluateJavaScript("""
            (function() {
                const name = prompt('Name', 'Draft');
                if (!confirm('Save ' + name + '?')) return 'cancelled';
                window.webkit.messageHandlers.editor.postMessage(name);
                return name;
            })()
            """)
        try check("WebKit dialog callbacks", answer as? String == "Draft 2")
        // The JavaScript interface posts to the main thread from WebView's worker.
        let posted = await delegate.message.first(where: { _ in true })
        try check("WebKit script message", posted == "Draft 2")
        let history = web.backForwardList
        try check("WebKit current page", history.currentItem != nil && history.currentItem === history.item(at: 0)
                  && history.forwardList.isEmpty)
    }
}

private final class Navigation: NSObject, WKNavigationDelegate, WKUIDelegate, WKURLSchemeHandler, WKScriptMessageHandler {
    var paths: Set<String> = []
    private let messages = AsyncStream<String>.makeStream()
    var message: AsyncStream<String> { messages.stream }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url else { task.didFailWithError(URLError(.badURL)); return }
        paths.insert(url.path)
        guard url.path == "/quantity.js" else { task.didFailWithError(URLError(.fileDoesNotExist)); return }
        let body = Data("window.quantity = 6;".utf8)
        task.didReceive(URLResponse(url: url, mimeType: "application/javascript", expectedContentLength: body.count,
                                    textEncodingName: "utf-8"))
        task.didReceive(body)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        prompt == "Name" ? defaultText.map { $0 + " 2" } : nil
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        message == "Save Draft 2?"
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        messages.continuation.yield(message.body as? String ?? "")
        messages.continuation.finish()
    }

    var finished: CheckedContinuation<Bool, Never>?

    private func finish(_ success: Bool) {
        finished?.resume(returning: success)
        finished = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(true) }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(false)
    }
}

private struct Welcome: View {
    @State private var opened = false
    let enter: () -> Void

    var body: some View {
        Button { opened = true } label: {
            Text("Explore workshops").frame(width: 280, height: 96)
        }
        .onAppear { report("screen welcome") }
        .onChange(of: opened) { _, new in if new { enter() } }
    }
}
