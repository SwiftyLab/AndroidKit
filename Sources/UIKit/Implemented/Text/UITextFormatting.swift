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

// The text formatting panel: a sheet of controls for the selected text's font, size, bold, italic, underline,
// strikethrough, color, highlight, alignment, lists and indentation, laid out by the configuration's groups.
// Each change goes to the delegate. Without a delegate, changes apply to the text view that was first
// responder when the panel was made, if it allows editing text attributes (as when a text view opens the
// panel itself). Lists are written as text ("• ", "1. ", "- "), so they can be edited and copied as plain
// text, and indentation as tabs. Colors are chosen from swatches, or with "More Colors" from the color picker.

@preconcurrency @MainActor open class UITextFormattingViewController: UIViewController {
    private let _configuration: UITextFormattingViewController.Configuration
    open var configuration: UITextFormattingViewController.Configuration { _configuration }
    @preconcurrency @MainActor public weak var delegate: (any UITextFormattingViewController.Delegate)?
    /// What the selection looks like, which the controls show. Without one, the target text view's.
    @preconcurrency @MainActor public var formattingDescriptor: UITextFormattingViewController.FormattingDescriptor? {
        didSet { _refresh() }
    }

    /// The text view changes apply to when there's no delegate.
    weak var _textView: UITextView?
    private let scroll = UIScrollView()
    private let titleLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private var rows: [UIView] = []
    /// Updates each control from the descriptor.
    private var refreshers: [(UITextFormattingViewController.FormattingDescriptor) -> Void] = []

    public init(configuration: UITextFormattingViewController.Configuration) {
        _configuration = configuration
        super.init(nibName: nil, bundle: nil)
        _setUp()
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        _configuration = UITextFormattingViewController.Configuration()
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        _configuration = UITextFormattingViewController.Configuration()
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        modalPresentationStyle = .pageSheet
        if let view = UIResponder._firstResponder as? UITextView, view.allowsEditingTextAttributes { _textView = view }
    }

    /// The descriptor the controls show.
    var _currentDescriptor: UITextFormattingViewController.FormattingDescriptor {
        if let formattingDescriptor { return formattingDescriptor }
        if let textView = _textView {
            let range = textView.selectedRange
            if range.length > 0 {
                var d = FormattingDescriptor(string: textView.attributedText, range: range)
                d._resolveNaturalAlignment(textView.textAlignment)
                return d
            }
            var d = FormattingDescriptor(attributes: textView.typingAttributes)
            d._resolveNaturalAlignment(textView.textAlignment)
            d._lists = _TextFormatting.lists(in: textView.attributedText.string as NSString, range: range)
            return d
        }
        return FormattingDescriptor()
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        titleLabel.text = "Format"
        titleLabel.font = .boldSystemFont(ofSize: 20)
        view.addSubview(titleLabel)
        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.accessibilityLabel = "Close"
        closeButton.addAction(UIAction { [weak self] _ in self?._finish() }, for: .touchUpInside)
        view.addSubview(closeButton)
        scroll.alwaysBounceVertical = true
        view.addSubview(scroll)
        for group in configuration.groups {
            let row = _row(for: group)
            if row.subviews.isEmpty { continue }
            rows.append(row)
            scroll.addSubview(row)
        }
        _refresh()
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        sheetPresentationController?.detents = [.medium(), .large()]
        _refresh()
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds, top = view.safeAreaInsets.top
        titleLabel.frame = CGRect(x: 20, y: top + 14, width: b.width - 80, height: 28)
        closeButton.frame = CGRect(x: b.width - 56, y: top + 8, width: 40, height: 40)
        scroll.frame = CGRect(x: 0, y: top + 56, width: b.width, height: b.height - top - 56)
        var y: CGFloat = 4
        let width = b.width - 32
        for row in rows {
            row.frame = CGRect(x: 16, y: y, width: width, height: 48)
            let items = row.subviews
            let w = width / CGFloat(max(1, items.count))
            for (i, item) in items.enumerated() {
                let cell = CGRect(x: CGFloat(i) * w, y: 0, width: w, height: 48)
                if item.tag == Self.swatchTag {
                    // Swatches are circles.
                    let d: CGFloat = min(30, w - 6)
                    item.frame = CGRect(x: cell.midX - d / 2, y: cell.midY - d / 2, width: d, height: d)
                    item.layer.cornerRadius = d / 2
                } else {
                    item.frame = cell.insetBy(dx: 3, dy: 6)
                }
            }
            y += 60
        }
        scroll.contentSize = CGSize(width: b.width, height: y + view.safeAreaInsets.bottom)
    }

