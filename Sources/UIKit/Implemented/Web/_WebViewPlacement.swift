import Foundation
import UIKitFoundationShims
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitPlatform

/// Keeps an Android web view (a panel window over UIKit's surface) at a view's frame, shown while the view can
/// be seen. UIWebView uses it, and so does WebKit's WKWebView, through this SPI.
@_spi(AndroidKit) @preconcurrency @MainActor public final class _WebViewPlacement {
    private weak var view: UIView?
    private var timer: DispatchSourceTimer?
    private var lastFrame: (Int, Int, Int, Int)?
    private var lastVisible: Bool?

    /// The web view to place. Setting it places the new one at the next `sync()`.
    public var handle: (any WebViewHandle)? {
        didSet {
            lastFrame = nil
            lastVisible = nil
        }
    }

    public init(view: UIView) { self.view = view }

    deinit { timer?.cancel() }

    /// The platform's web views (or a test's), nil without AndroidKit's WebViewBridge.
    public static var service: (any WebViewService)? { _DocumentPlatform.webViews }

    /// What the system's Back does in the app, for Back pressed while a web view has the key focus. False when
    /// the app has nothing to go back to.
    public static func goBackInApp() -> Bool { _AppHost.current?.platformBack() ?? false }

    /// Android's `WebViewClient.ERROR_*` codes, and WebViewBridge's certificate errors (-100 minus `SslError`'s
    /// primary error), as URL loading errors.
    public static func urlError(androidCode: Int, message: String, url: String?) -> NSError {
        let code: Int
        switch androidCode {
        case -100: code = NSURLErrorServerCertificateNotYetValid
        case -101, -104: code = NSURLErrorServerCertificateHasBadDate
        case -102, -103, -105: code = NSURLErrorServerCertificateUntrusted
        case -2: code = NSURLErrorCannotFindHost
        case -6: code = NSURLErrorCannotConnectToHost
        case -8: code = NSURLErrorTimedOut
        case -11: code = NSURLErrorSecureConnectionFailed
        case -12: code = NSURLErrorBadURL
        case -10: code = NSURLErrorUnsupportedURL
        case -14: code = NSURLErrorFileDoesNotExist
        case -4, -5: code = NSURLErrorUserAuthenticationRequired
        case -15: code = NSURLErrorResourceUnavailable
        case -7: code = NSURLErrorCannotLoadFromNetwork
        default: code = NSURLErrorUnknown
        }
        var info: [String: Any] = [NSLocalizedDescriptionKey: message]
        if let url { info[NSURLErrorFailingURLStringErrorKey] = url }
        return NSError(domain: NSURLErrorDomain, code: code, userInfo: info)
    }

    /// The error a load gets when there's no web view on this platform.
    public static func unavailableError(url: String?) -> NSError {
        var info: [String: Any] = [NSLocalizedDescriptionKey: "Web views need AndroidKit's WebViewBridge (hasCode=\"true\")"]
        if let url { info[NSURLErrorFailingURLStringErrorKey] = url }
        return NSError(domain: NSURLErrorDomain, code: NSURLErrorUnsupportedURL, userInfo: info)
    }

    /// Call from the view's `didMoveToWindow()`.
    public func viewDidMoveToWindow() {
        guard let view else { return }
        if view.window != nil {
            if handle != nil { startTracking() }
        } else {
            timer?.cancel()
            timer = nil
            sync()
        }
    }

    private func startTracking() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(50))
        timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.sync() } }
        timer.resume()
        self.timer = timer
    }

    /// Whether the view can be seen: in a window, not hidden or transparent up the tree, and not under a
    /// presented view controller.
    public var isShown: Bool {
        guard let view, let window = view.window, !view.isHidden, view.alpha > 0.01 else { return false }
        var v: UIView? = view.superview
        while let ancestor = v {
            if ancestor.isHidden || ancestor.alpha <= 0.01 { return false }
            v = ancestor.superview
        }
        var top = window.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        if let top, top !== window.rootViewController, let topView = top.viewIfLoaded, !view.isDescendant(of: topView) { return false }
        return true
    }

    /// Moves the Android web view to the view's frame in the window's pixels, and shows or hides it.
    public func sync() {
        guard let handle, let view else { return }
        let shown = isShown
        if shown {
            let scale = view.window?.screen.scale ?? UIScreen.main.scale
            let r = view.convert(view.bounds, to: nil)
            let frame = (Int((r.minX * scale).rounded()), Int((r.minY * scale).rounded()),
                         Int((r.width * scale).rounded()), Int((r.height * scale).rounded()))
            if lastFrame.map({ $0 != frame }) ?? true {
                lastFrame = frame
                handle.setFrame(x: frame.0, y: frame.1, width: frame.2, height: frame.3)
            }
        }
        if lastVisible != shown {
            lastVisible = shown
            handle.setVisible(shown)
        }
        if view.window != nil { startTracking() }
    }

    /// Stops following the view, and destroys the web view, on the main thread. For the view's `deinit`.
    public nonisolated static func tearDown(_ handle: (any WebViewHandle)?) {
        guard let handle else { return }
        nonisolated(unsafe) let h = handle
        DispatchQueue.main.async { h.destroy() }
    }
}
