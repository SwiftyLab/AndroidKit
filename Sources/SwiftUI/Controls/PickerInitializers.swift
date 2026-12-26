// More ways to make pickers: with an image in the label, for several values at once, and with a label for the
// current value.

/// A binding that reads the first source's selection and sets every source's.
func _sourcesSelection<C: RandomAccessCollection, V>(_ sources: C, _ selection: KeyPath<C.Element, Binding<V>>, fallback: V?) -> Binding<V> {
    Binding<V>(
        get: { sources.first.map { $0[keyPath: selection].wrappedValue } ?? fallback! },
        set: { value in for source in sources { source[keyPath: selection].wrappedValue = value } })
}

extension Picker {
    /// A picker for the selection of several sources at once: it shows the first's, and choosing sets them all.
    public init<C: RandomAccessCollection>(sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content,
                                           @ViewBuilder label: () -> Label) {
        self.init(selection: _sourcesSelection(sources, selection, fallback: nil), content: content, label: label)
    }

    /// A picker whose menu button shows `currentValueLabel` for the selection.
    public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: label)
        self.currentValueLabel = currentValueLabel()
    }

    /// A picker for several sources whose menu button shows `currentValueLabel` for the selection.
    public init<C: RandomAccessCollection>(sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content,
                                           @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: label)
        self.currentValueLabel = currentValueLabel()
    }

    @available(*, deprecated, renamed: "Picker(selection:content:label:)")
    public init(selection: Binding<SelectionValue>, label: Label, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { label }
    }
}

extension Picker where Label == Text {
    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection>(_ titleResource: LocalizedStringResource, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                                              @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { Text(titleKey) }, currentValueLabel: currentValueLabel)
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { Text(titleResource) }, currentValueLabel: currentValueLabel)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                                   @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { Text(title) }, currentValueLabel: currentValueLabel)
    }

    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { Text(titleKey) }, currentValueLabel: currentValueLabel)
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection>(_ titleResource: LocalizedStringResource, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { Text(titleResource) }, currentValueLabel: currentValueLabel)
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                                              @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { Text(title) }, currentValueLabel: currentValueLabel)
    }
}

extension Picker where Label == SwiftUI.Label<Text, Image> {
    public init(_ titleKey: LocalizedStringKey, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, systemImage: String, selection: Binding<SelectionValue>,
                @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(title: { Text(titleResource) }, icon: { Image(systemName: systemImage) }) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(title, systemImage: systemImage) }
    }

    public init(_ titleKey: LocalizedStringKey, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(title: { Text(titleKey) }, icon: { Image(image) }) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: ImageResource, selection: Binding<SelectionValue>,
                @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(title: { Text(titleResource) }, icon: { Image(image) }) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(title: { Text(title) }, icon: { Image(image) }) }
    }

    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, systemImage: String, sources: C,
                                           selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content)
    where C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection: selection, content: content) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection>(_ titleResource: LocalizedStringResource, systemImage: String, sources: C,
                                           selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content)
    where C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection: selection, content: content) {
            SwiftUI.Label(title: { Text(titleResource) }, icon: { Image(systemName: systemImage) })
        }
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, systemImage: String, sources: C,
                                                              selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content)
    where C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection: selection, content: content) { SwiftUI.Label(title, systemImage: systemImage) }
    }

    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, image: ImageResource, sources: C,
                                           selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content)
    where C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection: selection, content: content) { SwiftUI.Label(title: { Text(titleKey) }, icon: { Image(image) }) }
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection>(_ titleResource: LocalizedStringResource, image: ImageResource, sources: C,
                                           selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content)
    where C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection: selection, content: content) {
            SwiftUI.Label(title: { Text(titleResource) }, icon: { Image(image) })
        }
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, image: ImageResource, sources: C,
                                                              selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content)
    where C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection: selection, content: content) { SwiftUI.Label(title: { Text(title) }, icon: { Image(image) }) }
    }

    public init(_ titleKey: LocalizedStringKey, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(titleKey, systemImage: systemImage, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, systemImage: String, selection: Binding<SelectionValue>,
                @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(titleResource, systemImage: systemImage, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                                   @ViewBuilder currentValueLabel: () -> some View) {
        self.init(title, systemImage: systemImage, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    public init(_ titleKey: LocalizedStringKey, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(titleKey, image: image, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: ImageResource, selection: Binding<SelectionValue>,
                @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(titleResource, image: image, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                                   @ViewBuilder currentValueLabel: () -> some View) {
        self.init(title, image: image, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, systemImage: String, sources: C,
                                           selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content,
                                           @ViewBuilder currentValueLabel: () -> some View) where C.Element == Binding<SelectionValue> {
        self.init(titleKey, systemImage: systemImage, sources: sources, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection>(_ titleResource: LocalizedStringResource, systemImage: String, sources: C,
                                           selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content,
                                           @ViewBuilder currentValueLabel: () -> some View) where C.Element == Binding<SelectionValue> {
        self.init(titleResource, systemImage: systemImage, sources: sources, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, systemImage: String, sources: C,
                                                              selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content,
                                                              @ViewBuilder currentValueLabel: () -> some View) where C.Element == Binding<SelectionValue> {
        self.init(title, systemImage: systemImage, sources: sources, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, image: ImageResource, sources: C,
                                           selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content,
                                           @ViewBuilder currentValueLabel: () -> some View) where C.Element == Binding<SelectionValue> {
        self.init(titleKey, image: image, sources: sources, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection>(_ titleResource: LocalizedStringResource, image: ImageResource, sources: C,
                                           selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content,
                                           @ViewBuilder currentValueLabel: () -> some View) where C.Element == Binding<SelectionValue> {
        self.init(titleResource, image: image, sources: sources, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }

    @_disfavoredOverload
    public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, image: ImageResource, sources: C,
                                                              selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content,
                                                              @ViewBuilder currentValueLabel: () -> some View) where C.Element == Binding<SelectionValue> {
        self.init(title, image: image, sources: sources, selection: selection, content: content)
        self.currentValueLabel = currentValueLabel()
    }
}