    private func _finish() {
        delegate?.textFormattingDidFinish(self)
        if presentingViewController != nil { dismiss(animated: true) }
    }

    private func _refresh() {
        guard isViewLoaded else { return }
        let d = _currentDescriptor
        for r in refreshers { r(d) }
    }

    /// Sends a change to the delegate, or applies it to the text view.
    func _send(_ change: UITextFormattingViewController.ChangeValue) {
        if let delegate {
            delegate.textFormattingViewController(self, didChangeValue: change)
        } else if let textView = _textView {
            _TextFormatting.apply(change, to: textView, styles: configuration.formattingStyles ?? [])
        }
        _refresh()
    }

    // MARK: Controls

    private func _row(for group: ComponentGroup) -> UIView {
        let row = UIView()
        row.backgroundColor = .secondarySystemGroupedBackground
        row.layer.cornerRadius = 10
        for component in group.components { _addControls(for: component.componentKey, to: row) }
        return row
    }

    private func _button(_ title: String?, image: String? = nil, font: UIFont? = nil, label: String? = nil,
                         action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        if let title { b.setTitle(title, for: .normal) }
        if let image { b.setImage(UIImage(systemName: image), for: .normal) }
        if let font { b.titleLabel?.font = font }
        b.accessibilityLabel = label ?? title
        b.layer.cornerRadius = 7
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func _toggle(_ button: UIButton, _ on: Bool) {
        button.isSelected = on
        button.backgroundColor = on ? UIColor.tintColor.withAlphaComponent(0.18) : .clear
    }

    private static let swatchTag = 7_310_001

    private func _swatch(_ color: UIColor?, label: String, action: @escaping () -> Void) -> UIButton {
        let b = _button(color == nil ? "∅" : nil, label: label, action: action)
        b.tag = Self.swatchTag
        if let color { b.backgroundColor = color }
        b.layer.borderWidth = 2
        b.layer.borderColor = UIColor.clear.cgColor
        return b
    }

    private func _addControls(for key: ComponentKey, to row: UIView) {
        switch key {
        case .formattingStyles:
            for style in configuration.formattingStyles ?? [] {
                let b = _button(style.styleKey.prefix(1).uppercased() + style.styleKey.dropFirst(), label: style.styleKey) { [weak self] in
                    self?._send(.formattingStyle(style.styleKey))
                }
                row.addSubview(b)
                refreshers.append { [weak self] d in self?._toggle(b, d.formattingStyleKey == style.styleKey) }
            }
        case .fontAttributes:
            let bold = _button("B", font: .boldSystemFont(ofSize: 18), label: "Bold") { [weak self] in
                guard let self else { return }
                self._send(.bold(!self._currentDescriptor._isBold))
            }
            let italic = _button("I", font: .italicSystemFont(ofSize: 18), label: "Italic") { [weak self] in
                guard let self else { return }
                self._send(.italic(!self._currentDescriptor._isItalic))
            }
            let underline = _button(nil, label: "Underline") { [weak self] in
                guard let self else { return }
                self._send(.underline(!self._currentDescriptor.underlinePresent))
            }
            underline.setAttributedTitle(NSAttributedString(string: "U", attributes: [.underlineStyle: 1, .font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.tintColor]), for: .normal)
            let strike = _button(nil, label: "Strikethrough") { [weak self] in
                guard let self else { return }
                self._send(.strikethrough(!self._currentDescriptor.strikethroughPresent))
            }
            strike.setAttributedTitle(NSAttributedString(string: "S", attributes: [.strikethroughStyle: 1, .font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.tintColor]), for: .normal)
            for b in [bold, italic, underline, strike] { row.addSubview(b) }
            refreshers.append { [weak self] d in
                guard let self else { return }
                self._toggle(bold, d._isBold)
                self._toggle(italic, d._isItalic)
                self._toggle(underline, d.underlinePresent)
                self._toggle(strike, d.strikethroughPresent)
            }
        case .fontPicker:
            let b = _button("Font", label: "Font") { [weak self] in self?._showFontPicker() }
            row.addSubview(b)
            refreshers.append { d in
                let family = d.fonts.first.map { $0.familyName.hasPrefix(".") ? "System" : $0.familyName } ?? "Font"
                b.setTitle(family, for: .normal)
            }
        case .fontSize, .fontPointSize:
            let minus = _button(nil, image: "minus", label: "Smaller") { [weak self] in self?._send(.decreaseFontSize) }
            let size = UILabel()
            size.textAlignment = .center
            let plus = _button(nil, image: "plus", label: "Larger") { [weak self] in self?._send(.increaseFontSize) }
            for v in [minus, size, plus] { row.addSubview(v) }
            refreshers.append { d in
                let points = d.fonts.first?.pointSize ?? UIFont.systemFontSize
                size.text = points.rounded() == points ? "\(Int(points)) pt" : String(format: "%.1f pt", Double(points))
            }
        case .textColor:
            for (name, color) in _TextFormatting.textColors {
                let b = _swatch(color, label: name) { [weak self] in self?._send(.textColor(color)) }
                row.addSubview(b)
                refreshers.append { d in
                    let on = d.textColors.contains { _TextFormatting.sameColor($0, color) }
                    b.layer.borderColor = on ? UIColor.label.cgColor : UIColor.clear.cgColor
                }
            }
            row.addSubview(_button(nil, image: "plus", label: "More Colors") { [weak self] in self?._showColorPicker() })
        case .highlight, .highlightPicker:
            let none = _swatch(nil, label: "No Highlight") { [weak self] in self?._send(.highlight(nil)) }
            row.addSubview(none)
            for h in _TextFormatting.highlightOrder {
                let b = _swatch(_TextFormatting.color(for: h), label: h.rawValue.replacingOccurrences(of: "UITextFormattingViewControllerHighlight", with: "") + " Highlight") { [weak self] in
                    self?._send(.highlight(h))
                }
                row.addSubview(b)
                refreshers.append { d in b.layer.borderColor = d.highlights.contains(h) ? UIColor.label.cgColor : UIColor.clear.cgColor }
            }
        case .listStyles:
            let lists: [(String, String, UITextFormattingViewController.TextList)] = [("•", "Bulleted List", .disc), ("1.", "Numbered List", .decimal), ("–", "Dashed List", .hyphen)]
            for (title, label, list) in lists {
                let b = _button(title, font: .boldSystemFont(ofSize: 18), label: label) { [weak self] in
                    guard let self else { return }
                    self._send(.textList(self._currentDescriptor.textLists.contains(list) ? nil : list))
                }
                row.addSubview(b)
                refreshers.append { [weak self] d in self?._toggle(b, d.textLists.contains(list)) }
            }
        case .textAlignment, .textAlignmentAndJustification:
            var items: [(String, UITextFormattingViewController.TextAlignment)] = [("Left", .left), ("Center", .center), ("Right", .right)]
            if key == .textAlignmentAndJustification { items.append(("Justify", .justified)) }
            let control = UISegmentedControl(items: items.map(\.0))
            control.addAction(UIAction { [weak self, weak control] _ in
                guard let control, control.selectedSegmentIndex >= 0 else { return }
                self?._send(.textAlignment(items[control.selectedSegmentIndex].1))
            }, for: .valueChanged)
            row.addSubview(control)
            refreshers.append { d in
                let current = d.textAlignments.count == 1 ? d.textAlignments.first : nil
                control.selectedSegmentIndex = items.firstIndex { $0.1 == current || (current == .natural && $0.1 == .left) } ?? -1
            }
        case .textIndentation:
            row.addSubview(_button(nil, image: "chevron.left", label: "Decrease Indentation") { [weak self] in self?._send(.decreaseIndentation) })
            row.addSubview(_button(nil, image: "chevron.right", label: "Increase Indentation") { [weak self] in self?._send(.increaseIndentation) })
        case .lineHeight:
            let minus = _button(nil, image: "minus", label: "Decrease Line Height") { [weak self] in
                guard let self else { return }
                let current = self._currentDescriptor.lineHeight ?? Double((self._currentDescriptor.fonts.first ?? .systemFont(ofSize: 17)).lineHeight)
                self._send(.lineHeightPointSize(max(4, current - 2)))
            }
            let plus = _button(nil, image: "plus", label: "Increase Line Height") { [weak self] in
                guard let self else { return }
                let current = self._currentDescriptor.lineHeight ?? Double((self._currentDescriptor.fonts.first ?? .systemFont(ofSize: 17)).lineHeight)
                self._send(.lineHeightPointSize(current + 2))
            }
            let label = UILabel()
            label.text = "Line Height"
            label.textAlignment = .center
            label.font = .systemFont(ofSize: 14)
            for v in [minus, label, plus] { row.addSubview(v) }
        default:
            break
        }
    }

    private func _showFontPicker() {
        let picker = UIFontPickerViewController(configuration: configuration.fontPickerConfiguration ?? UIFontPickerViewController.Configuration())
        if let font = _currentDescriptor.fonts.first, !font.familyName.hasPrefix(".") {
            picker.selectedFontDescriptor = UIFontDescriptor(fontAttributes: [.family: font.familyName])
        }
        if let delegate, !delegate.textFormattingViewController(self, shouldPresentFontPicker: picker) { return }
        let relay = _FontPickerRelay(owner: self)
        picker.delegate = relay
        _pickerRelay = relay
        present(picker, animated: true)
    }

    private func _showColorPicker() {
        let picker = UIColorPickerViewController()
        if let color = _currentDescriptor.textColors.first { picker.selectedColor = color }
        if let delegate, !delegate.textFormattingViewController(self, shouldPresentColorPicker: picker) { return }
        let relay = _TextColorPickerRelay(owner: self)
        picker.delegate = relay
        _colorRelay = relay
        present(picker, animated: true)
    }

    private var _pickerRelay: _FontPickerRelay?
    private var _colorRelay: _TextColorPickerRelay?

    fileprivate func _didPick(_ picker: UIFontPickerViewController) {
        guard let descriptor = picker.selectedFontDescriptor else { return }
        let size = _currentDescriptor.fonts.first?.pointSize ?? UIFont.systemFontSize
        _send(.font(UIFont(descriptor: descriptor, size: size)))
        picker.dismiss(animated: true)
    }

    // MARK: @generated stubs begin UITextFormattingViewController
    public convenience init() { self.init(nibName: nil, bundle: nil) }
    // MARK: @generated stubs end
}

private final class _FontPickerRelay: NSObject, UIFontPickerViewControllerDelegate {
    weak var owner: UITextFormattingViewController?
    init(owner: UITextFormattingViewController) { self.owner = owner }
    func fontPickerViewControllerDidPickFont(_ viewController: UIFontPickerViewController) { owner?._didPick(viewController) }
    func fontPickerViewControllerDidCancel(_ viewController: UIFontPickerViewController) { viewController.dismiss(animated: true) }
}

private final class _TextColorPickerRelay: NSObject, UIColorPickerViewControllerDelegate {
    weak var owner: UITextFormattingViewController?
    init(owner: UITextFormattingViewController) { self.owner = owner }
    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        if !continuously { owner?._send(.textColor(color)) }
    }
}

