import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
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

// The iOS 13 bar appearance objects. Bars copy an appearance when it's assigned, as on iOS, so changing
// the original afterwards doesn't change the bar. The bar's own copy (what its getter returns) is watched,
// as on iOS: `bar.standardAppearance.backgroundColor = .red` restyles the bar.

@preconcurrency @MainActor open class UIBarAppearance: NSObject, @preconcurrency NSCopying {
    /// Keeps CoreFoundation from mistaking the object for a CF type (see `_cfSwiftObjectHeader`).
    private let _cfHeader = _cfSwiftObjectHeader

    public init(idiom: UIUserInterfaceIdiom) {
        _idiom = idiom
        super.init()
        _hookChildren()
        configureWithDefaultBackground()
    }

    public override convenience init() { self.init(idiom: .phone) }

    public init(barAppearance: UIBarAppearance) {
        _idiom = barAppearance._idiom
        super.init()
        _hookChildren()
        _copyFields(from: barAppearance)
    }

    public required init(coder: NSCoder) {
        _idiom = .phone
        super.init()
        _hookChildren()
        configureWithDefaultBackground()
    }

    private let _idiom: UIUserInterfaceIdiom
    open var idiom: UIUserInterfaceIdiom { _idiom }

    /// On iOS the default background is a blur (`UIBlurEffect(style: .systemChromeMaterial)`). There's no
    /// blur here: a default background is drawn as the material's translucent color, and this stays nil
    /// unless set.
    open var backgroundEffect: UIBlurEffect? { didSet { _didChange() } }
    open var backgroundColor: UIColor? { didSet { _didChange() } }
    open var backgroundImage: UIImage? { didSet { _didChange() } }
    open var backgroundImageContentMode: UIView.ContentMode = .scaleToFill { didSet { _didChange() } }
    open var shadowColor: UIColor? { didSet { _didChange() } }
    open var shadowImage: UIImage? { didSet { _didChange() } }
    open var overrideUserInterfaceStyle: UIUserInterfaceStyle = .unspecified { didSet { _didChange() } }

    /// Whether the background is the default material (see `backgroundEffect`).
    var _usesMaterial = false { didSet { _didChange() } }

    // MARK: Watching for changes

    /// Called when the appearance changes, by the bar or navigation item that owns it (or, for a button
    /// appearance inside it, by the appearance holding it). `@preconcurrency` itself so that subclasses in other
    /// files, which a build that isn't whole-module compiles apart, name the same symbol for it as this file does.
    @preconcurrency var _onChange: (@MainActor () -> Void)?
    private var _batching = 0

    func _didChange() { if _batching == 0 { _onChange?() } }

    /// Makes several changes that the owner hears about once.
    func _batch(_ body: () -> Void) {
        _batching += 1
        body()
        _batching -= 1
        _didChange()
    }

    /// Lets the button appearances a subclass holds report their changes as this appearance's.
    func _hookChildren() {}

    func _hook(_ child: UIBarButtonItemAppearance) {
        child._onChange = { [weak self] in self?._didChange() }
    }

    open func configureWithDefaultBackground() {
        _batch {
            _resetBackground()
            _usesMaterial = true
            shadowColor = _defaultShadowColor
        }
    }

    open func configureWithOpaqueBackground() {
        _batch {
            _resetBackground()
            backgroundColor = .systemBackground
            shadowColor = _defaultShadowColor
        }
    }

    open func configureWithTransparentBackground() {
        _batch {
            _resetBackground()
            shadowColor = nil
        }
    }

    private func _resetBackground() {
        backgroundEffect = nil
        backgroundColor = nil
        backgroundImage = nil
        backgroundImageContentMode = .scaleToFill
        shadowImage = nil
        _usesMaterial = false
    }

    /// A copy of this appearance, of the same class.
    public func copy() -> Self { _copied() }

    /// NSObject's untyped copy, disfavored so `appearance.copy()` picks the typed one above, as on iOS.
    @_disfavoredOverload public nonisolated override func copy() -> Any { _UIBarAppearanceCopying.copy(self) }

    public func copy(with zone: NSZone?) -> Any { _copied() }

    private func _copied() -> Self {
        let c = type(of: self).init(coder: NSCoder())
        c._copyFields(from: self)
        return c
    }

