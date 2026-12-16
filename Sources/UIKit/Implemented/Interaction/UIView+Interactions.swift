import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

extension UIView {
    /// Attaches an interaction: it's told `willMove(to:)` and `didMove(to:)`, as on iOS, and installs what it
    /// needs (a context menu interaction its long press, for example). An interaction belongs to one view.
    public func addInteraction(_ interaction: any UIInteraction) {
        guard !_interactions.contains(where: { $0 === interaction }) else { return }
        if let old = interaction.view, old !== self { old.removeInteraction(interaction) }
        interaction.willMove(to: self)
        _interactions.append(interaction)
        interaction.didMove(to: self)
    }

    public func removeInteraction(_ interaction: any UIInteraction) {
        guard let i = _interactions.firstIndex(where: { $0 === interaction }) else { return }
        interaction.willMove(to: nil)
        _interactions.remove(at: i)
        interaction.didMove(to: nil)
    }

    public var interactions: [any UIInteraction] {
        get { _interactions }
        set {
            for i in _interactions where !newValue.contains(where: { $0 === i }) { removeInteraction(i) }
            for i in newValue { addInteraction(i) }
        }
    }
}