extension UITextFormattingViewController.Delegate {
    @preconcurrency @MainActor public func textFormattingDidFinish(_ viewController: UITextFormattingViewController) {}
    /// Asked before "More Colors" shows the color picker.
    @preconcurrency @MainActor public func textFormattingViewController(_ viewController: UITextFormattingViewController, shouldPresentColorPicker colorPicker: UIColorPickerViewController) -> Bool { true }
    @preconcurrency @MainActor public func textFormattingViewController(_ viewController: UITextFormattingViewController, shouldPresentFontPicker fontPicker: UIFontPickerViewController) -> Bool { true }
}

extension UITextFormattingViewController {
    /// One control on the panel, by key.
    open class Component: NSObject {
        private let _componentKey: UITextFormattingViewController.ComponentKey
        private let _preferredSize: UITextFormattingViewController.ComponentSize
        open var componentKey: UITextFormattingViewController.ComponentKey { _componentKey }
        open var preferredSize: UITextFormattingViewController.ComponentSize { _preferredSize }

        public init(componentKey: UITextFormattingViewController.ComponentKey, preferredSize: UITextFormattingViewController.ComponentSize) {
            _componentKey = componentKey
            _preferredSize = preferredSize
            super.init()
        }

        public override convenience init() { self.init(componentKey: .fontAttributes, preferredSize: .automatic) }

