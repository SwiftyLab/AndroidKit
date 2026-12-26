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

// MARK: - UICollectionLayoutListConfiguration

/// How a list section looks and behaves: its appearance (the table view styles plus the sidebar ones),
/// separators, headers and footers, swipe actions and background.
public struct UICollectionLayoutListConfiguration {
    private let _appearance: UICollectionLayoutListConfiguration.Appearance

    public init(appearance: UICollectionLayoutListConfiguration.Appearance) {
        _appearance = appearance
        separatorConfiguration = UIListSeparatorConfiguration(listAppearance: appearance)
        showsSeparators = appearance != .sidebar && appearance != .sidebarPlain
    }

    public var appearance: UICollectionLayoutListConfiguration.Appearance { _appearance }
    /// The list's background; nil means the appearance's (`systemBackground` or `systemGroupedBackground`).
    public var backgroundColor: UIColor?
    public var contentHuggingElements: UICollectionLayoutListConfiguration.ContentHuggingElements = []
    public var footerMode: UICollectionLayoutListConfiguration.FooterMode = .none
    public var headerMode: UICollectionLayoutListConfiguration.HeaderMode = .none
    /// Extra space above each section's header; nil is the system's (none).
    public var headerTopPadding: CGFloat?
    public var itemSeparatorHandler: UICollectionLayoutListConfiguration.ItemSeparatorHandler? { didSet { _hasOwnSeparators = true } }
    public var leadingSwipeActionsConfigurationProvider: UICollectionLayoutListConfiguration.SwipeActionsConfigurationProvider?
    public var separatorConfiguration: UIListSeparatorConfiguration { didSet { _hasOwnSeparators = true } }
    public var showsSeparators: Bool { didSet { _hasOwnSeparators = true } }
    /// Whether the app chose the separators. Then they show in every theme.
    var _hasOwnSeparators = false
    public var trailingSwipeActionsConfigurationProvider: UICollectionLayoutListConfiguration.SwipeActionsConfigurationProvider?
}

// MARK: - UIListSeparatorConfiguration

public struct UIListSeparatorConfiguration: Hashable, Equatable {
    /// Insets that mean "the system's": separators start at the cell's text.
    public static var automaticInsets: NSDirectionalEdgeInsets {
        NSDirectionalEdgeInsets(top: -.greatestFiniteMagnitude, leading: -.greatestFiniteMagnitude, bottom: -.greatestFiniteMagnitude, trailing: -.greatestFiniteMagnitude)
    }

    public var bottomSeparatorInsets = UIListSeparatorConfiguration.automaticInsets
    public var bottomSeparatorVisibility: UIListSeparatorConfiguration.Visibility = .automatic
    public var color: UIColor = .separator
    public var multipleSelectionColor: UIColor = .separator
    public var topSeparatorInsets = UIListSeparatorConfiguration.automaticInsets
    public var topSeparatorVisibility: UIListSeparatorConfiguration.Visibility = .automatic
    /// Kept, but separators draw without effects here.
    public var visualEffect: UIVisualEffect?

    public init(listAppearance: UICollectionLayoutListConfiguration.Appearance) {}

    public static func == (a: UIListSeparatorConfiguration, b: UIListSeparatorConfiguration) -> Bool {
        a.bottomSeparatorInsets == b.bottomSeparatorInsets && a.bottomSeparatorVisibility == b.bottomSeparatorVisibility && a.color == b.color
            && a.multipleSelectionColor == b.multipleSelectionColor && a.topSeparatorInsets == b.topSeparatorInsets
            && a.topSeparatorVisibility == b.topSeparatorVisibility && a.visualEffect == b.visualEffect
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(color)
        hasher.combine(bottomSeparatorVisibility)
        hasher.combine(topSeparatorVisibility)
        hasher.combine(bottomSeparatorInsets.leading)
        hasher.combine(topSeparatorInsets.leading)
    }

    public var description: String {
        "<UIListSeparatorConfiguration: top \(topSeparatorVisibility), bottom \(bottomSeparatorVisibility), color \(color)>"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["topSeparatorVisibility": topSeparatorVisibility, "bottomSeparatorVisibility": bottomSeparatorVisibility, "color": color])
    }
}

// MARK: - List sections

