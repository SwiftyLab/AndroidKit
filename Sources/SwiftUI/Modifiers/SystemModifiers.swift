// Modifiers for system features: haptic feedback, hover, help text, and the settings that views pass down to
// the controls inside them (badge prominence, button sizing, toolbar title alignment, text options). The settings
// are kept in the environment, where views and the app read them, even where AndroidKit's controls don't draw
// them differently; docs/frameworks/swiftui.md says which.
import Foundation
import UIKit

// MARK: Environment values

struct _BadgeProminenceKey: EnvironmentKey { static var defaultValue: BadgeProminence { .standard } }
struct _BackgroundProminenceKey: EnvironmentKey { static var defaultValue: BackgroundProminence { .standard } }
struct _ButtonSizingKey: EnvironmentKey { static var defaultValue: ButtonSizing { .automatic } }
struct _LineHeightKey: EnvironmentKey { static var defaultValue: AttributedString.LineHeight? { nil } }
struct _MaterialActiveAppearanceKey: EnvironmentKey { static var defaultValue: MaterialActiveAppearance { .automatic } }
struct _SpringLoadingBehaviorKey: EnvironmentKey { static var defaultValue: SpringLoadingBehavior { .automatic } }
struct _SymbolColorRenderingModeKey: EnvironmentKey { static var defaultValue: SymbolColorRenderingMode? { nil } }
struct _SymbolVariableValueModeKey: EnvironmentKey { static var defaultValue: SymbolVariableValueMode? { nil } }
struct _TextSelectionAffinityKey: EnvironmentKey { static var defaultValue: TextSelectionAffinity { .automatic } }
struct _ToolbarTitleAlignmentKey: EnvironmentKey { static var defaultValue: ToolbarTitleAlignment { .automatic } }
struct _AllowedDynamicRangeKey: EnvironmentKey { static var defaultValue: Image.DynamicRange? { nil } }
struct _WritingToolsBehaviorKey: EnvironmentKey { static var defaultValue: WritingToolsBehavior? { nil } }
struct _SidebarRowSizeKey: EnvironmentKey { static var defaultValue: SidebarRowSize { .medium } }
struct _SplitArrangementAxisKey: EnvironmentKey { static var defaultValue: Axis? { nil } }
struct _RefreshActionKey: EnvironmentKey { static var defaultValue: RefreshAction? { nil } }
struct _ListItemTintKey: EnvironmentKey { static var defaultValue: ListItemTint? { nil } }
struct _ContainerShapeKey: EnvironmentKey { static var defaultValue: AnyShape? { nil } }
struct _TextAlignmentStrategyKey: EnvironmentKey { static var defaultValue: Text.AlignmentStrategy { .default } }
struct _WritingDirectionStrategyKey: EnvironmentKey { static var defaultValue: Text.WritingDirectionStrategy { .default } }
struct _TypesettingLanguageKey: EnvironmentKey { static var defaultValue: TypesettingLanguage { .automatic } }
struct _HoverEffectsEnabledKey: EnvironmentKey { static var defaultValue: Bool { true } }
struct _SearchDictationBehaviorKey: EnvironmentKey { static var defaultValue: TextInputDictationBehavior { .automatic } }
struct _PaletteSelectionEffectKey: EnvironmentKey { static var defaultValue: PaletteSelectionEffect { .automatic } }

extension EnvironmentValues {
    /// How much badges inside stand out. AndroidKit's badges look the same at every prominence.
    public var badgeProminence: BadgeProminence {
        get { self[_BadgeProminenceKey.self] }
        set { self[_BadgeProminenceKey.self] = newValue }
    }

    /// How much the background views inside are drawn on stands out.
    public var backgroundProminence: BackgroundProminence {
        get { self[_BackgroundProminenceKey.self] }
        set { self[_BackgroundProminenceKey.self] = newValue }
    }

    /// How buttons inside size themselves, as `buttonSizing(_:)` sets it.
    public var buttonSizing: ButtonSizing { self[_ButtonSizingKey.self] }

    /// The line height for text inside, as `lineHeight(_:)` sets it.
    public var lineHeight: AttributedString.LineHeight? {
        get { self[_LineHeightKey.self] }
        set { self[_LineHeightKey.self] = newValue }
    }