        public required convenience init?(coder: NSCoder) { self.init() }

        public static func component(_ componentKey: UITextFormattingViewController.ComponentKey, _ preferredSize: UITextFormattingViewController.ComponentSize) -> UITextFormattingViewController.Component {
            Component(componentKey: componentKey, preferredSize: preferredSize)
        }

        // MARK: @generated stubs begin UITextFormattingViewController.Component
        // MARK: @generated stubs end
    }

    /// Components shown together in one row.
    open class ComponentGroup: NSObject {
        private let _components: [UITextFormattingViewController.Component]
        open var components: [UITextFormattingViewController.Component] { _components }

        public init(components: [UITextFormattingViewController.Component]) {
            _components = components
            super.init()
        }

        public override convenience init() { self.init(components: []) }

        public required convenience init?(coder: NSCoder) { self.init() }

        public static func group(_ components: [UITextFormattingViewController.Component]) -> UITextFormattingViewController.ComponentGroup {
            ComponentGroup(components: components)
        }

        // MARK: @generated stubs begin UITextFormattingViewController.ComponentGroup
        // MARK: @generated stubs end
    }

    /// The panel's rows, its formatting styles and its font picker's configuration.
    open class Configuration: NSObject {
        private var _groups: [UITextFormattingViewController.ComponentGroup]
        open var groups: [UITextFormattingViewController.ComponentGroup] { _groups }
        open var fontPickerConfiguration: UIFontPickerViewController.Configuration?
        public var formattingStyles: [UITextFormattingViewController.FormattingStyle]?

