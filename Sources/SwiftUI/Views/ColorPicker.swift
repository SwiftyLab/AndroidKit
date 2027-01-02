// ColorPicker: a label with a UIKit color well, which presents UIKit's color picker.
import UIKit

/// A control for choosing a color: its label, then a color well that shows the color and, when tapped, presents
/// `UIColorPickerViewController` (AndroidKit's own picker, as Android has none).
public struct ColorPicker<Label: View>: View {
    let selection: Binding<UIColor>
    let supportsOpacity: Bool
    let label: Label

    public init(selection: Binding<Color>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) {
        self.selection = Binding(get: { selection.wrappedValue.uiColor }, set: { selection.wrappedValue = Color(uiColor: $0) })
        self.supportsOpacity = supportsOpacity
        self.label = label()
    }

    public init(selection: Binding<CGColor>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) {
        self.selection = Binding(get: { UIColor(cgColor: selection.wrappedValue) }, set: { selection.wrappedValue = $0.cgColor })
        self.supportsOpacity = supportsOpacity
        self.label = label()
    }

    public var body: some View {
        HStack {
            label
            Spacer()
            _ColorWell(selection: selection, supportsOpacity: supportsOpacity, title: ViewInspection.text(in: label))
        }
    }
}

extension ColorPicker where Label == Text {
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Color>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Color>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<CGColor>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<CGColor>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(title) }
    }
}

/// A UIColorWell bound to a color.
struct _ColorWell: UIViewRepresentable {
    let selection: Binding<UIColor>
    let supportsOpacity: Bool
    let title: String?

    final class Coordinator {
        var selection: Binding<UIColor>
        init(selection: Binding<UIColor>) { self.selection = selection }
    }

    func makeCoordinator() -> Coordinator { Coordinator(selection: selection) }

    func makeUIView(context: Context) -> UIColorWell {
        let well = UIColorWell()
        let coordinator = context.coordinator
        well.addAction(UIAction { [weak well] _ in
            guard let color = well?.selectedColor else { return }
            coordinator.selection.wrappedValue = color
        }, for: .valueChanged)
        return well
    }

    func updateUIView(_ well: UIColorWell, context: Context) {
        context.coordinator.selection = selection
        let color = selection.wrappedValue
        if well.selectedColor.map({ !$0.isEqual(color) }) ?? true { well.selectedColor = color }
        well.supportsAlpha = supportsOpacity
        well.title = title
        well.isEnabled = context.environment.isEnabled
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIColorWell, context: Context) -> CGSize? {
        uiView.sizeThatFits(.zero)
    }
}