    public var materialActiveAppearance: MaterialActiveAppearance {
        get { self[_MaterialActiveAppearanceKey.self] }
        set { self[_MaterialActiveAppearanceKey.self] = newValue }
    }

    /// Whether views inside activate when something dragged is held over them, as `springLoadingBehavior(_:)` sets it.
    public var springLoadingBehavior: SpringLoadingBehavior { self[_SpringLoadingBehaviorKey.self] }

    public var symbolColorRenderingMode: SymbolColorRenderingMode? {
        get { self[_SymbolColorRenderingModeKey.self] }
        set { self[_SymbolColorRenderingModeKey.self] = newValue }
    }

    public var symbolVariableValueMode: SymbolVariableValueMode? {
        get { self[_SymbolVariableValueModeKey.self] }
        set { self[_SymbolVariableValueModeKey.self] = newValue }
    }

    public var textSelectionAffinity: TextSelectionAffinity {
        get { self[_TextSelectionAffinityKey.self] }
        set { self[_TextSelectionAffinityKey.self] = newValue }
    }

    /// Where the navigation bar puts its title. AndroidKit's bars put it where the theme does.
    public var toolbarTitleAlignment: ToolbarTitleAlignment {
        get { self[_ToolbarTitleAlignmentKey.self] }
        set { self[_ToolbarTitleAlignmentKey.self] = newValue }
    }

    /// The dynamic range images inside may use; nil for the image's own. Android shows images in standard range.
    public var allowedDynamicRange: Image.DynamicRange? {
        get { self[_AllowedDynamicRangeKey.self] }
        set { self[_AllowedDynamicRangeKey.self] = newValue }
    }

    /// The Writing Tools behavior of text inside, as `writingToolsBehavior(_:)` sets it.
    public var writingToolsBehavior: WritingToolsBehavior? { self[_WritingToolsBehaviorKey.self] }

    /// The size of rows in a sidebar list.
    public var sidebarRowSize: SidebarRowSize {
        get { self[_SidebarRowSizeKey.self] }
        set { self[_SidebarRowSizeKey.self] = newValue }
    }

    public var splitArrangementAxis: Axis? {
        get { self[_SplitArrangementAxisKey.self] }
        set { self[_SplitArrangementAxisKey.self] = newValue }
    }

    /// The action `refreshable(action:)` set on a view around this one, which a view inside may run.
    public var refresh: RefreshAction? { self[_RefreshActionKey.self] }

    /// The app's undo manager: one for the whole app on Android, as it has one window scene.
    public var undoManager: UndoManager? { _sharedUndoManager }

    var _refresh: RefreshAction? {
        get { self[_RefreshActionKey.self] }
        set { self[_RefreshActionKey.self] = newValue }
    }

    var _listItemTint: ListItemTint? {
        get { self[_ListItemTintKey.self] }
        set { self[_ListItemTintKey.self] = newValue }
    }

    var _containerShape: AnyShape? {
        get { self[_ContainerShapeKey.self] }
        set { self[_ContainerShapeKey.self] = newValue }
    }
}

nonisolated(unsafe) private let _sharedUndoManager = UndoManager()

/// Refreshes a view's content: what `refreshable(action:)` gives the views inside it as `refresh`.
public struct RefreshAction: Sendable {
    let action: @Sendable () async -> Void

    public func callAsFunction() async { await action() }
}

// MARK: Settings for the views inside

