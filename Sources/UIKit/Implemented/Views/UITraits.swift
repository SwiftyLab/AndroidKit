import Foundation
import CoreGraphics
import UIKitFoundationShims
import QuartzCore
import UIKitPlatform

// iOS 17's trait system: trait definitions (system and custom), mutable traits and `traitOverrides`, trait
// change registrations, and how traits flow from the screen through window scenes, windows, view controllers
// and views. See UITraitCollection.swift for the collection itself.

// MARK: - Trait definitions

extension UITraitDefinition {
    public static var affectsColorAppearance: Bool { false }
    public static var identifier: String { String(reflecting: Self.self) }
    public static var name: String { String(describing: Self.self) }
}

extension UITraitAccessibilityContrast {
    public static var affectsColorAppearance: Bool { true }
    public static var defaultValue: UIAccessibilityContrast { .unspecified }
    public static var identifier: String { "UIKit.AccessibilityContrast" }
    public static var name: String { "accessibilityContrast" }
}

extension UITraitActiveAppearance {
    public static var affectsColorAppearance: Bool { true }
    public static var defaultValue: UIUserInterfaceActiveAppearance { .unspecified }
    public static var identifier: String { "UIKit.ActiveAppearance" }
    public static var name: String { "activeAppearance" }
}

extension UITraitDisplayGamut {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIDisplayGamut { .unspecified }
    public static var identifier: String { "UIKit.DisplayGamut" }
    public static var name: String { "displayGamut" }
}

extension UITraitDisplayScale {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: CGFloat { 0 }
    public static var identifier: String { "UIKit.DisplayScale" }
    public static var name: String { "displayScale" }
}

extension UITraitForceTouchCapability {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIForceTouchCapability { .unknown }
    public static var identifier: String { "UIKit.ForceTouchCapability" }
    public static var name: String { "forceTouchCapability" }
}

extension UITraitHDRHeadroomUsageLimit {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIHDRHeadroomUsageLimit { .unspecified }
    public static var identifier: String { "UIKit.HDRHeadroomUsageLimit" }
    public static var name: String { "headroomUsageLimit" }
}

extension UITraitHorizontalSizeClass {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIUserInterfaceSizeClass { .unspecified }
    public static var identifier: String { "UIKit.HorizontalSizeClass" }
    public static var name: String { "horizontalSizeClass" }
}

extension UITraitImageDynamicRange {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIImage.DynamicRange { .unspecified }
    public static var identifier: String { "UIKit.ImageDynamicRange" }
    public static var name: String { "imageDynamicRange" }
}

extension UITraitLayoutDirection {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UITraitEnvironmentLayoutDirection { .unspecified }
    public static var identifier: String { "UIKit.LayoutDirection" }
    public static var name: String { "layoutDirection" }
}

extension UITraitLegibilityWeight {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UILegibilityWeight { .unspecified }
    public static var identifier: String { "UIKit.LegibilityWeight" }
    public static var name: String { "legibilityWeight" }
}

extension UITraitListEnvironment {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIListEnvironment { .unspecified }
    public static var identifier: String { "UIKit.ListEnvironment" }
    public static var name: String { "listEnvironment" }
}

extension UITraitNavigationTitleAlignment {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UINavigationItem.TitleAlignment { .automatic }
    public static var identifier: String { "UIKit.NavigationTitleAlignment" }
    public static var name: String { "navigationTitleAlignment" }
}

extension UITraitPreferredContentSizeCategory {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIContentSizeCategory { .unspecified }
    public static var identifier: String { "UIKit.PreferredContentSizeCategory" }
    public static var name: String { "preferredContentSizeCategory" }
}

extension UITraitResolvesNaturalAlignmentWithBaseWritingDirection {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: Bool? { nil }
    public static var identifier: String { "UIKit.ResolvesNaturalAlignmentWithBaseWritingDirection" }
    public static var name: String { "resolvesNaturalAlignmentWithBaseWritingDirection" }
}

