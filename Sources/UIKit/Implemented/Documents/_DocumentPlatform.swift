import Foundation
import UIKitFoundationShims
import UIKitPlatform
import UniformTypeIdentifiers

// The platform's pickers, files, printing, notifications and web views (DocumentServices.swift in
// UIKitPlatform), and file helpers the document, media and printing classes share.

enum _DocumentPlatform {
    static var documents: (any DocumentServices)? {
        DocumentServicesOverride.documents ?? (Platforms.current as? any DocumentServicesProviding)?.documentServices
    }

    static var notifications: (any LocalNotificationService)? {
        DocumentServicesOverride.notifications ?? (Platforms.current as? any DocumentServicesProviding)?.localNotifications
    }

    static var webViews: (any WebViewService)? {
        DocumentServicesOverride.webViews ?? (Platforms.current as? any DocumentServicesProviding)?.webViews
    }

    static func log(_ message: String) {
        Platforms.current?.log(.warning, "UIKit: \(message)")
    }

    /// A new, empty folder under the temporary directory, for copies of picked files and files to print or share.
    static func scratchDirectory(_ name: String) -> URL {
        let base = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("UIKit-\(name)-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    /// The app's Documents folder, made if missing.
    static var documentsDirectory: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Documents")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// The MIME types for content types (`*/*` for none, or for types without one, such as `public.item`).
    static func mimeTypes(_ types: [UTType]) -> [String] {
        var result: [String] = []
        for type in types {
            let mime: String
            if let m = type.preferredMIMEType {
                mime = m
            } else if type.conforms(to: .image) {
                mime = "image/*"
            } else if type.conforms(to: .audio) {
                mime = "audio/*"
            } else if type.conforms(to: .movie) || type.conforms(to: .video) {
                mime = "video/*"
            } else if type.conforms(to: .text) {
                mime = "text/*"
            } else {
                return ["*/*"]
            }
            if !result.contains(mime) { result.append(mime) }
        }
        return result.isEmpty ? ["*/*"] : result
    }

    /// The MIME type of a file, from its extension.
    static func mimeType(forPath path: String) -> String {
        let ext = (path as NSString).pathExtension
        return UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
    }

    /// The view controller to present from: the top of the key window's presentations.
    @MainActor static var presenter: UIViewController? {
        var top = UIApplication._shared?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        return top
    }

    /// Calls `body` the next time the app becomes active after leaving it (the user coming back from another
    /// app's activity), once.
    @MainActor static func whenBackFromOtherApp(_ body: @escaping @MainActor () -> Void) {
        let center = NotificationCenter.default
        var left = false
        var tokens: [NSObjectProtocol] = []
        tokens.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { _ in left = true })
        tokens.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in
            guard left else { return }
            for t in tokens { center.removeObserver(t) }
            tokens = []
            MainActor.assumeIsolated { body() }
        })
    }
}