nonisolated extension View {
    public func badgeProminence(_ prominence: BadgeProminence) -> some View { environment(\.badgeProminence, prominence) }

    /// How buttons inside size themselves. AndroidKit's buttons size to their content whatever it says.
    public func buttonSizing(_ sizing: ButtonSizing) -> some View { transformEnvironment(\.self) { $0[_ButtonSizingKey.self] = sizing } }

    /// The line height of text inside, kept in the environment. AndroidKit's text keeps its font's line height.
    public func lineHeight(_ lineHeight: AttributedString.LineHeight?) -> some View { environment(\.lineHeight, lineHeight) }

    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some View {
        environment(\.materialActiveAppearance, appearance)
    }

    public func springLoadingBehavior(_ behavior: SpringLoadingBehavior) -> some View {
        transformEnvironment(\.self) { $0[_SpringLoadingBehaviorKey.self] = behavior }
    }

    /// How symbols inside draw their colors. AndroidKit draws them flat.
    public func symbolColorRenderingMode(_ mode: SymbolColorRenderingMode?) -> some View { environment(\.symbolColorRenderingMode, mode) }

    public func symbolVariableValueMode(_ mode: SymbolVariableValueMode?) -> some View { environment(\.symbolVariableValueMode, mode) }

    public func textSelectionAffinity(_ affinity: TextSelectionAffinity) -> some View { environment(\.textSelectionAffinity, affinity) }

    public func toolbarTitleAlignment(_ alignment: ToolbarTitleAlignment) -> some View { environment(\.toolbarTitleAlignment, alignment) }

    public func allowedDynamicRange(_ range: Image.DynamicRange?) -> some View { environment(\.allowedDynamicRange, range) }

    /// The Writing Tools behavior of text inside. Writing Tools are an Apple Intelligence feature: Android's text
    /// views offer none, so this only sets the environment value.
    public func writingToolsBehavior(_ behavior: WritingToolsBehavior) -> some View {
        transformEnvironment(\.self) { $0[_WritingToolsBehaviorKey.self] = behavior }
    }

    /// The tint of list rows' content inside.
    public func listItemTint(_ tint: ListItemTint?) -> some View { transformEnvironment(\.self) { $0._listItemTint = tint } }

    public func listItemTint(_ tint: Color?) -> some View { listItemTint(tint.map { ListItemTint.fixed($0) }) }

    /// The shape container-relative shapes inside take, such as `ConcentricRectangle`.
    public func containerShape<T: InsettableShape>(_ shape: T) -> some View { transformEnvironment(\.self) { $0._containerShape = AnyShape(shape) } }

    public func containerShape(_ shape: some RoundedRectangularShape) -> some View {
        transformEnvironment(\.self) { $0._containerShape = AnyShape(shape) }
    }

    public func multilineTextAlignment(strategy: Text.AlignmentStrategy) -> some View {
        transformEnvironment(\.self) { $0[_TextAlignmentStrategyKey.self] = strategy }
    }

    public func writingDirection(strategy: Text.WritingDirectionStrategy) -> some View {
        transformEnvironment(\.self) { $0[_WritingDirectionStrategyKey.self] = strategy }
    }

    /// The language text inside is laid out for. Android's text lays out by the text's own script.
    public func typesettingLanguage(_ language: TypesettingLanguage, isEnabled: Bool = true) -> some View {
        transformEnvironment(\.self) { if isEnabled { $0[_TypesettingLanguageKey.self] = language } }
    }

    public func typesettingLanguage(_ language: Locale.Language, isEnabled: Bool = true) -> some View {
        typesettingLanguage(.explicit(language), isEnabled: isEnabled)
    }

    /// How the search field's dictation works. Android's keyboards bring their own voice input.
    public func searchDictationBehavior(_ dictationBehavior: TextInputDictationBehavior) -> some View {
        transformEnvironment(\.self) { $0[_SearchDictationBehaviorKey.self] = dictationBehavior }
    }

    public func paletteSelectionEffect(_ effect: PaletteSelectionEffect) -> some View {
        transformEnvironment(\.self) { $0[_PaletteSelectionEffectKey.self] = effect }
    }
}

// MARK: Haptic feedback

extension SensoryFeedback {
    /// Plays the feedback with UIKit's feedback generators, which use Android's haptics.
    @MainActor func _play() {
        switch raw {
        case 0: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case 1: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case 2: UINotificationFeedbackGenerator().notificationOccurred(.error)
        case 3, 4, 5, 8, 9: UISelectionFeedbackGenerator().selectionChanged()
        case 6: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case 7: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        default: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }
}

extension View {
    /// Plays `feedback` each time `trigger` changes and `condition` holds for its old and new values.
    public func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T, condition: @escaping (T, T) -> Bool) -> some View {
        onChange(of: trigger) { old, new in
            if condition(old, new) { MainActor.assumeIsolated { feedback._play() } }
        }
    }