extension UITraitSceneCaptureState {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UISceneCaptureState { .unspecified }
    public static var identifier: String { "UIKit.SceneCaptureState" }
    public static var name: String { "sceneCaptureState" }
}

extension UITraitSplitViewControllerLayoutEnvironment {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UISplitViewController.LayoutEnvironment { .none }
    public static var identifier: String { "UIKit.SplitViewControllerLayoutEnvironment" }
    public static var name: String { "splitViewControllerLayoutEnvironment" }
}

extension UITraitSystemPrefersReducedResourceUsage {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: Bool { false }
    public static var identifier: String { "UIKit.SystemPrefersReducedResourceUsage" }
    public static var name: String { "systemPrefersReducedResourceUsage" }
}

extension UITraitTabAccessoryEnvironment {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UITabAccessory.Environment { .unspecified }
    public static var identifier: String { "UIKit.TabAccessoryEnvironment" }
    public static var name: String { "tabAccessoryEnvironment" }
}

extension UITraitToolbarItemPresentationSize {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UINSToolbarItemPresentationSize { .unspecified }
    public static var identifier: String { "UIKit.ToolbarItemPresentationSize" }
    public static var name: String { "toolbarItemPresentationSize" }
}

extension UITraitTypesettingLanguage {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: Locale.Language? { nil }
    public static var identifier: String { "UIKit.TypesettingLanguage" }
    public static var name: String { "typesettingLanguage" }
}

extension UITraitUserInterfaceIdiom {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIUserInterfaceIdiom { .unspecified }
    public static var identifier: String { "UIKit.UserInterfaceIdiom" }
    public static var name: String { "userInterfaceIdiom" }
}

extension UITraitUserInterfaceLevel {
    public static var affectsColorAppearance: Bool { true }
    public static var defaultValue: UIUserInterfaceLevel { .unspecified }
    public static var identifier: String { "UIKit.UserInterfaceLevel" }
    public static var name: String { "userInterfaceLevel" }
}

extension UITraitUserInterfaceStyle {
    public static var affectsColorAppearance: Bool { true }
    public static var defaultValue: UIUserInterfaceStyle { .unspecified }
    public static var identifier: String { "UIKit.UserInterfaceStyle" }
    public static var name: String { "userInterfaceStyle" }
}

extension UITraitVerticalSizeClass {
    public static var affectsColorAppearance: Bool { false }
    public static var defaultValue: UIUserInterfaceSizeClass { .unspecified }
    public static var identifier: String { "UIKit.VerticalSizeClass" }
    public static var name: String { "verticalSizeClass" }
}

// MARK: - Mutable traits

/// What `UIMutableTraits` conformers store: trait values by trait type.
protocol _TraitStorageHolding {
    var _entries: [ObjectIdentifier: UITraitCollection._Entry] { get }
}

/// The traits a `UITraitCollection(mutations:)` or `modifyingTraits(_:)` block edits.
struct _MutableTraits: UIMutableTraits, _TraitStorageHolding {
    var _entries: [ObjectIdentifier: UITraitCollection._Entry] = [:]

