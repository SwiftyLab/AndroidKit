// More environment values: system settings Android reports, and values views set for the views inside them.
import UIKit

private struct _AllowsTighteningKey: EnvironmentKey { static let defaultValue = false }
private struct _AppearsActiveKey: EnvironmentKey { static let defaultValue = true }
private struct _BackgroundMaterialKey: EnvironmentKey { static let defaultValue: Material? = nil }
private struct _ContentTransitionKey: EnvironmentKey { static let defaultValue = ContentTransition.identity }
private struct _ContentTransitionDrawingGroupKey: EnvironmentKey { static let defaultValue = false }
private struct _DefaultMinListHeaderHeightKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }
private struct _HeaderProminenceKey: EnvironmentKey { static let defaultValue = Prominence.standard }
private struct _FocusEffectEnabledKey: EnvironmentKey { static let defaultValue = true }
private struct _HoverEffectEnabledKey: EnvironmentKey { static let defaultValue = true }
private struct _LuminanceReducedKey: EnvironmentKey { static let defaultValue = false }
private struct _SceneCapturedKey: EnvironmentKey { static let defaultValue = false }
private struct _MenuIndicatorVisibilityKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
private struct _MenuOrderKey: EnvironmentKey { static let defaultValue = MenuOrder.automatic }
private struct _OverlayArrangementZIndexKey: EnvironmentKey { static let defaultValue = 0 }
private struct _SymbolRenderingModeKey: EnvironmentKey { static let defaultValue: SymbolRenderingMode? = nil }
private struct _SymbolVariantsKey: EnvironmentKey { static let defaultValue = SymbolVariants.none }
private struct _ReducedResourceUsageKey: EnvironmentKey { static let defaultValue = false }
private struct _CrossFadeTransitionsKey: EnvironmentKey { static let defaultValue: Bool? = nil }
private struct _ButtonRepeatBehaviorKey: EnvironmentKey { static let defaultValue = ButtonRepeatBehavior.automatic }
private struct _NavigationLinkIndicatorKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
private struct _KeyboardShortcutKey: EnvironmentKey { static let defaultValue: KeyboardShortcut? = nil }

extension EnvironmentValues {
    // System settings.

    /// Whether Assistive Access is on. Android has no such mode.
    public var accessibilityAssistiveAccessEnabled: Bool { false }
    /// Whether people asked to dim flashing lights in video. Android has no such setting.
    public var accessibilityDimFlashingLights: Bool { false }
    /// Whether the large content viewer is on. Android has no large content viewer.
    public var accessibilityLargeContentViewerEnabled: Bool { false }
    /// Whether animated images should play.
    public var accessibilityPlayAnimatedImages: Bool { true }
    /// Whether people prefer cross-fades to sliding transitions: true when Android's remove-animations setting is on.
    public var accessibilityPrefersCrossFadeTransitions: Bool {
        get { self[_CrossFadeTransitionsKey.self] ?? MainActor.assumeIsolated { UIAccessibility.prefersCrossFadeTransitions } }
        set { self[_CrossFadeTransitionsKey.self] = newValue }
    }
    /// Whether quick actions are on (watchOS). Always false here.
    public var accessibilityQuickActionsEnabled: Bool { false }
    /// Whether people asked for fewer highlighting effects. Android has no such setting.
    public var accessibilityReduceHighlightingEffects: Bool { false }
    /// Whether people asked for borders around controls. Android has no such setting.
    public var accessibilityShowBorders: Bool { false }
    @available(*, deprecated, renamed: "accessibilityShowBorders")
    public var accessibilityShowButtonShapes: Bool { MainActor.assumeIsolated { UIAccessibility.buttonShapesEnabled } }
    /// Whether Face ID or a passcode can be used. Android apps always may ask for the screen lock.
    public var isUserAuthenticationEnabled: Bool { true }
    /// Whether the system wants apps to use less power and memory, as in battery saver.
    public var systemPrefersReducedResourceUsage: Bool {
        get { self[_ReducedResourceUsageKey.self] }
        set { self[_ReducedResourceUsageKey.self] = newValue }
    }
    /// Whether the window is the active one. Android shows one window at a time, so it is.
    public var appearsActive: Bool {
        get { self[_AppearsActiveKey.self] }
        set { self[_AppearsActiveKey.self] = newValue }
    }
    /// Whether the display is dimmed (always-on displays). Always false here unless set.
    public var isLuminanceReduced: Bool {
        get { self[_LuminanceReducedKey.self] }
        set { self[_LuminanceReducedKey.self] = newValue }
    }
    /// Whether the screen is being recorded or mirrored. AndroidKit can't tell, so it is false unless set.
    public var isSceneCaptured: Bool {
        get { self[_SceneCapturedKey.self] }
        set { self[_SceneCapturedKey.self] = newValue }
    }

    // Values set by modifiers.

