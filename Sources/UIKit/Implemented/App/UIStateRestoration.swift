import Foundation
import UIKitFoundationShims

/// State restoration, saved when the app goes to the background and handed back at the next launch, so an app
/// the system ended while it was away comes back where it was:
///
/// - Scenes: the scene delegate's `stateRestorationActivity(for:)` is kept as the session's
///   `stateRestorationActivity` (with its persistent identifier), and given to
///   `scene(_:restoreInteractionStateWith:)` after `scene(_:willConnectTo:options:)`.
/// - View controllers: when the app delegate's `application(_:shouldSaveSecureApplicationState:)` returns true,
///   each view controller with a `restorationIdentifier` (and every parent up to the window's root having one)
///   encodes its state; at the next launch, once the window is up and
///   `application(_:shouldRestoreSecureApplicationState:)` agrees, the view controllers at the same identifier
///   paths decode it, then hear `applicationFinishedRestoringState()`. Nothing is re-created: the app builds its
///   view controllers as usual.
///
/// The files live in the app's files directory. A user closing the app (back, or `finish()`) discards them,
/// as swiping an app away does on iOS.
@MainActor enum _StateRestoration {
    static var directory: URL { _SystemEnvironment.directory.appendingPathComponent("StateRestoration", isDirectory: true) }
    static var sceneFile: URL { directory.appendingPathComponent("scene.plist") }
    static var applicationFile: URL { directory.appendingPathComponent("application.plist") }
    private static let appKey = "#application"

    // MARK: Scenes

    /// Gives a connecting scene's session the identifier and activity saved last time.
    static func prepare(_ session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let plist = read(sceneFile) else { return }
        if let identifier = plist["persistentIdentifier"] as? String { session.persistentIdentifier = identifier }
        if let activity = (plist["activity"] as? [String: Any]).flatMap(NSUserActivity.init(_propertyList:)) {
            session.stateRestorationActivity = activity
        }
    }

    static func saveScenes(_ app: UIApplication) {
        guard let scene = app._scenes.first, let delegate = scene.delegate else { return }
        let activity = delegate.stateRestorationActivity(for: scene)
        scene.session.stateRestorationActivity = activity
        var plist: [String: Any] = ["persistentIdentifier": scene.session.persistentIdentifier]
        if let activity {
            if let encoded = activity._propertyList() {
                plist["activity"] = encoded
            } else {
                Platforms_log("state restoration: the activity's userInfo holds values that aren't property-list types; not saved")
            }
        }
        write(plist, to: sceneFile)
    }

    // MARK: View controllers

    static func save(_ app: UIApplication) {
        saveScenes(app)
        guard let delegate = app.delegate else { return }
        let ask = NSKeyedArchiver(requiringSecureCoding: false)
        let wantsSecure = _OptionalRequirement.probe { delegate.application(app, shouldSaveSecureApplicationState: ask) }
        let wants = wantsSecure ?? _OptionalRequirement.probe { delegate.application(app, shouldSaveApplicationState: ask) }
        guard wants == true else {
            try? FileManager.default.removeItem(at: applicationFile)
            return
        }
        var states: [String: Any] = [:]
        let appCoder = NSKeyedArchiver(requiringSecureCoding: false)
        delegate.application(app, willEncodeRestorableStateWith: appCoder)
        appCoder.finishEncoding()
        states[appKey] = appCoder.encodedData
        for window in app._windows {
            guard let root = window.rootViewController else { continue }
            visit(root, path: []) { vc, path in
                let coder = NSKeyedArchiver(requiringSecureCoding: false)
                vc.encodeRestorableState(with: coder)
                coder.finishEncoding()
                states[path.joined(separator: "/")] = coder.encodedData
            }
        }
        write(states, to: applicationFile)
    }

    /// After the app's windows are up: decodes each view controller's state, then tells them restoration is done.
    static func restoreApplication(_ app: UIApplication) {
        guard let states = read(applicationFile), let delegate = app.delegate else { return }
        let appData = states[appKey] as? Data ?? {
            let empty = NSKeyedArchiver(requiringSecureCoding: false)
            empty.finishEncoding()
            return empty.encodedData
        }()
        guard let appCoder = try? NSKeyedUnarchiver(forReadingFrom: appData) else { return }
        appCoder.requiresSecureCoding = false
        let wantsSecure = _OptionalRequirement.probe { delegate.application(app, shouldRestoreSecureApplicationState: appCoder) }
        let wants = wantsSecure ?? _OptionalRequirement.probe { delegate.application(app, shouldRestoreApplicationState: appCoder) }
        guard wants == true else { return }
        var restored: [UIViewController] = []
        for window in app._windows {
            guard let root = window.rootViewController else { continue }
            visit(root, path: []) { vc, path in
                guard let data = states[path.joined(separator: "/")] as? Data,
                      let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return }
                coder.requiresSecureCoding = false
                vc.decodeRestorableState(with: coder)
                restored.append(vc)
            }
        }
        delegate.application(app, didDecodeRestorableStateWith: appCoder)
        for vc in restored { vc.applicationFinishedRestoringState() }
    }

    /// Calls `body` with each view controller whose whole parent chain has restoration identifiers.
    private static func visit(_ vc: UIViewController, path: [String], _ body: (UIViewController, [String]) -> Void) {
        guard let identifier = vc.restorationIdentifier else { return }
        let path = path + [identifier]
        body(vc, path)
        for child in vc.children { visit(child, path: path, body) }
        if let presented = vc.presentedViewController, presented.presentingViewController === vc {
            visit(presented, path: path, body)
        }
    }

    /// The user closed the app: start fresh next time.
    static func discard() {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Files

    private static func read(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any]
    }

    private static func write(_ plist: [String: Any], to url: URL) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
            try data.write(to: url, options: .atomic)
        } catch {
            Platforms_log("state restoration: couldn't save \(url.lastPathComponent): \(error)")
        }
    }
}

@MainActor private func Platforms_log(_ message: String) {
    _AppHost.current?.platform.log(.warning, "UIKit: " + message)
}
