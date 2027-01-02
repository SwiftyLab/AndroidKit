// Controls (the buttons and toggles of Control Center and the Lock Screen) and widget push updates. Android's
// counterparts (Quick Settings tiles, FCM-driven app widget updates) are declared in the app's manifest and Java, not
// through these: as with `WidgetCenter`, no controls are installed, reloads do nothing and there's no push token.
import Foundation

/// Tells the system the app's controls have new values. Android has no WidgetKit controls: reloads do nothing and
/// no controls are installed.
public class ControlCenter: @unchecked Sendable {
    public static let shared = ControlCenter()

    private init() {}

    /// The controls the user has added: none on Android.
    public func currentControls() async throws -> [ControlInfo] { [] }
    public func reloadControls(ofKind kind: String) {}
    public func reloadAllControls() {}
}

/// A control the user has added, as `ControlCenter.currentControls()` reports it.
public struct ControlInfo {
    public let kind: String
    public var pushInfo: ControlPushInfo?

    init(kind: String, pushInfo: ControlPushInfo? = nil) {
        self.kind = kind
        self.pushInfo = pushInfo
    }
}

extension ControlInfo: Identifiable, Hashable, Equatable {
    public typealias ID = String

    /// The control's kind.
    public var id: String { kind }

    public static func == (lhs: ControlInfo, rhs: ControlInfo) -> Bool {
        lhs.kind == rhs.kind && lhs.pushInfo?.token == rhs.pushInfo?.token
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(pushInfo?.token)
    }
}

/// The token a server sends control reloads to.
public struct ControlPushInfo {
    public let token: Data
}

/// Told when the push tokens of the app's controls change. Never called on Android.
public protocol ControlPushHandler {
    init()
    func pushTokensDidChange(controls: [ControlInfo])
}

/// Gives a control its current value, e.g. whether a toggle is on.
public protocol ControlValueProvider {
    associatedtype Value
    /// The value shown in the control gallery.
    var previewValue: Value { get }
    func currentValue() async throws -> Value
}

/// The token a server sends widget reloads to.
public struct WidgetPushInfo: Sendable {
    public let token: Data
}

/// Told when the widgets' push token changes. Never called on Android.
public protocol WidgetPushHandler {
    init()
    func pushTokenDidChange(_ pushInfo: WidgetPushInfo, widgets: [WidgetInfo])
}