    public var allowsTightening: Bool {
        get { self[_AllowsTighteningKey.self] }
        set { self[_AllowsTighteningKey.self] = newValue }
    }
    public var backgroundMaterial: Material? {
        get { self[_BackgroundMaterialKey.self] }
        set { self[_BackgroundMaterialKey.self] = newValue }
    }
    public var contentTransition: ContentTransition {
        get { self[_ContentTransitionKey.self] }
        set { self[_ContentTransitionKey.self] = newValue }
    }
    public var contentTransitionAddsDrawingGroup: Bool {
        get { self[_ContentTransitionDrawingGroupKey.self] }
        set { self[_ContentTransitionDrawingGroupKey.self] = newValue }
    }
    public var defaultMinListHeaderHeight: CGFloat? {
        get { self[_DefaultMinListHeaderHeightKey.self] }
        set { self[_DefaultMinListHeaderHeightKey.self] = newValue }
    }
    public var headerProminence: Prominence {
        get { self[_HeaderProminenceKey.self] }
        set { self[_HeaderProminenceKey.self] = newValue }
    }
    public var isFocusEffectEnabled: Bool {
        get { self[_FocusEffectEnabledKey.self] }
        set { self[_FocusEffectEnabledKey.self] = newValue }
    }
    public var isHoverEffectEnabled: Bool {
        get { self[_HoverEffectEnabledKey.self] }
        set { self[_HoverEffectEnabledKey.self] = newValue }
    }
    public var menuIndicatorVisibility: Visibility {
        get { self[_MenuIndicatorVisibilityKey.self] }
        set { self[_MenuIndicatorVisibilityKey.self] = newValue }
    }
    public var menuOrder: MenuOrder {
        get { self[_MenuOrderKey.self] }
        set { self[_MenuOrderKey.self] = newValue }
    }
    public var overlayArrangementZIndex: Int {
        get { self[_OverlayArrangementZIndexKey.self] }
        set { self[_OverlayArrangementZIndexKey.self] = newValue }
    }
    public var symbolRenderingMode: SymbolRenderingMode? {
        get { self[_SymbolRenderingModeKey.self] }
        set { self[_SymbolRenderingModeKey.self] = newValue }
    }
    public var symbolVariants: SymbolVariants {
        get { self[_SymbolVariantsKey.self] }
        set { self[_SymbolVariantsKey.self] = newValue }
    }
    public var buttonRepeatBehavior: ButtonRepeatBehavior { self[_ButtonRepeatBehaviorKey.self] }
    var _buttonRepeatBehavior: ButtonRepeatBehavior {
        get { self[_ButtonRepeatBehaviorKey.self] }
        set { self[_ButtonRepeatBehaviorKey.self] = newValue }
    }
    public var navigationLinkIndicatorVisibility: Visibility { self[_NavigationLinkIndicatorKey.self] }
    /// The keyboard shortcut `keyboardShortcut(_:)` gives the buttons inside.
    public var keyboardShortcut: KeyboardShortcut? { self[_KeyboardShortcutKey.self] }
    var _keyboardShortcut: KeyboardShortcut? {
        get { self[_KeyboardShortcutKey.self] }
        set { self[_KeyboardShortcutKey.self] = newValue }
    }
    /// Whether the tab bar shows tab sections. AndroidKit's tab bars don't.
    public var isTabBarShowingSections: Bool { false }
    /// Whether a tab view can show as a sidebar. AndroidKit's tab views can't.
    public var isTabViewSidebarAvailable: Bool { false }

    // Scroll views.

    public var horizontalScrollIndicatorVisibility: ScrollIndicatorVisibility {
        get { scrollIndicators }
        set { scrollIndicators = newValue }
    }
    public var verticalScrollIndicatorVisibility: ScrollIndicatorVisibility {
        get { scrollIndicators }
        set { scrollIndicators = newValue }
    }
    public var horizontalScrollBounceBehavior: ScrollBounceBehavior {
        get { scrollBounce }
        set { scrollBounce = newValue }
    }
    public var verticalScrollBounceBehavior: ScrollBounceBehavior {
        get { scrollBounce }
        set { scrollBounce = newValue }
    }
    public var scrollDismissesKeyboardMode: ScrollDismissesKeyboardMode {
        get { scrollDismissesKeyboard }
        set { scrollDismissesKeyboard = newValue }
    }

    @available(*, deprecated, message: "Use autocorrectionDisabled instead.")
    public var disableAutocorrection: Bool? {
        get { _autocorrection }
        set { _autocorrection = newValue }
    }
}

extension View {
    /// Sets the environment's navigation-link chevron visibility. AndroidKit's rows show their chevron as UIKit does.
    public func navigationLinkIndicatorVisibility(_ visibility: Visibility) -> some View {
        environment(\._navigationLinkIndicatorVisibility, visibility)
    }
}

extension EnvironmentValues {
    var _navigationLinkIndicatorVisibility: Visibility {
        get { self[_NavigationLinkIndicatorKey.self] }
        set { self[_NavigationLinkIndicatorKey.self] = newValue }
    }
}