    /// Plays the feedback the closure gives each time `trigger` changes, if it gives one.
    public func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping () -> SensoryFeedback?) -> some View {
        onChange(of: trigger) { _, _ in
            if let chosen = feedback() { MainActor.assumeIsolated { chosen._play() } }
        }
    }

    /// Plays the feedback the closure gives for the old and new values each time `trigger` changes, if it gives one.
    public func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping (T, T) -> SensoryFeedback?) -> some View {
        onChange(of: trigger) { old, new in
            if let chosen = feedback(old, new) { MainActor.assumeIsolated { chosen._play() } }
        }
    }
}

// MARK: Pointers, keyboards and help

nonisolated extension View {
    /// Runs `action` as a pointer (a mouse, or a stylus hovering) moves over the view, with its location in the
    /// view, and with `.ended` when it leaves. The location is always in the view's own coordinates.
    public func onContinuousHover(coordinateSpace: some CoordinateSpaceProtocol = .local, perform action: @escaping (HoverPhase) -> Void) -> some View {
        modifier(_GestureModifier {
            [UIHoverGestureRecognizer { recognizer in
                switch recognizer.state {
                case .began, .changed: action(.active(recognizer.location(in: recognizer.view)))
                case .ended, .cancelled, .failed: action(.ended)
                default: break
                }
            }]
        })
    }

    public func onContinuousHover(coordinateSpace: CoordinateSpace = .local, perform action: @escaping (HoverPhase) -> Void) -> some View {
        onContinuousHover(coordinateSpace: LocalCoordinateSpace.local, perform: action)
    }

    /// The text a keyboard user types to select the view in a list. Android's lists have no type-to-select.
    public func typeSelectEquivalent(_ text: Text?) -> some View { self }

    public func typeSelectEquivalent(_ stringKey: LocalizedStringKey) -> some View { self }

    public func typeSelectEquivalent(_ stringResource: LocalizedStringResource) -> some View { self }

    public func typeSelectEquivalent<S: StringProtocol>(_ string: S) -> some View { self }

    /// A name for the view's interactions in performance traces. AndroidKit records no such traces.
    public func interactionActivityTrackingTag(_ tag: String) -> some View { self }
}

extension View {
    /// Help text for the view: Android reads it as the view's accessibility hint (iOS shows it as a tooltip on a
    /// pointer, too).
    public func help(_ text: Text) -> some View { accessibilityHint(text) }

    public func help(_ textKey: LocalizedStringKey) -> some View { help(Text(textKey)) }

    public func help(_ textKey: LocalizedStringResource) -> some View { help(Text(textKey)) }

    public func help<S: StringProtocol>(_ text: S) -> some View { help(Text(text)) }

    /// Updates the view only when it changes by `==`.
    public func equatable() -> EquatableView<Self> where Self: Equatable { EquatableView(content: self) }
}

// MARK: Drawing

nonisolated extension View {
    /// Shifts the view's colors around the color wheel on iOS. Android draws them unchanged, as with the other
    /// color filters.
    public func hueRotation(_ angle: Angle) -> some View { self }

    /// Turns off the symbol effects inside. AndroidKit's symbols don't animate, so they look the same.
    public func symbolEffectsRemoved(_ isEnabled: Bool = true) -> some View { self }

    /// Extends the view's background under the safe area on iOS 26 with a mirrored copy. AndroidKit draws the
    /// view as it is.
    @preconcurrency @MainActor public func backgroundExtensionEffect() -> some View { self }

    @preconcurrency @MainActor public func backgroundExtensionEffect(isEnabled: Bool) -> some View { self }

    /// Hides the slider's thumb on iOS 26. AndroidKit's sliders always show it.
    public func sliderThumbVisibility(_ visibility: Visibility) -> some View { self }

    /// The shape of a text field's border. AndroidKit's text fields keep their theme's.
    public func textInputBorderShape(_ shape: TextInputBorderShape) -> some View { self }

    /// Whether text views show their formatting controls. Android's text views have none.
    public func textInputFormattingControlVisibility(_ visibility: Visibility, for placement: TextInputFormattingControlPlacement.Set) -> some View {
        self
    }

    /// Whether text views show the Writing Tools button, an Apple Intelligence feature Android doesn't have.
    public func writingToolsAffordanceVisibility(_ visibility: Visibility) -> some View { self }
}

// MARK: Scrolling, find and the containers apps don't show on a phone

