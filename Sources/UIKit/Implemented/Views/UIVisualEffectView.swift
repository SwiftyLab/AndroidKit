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

/// An effect for a `UIVisualEffectView`.
@MainActor open class UIVisualEffect: NSObject {
    public required init?(coder: NSCoder) { super.init() }
    public override init() { super.init() }

    // MARK: @generated stubs begin UIVisualEffect
    // MARK: @generated stubs end UIVisualEffect
}

/// A blur of what's behind the view, with the saturation boost and tint of iOS's materials. The blur is
/// real in both renderers: the compositor blurs the backdrop under the view's shape (`CALayer._backdropBlurRadius`).
@MainActor open class UIBlurEffect: UIVisualEffect {
    var _style: UIBlurEffect.Style = .regular

    public init(style: UIBlurEffect.Style) {
        super.init()
        _style = style
    }
    public required init?(coder: NSCoder) { super.init(coder: coder) }
    public override init() { super.init() }

    /// Blur radius (points), saturation and tint for the style in light or dark appearance.
    func _material(dark: Bool) -> (radius: CGFloat, saturation: CGFloat, tint: UIColor) {
        func white(_ w: CGFloat, _ a: CGFloat) -> UIColor { UIColor(white: w, alpha: a) }
        switch _style {
        case .extraLight: return (30, 1.8, white(0.97, 0.82))
        case .light: return (30, 1.8, white(0.97, 0.30))
        case .dark: return (20, 1.8, white(0.11, 0.73))
        case .regular: return dark ? (20, 1.8, white(0.11, 0.73)) : (30, 1.8, white(0.97, 0.30))
        case .prominent: return dark ? (20, 1.8, white(0.11, 0.82)) : (30, 1.8, white(0.97, 0.82))
        case .systemUltraThinMaterial: return dark ? _ultraThin(true) : _ultraThin(false)
        case .systemUltraThinMaterialLight: return _ultraThin(false)
        case .systemUltraThinMaterialDark: return _ultraThin(true)
        case .systemThinMaterial: return _thin(dark)
        case .systemThinMaterialLight: return _thin(false)
        case .systemThinMaterialDark: return _thin(true)
        case .systemMaterial: return _regularMaterial(dark)
        case .systemMaterialLight: return _regularMaterial(false)
        case .systemMaterialDark: return _regularMaterial(true)
        case .systemThickMaterial: return _thick(dark)
        case .systemThickMaterialLight: return _thick(false)
        case .systemThickMaterialDark: return _thick(true)
        case .systemChromeMaterial: return _chrome(dark)
        case .systemChromeMaterialLight: return _chrome(false)
        case .systemChromeMaterialDark: return _chrome(true)
        }
    }
    private func _ultraThin(_ dark: Bool) -> (CGFloat, CGFloat, UIColor) {
        dark ? (16, 1.8, UIColor(white: 0.1, alpha: 0.35)) : (16, 1.8, UIColor(white: 0.97, alpha: 0.30))
    }
    private func _thin(_ dark: Bool) -> (CGFloat, CGFloat, UIColor) {
        dark ? (20, 1.8, UIColor(white: 0.12, alpha: 0.50)) : (20, 1.8, UIColor(white: 0.97, alpha: 0.48))
    }
    private func _regularMaterial(_ dark: Bool) -> (CGFloat, CGFloat, UIColor) {
        dark ? (24, 1.8, UIColor(white: 0.12, alpha: 0.64)) : (24, 1.8, UIColor(white: 0.97, alpha: 0.62))
    }
    private func _thick(_ dark: Bool) -> (CGFloat, CGFloat, UIColor) {
        dark ? (28, 1.8, UIColor(white: 0.1, alpha: 0.80)) : (28, 1.8, UIColor(white: 0.97, alpha: 0.78))
    }
    private func _chrome(_ dark: Bool) -> (CGFloat, CGFloat, UIColor) {
        dark ? (24, 1.8, UIColor(white: 0.12, alpha: 0.72)) : (24, 1.8, UIColor(white: 0.97, alpha: 0.70))
    }

    // MARK: @generated stubs begin UIBlurEffect
    // MARK: @generated stubs end UIBlurEffect
}

/// Makes the content of a visual effect view (nested in a blur's content view) let the blur show through,
/// by the style's opacity: Android has no blend modes for the vibrant look, so content is translucent.
@MainActor open class UIVibrancyEffect: UIVisualEffect {
    var _blur: UIBlurEffect?
    var _style: UIVibrancyEffectStyle = .label

    public init(blurEffect: UIBlurEffect) {
        super.init()
        _blur = blurEffect
    }
    public init(blurEffect: UIBlurEffect, style: UIVibrancyEffectStyle) {
        super.init()
        _blur = blurEffect
        _style = style
    }
    public required init?(coder: NSCoder) { super.init(coder: coder) }
    public override init() { super.init() }

    var _opacity: CGFloat {
        switch _style {
        case .label: return 0.85
        case .secondaryLabel: return 0.6
        case .tertiaryLabel: return 0.4
        case .quaternaryLabel: return 0.28
        case .fill: return 0.35
        case .secondaryFill: return 0.25
        case .tertiaryFill: return 0.18
        case .separator: return 0.3
        }
    }