    /// Copies what `other` has: the background, and in subclasses the subclass's own fields when `other`
    /// is of that class.
    final func _copyFields(from other: UIBarAppearance) { _batch { _copyOwnFields(from: other) } }

    func _copyOwnFields(from other: UIBarAppearance) {
        backgroundEffect = other.backgroundEffect
        backgroundColor = other.backgroundColor
        backgroundImage = other.backgroundImage
        backgroundImageContentMode = other.backgroundImageContentMode
        shadowColor = other.shadowColor
        shadowImage = other.shadowImage
        overrideUserInterfaceStyle = other.overrideUserInterfaceStyle
        _usesMaterial = other._usesMaterial
    }

    /// The theme's style for this kind of bar.
    class var _themeBackground: KeyPath<UITheme.Controls, UITheme.Controls.BarBackground> { \.navigationBar.background }

    /// The theme's line between the bar and the content.
    var _defaultShadowColor: UIColor {
        let background = Self._themeBackground
        return UIColor(dynamicProvider: { $0.theme._control(background).hairline.resolved(with: $0) })
    }

    /// The theme's color for a bar with the default background. iOS's blur is a nearly opaque color.
    var _materialColor: UIColor {
        let background = Self._themeBackground
        return UIColor(dynamicProvider: { $0.theme._control(background).color.resolved(with: $0) })
    }

    /// Whether the background has a material (the default one or an effect).
    var _hasMaterial: Bool { _usesMaterial || backgroundEffect != nil }

    /// Whether the background draws anything.
    var _hasBackground: Bool { _usesMaterial || backgroundEffect != nil || backgroundColor != nil || backgroundImage != nil }