nonisolated extension View {
    /// Whether a scroll view's drags lock to one axis. Android's scroll views scroll along their own axes.
    @preconcurrency @MainActor public func scrollGestureAxisLock(_ lock: ScrollGestureAxisLock) -> some View { self }

    /// How a scroll view takes an input. AndroidKit's scroll views take every input as they do on a phone.
    @preconcurrency @MainActor public func scrollInputBehavior(_ behavior: ScrollInputBehavior, for input: ScrollInputKind) -> some View { self }

    /// Turns off the find interaction of the text editors inside.
    public func findDisabled(_ isDisabled: Bool = true) -> some View {
        transformEnvironment(\._findDisabled) { $0 = isDisabled }
    }

    /// Turns off the replace part of the find interaction of the text editors inside.
    public func replaceDisabled(_ isDisabled: Bool = true) -> some View {
        transformEnvironment(\._replaceDisabled) { $0 = isDisabled }
    }

    /// A container that closes the open swipe actions of the rows inside when scrolled.
    public func swipeActionsContainer() -> some View { self }

    /// The sidebar's header of a tab view shown as a sidebar, which a phone never shows.
    public func tabViewSidebarHeader<Content: View>(@ViewBuilder content: () -> Content) -> some View { self }

    /// The sidebar's footer of a tab view shown as a sidebar, which a phone never shows.
    public func tabViewSidebarFooter<Content: View>(@ViewBuilder content: () -> Content) -> some View { self }

    /// The sidebar's bottom bar of a tab view shown as a sidebar, which a phone never shows.
    public func tabViewSidebarBottomBar<Content: View>(@ViewBuilder content: () -> Content) -> some View { self }

    /// Commands for the edit menu's copy, which a keyboard's shortcut runs on iPad and Mac. AndroidKit's views have
    /// no such commands.
    public func copyable<T: Transferable>(_ payload: @autoclosure @escaping () -> [T]) -> some View { self }

    public func cuttable<T: Transferable>(for payloadType: T.Type, action: @escaping () -> [T]) -> some View { self }

    public func pasteDestination<T: Transferable>(for payloadType: T.Type, action: @escaping ([T]) -> Void,
                                                  validator: @escaping ([T]) -> [T] = { $0 }) -> some View { self }

    /// A context menu for a list's selection: AndroidKit doesn't show context menus yet.
    public func contextMenu<I: Hashable, M: View>(forSelectionType itemType: I.Type, @ViewBuilder menu: @escaping (Set<I>) -> M,
                                                  primaryAction: ((Set<I>) -> Void)? = nil) -> some View { self }
}

// MARK: Image and Text forms

extension Image {
    /// Android draws every image in standard range, so the image is returned as it is.
    public func allowedDynamicRange(_ range: Image.DynamicRange?) -> Image { self }

    /// Symbols are drawn from their template tint, so the image is returned as it is.
    public func symbolColorRenderingMode(_ mode: SymbolColorRenderingMode?) -> Image { self }

    /// Symbols have no variable layers on Android, so the image is returned as it is.
    public func symbolVariableValueMode(_ mode: SymbolVariableValueMode?) -> Image { self }
}

extension Text {
    /// Android's text lays out by the text's own script, so the text is returned as it is.
    public func typesettingLanguage(_ language: Locale.Language, isEnabled: Bool = true) -> Text { self }

    public func typesettingLanguage(_ language: TypesettingLanguage, isEnabled: Bool = true) -> Text { self }
}

// MARK: Find and replace

enum _FindNavigatorPresentedKey: EnvironmentKey { static var defaultValue: Binding<Bool>? { nil } }
enum _FindDisabledKey: EnvironmentKey { static var defaultValue: Bool { false } }
enum _ReplaceDisabledKey: EnvironmentKey { static var defaultValue: Bool { false } }

extension EnvironmentValues {
    var _findNavigatorPresented: Binding<Bool>? {
        get { self[_FindNavigatorPresentedKey.self] }
        set { self[_FindNavigatorPresentedKey.self] = newValue }
    }

    var _findDisabled: Bool {
        get { self[_FindDisabledKey.self] }
        set { self[_FindDisabledKey.self] = newValue }
    }

    var _replaceDisabled: Bool {
        get { self[_ReplaceDisabledKey.self] }
        set { self[_ReplaceDisabledKey.self] = newValue }
    }
}