    // MARK: @generated stubs begin UIVibrancyEffect
    // MARK: @generated stubs end UIVibrancyEffect
}

/// iOS 26's Liquid Glass, approximated: a light blur with a strong saturation boost and a faint tint (the
/// `tintColor`, if set), lighter still for `.clear`. The refraction and specular edge aren't drawn.
@MainActor open class UIGlassEffect: UIVisualEffect {
    var _style: UIGlassEffect.Style = .regular
    open var isInteractive = false
    open var tintColor: UIColor?

    public init(style: UIGlassEffect.Style) {
        super.init()
        _style = style
    }
    public required init?(coder: NSCoder) { super.init(coder: coder) }
    public override init() { super.init() }

    func _material(dark: Bool) -> (radius: CGFloat, saturation: CGFloat, tint: UIColor) {
        let clear = _style == .clear
        if let tintColor {
            return (clear ? 4 : 8, 1.6, tintColor.withAlphaComponent(tintColor.cgColor.alpha * (clear ? 0.25 : 0.45)))
        }
        let base = dark ? UIColor(white: 0.08, alpha: clear ? 0.08 : 0.22) : UIColor(white: 1, alpha: clear ? 0.08 : 0.24)
        return (clear ? 4 : 8, 1.6, base)
    }

    // MARK: @generated stubs begin UIGlassEffect
    // MARK: @generated stubs end UIGlassEffect
}

/// Groups glass effect views; on Android their shapes don't merge, so it only lays out its content.
@MainActor open class UIGlassContainerEffect: UIVisualEffect {
    /// How close glass views must be to merge on iOS (stored only).
    open var spacing: CGFloat = 0

    // MARK: @generated stubs begin UIGlassContainerEffect
    // MARK: @generated stubs end UIGlassContainerEffect
}

/// A flat color over what's behind the view, with no blur.
@MainActor open class UIColorEffect: UIVisualEffect {
    var _color: UIColor?

    public convenience init(color: UIColor?) {
        self.init()
        _color = color
    }

    // MARK: @generated stubs begin UIColorEffect
    // MARK: @generated stubs end UIColorEffect
}

/// Shows its effect behind `contentView`, where subviews go. Changing `effect` in an animation block
/// animates the blur and tint in or out.
@MainActor open class UIVisualEffectView: UIView {
    private let _contentView = UIView()
    /// The material's tint, over the blurred backdrop.
    private let _tintView = UIView()
    private var _effect: UIVisualEffect?

    open var contentView: UIView { _contentView }

    open var effect: UIVisualEffect? {
        get { _effect }
        set {
            _effect = newValue
            _applyEffect()
        }
    }

    public init(effect: UIVisualEffect?) {
        super.init(frame: .zero)
        _setUp()
        self.effect = effect
    }
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }
    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    private func _setUp() {
        UIView.performWithoutAnimation {
            for v in [_tintView, _contentView] {
                v.frame = bounds
                v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                super.addSubview(v)
            }
            _tintView.isUserInteractionEnabled = false
        }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _tintView.frame = bounds
        _contentView.frame = bounds
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        UIView.performWithoutAnimation { _applyEffect() }
    }

    /// Subviews belong in `contentView`; iOS warns about adding them directly, and so they go there.
    open override func addSubview(_ view: UIView) {
        if view === _tintView || view === _contentView { super.addSubview(view) } else { _contentView.addSubview(view) }
    }

    private func _applyEffect() {
        let dark = traitCollection.userInterfaceStyle == .dark
        switch _effect {
        case let blur as UIBlurEffect:
            let m = blur._material(dark: dark)
            layer._backdropBlurRadius = m.radius
            layer._backdropSaturation = m.saturation
            _tintView.backgroundColor = m.tint
            _contentView.alpha = 1
        case let glass as UIGlassEffect:
            let m = glass._material(dark: dark)
            layer._backdropBlurRadius = m.radius
            layer._backdropSaturation = m.saturation
            _tintView.backgroundColor = m.tint
            _contentView.alpha = 1
        case let color as UIColorEffect:
            layer._backdropBlurRadius = 0
            layer._backdropSaturation = 1
            _tintView.backgroundColor = color._color ?? UIColor(white: 0, alpha: 0)
            _contentView.alpha = 1
        case let vibrancy as UIVibrancyEffect:
            layer._backdropBlurRadius = 0
            layer._backdropSaturation = 1
            _tintView.backgroundColor = UIColor(white: 0, alpha: 0)
            _contentView.alpha = vibrancy._opacity
        default:
            layer._backdropBlurRadius = 0
            layer._backdropSaturation = 1
            // Fades to clear of the old tint's color, so the change animates as a fade.
            let old = _tintView.backgroundColor ?? UIColor(white: 1, alpha: 0)
            _tintView.backgroundColor = old.withAlphaComponent(0)
            _contentView.alpha = 1
        }
    }

    // MARK: @generated stubs begin UIVisualEffectView
    // MARK: @generated stubs end UIVisualEffectView
}
