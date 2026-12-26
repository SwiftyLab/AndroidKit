// Overloads iOS has beside the ones AndroidKit already had: a range of control sizes, an optional keyboard
// shortcut and list section spacing by kind.

extension View {
    /// Keeps the control size inside `range`: a size outside it becomes the nearest size in it.
    public func controlSize<T: RangeExpression>(_ range: T) -> some View where T.Bound == ControlSize {
        transformEnvironment(\.controlSize) { size in
            guard !range.contains(size) else { return }
            let sizes = ControlSize.allCases
            let allowed = sizes.filter(range.contains)
            guard let index = sizes.firstIndex(of: size), !allowed.isEmpty else { return }
            size = allowed.min { abs(sizes.firstIndex(of: $0)! - index) < abs(sizes.firstIndex(of: $1)! - index) }!
        }
    }

    /// A keyboard shortcut for the control, or none. As the other forms, it's accepted and does nothing.
    public func keyboardShortcut(_ shortcut: KeyboardShortcut?) -> some View { self }

    /// The space between the sections of a list. As `listSectionSpacing(_:)` with a number, lists keep their own.
    public func listSectionSpacing(_ spacing: ListSectionSpacing) -> some View { self }
}

/// Control sizes in order from the smallest, as iOS compares them.
extension ControlSize: Comparable {
    public static func < (lhs: ControlSize, rhs: ControlSize) -> Bool {
        let order = ControlSize.allCases
        return order.firstIndex(of: lhs)! < order.firstIndex(of: rhs)!
    }
}
