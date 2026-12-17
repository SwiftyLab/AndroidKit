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

/// A set of traits, stored by trait type (`UITraitDefinition`), so system and custom traits work alike. A trait
/// the collection doesn't hold reads as its `defaultValue` (`.unspecified` for most system traits).
open class UITraitCollection: NSObject {
    /// One trait's value, with its type, so collections can be compared and merged.
    struct _Entry {
        let trait: any UITraitDefinition.Type
        let value: Any
    }

    var _values: [ObjectIdentifier: _Entry] = [:]

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    init(_values values: [ObjectIdentifier: _Entry]) {
        _values = values
        super.init()
    }

    // MARK: Storage

    func _get<T: UITraitDefinition>(_ trait: T.Type) -> T.Value {
        guard let entry = _values[ObjectIdentifier(trait)], let value = entry.value as? T.Value else { return T.defaultValue }
        return value
    }

    func _set<T: UITraitDefinition>(_ trait: T.Type, _ value: T.Value) {
        _values[ObjectIdentifier(trait)] = _Entry(trait: trait, value: value)
    }

    /// Stores a system trait unless it's the trait's unspecified default, which `init(traitsFrom:)` and
    /// `UITraitCollection(userInterfaceStyle: .unspecified)` treat as not specified, as iOS does.
    func _setSpecified<T: UITraitDefinition>(_ trait: T.Type, _ value: T.Value) {
        if _traitValuesEqual(value, T.defaultValue) { return }
        _set(trait, value)
    }

    // MARK: System traits

    open var displayScale: CGFloat { _get(UITraitDisplayScale.self) }
    open var userInterfaceStyle: UIUserInterfaceStyle { _get(UITraitUserInterfaceStyle.self) }
    open var horizontalSizeClass: UIUserInterfaceSizeClass { _get(UITraitHorizontalSizeClass.self) }
    open var verticalSizeClass: UIUserInterfaceSizeClass { _get(UITraitVerticalSizeClass.self) }
    open var userInterfaceIdiom: UIUserInterfaceIdiom { _get(UITraitUserInterfaceIdiom.self) }
    open var layoutDirection: UITraitEnvironmentLayoutDirection { _get(UITraitLayoutDirection.self) }
    open var preferredContentSizeCategory: UIContentSizeCategory { _get(UITraitPreferredContentSizeCategory.self) }
    open var accessibilityContrast: UIAccessibilityContrast { _get(UITraitAccessibilityContrast.self) }
    open var activeAppearance: UIUserInterfaceActiveAppearance { _get(UITraitActiveAppearance.self) }
    open var displayGamut: UIDisplayGamut { _get(UITraitDisplayGamut.self) }
    open var forceTouchCapability: UIForceTouchCapability { _get(UITraitForceTouchCapability.self) }
    open var hdrHeadroomUsageLimit: UIHDRHeadroomUsageLimit { _get(UITraitHDRHeadroomUsageLimit.self) }
    open var imageDynamicRange: UIImage.DynamicRange { _get(UITraitImageDynamicRange.self) }
    open var legibilityWeight: UILegibilityWeight { _get(UITraitLegibilityWeight.self) }
    open var listEnvironment: UIListEnvironment { _get(UITraitListEnvironment.self) }
    open var navigationTitleAlignment: UINavigationItem.TitleAlignment { _get(UITraitNavigationTitleAlignment.self) }
    open var sceneCaptureState: UISceneCaptureState { _get(UITraitSceneCaptureState.self) }
    open var splitViewControllerLayoutEnvironment: UISplitViewController.LayoutEnvironment { _get(UITraitSplitViewControllerLayoutEnvironment.self) }
    open var tabAccessoryEnvironment: UITabAccessory.Environment { _get(UITraitTabAccessoryEnvironment.self) }
    open var toolbarItemPresentationSize: UINSToolbarItemPresentationSize { _get(UITraitToolbarItemPresentationSize.self) }
    open var userInterfaceLevel: UIUserInterfaceLevel { _get(UITraitUserInterfaceLevel.self) }
    public var resolvesNaturalAlignmentWithBaseWritingDirection: Bool { _get(UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self) ?? false }
    public var systemPrefersReducedResourceUsage: Bool { _get(UITraitSystemPrefersReducedResourceUsage.self) }
    public var typesettingLanguage: Locale.Language? { _get(UITraitTypesettingLanguage.self) }
    /// iPhone and iPad bars sit at the top: no vertical bar edge.
    open var verticalBarEdge: UIVerticalBarEdge { .unspecified }