    // MARK: @generated stubs begin UIBarAppearance
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIBarButtonItemStateAppearance: NSObject {
    open var titleTextAttributes: [NSAttributedString.Key: Any] = [:] { didSet { _onChange?() } }
    open var titlePositionAdjustment: UIOffset = .zero { didSet { _onChange?() } }
    open var backgroundImage: UIImage? { didSet { _onChange?() } }
    open var backgroundImagePositionAdjustment: UIOffset = .zero { didSet { _onChange?() } }
    /// Called when a field changes, by the button appearance holding this one.
    var _onChange: (@MainActor () -> Void)?

    func _copy(from other: UIBarButtonItemStateAppearance) {
        titleTextAttributes = other.titleTextAttributes
        titlePositionAdjustment = other.titlePositionAdjustment
        backgroundImage = other.backgroundImage
        backgroundImagePositionAdjustment = other.backgroundImagePositionAdjustment
    }

    func _reset() {
        titleTextAttributes = [:]
        titlePositionAdjustment = .zero
        backgroundImage = nil
        backgroundImagePositionAdjustment = .zero
    }

    // MARK: @generated stubs begin UIBarButtonItemStateAppearance
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIBarButtonItemAppearance: NSObject, @preconcurrency NSCopying {
    public init(style: UIBarButtonItem.Style) {
        _style = style
        super.init()
        _hookStates()
    }

    public override convenience init() { self.init(style: .plain) }

    public required init(coder: NSCoder) {
        _style = .plain
        super.init()
        _hookStates()
    }

    /// Called when a state appearance changes, by the bar appearance holding this one.
    var _onChange: (@MainActor () -> Void)?
    private var _batching = 0

    private func _hookStates() {
        for s in [normal, highlighted, disabled, focused] {
            s._onChange = { [weak self] in
                guard let self, self._batching == 0 else { return }
                self._onChange?()
            }
        }
    }

    private func _batch(_ body: () -> Void) {
        _batching += 1
        body()
        _batching -= 1
        if _batching == 0 { _onChange?() }
    }

    var _style: UIBarButtonItem.Style
    open private(set) var normal = UIBarButtonItemStateAppearance()
    open private(set) var highlighted = UIBarButtonItemStateAppearance()
    open private(set) var disabled = UIBarButtonItemStateAppearance()
    open private(set) var focused = UIBarButtonItemStateAppearance()

    open func configureWithDefault(for style: UIBarButtonItem.Style) {
        _batch {
            _style = style
            for s in [normal, highlighted, disabled, focused] { s._reset() }
        }
    }

    /// A copy of this appearance.
    public func copy() -> Self { _copied() }

    @_disfavoredOverload public nonisolated override func copy() -> Any { _UIBarAppearanceCopying.copy(self) }

    public func copy(with zone: NSZone?) -> Any { _copied() }

    private func _copied() -> Self {
        let c = type(of: self).init(coder: NSCoder())
        c._copy(from: self)
        return c
    }

    func _copy(from other: UIBarButtonItemAppearance) { _batch { _copyStates(from: other) } }

    private func _copyStates(from other: UIBarButtonItemAppearance) {
        _style = other._style
        normal._copy(from: other.normal)
        highlighted._copy(from: other.highlighted)
        disabled._copy(from: other.disabled)
        focused._copy(from: other.focused)
    }

    /// The state appearance for a control state, falling back to `normal` for attributes the state doesn't set.
    func _titleAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any] {
        var attributes = normal.titleTextAttributes
        let extra: UIBarButtonItemStateAppearance?
        if state.contains(.disabled) { extra = disabled } else if state.contains(.highlighted) { extra = highlighted }
        else if state.contains(.focused) { extra = focused } else { extra = nil }
        if let extra { attributes.merge(extra.titleTextAttributes) { _, new in new } }
        return attributes
    }

    // MARK: @generated stubs begin UIBarButtonItemAppearance
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UINavigationBarAppearance: UIBarAppearance {
    open var titleTextAttributes: [NSAttributedString.Key: Any] = [:] { didSet { _didChange() } }
    open var largeTitleTextAttributes: [NSAttributedString.Key: Any] = [:] { didSet { _didChange() } }
    open var subtitleTextAttributes: [NSAttributedString.Key: Any] = [:] { didSet { _didChange() } }
    open var largeSubtitleTextAttributes: [NSAttributedString.Key: Any] = [:] { didSet { _didChange() } }
    open var titlePositionAdjustment: UIOffset = .zero { didSet { _didChange() } }
    open var buttonAppearance = UIBarButtonItemAppearance(style: .plain) {
        didSet { buttonAppearance = buttonAppearance.copy(); _hook(buttonAppearance); _didChange() }
    }
    open var prominentButtonAppearance = UIBarButtonItemAppearance(style: .prominent) {
        didSet { prominentButtonAppearance = prominentButtonAppearance.copy(); _hook(prominentButtonAppearance); _didChange() }
    }
    /// The same object as `prominentButtonAppearance` (`.done` became `.prominent` in iOS 26).
    open var doneButtonAppearance: UIBarButtonItemAppearance {
        get { prominentButtonAppearance }
        set { prominentButtonAppearance = newValue }
    }
    open var backButtonAppearance = UIBarButtonItemAppearance(style: .plain) {
        didSet { backButtonAppearance = backButtonAppearance.copy(); _hook(backButtonAppearance); _didChange() }
    }

    override func _hookChildren() {
        for a in [buttonAppearance, prominentButtonAppearance, backButtonAppearance] { _hook(a) }
    }

    private var _backIndicatorImage: UIImage?
    private var _backIndicatorTransitionMaskImage: UIImage?
    open var backIndicatorImage: UIImage { _backIndicatorImage ?? _BarGlyphs.backChevron }
    open var backIndicatorTransitionMaskImage: UIImage { _backIndicatorTransitionMaskImage ?? _BarGlyphs.backChevron }
    /// Whether `setBackIndicatorImage(_:transitionMaskImage:)` set an image.
    var _hasCustomBackIndicator: Bool { _backIndicatorImage != nil }

    open func setBackIndicatorImage(_ backIndicatorImage: UIImage?, transitionMaskImage backIndicatorTransitionMaskImage: UIImage?) {
        // As on iOS, both images or neither.
        if let backIndicatorImage, let backIndicatorTransitionMaskImage {
            _backIndicatorImage = backIndicatorImage
            _backIndicatorTransitionMaskImage = backIndicatorTransitionMaskImage
        } else {
            _backIndicatorImage = nil
            _backIndicatorTransitionMaskImage = nil
        }
        _didChange()
    }

    override func _copyOwnFields(from other: UIBarAppearance) {
        super._copyOwnFields(from: other)
        guard let other = other as? UINavigationBarAppearance else { return }
        titleTextAttributes = other.titleTextAttributes
        largeTitleTextAttributes = other.largeTitleTextAttributes
        subtitleTextAttributes = other.subtitleTextAttributes
        largeSubtitleTextAttributes = other.largeSubtitleTextAttributes
        titlePositionAdjustment = other.titlePositionAdjustment
        buttonAppearance = other.buttonAppearance
        prominentButtonAppearance = other.prominentButtonAppearance
        backButtonAppearance = other.backButtonAppearance
        _backIndicatorImage = other._backIndicatorImage
        _backIndicatorTransitionMaskImage = other._backIndicatorTransitionMaskImage
    }

    // MARK: @generated stubs begin UINavigationBarAppearance
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIToolbarAppearance: UIBarAppearance {
    override class var _themeBackground: KeyPath<UITheme.Controls, UITheme.Controls.BarBackground> { \.toolbar.background }

    open var buttonAppearance = UIBarButtonItemAppearance(style: .plain) {
        didSet { buttonAppearance = buttonAppearance.copy(); _hook(buttonAppearance); _didChange() }
    }
    open var prominentButtonAppearance = UIBarButtonItemAppearance(style: .prominent) {
        didSet { prominentButtonAppearance = prominentButtonAppearance.copy(); _hook(prominentButtonAppearance); _didChange() }
    }

    override func _hookChildren() {
        for a in [buttonAppearance, prominentButtonAppearance] { _hook(a) }
    }
    /// The same object as `prominentButtonAppearance`.
    open var doneButtonAppearance: UIBarButtonItemAppearance {
        get { prominentButtonAppearance }
        set { prominentButtonAppearance = newValue }
    }

    override func _copyOwnFields(from other: UIBarAppearance) {
        super._copyOwnFields(from: other)
        guard let other = other as? UIToolbarAppearance else { return }
        buttonAppearance = other.buttonAppearance
        prominentButtonAppearance = other.prominentButtonAppearance
    }

    // MARK: @generated stubs begin UIToolbarAppearance
    // MARK: @generated stubs end
}

/// NSObject's `copy()` isn't isolated; appearances are only used on the main thread.
enum _UIBarAppearanceCopying {
    static func copy(_ object: NSObject) -> Any {
        nonisolated(unsafe) let object = object
        nonisolated(unsafe) var result: Any?
        MainActor.assumeIsolated {
            if let a = object as? UIBarAppearance { result = a.copy(with: nil) }
            else if let a = object as? UIBarButtonItemAppearance { result = a.copy(with: nil) }
        }
        return result as Any
    }
}

// MARK: - Drawing a bar's background

/// The background of a navigation bar or toolbar: color (or the default material), image and hairline.
/// It extends past the bar, behind the status bar or the home indicator.
final class _BarBackgroundView: UIView {
    private let colorView = UIView()
    private let imageView = UIImageView()
    private let shadowView = UIImageView()
    /// Whether the hairline is at the top (a toolbar) rather than the bottom (a navigation bar).
    var shadowAtTop = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        imageView.clipsToBounds = true
        addSubview(colorView)
        addSubview(imageView)
        addSubview(shadowView)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    /// Shows `appearance`.
    func apply(_ appearance: UIBarAppearance) {
        if let color = appearance.backgroundColor {
            colorView.backgroundColor = color
        } else if appearance._usesMaterial || appearance.backgroundEffect != nil {
            colorView.backgroundColor = appearance._materialColor
        } else {
            colorView.backgroundColor = nil
        }
        imageView.image = appearance.backgroundImage
        imageView.isHidden = appearance.backgroundImage == nil
        imageView.contentMode = appearance.backgroundImageContentMode
        if let image = appearance.shadowImage {
            // An empty image (`UIImage()`) hides the hairline, as on iOS.
            shadowView.image = image.size == .zero ? nil : image
            shadowView.backgroundColor = nil
            shadowView.isHidden = image.size == .zero
        } else {
            shadowView.image = nil
            shadowView.backgroundColor = appearance.shadowColor
            shadowView.isHidden = appearance.shadowColor == nil
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        colorView.frame = bounds
        imageView.frame = bounds
        let hairline = shadowView.image.map { $0.size.height } ?? 1 / max(1, UIScreen._mainScale)
        shadowView.frame = shadowAtTop
            ? CGRect(x: 0, y: -hairline, width: bounds.width, height: hairline)
            : CGRect(x: 0, y: bounds.height, width: bounds.width, height: hairline)
    }
}
