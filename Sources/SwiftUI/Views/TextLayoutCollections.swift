// Text.Layout and its lines and runs are collections, as on iOS: a layout's lines, a line's runs and a run's
// glyph slices, indexed from zero.

extension Text.Layout: RandomAccessCollection {
    public typealias Element = Text.Layout.Line
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<Text.Layout>
    public typealias SubSequence = Slice<Text.Layout>
}

extension Text.Layout.Line: RandomAccessCollection {
    public typealias Element = Text.Layout.Run
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<Text.Layout.Line>
    public typealias SubSequence = Slice<Text.Layout.Line>
}

extension Text.Layout.Run: RandomAccessCollection {
    public typealias Element = Text.Layout.RunSlice
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<Text.Layout.Run>
    public typealias SubSequence = Text.Layout.RunSlice
}

extension Text.Layout.RunSlice: RandomAccessCollection {
    public typealias Element = Text.Layout.RunSlice
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<Text.Layout.RunSlice>
    public typealias SubSequence = Text.Layout.RunSlice
}