    public init(displayScale scale: CGFloat) { super.init(); _setSpecified(UITraitDisplayScale.self, scale) }
    public init(userInterfaceStyle: UIUserInterfaceStyle) { super.init(); _setSpecified(UITraitUserInterfaceStyle.self, userInterfaceStyle) }
    public init(horizontalSizeClass: UIUserInterfaceSizeClass) { super.init(); _setSpecified(UITraitHorizontalSizeClass.self, horizontalSizeClass) }
    public init(verticalSizeClass: UIUserInterfaceSizeClass) { super.init(); _setSpecified(UITraitVerticalSizeClass.self, verticalSizeClass) }
    public init(userInterfaceIdiom idiom: UIUserInterfaceIdiom) { super.init(); _setSpecified(UITraitUserInterfaceIdiom.self, idiom) }
    public init(layoutDirection: UITraitEnvironmentLayoutDirection) { super.init(); _setSpecified(UITraitLayoutDirection.self, layoutDirection) }
    public init(preferredContentSizeCategory: UIContentSizeCategory) { super.init(); _setSpecified(UITraitPreferredContentSizeCategory.self, preferredContentSizeCategory) }
    public init(accessibilityContrast: UIAccessibilityContrast) { super.init(); _setSpecified(UITraitAccessibilityContrast.self, accessibilityContrast) }
    public init(activeAppearance userInterfaceActiveAppearance: UIUserInterfaceActiveAppearance) { super.init(); _setSpecified(UITraitActiveAppearance.self, userInterfaceActiveAppearance) }
    public init(displayGamut: UIDisplayGamut) { super.init(); _setSpecified(UITraitDisplayGamut.self, displayGamut) }
    public init(forceTouchCapability capability: UIForceTouchCapability) { super.init(); _setSpecified(UITraitForceTouchCapability.self, capability) }
    public init(hdrHeadroomUsageLimit: UIHDRHeadroomUsageLimit) { super.init(); _setSpecified(UITraitHDRHeadroomUsageLimit.self, hdrHeadroomUsageLimit) }
    public init(imageDynamicRange: UIImage.DynamicRange) { super.init(); _setSpecified(UITraitImageDynamicRange.self, imageDynamicRange) }
    public init(legibilityWeight: UILegibilityWeight) { super.init(); _setSpecified(UITraitLegibilityWeight.self, legibilityWeight) }
    public init(listEnvironment: UIListEnvironment) { super.init(); _setSpecified(UITraitListEnvironment.self, listEnvironment) }
    public init(sceneCaptureState: UISceneCaptureState) { super.init(); _setSpecified(UITraitSceneCaptureState.self, sceneCaptureState) }
    public init(tabAccessoryEnvironment: UITabAccessory.Environment) { super.init(); _setSpecified(UITraitTabAccessoryEnvironment.self, tabAccessoryEnvironment) }
    public init(toolbarItemPresentationSize: UINSToolbarItemPresentationSize) { super.init(); _setSpecified(UITraitToolbarItemPresentationSize.self, toolbarItemPresentationSize) }
    public init(userInterfaceLevel: UIUserInterfaceLevel) { super.init(); _setSpecified(UITraitUserInterfaceLevel.self, userInterfaceLevel) }
    public convenience init(resolvesNaturalAlignmentWithBaseWritingDirection: Bool) {
        self.init(); _set(UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self, resolvesNaturalAlignmentWithBaseWritingDirection)
    }
    public convenience init(systemPrefersReducedResourceUsage: Bool) {
        self.init(); _set(UITraitSystemPrefersReducedResourceUsage.self, systemPrefersReducedResourceUsage)
    }
    public convenience init(typesettingLanguage: Locale.Language?) {
        self.init(); _set(UITraitTypesettingLanguage.self, typesettingLanguage)
    }

    /// Later collections win for every trait they specify.
    public init(traitsFrom traitCollections: [UITraitCollection]) {
        super.init()
        for t in traitCollections { _values.merge(t._values) { _, new in new } }
    }

