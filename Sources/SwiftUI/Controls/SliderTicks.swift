// Slider ticks: values a slider marks under its track and snaps to, built with a result builder.

/// Values a slider marks: a collection of ticks.
public protocol SliderTickContent<Value> {
    associatedtype Value: BinaryFloatingPoint
    associatedtype Body: RandomAccessCollection where Self.Body.Element == SliderTick<Self.Value>
    var body: Self.Body { get }
}

extension SliderTickContent {
    /// The values of the ticks, in order.
    var _tickValues: [Value] { body.map(\.value).sorted() }
}

/// One mark on a slider, at a value, with an optional label.
public struct SliderTick<V: BinaryFloatingPoint>: SliderTickContent, Identifiable, Comparable {
    public typealias Value = V
    public typealias Body = [SliderTick<V>]

    /// A tick's identity: its value.
    public struct ID: Hashable {
        let value: Double
    }

    let value: V
    let label: (any View)?

    public init(_ value: V) {
        self.value = value
        label = nil
    }

    public init(_ value: V, @ViewBuilder label: () -> some View) {
        self.value = value
        self.label = label()
    }

    public init(_ titleKey: LocalizedStringKey, _ value: V) {
        self.value = value
        label = Text(titleKey)
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, _ value: V) {
        self.value = value
        label = Text(titleResource)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, _ value: V) {
        self.value = value
        label = Text(title)
    }

    public var id: SliderTick<V>.ID { ID(value: Double(value)) }

    public var body: SliderTick<V>.Body { [self] }

    public static func < (lhs: SliderTick<V>, rhs: SliderTick<V>) -> Bool { lhs.value < rhs.value }

    public static func == (lhs: SliderTick<V>, rhs: SliderTick<V>) -> Bool { lhs.value == rhs.value }
}

/// Several tick contents, as a builder makes from several statements.
public struct TupleSliderTickContent<V: BinaryFloatingPoint, T>: SliderTickContent {
    public typealias Value = V
    public typealias TicksCollection = [SliderTick<V>]

    public var value: T
    let ticks: [SliderTick<V>]

    public typealias Body = [SliderTick<V>]
    public var body: [SliderTick<V>] { ticks }
}

/// Ticks for each element of a collection.
public struct SliderTickContentForEach<Data: RandomAccessCollection, ID: Hashable, Content: SliderTickContent>: SliderTickContent {
    public typealias Value = Content.Value

    let data: Data
    let content: (Data.Element) -> Content

    public init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @SliderTickBuilder<V> content: @escaping (Data.Element) -> Content)
    where V == Data.Element, Data.Element == Content.Value {
        self.data = data
        self.content = content
    }

    public init<V>(_ data: Data, @SliderTickBuilder<V> content: @escaping (Data.Element) -> Content)
    where ID == V.ID, V: Identifiable, V == Data.Element, Data.Element == Content.Value {
        self.data = data
        self.content = content
    }

    public init<V>(_ data: Range<Int>, @SliderTickBuilder<V> content: @escaping (Range<Int>.Element) -> Content)
    where Data == Range<Int>, V == Content.Value {
        self.data = data
        self.content = content
    }

    public typealias Body = [SliderTick<SliderTickContentForEach<Data, ID, Content>.Value>]
    public var body: [SliderTick<SliderTickContentForEach<Data, ID, Content>.Value>] { data.flatMap { Array(content($0).body) } }
}

extension Optional: SliderTickContent where Wrapped: SliderTickContent {
    public typealias Value = Wrapped.Value
    public typealias TicksCollection = [SliderTick<Wrapped.Value>]

    public var body: [SliderTick<Wrapped.Value>] { self.map { Array($0.body) } ?? [] }
}

/// The ticks of a slider with none.
struct _EmptySliderTickContent<V: BinaryFloatingPoint>: SliderTickContent {
    typealias Value = V
    var body: [SliderTick<V>] { [] }
}

/// Builds a slider's ticks from statements.
@resultBuilder
public struct SliderTickBuilder<V: BinaryFloatingPoint> {
    public static func buildBlock() -> some SliderTickContent<V> { _EmptySliderTickContent<V>() }

    public static func buildBlock(_ content: some SliderTickContent<V>) -> some SliderTickContent<V> { content }

    public static func buildExpression(_ content: some SliderTickContent<V>) -> some SliderTickContent<V> { content }