        /// The default panel: font, size, font attributes, color and highlight, lists, alignment and indentation.
        public override init() {
            _groups = [
                .group([.component(.fontPicker, .regular), .component(.fontPointSize, .regular)]),
                .group([.component(.fontAttributes, .regular)]),
                .group([.component(.textColor, .regular)]),
                .group([.component(.highlight, .regular)]),
                .group([.component(.listStyles, .regular), .component(.textIndentation, .regular)]),
                .group([.component(.textAlignmentAndJustification, .regular)]),
            ]
            super.init()
        }

        public required convenience init?(coder: NSCoder) { self.init() }

        public convenience init(groups: [UITextFormattingViewController.ComponentGroup]) {
            self.init()
            _groups = groups
        }

        // MARK: @generated stubs begin UITextFormattingViewController.Configuration
        // MARK: @generated stubs end
    }

    /// What some text looks like: its fonts, colors, highlights, alignments and lists.
    public struct FormattingDescriptor {
        public private(set) var fonts: [UIFont] = []
        public private(set) var formattingStyleKey: String?
        public private(set) var highlights: Set<UITextFormattingViewController.Highlight> = []
        public private(set) var lineHeight: Double?
        public private(set) var strikethroughPresent = false
        public private(set) var textAlignments: Set<UITextFormattingViewController.TextAlignment> = []
        public private(set) var textColors: [UIColor] = []
        var _lists: Set<UITextFormattingViewController.TextList> = []
        public var textLists: Set<UITextFormattingViewController.TextList> { _lists }
        public private(set) var underlinePresent = false

        public init() {}

        public init(attributes: AttributeContainer) {
            self.init(attributes: _UIKitAttributedText.attributes(attributes))
        }

        public init(attributes: [NSAttributedString.Key: Any]) {
            add(attributes)
        }

        public init(string: some AttributedStringProtocol) {
            let ns = _UIKitAttributedText.nsAttributedString(AttributedString(string[string.startIndex..<string.endIndex]), defaults: [:])
            self.init(string: ns, range: NSRange(location: 0, length: ns.length))
        }

        public init(string: NSAttributedString, range: NSRange) {
            let string = string._ownCopy()
            let range = NSIntersectionRange(range, NSRange(location: 0, length: string.length))
            if range.length > 0 {
                string.enumerateAttributes(in: range, options: []) { attributes, _, _ in add(attributes) }
            } else if string.length > 0 {
                add(string.attributes(at: min(range.location, string.length - 1), effectiveRange: nil))
            }
            _lists = _TextFormatting.lists(in: string.string as NSString, range: range)
        }

        private mutating func add(_ attributes: [NSAttributedString.Key: Any]) {
            if let font = attributes[.font] as? UIFont, !fonts.contains(where: { $0.isEqual(font) }) { fonts.append(font) }
            if let color = attributes[.foregroundColor] as? UIColor, !textColors.contains(where: { _TextFormatting.sameColor($0, color) }) { textColors.append(color) }
            if let color = attributes[.backgroundColor] as? UIColor, let h = _TextFormatting.highlight(for: color) { highlights.insert(h) }
            if (attributes[.underlineStyle] as? Int ?? (attributes[.underlineStyle] as? NSNumber)?.intValue ?? 0) != 0 { underlinePresent = true }
            if (attributes[.strikethroughStyle] as? Int ?? (attributes[.strikethroughStyle] as? NSNumber)?.intValue ?? 0) != 0 { strikethroughPresent = true }
            let style = attributes[.paragraphStyle] as? NSParagraphStyle
            textAlignments.insert(TextAlignment(nsTextAlignment: style?.alignment ?? .natural))
            if let style, style.minimumLineHeight > 0 { lineHeight = Double(style.minimumLineHeight) }
            if let key = attributes[_TextFormatting.styleKey] as? String { formattingStyleKey = key }
        }

