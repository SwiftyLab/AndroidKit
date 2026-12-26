// The public style, edit mode, rename and representable gesture modifiers, over the controls' own environment
// hooks (`_gaugeStyle(_:)`, `_editModeBinding` and the others).
import UIKit

extension View {
    /// Draws the gauges inside with `style`.
    public func gaugeStyle<S>(_ style: S) -> some View where S: GaugeStyle { _gaugeStyle(style) }

    /// Draws the date pickers inside with `style`.
    public func datePickerStyle<S>(_ style: S) -> some View where S: DatePickerStyle { _datePickerStyle(style) }

    /// Draws the group boxes inside with `style`.
    public func groupBoxStyle<S>(_ style: S) -> some View where S: GroupBoxStyle { _groupBoxStyle(style) }

    /// Draws the labeled content inside with `style`.
    public func labeledContentStyle<S>(_ style: S) -> some View where S: LabeledContentStyle { _labeledContentStyle(style) }

    /// Draws the control groups inside with `style`.
    public func controlGroupStyle<S>(_ style: S) -> some View where S: ControlGroupStyle { _controlGroupStyle(style) }

    /// Draws the forms inside with `style`.
    public func formStyle<S>(_ style: S) -> some View where S: FormStyle { _formStyle(style) }

    /// Draws the disclosure groups inside with `style`.
    public func disclosureGroupStyle<S>(_ style: S) -> some View where S: DisclosureGroupStyle { _disclosureGroupStyle(style) }

    /// The look of the text editors inside. Text editors are drawn by the platform, so the style is kept.
    public func textEditorStyle(_ style: some TextEditorStyle) -> some View { self }

    /// What `RenameButton`s inside run.
    public func renameAction(_ action: @escaping () -> Void) -> some View {
        environment(\._renameAction, RenameAction { action() })
    }

    /// Makes `RenameButton`s inside focus the field bound to `isFocused`.
    public func renameAction(_ isFocused: FocusState<Bool>.Binding) -> some View {
        environment(\._renameAction, RenameAction { isFocused.wrappedValue = true })
    }

    /// Attaches a UIKit gesture recognizer.
    public func gesture(_ representable: some UIGestureRecognizerRepresentable) -> some View {
        modifier(_GestureModifier { [representable._makeRecognizer()] })
    }
}

extension EnvironmentValues {
    /// The edit mode of the views inside: lists show their editing controls while it's active.
    public var editMode: Binding<EditMode>? {
        get { _editModeBinding }
        set { _editModeBinding = newValue }
    }
}