    public static func buildIf(_ content: (some SliderTickContent<V>)?) -> some SliderTickContent<V> { content }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent>(_ c0: C0, _ c1: C1) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value {
        TupleSliderTickContent<V, (C0, C1)>(value: (c0, c1), ticks: Array(c0.body) + Array(c1.body))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2)
        -> some SliderTickContent<V> where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value {
        TupleSliderTickContent<V, (C0, C1, C2)>(value: (c0, c1, c2), ticks: Array(c0.body) + Array(c1.body) + Array(c2.body))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3
    ) -> some SliderTickContent<V> where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value {
        TupleSliderTickContent<V, (C0, C1, C2, C3)>(value: (c0, c1, c2, c3), ticks: [Array(c0.body), Array(c1.body), Array(c2.body), Array(c3.body)].flatMap { $0 })
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent,
                                  C4: SliderTickContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4
    ) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value {
        TupleSliderTickContent<V, (C0, C1, C2, C3, C4)>(
            value: (c0, c1, c2, c3, c4), ticks: [Array(c0.body), Array(c1.body), Array(c2.body), Array(c3.body), Array(c4.body)].flatMap { $0 })
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent,
                                  C4: SliderTickContent, C5: SliderTickContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5
    ) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value {
        TupleSliderTickContent<V, (C0, C1, C2, C3, C4, C5)>(
            value: (c0, c1, c2, c3, c4, c5),
            ticks: [Array(c0.body), Array(c1.body), Array(c2.body), Array(c3.body), Array(c4.body), Array(c5.body)].flatMap { $0 })
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent,
                                  C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6
    ) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value,
          C5.Value == C6.Value {
        TupleSliderTickContent<V, (C0, C1, C2, C3, C4, C5, C6)>(
            value: (c0, c1, c2, c3, c4, c5, c6),
            ticks: [Array(c0.body), Array(c1.body), Array(c2.body), Array(c3.body), Array(c4.body), Array(c5.body), Array(c6.body)]
                .flatMap { $0 })
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent,
                                  C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7
    ) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value,
          C5.Value == C6.Value, C6.Value == C7.Value {
        TupleSliderTickContent<V, (C0, C1, C2, C3, C4, C5, C6, C7)>(
            value: (c0, c1, c2, c3, c4, c5, c6, c7),
            ticks: [Array(c0.body), Array(c1.body), Array(c2.body), Array(c3.body), Array(c4.body), Array(c5.body), Array(c6.body),
                    Array(c7.body)].flatMap { $0 })
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent,
                                  C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent,
                                  C8: SliderTickContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8
    ) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value,
          C5.Value == C6.Value, C6.Value == C7.Value, C7.Value == C8.Value {
        TupleSliderTickContent<V, (C0, C1, C2, C3, C4, C5, C6, C7, C8)>(
            value: (c0, c1, c2, c3, c4, c5, c6, c7, c8),
            ticks: [Array(c0.body), Array(c1.body), Array(c2.body), Array(c3.body), Array(c4.body), Array(c5.body), Array(c6.body),
                    Array(c7.body), Array(c8.body)].flatMap { $0 })
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent,
                                  C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent,
                                  C8: SliderTickContent, C9: SliderTickContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9
    ) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value,
          C5.Value == C6.Value, C6.Value == C7.Value, C7.Value == C8.Value, C8.Value == C9.Value {
        TupleSliderTickContent<V, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9)>(
            value: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9),
            ticks: [Array(c0.body), Array(c1.body), Array(c2.body), Array(c3.body), Array(c4.body), Array(c5.body), Array(c6.body),
                    Array(c7.body), Array(c8.body), Array(c9.body)].flatMap { $0 })
    }
}

/// Small marks under a slider's track at its ticks' values.
struct _SliderTickMarks: View {
    let ticks: [Double]
    let bounds: ClosedRange<Double>

    var body: some View {
        GeometryReader { proxy in
            let width = max(0, proxy.size.width - 28)
            let span = bounds.upperBound - bounds.lowerBound
            ZStack(alignment: .leading) {
                ForEach(Array(ticks.enumerated()), id: \.offset) { item in
                    let x = span > 0 ? (item.element - bounds.lowerBound) / span : 0
                    Rectangle().fill(Color.secondary).frame(width: 1, height: 6).offset(x: 14 + width * x)
                }
            }
        }
        .frame(height: 6)
    }
}