    func _get<T: UITraitDefinition>(_ trait: T.Type) -> T.Value {
        (_entries[ObjectIdentifier(trait)]?.value as? T.Value) ?? T.defaultValue
    }
    mutating func _set<T: UITraitDefinition>(_ trait: T.Type, _ value: T.Value) {
        _entries[ObjectIdentifier(trait)] = UITraitCollection._Entry(trait: trait, value: value)
    }

    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == CGFloat { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Double { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Int { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Bool { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat? { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double? { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int? { get { _get(trait) } set { _set(trait, newValue) } }}

extension UIMutableTraits {
    public var accessibilityContrast: UIAccessibilityContrast { get { self[UITraitAccessibilityContrast.self] } set { self[UITraitAccessibilityContrast.self] = newValue } }
    public var activeAppearance: UIUserInterfaceActiveAppearance { get { self[UITraitActiveAppearance.self] } set { self[UITraitActiveAppearance.self] = newValue } }
    public var displayGamut: UIDisplayGamut { get { self[UITraitDisplayGamut.self] } set { self[UITraitDisplayGamut.self] = newValue } }
    public var displayScale: CGFloat { get { self[UITraitDisplayScale.self] } set { self[UITraitDisplayScale.self] = newValue } }
    public var forceTouchCapability: UIForceTouchCapability { get { self[UITraitForceTouchCapability.self] } set { self[UITraitForceTouchCapability.self] = newValue } }
    public var headroomUsageLimit: UITraitHDRHeadroomUsageLimit.Value { get { self[UITraitHDRHeadroomUsageLimit.self] } set { self[UITraitHDRHeadroomUsageLimit.self] = newValue } }
    public var horizontalSizeClass: UIUserInterfaceSizeClass { get { self[UITraitHorizontalSizeClass.self] } set { self[UITraitHorizontalSizeClass.self] = newValue } }
    public var imageDynamicRange: UIImage.DynamicRange { get { self[UITraitImageDynamicRange.self] } set { self[UITraitImageDynamicRange.self] = newValue } }
    public var layoutDirection: UITraitEnvironmentLayoutDirection { get { self[UITraitLayoutDirection.self] } set { self[UITraitLayoutDirection.self] = newValue } }
    public var legibilityWeight: UILegibilityWeight { get { self[UITraitLegibilityWeight.self] } set { self[UITraitLegibilityWeight.self] = newValue } }
    public var listEnvironment: UIListEnvironment { get { self[UITraitListEnvironment.self] } set { self[UITraitListEnvironment.self] = newValue } }
    public var navigationTitleAlignment: UINavigationItem.TitleAlignment { get { self[UITraitNavigationTitleAlignment.self] } set { self[UITraitNavigationTitleAlignment.self] = newValue } }
    public var preferredContentSizeCategory: UIContentSizeCategory { get { self[UITraitPreferredContentSizeCategory.self] } set { self[UITraitPreferredContentSizeCategory.self] = newValue } }
    public var resolvesNaturalAlignmentWithBaseWritingDirection: Bool { get { self[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] ?? false } set { self[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] = newValue } }
    public var sceneCaptureState: UISceneCaptureState { get { self[UITraitSceneCaptureState.self] } set { self[UITraitSceneCaptureState.self] = newValue } }
    public var splitViewControllerLayoutEnvironment: UISplitViewController.LayoutEnvironment { get { self[UITraitSplitViewControllerLayoutEnvironment.self] } set { self[UITraitSplitViewControllerLayoutEnvironment.self] = newValue } }
    public var systemPrefersReducedResourceUsage: Bool { get { self[UITraitSystemPrefersReducedResourceUsage.self] } set { self[UITraitSystemPrefersReducedResourceUsage.self] = newValue } }
    public var tabAccessoryEnvironment: UITabAccessory.Environment { get { self[UITraitTabAccessoryEnvironment.self] } set { self[UITraitTabAccessoryEnvironment.self] = newValue } }
    public var toolbarItemPresentationSize: UINSToolbarItemPresentationSize { get { self[UITraitToolbarItemPresentationSize.self] } set { self[UITraitToolbarItemPresentationSize.self] = newValue } }
    public var typesettingLanguage: Locale.Language? { get { self[UITraitTypesettingLanguage.self] } set { self[UITraitTypesettingLanguage.self] = newValue } }
    public var userInterfaceIdiom: UIUserInterfaceIdiom { get { self[UITraitUserInterfaceIdiom.self] } set { self[UITraitUserInterfaceIdiom.self] = newValue } }
    public var userInterfaceLevel: UIUserInterfaceLevel { get { self[UITraitUserInterfaceLevel.self] } set { self[UITraitUserInterfaceLevel.self] = newValue } }
    public var userInterfaceStyle: UIUserInterfaceStyle { get { self[UITraitUserInterfaceStyle.self] } set { self[UITraitUserInterfaceStyle.self] = newValue } }
    public var verticalSizeClass: UIUserInterfaceSizeClass { get { self[UITraitVerticalSizeClass.self] } set { self[UITraitVerticalSizeClass.self] = newValue } }}

/// Traits an object sets for itself and everything that inherits its traits. Setting them updates the traits
/// of the object and its descendants before their next layout (or at once with `updateTraitsIfNeeded()`).
public struct UITraitOverrides: UIMutableTraits, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable, _TraitStorageHolding {
    var _entries: [ObjectIdentifier: UITraitCollection._Entry] = [:]

    init() {}

    func _get<T: UITraitDefinition>(_ trait: T.Type) -> T.Value {
        (_entries[ObjectIdentifier(trait)]?.value as? T.Value) ?? T.defaultValue
    }
    mutating func _set<T: UITraitDefinition>(_ trait: T.Type, _ value: T.Value) {
        _entries[ObjectIdentifier(trait)] = UITraitCollection._Entry(trait: trait, value: value)
    }

    /// Whether an override is set for the trait.
    public func contains(_ trait: UITrait) -> Bool { _entries[ObjectIdentifier(trait)] != nil }
    /// Removes the override for the trait, so it's inherited again.
    public mutating func remove(_ trait: UITrait) { _entries[ObjectIdentifier(trait)] = nil }

    public var description: String {
        "UITraitOverrides(" + _entries.values.map { "\($0.trait.name): \($0.value)" }.sorted().joined(separator: ", ") + ")"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: _entries.values.map { (label: Optional($0.trait.name), value: $0.value) }.sorted { ($0.label ?? "") < ($1.label ?? "") })
    }

    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == CGFloat { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Double { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Int { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Bool { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat? { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double? { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int { get { _get(trait) } set { _set(trait, newValue) } }
    public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int? { get { _get(trait) } set { _set(trait, newValue) } }
    public var accessibilityContrast: UIAccessibilityContrast { get { self[UITraitAccessibilityContrast.self] } set { self[UITraitAccessibilityContrast.self] = newValue } }
    public var activeAppearance: UIUserInterfaceActiveAppearance { get { self[UITraitActiveAppearance.self] } set { self[UITraitActiveAppearance.self] = newValue } }
    public var displayGamut: UIDisplayGamut { get { self[UITraitDisplayGamut.self] } set { self[UITraitDisplayGamut.self] = newValue } }
    public var displayScale: CGFloat { get { self[UITraitDisplayScale.self] } set { self[UITraitDisplayScale.self] = newValue } }
    public var forceTouchCapability: UIForceTouchCapability { get { self[UITraitForceTouchCapability.self] } set { self[UITraitForceTouchCapability.self] = newValue } }
    public var headroomUsageLimit: UITraitHDRHeadroomUsageLimit.Value { get { self[UITraitHDRHeadroomUsageLimit.self] } set { self[UITraitHDRHeadroomUsageLimit.self] = newValue } }
    public var horizontalSizeClass: UIUserInterfaceSizeClass { get { self[UITraitHorizontalSizeClass.self] } set { self[UITraitHorizontalSizeClass.self] = newValue } }
    public var imageDynamicRange: UIImage.DynamicRange { get { self[UITraitImageDynamicRange.self] } set { self[UITraitImageDynamicRange.self] = newValue } }
    public var layoutDirection: UITraitEnvironmentLayoutDirection { get { self[UITraitLayoutDirection.self] } set { self[UITraitLayoutDirection.self] = newValue } }
    public var legibilityWeight: UILegibilityWeight { get { self[UITraitLegibilityWeight.self] } set { self[UITraitLegibilityWeight.self] = newValue } }
    public var listEnvironment: UIListEnvironment { get { self[UITraitListEnvironment.self] } set { self[UITraitListEnvironment.self] = newValue } }
    public var navigationTitleAlignment: UINavigationItem.TitleAlignment { get { self[UITraitNavigationTitleAlignment.self] } set { self[UITraitNavigationTitleAlignment.self] = newValue } }
    public var preferredContentSizeCategory: UIContentSizeCategory { get { self[UITraitPreferredContentSizeCategory.self] } set { self[UITraitPreferredContentSizeCategory.self] = newValue } }
    public var resolvesNaturalAlignmentWithBaseWritingDirection: Bool { get { self[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] ?? false } set { self[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] = newValue } }
    public var sceneCaptureState: UISceneCaptureState { get { self[UITraitSceneCaptureState.self] } set { self[UITraitSceneCaptureState.self] = newValue } }
    public var splitViewControllerLayoutEnvironment: UISplitViewController.LayoutEnvironment { get { self[UITraitSplitViewControllerLayoutEnvironment.self] } set { self[UITraitSplitViewControllerLayoutEnvironment.self] = newValue } }
    public var systemPrefersReducedResourceUsage: Bool { get { self[UITraitSystemPrefersReducedResourceUsage.self] } set { self[UITraitSystemPrefersReducedResourceUsage.self] = newValue } }
    public var tabAccessoryEnvironment: UITabAccessory.Environment { get { self[UITraitTabAccessoryEnvironment.self] } set { self[UITraitTabAccessoryEnvironment.self] = newValue } }
    public var toolbarItemPresentationSize: UINSToolbarItemPresentationSize { get { self[UITraitToolbarItemPresentationSize.self] } set { self[UITraitToolbarItemPresentationSize.self] = newValue } }
    public var typesettingLanguage: Locale.Language? { get { self[UITraitTypesettingLanguage.self] } set { self[UITraitTypesettingLanguage.self] = newValue } }
    public var userInterfaceIdiom: UIUserInterfaceIdiom { get { self[UITraitUserInterfaceIdiom.self] } set { self[UITraitUserInterfaceIdiom.self] = newValue } }
    public var userInterfaceLevel: UIUserInterfaceLevel { get { self[UITraitUserInterfaceLevel.self] } set { self[UITraitUserInterfaceLevel.self] = newValue } }
    public var userInterfaceStyle: UIUserInterfaceStyle { get { self[UITraitUserInterfaceStyle.self] } set { self[UITraitUserInterfaceStyle.self] = newValue } }
    public var verticalSizeClass: UIUserInterfaceSizeClass { get { self[UITraitVerticalSizeClass.self] } set { self[UITraitVerticalSizeClass.self] = newValue } }}

// MARK: - Registrations

/// A `registerForTraitChanges` registration: the traits it watches and what to call.
@MainActor final class _TraitChangeRegistration: NSObject, UITraitChangeRegistration {
    let traits: Set<ObjectIdentifier>
    let fire: (UITraitCollection) -> Void

    init(traits: [UITrait], fire: @escaping (UITraitCollection) -> Void) {
        self.traits = Set(traits.map { ObjectIdentifier($0) })
        self.fire = fire
        super.init()
    }

    nonisolated func copy(with zone: NSZone? = nil) -> Any { self }
}

/// The trait state of a trait environment (view, view controller, window scene): its overrides, registrations,
/// the traits it last heard about, and the traits it resolved last (kept while its inherited traits are the
/// same object, so reading `traitCollection` doesn't make new collections).
@MainActor final class _TraitState {
    var overrides = UITraitOverrides() { didSet { version += 1 } }
    /// What a parent view controller set with `setOverrideTraitCollection(_:forChild:)`.
    var childOverride: UITraitCollection? { didSet { version += 1 } }
    var registrations: [_TraitChangeRegistration] = []
    /// The traits the environment was last told about (view controllers and scenes; views use `_reportedTraits`).
    var reported: UITraitCollection?
    private var version = 0
    private var cached: (base: UITraitCollection, style: UIUserInterfaceStyle, version: Int, result: UITraitCollection)?

    func resolve(_ base: UITraitCollection, style: UIUserInterfaceStyle) -> UITraitCollection {
        if overrides._entries.isEmpty, childOverride == nil, style == .unspecified { return base }
        if let c = cached, c.base === base, c.style == style, c.version == version { return c.result }
        var values = base._values
        if let childOverride { values.merge(childOverride._values) { _, new in new } }
        if style != .unspecified {
            values[ObjectIdentifier(UITraitUserInterfaceStyle.self)] = UITraitCollection._Entry(trait: UITraitUserInterfaceStyle.self, value: style)
        }
        values.merge(overrides._entries) { _, new in new }
        let result = UITraitCollection(_values: values)
        cached = (base, style, version, result)
        return result
    }

    func register(_ traits: [UITrait], _ fire: @escaping (UITraitCollection) -> Void) -> _TraitChangeRegistration {
        let registration = _TraitChangeRegistration(traits: traits, fire: fire)
        registrations.append(registration)
        return registration
    }

    func unregister(_ registration: any UITraitChangeRegistration) {
        registrations.removeAll { $0 === (registration as AnyObject) }
    }

    /// Calls the registrations watching any trait that changed.
    func fireRegistrations(previous: UITraitCollection, current: UITraitCollection) {
        guard !registrations.isEmpty else { return }
        let changed = Set(current.changedTraits(from: previous).map { ObjectIdentifier($0) })
        for registration in registrations where !registration.traits.isDisjoint(with: changed) {
            registration.fire(previous)
        }
    }
}

/// Target-action registrations call `perform(_:with:)` with the previous trait collection, as targets must adopt
/// `SelectorPerforming` on Android.
@MainActor private func _performTraitAction(_ target: AnyObject?, _ action: Selector, _ previous: UITraitCollection) {
    guard let performer = target as? SelectorPerforming else {
        Platforms.current?.log(.warning, "UIKit: a trait change target must adopt SelectorPerforming on Android; \(action) wasn't sent")
        return
    }
    performer.perform(action, with: previous)
}

// MARK: - Views

extension UIView {
    var _madeTraitState: _TraitState {
        if let state = _traitState { return state }
        let state = _TraitState()
        _traitState = state
        return state
    }

    /// The traits the view inherits: its view controller's when it's one's view, else its superview's, else (a
    /// window) its scene's or screen's.
    var _inheritedTraitCollection: UITraitCollection {
        if let vc = _viewController { return vc.traitCollection }
        if let superview { return superview.traitCollection }
        if let window = self as? UIWindow { return window.windowScene?.traitCollection ?? window.screen.traitCollection }
        return UIScreen.main.traitCollection
    }

    var _resolvedTraitCollection: UITraitCollection {
        let base = _inheritedTraitCollection
        guard let state = _traitState else {
            guard overrideUserInterfaceStyle != .unspecified else { return base }
            return _madeTraitState.resolve(base, style: overrideUserInterfaceStyle)
        }
        return state.resolve(base, style: overrideUserInterfaceStyle)
    }

    @preconcurrency @MainActor public var traitOverrides: UITraitOverrides {
        get { _traitState?.overrides ?? UITraitOverrides() }
        set {
            _madeTraitState.overrides = newValue
            _TraitChanges.setNeedsUpdate()
            setNeedsLayout()
        }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges(_ traits: [UITrait], action: Selector) -> any UITraitChangeRegistration {
        _madeTraitState.register(traits) { [weak self] previous in _performTraitAction(self, action, previous) }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges<TraitEnvironment>(_ traits: [UITrait], handler: @escaping UIView.TraitChangeHandler<TraitEnvironment>) -> any UITraitChangeRegistration where TraitEnvironment : UITraitEnvironment {
        _madeTraitState.register(traits) { [weak self] previous in
            if let environment = self as? TraitEnvironment { handler(environment, previous) }
        }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges(_ traits: [UITrait], target: Any, action: Selector) -> any UITraitChangeRegistration {
        let target = target as AnyObject
        return _madeTraitState.register(traits) { [weak target] previous in _performTraitAction(target, action, previous) }
    }

    @preconcurrency @MainActor public func unregisterForTraitChanges(_ registration: any UITraitChangeRegistration) {
        _traitState?.unregister(registration)
    }

    /// Applies pending trait changes (from `traitOverrides`) to the view and its subviews now.
    public func updateTraitsIfNeeded() {
        _TraitChanges.visit(self, nil)
    }

    /// The view's traits changed from `previous`: tells it (and its registrations), and re-resolves dynamic colors
    /// when the color appearance changed.
    func _traitsDidChange(from previous: UITraitCollection, to current: UITraitCollection) {
        _Appearance.traitsChanged(self, from: previous, to: current)
        // Text styles have the theme's sizes.
        if let view = self as? any _ContentSizeCategoryAdjustingView, current.theme != previous.theme {
            view._adjustFontForContentSizeCategory()
        }
        current.performAsCurrent {
            traitCollectionDidChange(previous)
            _traitState?.fireRegistrations(previous: previous, current: current)
        }
        if current.hasDifferentColorAppearance(comparedTo: previous) {
            if let color = backgroundColor { _withoutAppearanceTracking { backgroundColor = color } }
            setNeedsDisplay()
        }
    }
}

// MARK: - View controllers

extension UIViewController {
    var _madeTraitState: _TraitState {
        if let state = _traitState { return state }
        let state = _TraitState()
        _traitState = state
        return state
    }

    /// A child's traits come from its parent (with what the parent overrides for it), a presented controller's
    /// from its presentation controller (the presenter's, with the presentation's `overrideTraitCollection`),
    /// a root view controller's from where its view is, else the screen's.
    var _resolvedTraitCollection: UITraitCollection {
        let base: UITraitCollection
        if let parent { base = parent.traitCollection }
        else if let pc = _presentation.active, pc.presentedViewController === self, _presentation.presenting != nil {
            base = pc.traitCollection
        }
        else if let superview = viewIfLoaded?.superview { base = superview.traitCollection }
        else if let presenting = presentingViewController { base = presenting.traitCollection }
        else { base = UIScreen.main.traitCollection }
        guard let state = _traitState else {
            guard overrideUserInterfaceStyle != .unspecified else { return base }
            return _madeTraitState.resolve(base, style: overrideUserInterfaceStyle)
        }
        return state.resolve(base, style: overrideUserInterfaceStyle)
    }

    @preconcurrency @MainActor public var traitOverrides: UITraitOverrides {
        get { _traitState?.overrides ?? UITraitOverrides() }
        set {
            _madeTraitState.overrides = newValue
            _TraitChanges.setNeedsUpdate()
            viewIfLoaded?.setNeedsLayout()
        }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges(_ traits: [UITrait], action: Selector) -> any UITraitChangeRegistration {
        _madeTraitState.register(traits) { [weak self] previous in _performTraitAction(self, action, previous) }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges<TraitEnvironment>(_ traits: [UITrait], handler: @escaping UIViewController.TraitChangeHandler<TraitEnvironment>) -> any UITraitChangeRegistration where TraitEnvironment : UITraitEnvironment {
        _madeTraitState.register(traits) { [weak self] previous in
            if let environment = self as? TraitEnvironment { handler(environment, previous) }
        }
    }

    @discardableResult @preconcurrency @MainActor public func registerForTraitChanges(_ traits: [UITrait], target: Any, action: Selector) -> any UITraitChangeRegistration {
        let target = target as AnyObject
        return _madeTraitState.register(traits) { [weak target] previous in _performTraitAction(target, action, previous) }
    }

    @preconcurrency @MainActor public func unregisterForTraitChanges(_ registration: any UITraitChangeRegistration) {
        _traitState?.unregister(registration)
    }

    /// Applies pending trait changes to the view controller and its view's tree now.
    public func updateTraitsIfNeeded() {
        if let view = viewIfLoaded { _TraitChanges.visit(view, nil) } else { _TraitChanges.check(self, nil) }
    }
}

// MARK: - Propagation

/// Tells views, view controllers and window scenes when their traits change: when the screen's traits change
/// (rotation, dark mode, text size), when `traitOverrides` or `overrideUserInterfaceStyle` change (before the
/// next frame), and when a view comes into a window with traits it hasn't heard about.
@MainActor enum _TraitChanges {
    private static var updateScheduled = false

    /// The screen's traits changed from `previous`.
    static func notify(from previous: UITraitCollection) {
        guard UIScreen.main.traitCollection._differs(from: previous) else { return }
        updateAll(fallback: previous)
    }

    /// Some trait source changed: update everything before the next frame.
    static func setNeedsUpdate() {
        guard !updateScheduled else { return }
        updateScheduled = true
        Platforms_requestFrame()
        DispatchQueue.main.async { flushIfNeeded() }
    }

    /// Runs a pending update (UIKit calls it at the start of each frame).
    static func flushIfNeeded() {
        guard updateScheduled else { return }
        updateScheduled = false
        updateAll(fallback: nil)
    }

    static func updateAll(fallback previous: UITraitCollection?) {
        guard let app = UIApplication._shared else { return }
        for scene in app._scenes {
            guard let scene = scene as? UIWindowScene else { continue }
            scene._checkTraits(fallback: previous)
        }
        for window in app._windows { visit(window, previous) }
    }

    /// Checks a view and its subviews (and their view controllers). Views that never heard about their traits
    /// hear `fallback` as the previous ones, if given.
    static func visit(_ view: UIView, _ fallback: UITraitCollection?) {
        // A view controller hears before its view, as on iOS.
        if let vc = view._viewController { check(vc, view._reportedTraits ?? fallback) }
        let current = view.traitCollection
        let before = view._reportedTraits ?? fallback
        view._reportedTraits = current
        if let before, current._differs(from: before) { view._traitsDidChange(from: before, to: current) }
        for subview in view.subviews { visit(subview, fallback) }
    }

    static func check(_ vc: UIViewController, _ fallback: UITraitCollection?) {
        // A presentation controller hears before the controller it presents.
        if let pc = vc._presentation.active, pc.presentedViewController === vc, vc._presentation.presenting != nil {
            let current = pc.traitCollection
            if let before = pc._reportedTraits, current._differs(from: before) {
                pc._reportedTraits = current
                current.performAsCurrent {
                    pc.traitCollectionDidChange(before)
                    pc._traitState?.fireRegistrations(previous: before, current: current)
                }
            } else {
                pc._reportedTraits = current
            }
        }
        let state = vc._madeTraitState
        let current = vc.traitCollection
        let before = state.reported ?? fallback
        state.reported = current
        guard let before, current._differs(from: before) else { return }
        current.performAsCurrent {
            vc.traitCollectionDidChange(before)
            state.fireRegistrations(previous: before, current: current)
        }
    }

    /// A view moved into a window with `current` traits: tells it (and its view controller) if they differ from
    /// what it last heard.
    static func report(_ view: UIView, _ current: UITraitCollection) {
        if let vc = view._viewController { check(vc, view._reportedTraits) }
        guard let previous = view._reportedTraits else {
            view._reportedTraits = current
            // Its colors were worked out with the screen's traits, which a sheet's or a dark window's aren't.
            if current.hasDifferentColorAppearance(comparedTo: UIScreen.main.traitCollection) {
                if let color = view.backgroundColor { view._withoutAppearanceTracking { view.backgroundColor = color } }
                view.setNeedsDisplay()
            }
            return
        }
        guard current._differs(from: previous) else { return }
        view._reportedTraits = current
        view._traitsDidChange(from: previous, to: current)
    }
}

@MainActor private func Platforms_requestFrame() {
    _AppHost.current?.platform.requestFrame()
}
