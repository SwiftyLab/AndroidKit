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

// MARK: - UISearchSuggestionItem

/// A search suggestion: its text (plain or attributed), an optional description and icon, and an object
/// the app attaches to it.
@preconcurrency @MainActor open class UISearchSuggestionItem: NSObject, UISearchSuggestion {
    private let _suggestion: String?
    private let _attributedSuggestion: NSAttributedString?
    private let _description: String?
    private let _icon: UIImage?
    open var representedObject: Any?

    public convenience init(localizedSuggestion suggestion: String) {
        self.init(localizedSuggestion: suggestion, localizedDescription: nil, iconImage: nil)
    }

    public convenience init(localizedSuggestion suggestion: String, localizedDescription description: String?) {
        self.init(localizedSuggestion: suggestion, localizedDescription: description, iconImage: nil)
    }

    public init(localizedSuggestion suggestion: String, localizedDescription description: String?, iconImage: UIImage?) {
        _suggestion = suggestion
        _attributedSuggestion = nil
        _description = description
        _icon = iconImage
        super.init()
    }

    public convenience init(localizedAttributedSuggestion suggestion: NSAttributedString) {
        self.init(localizedAttributedSuggestion: suggestion, localizedDescription: nil, iconImage: nil)
    }

    public convenience init(localizedAttributedSuggestion suggestion: NSAttributedString, localizedDescription description: String?) {
        self.init(localizedAttributedSuggestion: suggestion, localizedDescription: description, iconImage: nil)
    }

    public init(localizedAttributedSuggestion suggestion: NSAttributedString, localizedDescription description: String?, iconImage: UIImage?) {
        _suggestion = nil
        _attributedSuggestion = suggestion
        _description = description
        _icon = iconImage
        super.init()
    }

    public override init() {
        _suggestion = nil
        _attributedSuggestion = nil
        _description = nil
        _icon = nil
        super.init()
    }

    open var localizedSuggestion: String? { _suggestion ?? _attributedSuggestion?.string }
    open var localizedAttributedSuggestion: NSAttributedString? { _attributedSuggestion }
    open var localizedDescription: String? { _description }
    open var iconImage: UIImage? { _icon }

    // MARK: @generated stubs begin UISearchSuggestionItem
    // MARK: @generated stubs end
}

// MARK: - The suggestions list

/// Lists a search field's suggestions in a card under it while it's editing. Choosing one tells the
/// search controller's results updater (`updateSearchResults(for:selecting:)`) or, for a field on its
/// own, the field's delegate (`searchTextField(_:didSelect:)`).
@MainActor final class _SearchSuggestionsController {
    weak var field: UISearchTextField?
    weak var searchController: UISearchController?
    private(set) var card: _SearchSuggestionsView?
    /// The one whose card shows.
    private(set) static weak var active: _SearchSuggestionsController?

    init(field: UISearchTextField) {
        self.field = field
        for event: UIControl.Event in [.editingDidBegin, .editingDidEnd] {
            field.addAction(UIAction { [weak self] _ in self?.update() }, for: event)
        }
    }

    private var suggestions: [any UISearchSuggestion] { field?.searchSuggestions ?? [] }

    private var shouldShow: Bool {
        guard let field, field.window != nil, field.isFirstResponder, !suggestions.isEmpty else { return false }
        // The search bar sits stacked under the navigation bar here.
        if let controller = searchController, controller.ignoresSearchSuggestionsForSearchBarPlacementStacked { return false }
        return true
    }

    /// Shows, refreshes or hides the list.
    func update() {
        guard shouldShow, let field, let window = field.window else {
            card?.removeFromSuperview()
            card = nil
            return
        }
        Self.active = self
        let card = self.card ?? _SearchSuggestionsView()
        self.card = card
        card.onSelect = { [weak self] i in self?.select(i) }
        card.setSuggestions(suggestions)
        if card.superview !== window { window.addSubview(card) }
        window.bringSubviewToFront(card)
        place()
    }