/// What a list section's cells, headers and footers need to know about their place in it.
struct _ListItemInfo {
    enum Role { case cell, header, footer }
    var role: Role
    var appearance: UICollectionLayoutListConfiguration.Appearance
    var isFirst: Bool
    var isLast: Bool
    /// The separator for this item, or nil without separators.
    var separator: UIListSeparatorConfiguration?
    let style: _ListSectionStyle
}

/// A list section's configuration, shared by the attributes of its items.
@MainActor final class _ListSectionStyle {
    let configuration: UICollectionLayoutListConfiguration
    let showsSeparators: Bool

    init(configuration: UICollectionLayoutListConfiguration, style: UITheme.Controls.List) {
        self.configuration = configuration
        showsSeparators = configuration.showsSeparators && (configuration._hasOwnSeparators || style.showsSeparators)
    }

    var appearance: UICollectionLayoutListConfiguration.Appearance { configuration.appearance }

    var backgroundColor: UIColor {
        if let c = configuration.backgroundColor { return c }
        switch configuration.appearance {
        case .plain, .sidebarPlain: return .systemBackground
        case .grouped, .insetGrouped, .sidebar: return .systemGroupedBackground
        }
    }

    func info(role: _ListItemInfo.Role, first: Bool, last: Bool, indexPath: IndexPath) -> _ListItemInfo {
        var separator: UIListSeparatorConfiguration?
        if showsSeparators, role == .cell {
            var s = configuration.separatorConfiguration
            if let handler = configuration.itemSeparatorHandler { s = handler(indexPath, s) }
            separator = s
        }
        return _ListItemInfo(role: role, appearance: configuration.appearance, isFirst: first, isLast: last, separator: separator, style: self)
    }
}

extension NSCollectionLayoutSection {
    /// A section of full-width, self-sizing rows styled as the list configuration says.
    @preconcurrency @MainActor public static func list(using configuration: UICollectionLayoutListConfiguration, layoutEnvironment: any NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection {
        _list(using: configuration, layoutEnvironment: layoutEnvironment)
    }

    @MainActor static func _list(using configuration: UICollectionLayoutListConfiguration, layoutEnvironment: any NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection {
        let style = _ListLook.of(layoutEnvironment.traitCollection.theme).style
        let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(style.height))
        let item = NSCollectionLayoutItem(layoutSize: size)
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        let appearance = configuration.appearance
        let hasHeader = configuration.headerMode == .supplementary
        let hasFooter = configuration.footerMode == .supplementary
        var insets = NSDirectionalEdgeInsets.zero
        switch appearance {
        case .plain:
            break
        case .grouped, .insetGrouped:
            // Grouped sections stand apart; a header or footer brings its own space.
            // The layout adds the rest of the first section's 35 points (it knows which section is first).
            insets.top = hasHeader ? 0 : 17.5
            insets.bottom = hasFooter ? 0 : 17.5
            if appearance == .insetGrouped {
                let width = layoutEnvironment.container.effectiveContentSize.width
                insets.leading = width >= 414 ? 20 : 16
                insets.trailing = insets.leading
            }
        case .sidebar, .sidebarPlain:
            insets = NSDirectionalEdgeInsets(top: hasHeader ? 0 : 8, leading: 10, bottom: 8, trailing: 10)
        }
        section.contentInsets = insets
        var boundary: [NSCollectionLayoutBoundarySupplementaryItem] = []
        if hasHeader {
            let header = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(appearance == .plain ? 28 : 38)),
                elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
            header.pinToVisibleBounds = appearance == .plain
            boundary.append(header)
        }
        if hasFooter {
            boundary.append(NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(28)),
                elementKind: UICollectionView.elementKindSectionFooter, alignment: .bottom))
        }
        section.boundarySupplementaryItems = boundary
        section._headerTopPadding = hasHeader ? (configuration.headerTopPadding ?? 0) : 0
        if appearance == .grouped || appearance == .insetGrouped { section._firstSectionExtraTop = hasHeader ? 0 : 17.5 }
        let list = _ListSectionStyle(configuration: configuration, style: style)
        section._list = list
        if appearance == .grouped || appearance == .insetGrouped, !list.showsSeparators, let segments = style.segments { section.interGroupSpacing = segments.gap }
        return section
    }
}
