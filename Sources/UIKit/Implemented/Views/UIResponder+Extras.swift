import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform

// UIResponder's less common members: stored values, shake events from the
// accelerometer (with shake to undo), and media keys as remote-control events.

/// What few responders store.
@MainActor final class _ResponderExtras {
    var activityItemsConfiguration: (any UIActivityItemsConfigurationReading)?
    var pasteConfiguration: UIPasteConfiguration?
}

extension UIResponder {
    var _responderStorage: _ResponderExtras {
        if let extras = _responderExtras { return extras }
        let extras = _ResponderExtras()
        _responderExtras = extras
        return extras
    }
}

// MARK: Motion and remote-control events

/// A shake or remote-control event (`UIEvent.EventType.motion` or `.remoteControl`).
final class _SubtypedEvent: UIEvent {
    let _type: UIEvent.EventType
    let _subtype: UIEvent.EventSubtype
    init(type: UIEvent.EventType, subtype: UIEvent.EventSubtype, timestamp: TimeInterval) {
        _type = type
        _subtype = subtype
        super.init()
        self.timestamp = timestamp
    }
    override var type: UIEvent.EventType { _type }
    override var subtype: UIEvent.EventSubtype { _subtype }
    override var allTouches: Set<UITouch>? { nil }
}

/// Where motion and remote-control events start: the first responder, else the key window.
@MainActor func _eventResponder() -> UIResponder? {
    if let first = UIResponder._firstResponder { return first }
    let app = UIApplication._shared
    return app?.keyWindow ?? app?._windows.first(where: { !$0.isHidden }) ?? app
}

/// Media keys, delivered as remote-control events once the app calls `beginReceivingRemoteControlEvents()`.
@MainActor enum _RemoteControl {
    static var isReceiving = false

    /// Android key codes (`KEYCODE_MEDIA_*`, `KEYCODE_HEADSETHOOK`).
    static func subtype(for code: Int32, isDown: Bool) -> UIEvent.EventSubtype? {
        switch (code, isDown) {
        case (126, true): return .remoteControlPlay
        case (127, true): return .remoteControlPause
        case (86, true): return .remoteControlStop
        case (85, true), (79, true): return .remoteControlTogglePlayPause
        case (87, true): return .remoteControlNextTrack
        case (88, true): return .remoteControlPreviousTrack
        case (89, true): return .remoteControlBeginSeekingBackward
        case (89, false): return .remoteControlEndSeekingBackward
        case (90, true): return .remoteControlBeginSeekingForward
        case (90, false): return .remoteControlEndSeekingForward
        default: return nil
        }
    }

    /// Whether the key was a media key that went to the responder chain.
    static func handle(_ key: PlatformKey) -> Bool {
        guard isReceiving, key.repeatCount == 0, let subtype = subtype(for: key.code, isDown: key.isDown) else { return false }
        let event = _SubtypedEvent(type: .remoteControl, subtype: subtype, timestamp: key.timestamp)
        _eventResponder()?.remoteControlReceived(with: event)
        return true
    }

    static func isMediaKey(_ code: Int32) -> Bool { subtype(for: code, isDown: true) != nil }
}