        /// Paragraphs without an alignment of their own take the text view's.
        mutating func _resolveNaturalAlignment(_ alignment: NSTextAlignment) {
            guard alignment != .natural, textAlignments.remove(.natural) != nil else { return }
            textAlignments.insert(TextAlignment(nsTextAlignment: alignment))
        }

        var _isBold: Bool { fonts.contains { $0.fontDescriptor.symbolicTraits.contains(.traitBold) } }
        var _isItalic: Bool { fonts.contains { $0.fontDescriptor.symbolicTraits.contains(.traitItalic) } }

        // MARK: @generated stubs begin UITextFormattingViewController.FormattingDescriptor
        // MARK: @generated stubs end
    }

    /// A named set of attributes the panel offers, such as a title or body style.
    public struct FormattingStyle: Equatable {
        private let _attributes: [NSAttributedString.Key: Any]
        public let styleKey: String
        public let title: LocalizedStringResource
        public var attributes: AttributeContainer { _UIKitAttributedText.container(_attributes) }
        var _nsAttributes: [NSAttributedString.Key: Any] { _attributes }

        public init(styleKey: String, title: LocalizedStringResource, attributes: AttributeContainer) {
            self.init(styleKey: styleKey, title: title, attributes: _UIKitAttributedText.attributes(attributes))
        }

        public init(styleKey: String, title: LocalizedStringResource, attributes: [NSAttributedString.Key: Any]) {
            self.styleKey = styleKey
            self.title = title
            _attributes = attributes
        }

        public static func == (a: FormattingStyle, b: FormattingStyle) -> Bool {
            a.styleKey == b.styleKey && a.title == b.title && NSDictionary(dictionary: a._attributes.reduce(into: [String: Any]()) { $0[$1.key.rawValue] = $1.value })
                .isEqual(to: b._attributes.reduce(into: [String: Any]()) { $0[$1.key.rawValue] = $1.value })
        }

        // MARK: @generated stubs begin UITextFormattingViewController.FormattingStyle
        // MARK: @generated stubs end
    }
}

extension UITextFormattingViewController.TextAlignment {
    public init(nsTextAlignment: NSTextAlignment) {
        switch nsTextAlignment {
        case .left: self = .left
        case .center: self = .center
        case .right: self = .right
        case .justified: self = .justified
        default: self = .natural
        }
    }

    public var nsTextAlignment: NSTextAlignment {
        switch self {
        case .left: .left
        case .center: .center
        case .right: .right
        case .justified: .justified
        default: .natural
        }
    }
}

// MARK: Applying changes to a text view

@MainActor enum _TextFormatting {
    /// Marks text a formatting style was applied to.
    nonisolated static let styleKey = NSAttributedString.Key("UIKit.formattingStyleKey")

    static let textColors: [(String, UIColor)] = [
        ("Black", .label), ("Gray", .systemGray), ("Red", .systemRed), ("Orange", .systemOrange),
        ("Green", .systemGreen), ("Blue", .systemBlue), ("Purple", .systemPurple),
    ]

    nonisolated static let highlightOrder: [UITextFormattingViewController.Highlight] = [.default, .purple, .pink, .orange, .mint, .blue]

    nonisolated static func color(for highlight: UITextFormattingViewController.Highlight) -> UIColor {
        let base: UIColor = switch highlight {
        case .purple: .systemPurple
        case .pink: .systemPink
        case .orange: .systemOrange
        case .mint: .systemMint
        case .blue: .systemBlue
        default: .systemYellow
        }
        return base.withAlphaComponent(0.35)
    }

    nonisolated static func highlight(for color: UIColor) -> UITextFormattingViewController.Highlight? {
        highlightOrder.first { sameColor(Self.color(for: $0), color) }
    }