    /// Puts the card by the field: in every frame, as the field scrolls and the keyboard comes and goes.
    func place() {
        guard let card, let field, let window = field.window else { return }
        let f = field.convert(field.bounds, to: window)
        // Below the field, or above it when the keyboard (or the screen's end) leaves more room there.
        let bottom = window.bounds.height - max(window.safeAreaInsets.bottom, _KeyboardFrames.coveredHeight(of: window))
        let below = max(0, bottom - f.maxY - 16), above = max(0, f.minY - window.safeAreaInsets.top - 16)
        let up = below < card.preferredHeight && above > below
        let height = min(card.preferredHeight, up ? above : below)
        let frame = CGRect(x: f.minX, y: up ? f.minY - 6 - height : f.maxY + 6, width: f.width, height: height)
        if card.frame != frame { card.frame = frame }
    }

    private func select(_ index: Int) {
        let list = suggestions
        guard let field, list.indices.contains(index) else { return }
        let suggestion = list[index]
        card?.removeFromSuperview()
        card = nil
        if let controller = searchController {
            controller.searchResultsUpdater?.updateSearchResults(for: controller, selecting: suggestion)
        } else if let d = field.delegate as? any UISearchTextFieldDelegate {
            d.searchTextField(field, didSelect: suggestion)
        }
    }
}

/// The card: one row per suggestion, its icon, text and description (as many as fit).
@MainActor final class _SearchSuggestionsView: UIView {
    static let rowHeight: CGFloat = 44
    var onSelect: ((Int) -> Void)?
    private let scroller = UIView()
    private var rows: [_SearchSuggestionRow] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 12
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.18
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 4)
        scroller.layer.cornerRadius = 12
        scroller.clipsToBounds = true
        addSubview(scroller)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    var preferredHeight: CGFloat { CGFloat(rows.count) * Self.rowHeight }

    func setSuggestions(_ suggestions: [any UISearchSuggestion]) {
        while rows.count < suggestions.count {
            let row = _SearchSuggestionRow()
            let index = rows.count
            row.addAction(UIAction { [weak self] _ in self?.onSelect?(index) }, for: .touchUpInside)
            scroller.addSubview(row)
            rows.append(row)
        }
        while rows.count > suggestions.count { rows.removeLast().removeFromSuperview() }
        for (row, s) in zip(rows, suggestions) { row.configure(s) }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroller.frame = bounds
        for (i, row) in rows.enumerated() {
            row.frame = CGRect(x: 0, y: CGFloat(i) * Self.rowHeight, width: bounds.width, height: Self.rowHeight)
            row.separator.isHidden = i == rows.count - 1
        }
    }
}

@MainActor final class _SearchSuggestionRow: UIControl {
    let icon = UIImageView()
    let title = UILabel()
    let detail = UILabel()
    let separator = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        icon.contentMode = .scaleAspectFit
        icon.tintColor = .secondaryLabel
        title.font = .systemFont(ofSize: 17)
        title.textColor = .label
        detail.font = .systemFont(ofSize: 15)
        detail.textColor = .secondaryLabel
        separator.backgroundColor = .separator
        for v in [icon, title, detail, separator] as [UIView] {
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    func configure(_ s: any UISearchSuggestion) {
        icon.image = s.iconImage ?? UIImage(systemName: "magnifyingglass")
        if let attributed = s.localizedAttributedSuggestion {
            title.attributedText = attributed
        } else {
            title.text = s.localizedSuggestion
        }
        detail.text = s.localizedDescription
        accessibilityLabel = [s.localizedSuggestion, s.localizedDescription].compactMap { $0 }.joined(separator: ", ")
        setNeedsLayout()
    }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? .systemFill : nil }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset: CGFloat = 16
        icon.frame = CGRect(x: inset, y: (bounds.height - 20) / 2, width: 20, height: 20)
        let x = icon.frame.maxX + 12
        let detailWidth = detail.text == nil ? 0 : min(detail.sizeThatFits(bounds.size).width, (bounds.width - x - inset) / 2)
        title.frame = CGRect(x: x, y: 0, width: max(0, bounds.width - x - inset - detailWidth - (detailWidth > 0 ? 8 : 0)), height: bounds.height)
        detail.frame = CGRect(x: bounds.width - inset - detailWidth, y: 0, width: detailWidth, height: bounds.height)
        let px = 1 / max(1, traitCollection.displayScale)
        separator.frame = CGRect(x: x, y: bounds.height - px, width: bounds.width - x, height: px)
    }
}
