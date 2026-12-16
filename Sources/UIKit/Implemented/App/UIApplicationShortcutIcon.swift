import Foundation
import UIKitFoundationShims
import FoundationNetworking
import CoreGraphics
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// A quick action's icon. Android's launcher draws the app's own icon for dynamic shortcuts made here (see
/// `UIApplication.shortcutItems`), so the icon is kept for the app to read back but isn't shown.
open class UIApplicationShortcutIcon: NSObject {
    var _type: UIApplicationShortcutIcon.IconType?
    var _systemImageName: String?
    var _templateImageName: String?

    public convenience init(type: UIApplicationShortcutIcon.IconType) {
        self.init()
        _type = type
    }

    public convenience init(systemImageName: String) {
        self.init()
        _systemImageName = systemImageName
    }

    public convenience init(templateImageName: String) {
        self.init()
        _templateImageName = templateImageName
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UIApplicationShortcutIcon else { return false }
        return other._type == _type && other._systemImageName == _systemImageName && other._templateImageName == _templateImageName
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(_type)
        hasher.combine(_systemImageName)
        hasher.combine(_templateImageName)
        return hasher.finalize()
    }

    // MARK: @generated stubs begin UIApplicationShortcutIcon
    // MARK: @generated stubs end
}