    nonisolated static func sameColor(_ a: UIColor, _ b: UIColor) -> Bool {
        var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        guard a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1), b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else { return a == b }
        return abs(r1 - r2) < 0.01 && abs(g1 - g2) < 0.01 && abs(b1 - b2) < 0.01 && abs(a1 - a2) < 0.01
    }

    /// List prefixes, by list.
    nonisolated static func prefix(for list: UITextFormattingViewController.TextList, number: Int) -> String {
        switch list {
        case .decimal: "\(number). "
        case .hyphen: "- "
        case .disc: "• "
        default: "◦ "
        }
    }

    /// The list a paragraph starts with, and its prefix's length.
    nonisolated static func list(of paragraph: String) -> (UITextFormattingViewController.TextList, Int)? {
        let body = paragraph.drop { $0 == "\t" }
        let tabs = paragraph.count - body.count
        if body.hasPrefix("• ") { return (.disc, tabs + 2) }
        if body.hasPrefix("- ") { return (.hyphen, tabs + 2) }
        if body.hasPrefix("◦ ") { return (.other, tabs + 2) }
        let digits = body.prefix { $0.isASCII && $0.isNumber }
        if !digits.isEmpty, body.dropFirst(digits.count).hasPrefix(". ") { return (.decimal, tabs + digits.count + 2) }
        return nil
    }

    /// The paragraphs a range touches.
    nonisolated static func paragraphs(in text: NSString, range: NSRange) -> [NSRange] {
        var result: [NSRange] = []
        var location = text.paragraphRange(for: NSRange(location: min(range.location, text.length), length: 0)).location
        let end = range.location + range.length
        repeat {
            let p = text.paragraphRange(for: NSRange(location: location, length: 0))
            result.append(p)
            location = p.location + p.length
        } while location < end && location < text.length
        return result
    }

    nonisolated static func lists(in text: NSString, range: NSRange) -> Set<UITextFormattingViewController.TextList> {
        Set(paragraphs(in: text, range: range).compactMap { list(of: text.substring(with: $0))?.0 })
    }

    /// Applies a change to the text view's selection (or its typing attributes when nothing is selected), as one
    /// step its undo manager can undo (see TextFormattingUndo.swift).
    static func apply(_ change: UITextFormattingViewController.ChangeValue, to host: any _FormattableText,
                      styles: [UITextFormattingViewController.FormattingStyle]) {
        let name = undoName(change)
        func font(_ attrs: [NSAttributedString.Key: Any]) -> UIFont { attrs[.font] as? UIFont ?? host._formattingFont }
        func characters(_ transform: (inout [NSAttributedString.Key: Any]) -> Void) {
            changeCharacters(of: host, name: name, transform)
        }
        func paragraphStyle(_ transform: (NSMutableParagraphStyle) -> Void) {
            changeParagraphStyles(of: host, name: name, transform)
        }
        func paragraphStarts(_ edit: (String, Int) -> (remove: Int, insert: String)) {
            changeParagraphStarts(of: host, name: name, edit)
        }

        switch change {
        case .bold(let on): characters { $0[.font] = font($0)._with(.traitBold, on) }
        case .italic(let on): characters { $0[.font] = font($0)._with(.traitItalic, on) }
        case .underline(let on): characters { $0[.underlineStyle] = on ? NSUnderlineStyle.single.rawValue : nil }
        case .strikethrough(let on): characters { $0[.strikethroughStyle] = on ? NSUnderlineStyle.single.rawValue : nil }
        case .font(let picked):
            characters {
                let current = font($0)
                let descriptor = picked.fontDescriptor.withSymbolicTraits(current.fontDescriptor.symbolicTraits) ?? picked.fontDescriptor
                $0[.font] = UIFont(descriptor: descriptor, size: current.pointSize)
            }
        case .fontSize(let size): characters { $0[.font] = font($0).withSize(CGFloat(size)) }
        case .increaseFontSize: characters { $0[.font] = font($0).withSize(min(200, font($0).pointSize + 1)) }
        case .decreaseFontSize: characters { $0[.font] = font($0).withSize(max(6, font($0).pointSize - 1)) }
        case .textColor(let color): characters { $0[.foregroundColor] = color }
        case .highlight(let h): characters { $0[.backgroundColor] = h.map(color(for:)) }
        case .formattingStyle(let key):
            guard let style = styles.first(where: { $0.styleKey == key }) else { return }
            characters { attrs in
                for (k, v) in style._nsAttributes { attrs[k] = v }
                attrs[styleKey] = key
            }
        case .textAlignment(let alignment):
            paragraphStyle { $0.alignment = alignment.nsTextAlignment }
        case .lineHeightPointSize(let height):
            paragraphStyle {
                $0.minimumLineHeight = CGFloat(height)
                $0.maximumLineHeight = CGFloat(height)
            }
        case .textList(let list):
            paragraphStarts { paragraph, number in
                let tabs = paragraph.prefix { $0 == "\t" }.count
                let existing = Self.list(of: paragraph)?.1 ?? tabs
                guard let list else { return (existing, String(repeating: "\t", count: tabs)) }
                return (existing, String(repeating: "\t", count: tabs) + prefix(for: list, number: number))
            }
        case .increaseIndentation:
            paragraphStarts { _, _ in (0, "\t") }
        case .decreaseIndentation:
            paragraphStarts { paragraph, _ in (paragraph.hasPrefix("\t") ? 1 : 0, "") }
        case .undefined:
            return
        }
    }
}