    // MARK: Generic traits (iOS 17)

    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value : RawRepresentable { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == CGFloat { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Double { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Int { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value == Bool { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value == CGFloat { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value == CGFloat? { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value == Double { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value == Double? { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value == Int { self.init(); _set(trait, value) }
    public convenience init<T>(_ trait: T.Type, value: T.Value) where T : UITraitDefinition, T.Value == Int? { self.init(); _set(trait, value) }

    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == CGFloat { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Double { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Int { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Bool { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat? { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double? { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int { _get(trait) }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int? { _get(trait) }

    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value : RawRepresentable { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == CGFloat { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Double { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Int { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value == Bool { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value == CGFloat { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value == CGFloat? { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value == Double { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value == Double? { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value == Int { _replacing(trait, value) }
    public func replacing<T>(_ trait: T.Type, value: T.Value) -> UITraitCollection where T : UITraitDefinition, T.Value == Int? { _replacing(trait, value) }

    private func _replacing<T: UITraitDefinition>(_ trait: T.Type, _ value: T.Value) -> UITraitCollection {
        let copy = UITraitCollection(_values: _values)
        copy._set(trait, value)
        return copy
    }

    public convenience init(mutations: UITraitCollection.TraitMutations) {
        var traits: any UIMutableTraits = _MutableTraits()
        mutations(&traits)
        self.init(_values: (traits as? _TraitStorageHolding)?._entries ?? [:])
    }

    public func modifyingTraits(_ mutations: UITraitCollection.TraitMutations) -> UITraitCollection {
        var traits: any UIMutableTraits = _MutableTraits(_entries: _values)
        mutations(&traits)
        return UITraitCollection(_values: (traits as? _TraitStorageHolding)?._entries ?? _values)
    }

    // MARK: Comparing

    /// The traits whose values differ between the two collections.
    public func changedTraits(from traitCollection: UITraitCollection?) -> [UITrait] {
        let other = traitCollection?._values ?? [:]
        var changed: [UITrait] = []
        for (key, entry) in _values {
            let otherValue = other[key]?.value ?? entry.trait._defaultValueAny
            if !_traitValuesEqual(entry.value, otherValue) { changed.append(entry.trait) }
        }
        for (key, entry) in other where _values[key] == nil {
            if !_traitValuesEqual(entry.value, entry.trait._defaultValueAny) { changed.append(entry.trait) }
        }
        return changed
    }

    /// Whether every trait `trait` specifies has the same value here.
    @discardableResult open func containsTraits(in trait: UITraitCollection?) -> Bool {
        guard let trait else { return true }
        for (key, entry) in trait._values {
            guard let mine = _values[key], _traitValuesEqual(mine.value, entry.value) else { return false }
        }
        return true
    }

    open func hasDifferentColorAppearance(comparedTo traitCollection: UITraitCollection?) -> Bool {
        let other = traitCollection ?? UITraitCollection()
        return _values.values.contains { $0.trait.affectsColorAppearance && _differs(in: $0.trait, from: other) }
            || other._values.values.contains { $0.trait.affectsColorAppearance && _differs(in: $0.trait, from: other) }
    }

    private func _differs(in trait: any UITraitDefinition.Type, from other: UITraitCollection) -> Bool {
        let key = ObjectIdentifier(trait)
        let a = _values[key]?.value ?? trait._defaultValueAny, b = other._values[key]?.value ?? trait._defaultValueAny
        return !_traitValuesEqual(a, b)
    }

    /// Whether any trait differs from `other`'s.
    func _differs(from other: UITraitCollection?) -> Bool {
        guard let other else { return true }
        if other === self { return false }
        return !changedTraits(from: other).isEmpty
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UITraitCollection else { return false }
        return !_differs(from: other)
    }

    /// From trait values (not which traits are stored), so collections `isEqual` treats as equal (one holding a
    /// trait's default, one not holding it) hash alike.
    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(userInterfaceStyle.rawValue)
        hasher.combine(horizontalSizeClass.rawValue)
        hasher.combine(verticalSizeClass.rawValue)
        hasher.combine(userInterfaceIdiom.rawValue)
        hasher.combine(displayScale)
        return hasher.finalize()
    }

    open override var description: String {
        let parts = _values.values.map { "\($0.trait.name) = \($0.value)" }.sorted()
        return "<UITraitCollection: " + parts.joined(separator: "; ") + ">"
    }

    public static var systemTraitsAffectingColorAppearance: [UITrait] {
        [UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitUserInterfaceLevel.self, UITraitActiveAppearance.self,
         UITraitTheme.self, _UITraitDeviceColors.self]
    }
    public static var systemTraitsAffectingImageLookup: [UITrait] {
        [UITraitUserInterfaceStyle.self, UITraitDisplayScale.self, UITraitAccessibilityContrast.self, UITraitLayoutDirection.self,
         UITraitUserInterfaceIdiom.self, UITraitHorizontalSizeClass.self, UITraitVerticalSizeClass.self,
         UITraitLegibilityWeight.self, UITraitDisplayGamut.self, UITraitImageDynamicRange.self]
    }
    public static var systemTraitsAffectingVerticalBarEdge: [UITrait] { [UITraitUserInterfaceIdiom.self] }

    /// For looking up images: the collection's traits.
    open var imageConfiguration: UIImage.Configuration { UIImage.Configuration(traitCollection: self) }

    // MARK: The current traits

    /// The calling thread's current traits, as on iOS: main's while UIKit lays out or draws don't reach other threads.
    static var _current: UITraitCollection? {
        get { _ThreadState.current.traits }
        set { _ThreadState.current.traits = newValue }
    }
    /// The traits UIKit is resolving colors and images for: a view's or view controller's while UIKit lays it
    /// out, draws it or tells it about trait changes, else the main screen's.
    open class var current: UITraitCollection {
        get { _current ?? UIScreen._mainTraits }
        set { _current = newValue }
    }

    open func performAsCurrent(_ actions: () -> Void) {
        let saved = UITraitCollection._current
        UITraitCollection._current = self
        defer { UITraitCollection._current = saved }
        actions()
    }

    /// The device's traits for a window of this size. Idiom and size classes follow iOS's split: a pad when the
    /// shorter side is at least 600 points, regular width from 600 points and regular height from 500. The
    /// appearance (dark mode, right-to-left) comes from the system's configuration.
    static func _device(width: CGFloat, height: CGFloat, scale: CGFloat) -> UITraitCollection {
        let appearance = _SystemEnvironment.appearance
        let settings = _AccessibilityState.settings
        let t = UITraitCollection()
        t._set(UITraitTheme.self, UITheme.current)
        let colorChanges = _SystemEnvironment.deviceColorChanges
        if colorChanges > 0 { t._set(_UITraitDeviceColors.self, colorChanges) }
        t._set(UITraitDisplayScale.self, scale)
        t._set(UITraitUserInterfaceStyle.self, appearance.isDark ? .dark : .light)
        t._set(UITraitUserInterfaceIdiom.self, min(width, height) >= 600 ? .pad : .phone)
        t._set(UITraitHorizontalSizeClass.self, width >= 600 ? .regular : .compact)
        t._set(UITraitVerticalSizeClass.self, height >= 500 ? .regular : .compact)
        t._set(UITraitLayoutDirection.self, appearance.isRightToLeft ? .rightToLeft : .leftToRight)
        t._set(UITraitPreferredContentSizeCategory.self, _AccessibilityState.contentSizeCategory)
        t._set(UITraitAccessibilityContrast.self, settings.isDarkerSystemColorsEnabled || _AccessibilityState.status.isHighContrastTextEnabled ? .high : .normal)
        t._set(UITraitLegibilityWeight.self, settings.isBoldTextEnabled ? .bold : .regular)
        t._set(UITraitUserInterfaceLevel.self, .base)
        t._set(UITraitActiveAppearance.self, .active)
        t._set(UITraitDisplayGamut.self, .SRGB)
        t._set(UITraitForceTouchCapability.self, .unavailable)
        t._set(UITraitImageDynamicRange.self, .standard)
        t._set(UITraitSceneCaptureState.self, .inactive)
        return t
    }

    // MARK: @generated stubs begin UITraitCollection
    // MARK: @generated stubs end
}

/// Compares two trait values of unknown type: equatable values by `==`, objects by identity, nil optionals as
/// equal.
func _traitValuesEqual(_ a: Any, _ b: Any) -> Bool {
    if let x = a as? any Equatable {
        return _openEquals(x, b)
    }
    let aNil = _isNilOptional(a), bNil = _isNilOptional(b)
    if aNil || bNil { return aNil && bNil }
    if type(of: a) is AnyClass, type(of: b) is AnyClass { return (a as AnyObject) === (b as AnyObject) }
    return false
}

private func _openEquals<E: Equatable>(_ a: E, _ b: Any) -> Bool {
    guard let b = b as? E else { return _isNilOptional(b) && _isNilOptional(a) }
    return a == b
}

private func _isNilOptional(_ value: Any) -> Bool {
    let mirror = Mirror(reflecting: value)
    return mirror.displayStyle == .optional && mirror.children.isEmpty
}

extension UITraitDefinition {
    /// `defaultValue`, type-erased.
    static var _defaultValueAny: Any { defaultValue }
}