// MARK: The font panel

/// Tells the first responder about font changes from the font panel (the system font picker in a sheet).
@preconcurrency @MainActor open class UITextFormattingCoordinator: NSObject, UIFontPickerViewControllerDelegate {
    private static var coordinators: [ObjectIdentifier: UITextFormattingCoordinator] = [:]
    private static weak var visiblePicker: UIFontPickerViewController?
    private weak var windowScene: UIWindowScene?
    open weak var delegate: (any UITextFormattingCoordinatorDelegate)?
    /// The selection's attributes, which the font panel shows.
    private(set) var _selectedAttributes: [NSAttributedString.Key: Any] = [:]

    public override init() { super.init() }

    public init(windowScene: UIWindowScene) {
        self.windowScene = windowScene
        super.init()
    }

    /// The scene's coordinator, made once per scene.
    public convenience init(for windowScene: UIWindowScene) {
        self.init(windowScene: windowScene)
    }

    /// The coordinator for a scene.
    static func _coordinator(for scene: UIWindowScene?) -> UITextFormattingCoordinator {
        let key = scene.map(ObjectIdentifier.init) ?? ObjectIdentifier(UITextFormattingCoordinator.self)
        if let existing = coordinators[key] { return existing }
        let made = scene.map { UITextFormattingCoordinator(windowScene: $0) } ?? UITextFormattingCoordinator()
        coordinators[key] = made
        return made
    }

    open class var isFontPanelVisible: Bool { visiblePicker?.presentingViewController != nil }

    open func setSelectedAttributes(_ attributes: [NSAttributedString.Key: Any], isMultiple flag: Bool) {
        _selectedAttributes = attributes
        if let picker = Self.visiblePicker, let font = attributes[.font] as? UIFont, !font.familyName.hasPrefix(".") {
            picker.selectedFontDescriptor = UIFontDescriptor(fontAttributes: [.family: font.familyName])
        }
    }

    /// Shows the font panel over the key window's frontmost controller, or hides it.
    open class func toggleFontPanel(_ sender: Any) {
        if let picker = visiblePicker, picker.presentingViewController != nil {
            picker.dismiss(animated: true)
            visiblePicker = nil
            return
        }
        let window = (sender as? UIView)?.window ?? UIApplication._shared?.keyWindow
        let coordinator = _coordinator(for: window?.windowScene)
        guard var top = window?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }
        let picker = UIFontPickerViewController()
        picker.delegate = coordinator
        if let font = coordinator._selectedAttributes[.font] as? UIFont, !font.familyName.hasPrefix(".") {
            picker.selectedFontDescriptor = UIFontDescriptor(fontAttributes: [.family: font.familyName])
        }
        visiblePicker = picker
        top.present(picker, animated: true)
    }

    public func fontPickerViewControllerDidPickFont(_ viewController: UIFontPickerViewController) {
        guard let descriptor = viewController.selectedFontDescriptor else { return }
        let convert: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] = { attributes in
            var a = attributes
            let size = (attributes[.font] as? UIFont)?.pointSize ?? UIFont.systemFontSize
            a[.font] = UIFont(descriptor: descriptor, size: size)
            return a
        }
        if let delegate {
            delegate.updateTextAttributes(conversionHandler: convert)
        } else if let target = UIResponder._firstResponder as? UITextFormattingCoordinatorDelegate {
            target.updateTextAttributes(conversionHandler: convert)
        } else if let textView = UIResponder._firstResponder as? UITextView, textView.allowsEditingTextAttributes {
            _TextFormatting.apply(.font(UIFont(descriptor: descriptor, size: UIFont.systemFontSize)), to: textView, styles: [])
        }
    }

    public func fontPickerViewControllerDidCancel(_ viewController: UIFontPickerViewController) {
        viewController.dismiss(animated: true)
        Self.visiblePicker = nil
    }

    // MARK: @generated stubs begin UITextFormattingCoordinator
    // MARK: @generated stubs end
}
