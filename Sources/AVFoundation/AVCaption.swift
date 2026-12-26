import Foundation
import CoreGraphics
import CoreMedia

// MARK: - Geometry

/// The units a caption dimension is in.
public enum AVCaptionUnitsType: Int, @unchecked Sendable {
    case unspecified = 0
    /// Character cells of the caption format's grid.
    case cells = 1
    /// Percent of the video's width or height.
    case percent = 2
}

/// A length in caption units.
public struct AVCaptionDimension: @unchecked Sendable {
    public var value: CGFloat
    public var units: AVCaptionUnitsType
    public init() { value = 0; units = .unspecified }
    public init(value: CGFloat, units: AVCaptionUnitsType) {
        self.value = value
        self.units = units
    }
}

/// A point in caption units.
public struct AVCaptionPoint: @unchecked Sendable {
    public var x: AVCaptionDimension
    public var y: AVCaptionDimension
    public init() { x = AVCaptionDimension(); y = AVCaptionDimension() }
    public init(x: AVCaptionDimension, y: AVCaptionDimension) {
        self.x = x
        self.y = y
    }
}

/// A size in caption units.
public struct AVCaptionSize: @unchecked Sendable {
    public var width: AVCaptionDimension
    public var height: AVCaptionDimension
    public init() { width = AVCaptionDimension(); height = AVCaptionDimension() }
    public init(width: AVCaptionDimension, height: AVCaptionDimension) {
        self.width = width
        self.height = height
    }
}

extension AVCaptionDimension: Equatable {
    public static func == (a: AVCaptionDimension, b: AVCaptionDimension) -> Bool { a.value == b.value && a.units == b.units }
}

extension AVCaptionPoint: Equatable {
    public static func == (a: AVCaptionPoint, b: AVCaptionPoint) -> Bool { a.x == b.x && a.y == b.y }
}

extension AVCaptionSize: Equatable {
    public static func == (a: AVCaptionSize, b: AVCaptionSize) -> Bool { a.width == b.width && a.height == b.height }
}

// MARK: - Regions

/// Where on the video a caption is shown.
open class AVCaptionRegion: NSObject, NSCopying, NSMutableCopying, NSSecureCoding, @unchecked Sendable {
    public enum DisplayAlignment: Int, @unchecked Sendable {
        case before = 0, center = 1, after = 2
    }

    public enum WritingMode: Int, @unchecked Sendable {
        case leftToRightAndTopToBottom = 0
        case topToBottomAndRightToLeft = 2
    }

    public enum Scroll: Int, @unchecked Sendable {
        case none = 0, rollUp = 1
    }

    var _identifier: String?
    var _origin = AVCaptionPoint()
    var _size = AVCaptionSize()
    var _displayAlignment: DisplayAlignment = .before
    var _writingMode: WritingMode = .leftToRightAndTopToBottom
    var _scroll: Scroll = .none

    public required override init() { super.init() }

    init(identifier: String?, origin: AVCaptionPoint, size: AVCaptionSize, alignment: DisplayAlignment = .before) {
        _identifier = identifier
        _origin = origin
        _size = size
        _displayAlignment = alignment
        super.init()
    }

    private static func percent(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> (AVCaptionPoint, AVCaptionSize) {
        (AVCaptionPoint(x: .init(value: x, units: .percent), y: .init(value: y, units: .percent)),
         AVCaptionSize(width: .init(value: w, units: .percent), height: .init(value: h, units: .percent)))
    }

    private static func region(_ id: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ a: DisplayAlignment) -> AVCaptionRegion {
        let (origin, size) = percent(x, y, w, h)
        return AVCaptionRegion(identifier: id, origin: origin, size: size, alignment: a)
    }

    /// The top of the video, for iTT captions.
    open class var appleITTTop: AVCaptionRegion { region("top", 0, 0, 100, 15, .before) }
    /// The bottom of the video, for iTT captions.
    open class var appleITTBottom: AVCaptionRegion { region("bottom", 0, 85, 100, 15, .after) }
    /// The left edge, for vertical iTT captions.
    open class var appleITTLeft: AVCaptionRegion {
        let r = region("left", 0, 0, 15, 100, .before)
        r._writingMode = .topToBottomAndRightToLeft
        return r
    }
    /// The right edge, for vertical iTT captions.
    open class var appleITTRight: AVCaptionRegion {
        let r = region("right", 85, 0, 15, 100, .before)
        r._writingMode = .topToBottomAndRightToLeft
        return r
    }
    /// The bottom of the video, where SubRip captions go.
    open class var subRipTextBottom: AVCaptionRegion { region("subrip-bottom", 0, 80, 100, 20, .after) }

    open var identifier: String? { _identifier }
    open var origin: AVCaptionPoint { _origin }
    open var size: AVCaptionSize { _size }
    open var displayAlignment: DisplayAlignment { _displayAlignment }
    open var writingMode: WritingMode { _writingMode }
    open var scroll: Scroll { _scroll }

    func _copy<T: AVCaptionRegion>(as type: T.Type) -> T {
        let r = T()
        r._identifier = _identifier
        r._origin = _origin
        r._size = _size
        r._displayAlignment = _displayAlignment
        r._writingMode = _writingMode
        r._scroll = _scroll
        return r
    }

    open func copy(with zone: NSZone? = nil) -> Any { _copy(as: AVCaptionRegion.self) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { _copy(as: AVMutableCaptionRegion.self) }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? AVCaptionRegion else { return false }
        return o._identifier == _identifier && o._origin == _origin && o._size == _size
            && o._displayAlignment == _displayAlignment && o._writingMode == _writingMode && o._scroll == _scroll
    }

    open override var hash: Int { (_identifier?.hashValue ?? 0) ^ Int(_origin.x.value * 31 + _origin.y.value) }

    public static var supportsSecureCoding: Bool { true }

    open func encode(with encoder: NSCoder) {
        encoder.encode(_identifier, forKey: "identifier")
        for (key, d) in [("x", _origin.x), ("y", _origin.y), ("width", _size.width), ("height", _size.height)] {
            encoder.encode(Double(d.value), forKey: key)
            encoder.encode(d.units.rawValue, forKey: key + "Units")
        }
        encoder.encode(_displayAlignment.rawValue, forKey: "displayAlignment")
        encoder.encode(_writingMode.rawValue, forKey: "writingMode")
        encoder.encode(_scroll.rawValue, forKey: "scroll")
    }

    public required init?(coder: NSCoder) {
        func d(_ key: String) -> AVCaptionDimension {
            AVCaptionDimension(value: CGFloat(coder.decodeDouble(forKey: key)),
                               units: AVCaptionUnitsType(rawValue: coder.decodeInteger(forKey: key + "Units")) ?? .unspecified)
        }
        _identifier = coder.decodeObject(forKey: "identifier") as? String
        _origin = AVCaptionPoint(x: d("x"), y: d("y"))
        _size = AVCaptionSize(width: d("width"), height: d("height"))
        _displayAlignment = DisplayAlignment(rawValue: coder.decodeInteger(forKey: "displayAlignment")) ?? .before
        _writingMode = WritingMode(rawValue: coder.decodeInteger(forKey: "writingMode")) ?? .leftToRightAndTopToBottom
        _scroll = Scroll(rawValue: coder.decodeInteger(forKey: "scroll")) ?? .none
        super.init()
    }

    /// The region's frame in a rectangle the size of the video (cells are a 32 × 15 grid, as CEA-608's).
    func _frame(in bounds: CGRect) -> CGRect {
        func length(_ d: AVCaptionDimension, _ total: CGFloat, cells: CGFloat) -> CGFloat {
            switch d.units {
            case .percent: return d.value / 100 * total
            case .cells: return d.value * total / cells
            case .unspecified: return d.value
            }
        }
        let w = _size.width.value == 0 && _size.width.units == .unspecified ? bounds.width : length(_size.width, bounds.width, cells: 32)
        let h = _size.height.value == 0 && _size.height.units == .unspecified ? bounds.height : length(_size.height, bounds.height, cells: 15)
        return CGRect(x: bounds.minX + length(_origin.x, bounds.width, cells: 32), y: bounds.minY + length(_origin.y, bounds.height, cells: 15),
                      width: w, height: h)
    }
}

/// A caption region whose properties can be changed.
open class AVMutableCaptionRegion: AVCaptionRegion, @unchecked Sendable {
    public required init() { super.init() }
    public init(identifier: String) {
        super.init()
        _identifier = identifier
    }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open override var origin: AVCaptionPoint { get { _origin } set { _origin = newValue } }
    open override var size: AVCaptionSize { get { _size } set { _size = newValue } }
    open override var displayAlignment: AVCaptionRegion.DisplayAlignment { get { _displayAlignment } set { _displayAlignment = newValue } }
    open override var writingMode: AVCaptionRegion.WritingMode { get { _writingMode } set { _writingMode = newValue } }
    open override var scroll: AVCaptionRegion.Scroll { get { _scroll } set { _scroll = newValue } }
}

// MARK: - Captions

/// Styled text shown over a video for a time range.
open class AVCaption: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    public enum Animation: Int, @unchecked Sendable {
        case none = 0, characterReveal = 1
    }

    public enum TextAlignment: Int, @unchecked Sendable {
        case start = 0, end = 1, center = 2, left = 3, right = 4
    }

    public enum FontWeight: Int, @unchecked Sendable {
        case unknown = 0, normal = 1, bold = 2
    }

    public enum FontStyle: Int, @unchecked Sendable {
        case unknown = 0, normal = 1, italic = 2
    }

    public struct Decoration: OptionSet, @unchecked Sendable {
        public var rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static var underline: AVCaption.Decoration { Decoration(rawValue: 1 << 0) }
        public static var lineThrough: AVCaption.Decoration { Decoration(rawValue: 1 << 1) }
        public static var overline: AVCaption.Decoration { Decoration(rawValue: 1 << 2) }
    }

    public enum TextCombine: Int, @unchecked Sendable {
        case all = -1, none = 0, oneDigit = 1, twoDigits = 2, threeDigits = 3, fourDigits = 4
    }

    /// Small annotation text over (or beside) the base text, as in Japanese captions.
    open class Ruby: NSObject, NSCopying, @unchecked Sendable {
        public enum Position: Int, @unchecked Sendable {
            case before = 0, after = 1
        }

        public enum Alignment: Int, @unchecked Sendable {
            case start = 0, center = 1, distributeSpaceBetween = 2, distributeSpaceAround = 3
        }

        private let _text: String
        private let _position: Position
        private let _alignment: Alignment

        public init(text: String) {
            _text = text
            _position = .before
            _alignment = .center
            super.init()
        }

        public convenience init(text: String, position: AVCaption.Ruby.Position, alignment: AVCaption.Ruby.Alignment) {
            self.init(text: text, position: position, alignment: alignment, designated: ())
        }

        private init(text: String, position: Position, alignment: Alignment, designated: Void) {
            _text = text
            _position = position
            _alignment = alignment
            super.init()
        }

        open var text: String { _text }
        open var position: AVCaption.Ruby.Position { _position }
        open var alignment: AVCaption.Ruby.Alignment { _alignment }

        open func copy(with zone: NSZone? = nil) -> Any { self }

        open override func isEqual(_ object: Any?) -> Bool {
            guard let o = object as? Ruby else { return false }
            return o._text == _text && o._position == _position && o._alignment == _alignment
        }

        open override var hash: Int { _text.hashValue }
    }

    /// Per UTF-16 unit styles.
    struct Styles {
        var textColor: [CGColor?] = []
        var backgroundColor: [CGColor?] = []
        var fontWeight: [FontWeight] = []
        var fontStyle: [FontStyle] = []
        var decoration: [Decoration] = []
        var textCombine: [TextCombine] = []
        var ruby: [Ruby?] = []

        mutating func resize(_ count: Int) {
            func fit<T>(_ a: inout [T], _ fill: T) {
                if a.count > count { a.removeLast(a.count - count) } else { a += Array(repeating: fill, count: count - a.count) }
            }
            fit(&textColor, nil)
            fit(&backgroundColor, nil)
            fit(&fontWeight, .unknown)
            fit(&fontStyle, .unknown)
            fit(&decoration, [])
            fit(&textCombine, .none)
            fit(&ruby, nil)
        }
    }

    var _text: String { didSet { _styles.resize(_text.utf16.count) } }
    var _timeRange: CMTimeRange
    var _region: AVCaptionRegion?
    var _textAlignment: TextAlignment = .start
    var _animation: Animation = .none
    var _styles = Styles()

    public required init(_ text: String, timeRange: CMTimeRange) {
        _text = text
        _timeRange = timeRange
        super.init()
        _styles.resize(text.utf16.count)
    }

    open var text: String { _text }
    open var timeRange: CMTimeRange { _timeRange }
    open var region: AVCaptionRegion? { _region }
    open var textAlignment: AVCaption.TextAlignment { _textAlignment }
    open var animation: AVCaption.Animation { _animation }

    /// The value at a UTF-16 offset and the run of equal values around it.
    private func run<T>(_ values: [T], at index: String.Index, _ same: (T, T) -> Bool, _ empty: T) -> (T, Range<String.Index>) {
        let offset = index.utf16Offset(in: _text)
        guard offset >= 0, offset < values.count else { return (empty, index..<index) }
        let value = values[offset]
        var lo = offset, hi = offset + 1
        while lo > 0, same(values[lo - 1], value) { lo -= 1 }
        while hi < values.count, same(values[hi], value) { hi += 1 }
        return (value, String.Index(utf16Offset: lo, in: _text)..<String.Index(utf16Offset: hi, in: _text))
    }

    private static func sameColor(_ a: CGColor?, _ b: CGColor?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (x?, y?): return x === y || x == y
        default: return false
        }
    }

    @nonobjc open func textColor(at index: String.Index) -> (CGColor?, Range<String.Index>) {
        run(_styles.textColor, at: index, Self.sameColor, nil)
    }

    @nonobjc open func backgroundColor(at index: String.Index) -> (CGColor?, Range<String.Index>) {
        run(_styles.backgroundColor, at: index, Self.sameColor, nil)
    }

    @nonobjc open func fontWeight(at index: String.Index) -> (AVCaption.FontWeight, Range<String.Index>) {
        run(_styles.fontWeight, at: index, ==, .unknown)
    }

    @nonobjc open func fontStyle(at index: String.Index) -> (AVCaption.FontStyle, Range<String.Index>) {
        run(_styles.fontStyle, at: index, ==, .unknown)
    }

    @nonobjc open func decoration(at index: String.Index) -> (AVCaption.Decoration, Range<String.Index>) {
        run(_styles.decoration, at: index, ==, [])
    }

    @nonobjc open func textCombine(at index: String.Index) -> (AVCaption.TextCombine, Range<String.Index>) {
        run(_styles.textCombine, at: index, ==, .none)
    }

    @nonobjc open func ruby(at index: String.Index) -> (AVCaption.Ruby?, Range<String.Index>) {
        run(_styles.ruby, at: index, { a, b in a === b || (a != nil && a?.isEqual(b) == true) || (a == nil && b == nil) }, nil)
    }

    func _copy<T: AVCaption>(as type: T.Type) -> T {
        let c = T(_text, timeRange: _timeRange)
        c._region = _region?.copy() as? AVCaptionRegion
        c._textAlignment = _textAlignment
        c._animation = _animation
        c._styles = _styles
        return c
    }

    open func copy(with zone: NSZone? = nil) -> Any { _copy(as: AVCaption.self) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { _copy(as: AVMutableCaption.self) }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? AVCaption else { return false }
        return o._text == _text && o._timeRange == _timeRange && o._textAlignment == _textAlignment && o._animation == _animation
            && ((o._region == nil && _region == nil) || o._region?.isEqual(_region) == true)
    }

    open override var hash: Int { _text.hashValue }

    open override var description: String { "<AVCaption \"\(_text)\" \(_timeRange.start.seconds)s+\(_timeRange.duration.seconds)s>" }
}

/// A caption whose text, timing and styles can be changed.
open class AVMutableCaption: AVCaption, @unchecked Sendable {
    public required init(_ text: String, timeRange: CMTimeRange) { super.init(text, timeRange: timeRange) }

    open override var text: String { get { _text } set { _text = newValue } }
    open override var timeRange: CMTimeRange { get { _timeRange } set { _timeRange = newValue } }
    /// Copied when set.
    open override var region: AVCaptionRegion! {
        get { _region }
        set { _region = newValue?.copy() as? AVCaptionRegion }
    }
    open override var textAlignment: AVCaption.TextAlignment { get { _textAlignment } set { _textAlignment = newValue } }
    open override var animation: AVCaption.Animation { get { _animation } set { _animation = newValue } }

    private func set<T>(_ values: inout [T], _ value: T, in range: NSRange) {
        let lo = max(0, range.location), hi = min(values.count, range.location + range.length)
        guard lo < hi else { return }
        for i in lo..<hi { values[i] = value }
    }

    @nonobjc open func setTextColor(_ textColor: CGColor, in range: NSRange) { set(&_styles.textColor, textColor, in: range) }
    @nonobjc open func removeTextColor(in range: NSRange) { set(&_styles.textColor, nil, in: range) }
    @nonobjc open func setBackgroundColor(_ backgroundColor: CGColor, in range: NSRange) { set(&_styles.backgroundColor, backgroundColor, in: range) }
    @nonobjc open func removeBackgroundColor(in range: NSRange) { set(&_styles.backgroundColor, nil, in: range) }
    @nonobjc open func setFontWeight(_ fontWeight: AVCaption.FontWeight, in range: NSRange) { set(&_styles.fontWeight, fontWeight, in: range) }
    @nonobjc open func removeFontWeight(in range: NSRange) { set(&_styles.fontWeight, .unknown, in: range) }
    @nonobjc open func setFontStyle(_ fontStyle: AVCaption.FontStyle, in range: NSRange) { set(&_styles.fontStyle, fontStyle, in: range) }
    @nonobjc open func removeFontStyle(in range: NSRange) { set(&_styles.fontStyle, .unknown, in: range) }
    @nonobjc open func setDecoration(_ decoration: AVCaption.Decoration, in range: NSRange) { set(&_styles.decoration, decoration, in: range) }
    @nonobjc open func removeDecoration(in range: NSRange) { set(&_styles.decoration, [], in: range) }
    @nonobjc open func setTextCombine(_ textCombine: AVCaption.TextCombine, in range: NSRange) { set(&_styles.textCombine, textCombine, in: range) }
    @nonobjc open func removeTextCombine(in range: NSRange) { set(&_styles.textCombine, .none, in: range) }
    @nonobjc open func setRuby(_ rubyText: AVCaption.Ruby, in range: NSRange) { set(&_styles.ruby, rubyText, in: range) }
    @nonobjc open func removeRuby(in range: NSRange) { set(&_styles.ruby, nil, in: range) }
}

// MARK: - Groups

/// The captions shown together during a time range.
open class AVCaptionGroup: NSObject, @unchecked Sendable {
    private let _captions: [AVCaption]
    private let _timeRange: CMTimeRange

    public init(captions: [AVCaption], timeRange: CMTimeRange) {
        _captions = captions
        _timeRange = timeRange
        super.init()
    }

    /// A group with no captions, for a time when none is shown.
    public init(timeRange: CMTimeRange) {
        _captions = []
        _timeRange = timeRange
        super.init()
    }

    open var captions: [AVCaption] { _captions }
    open var timeRange: CMTimeRange { _timeRange }
}

/// The time ranges between the captions' starts and ends, each with the captions shown in it.
func _captionIntervals(_ captions: [AVCaption], in range: CMTimeRange?) -> [(CMTimeRange, [AVCaption])] {
    var times = Set<CMTime>()
    for c in captions where c.timeRange.isValid && c.timeRange.start.isNumeric {
        times.insert(c.timeRange.start)
        if c.timeRange.end.isNumeric { times.insert(c.timeRange.end) }
    }
    if let range {
        times = times.filter { range.containsTime($0) || $0 == range.end }
        times.insert(range.start)
        if range.end.isNumeric { times.insert(range.end) }
    }
    let sorted = times.sorted()
    guard sorted.count > 1 else { return [] }
    return (0..<(sorted.count - 1)).map { i in
        let interval = CMTimeRange(start: sorted[i], end: sorted[i + 1])
        let shown = captions.filter { $0.timeRange.containsTime(interval.start) }
        return (interval, shown)
    }
}

/// Turns captions that overlap in time into groups of captions shown together.
open class AVCaptionGrouper: NSObject, @unchecked Sendable {
    private let lock = NSLock()
    private var added: [AVCaption] = []
    private var flushedUpTo: CMTime = .negativeInfinity

    public override init() { super.init() }

    open func add(_ input: AVCaption) { lock.withLock { added.append(input) } }

    /// The groups up to the time, from the first caption added (or the last flush), gaps included as empty groups.
    /// Captions that go on past the time stay for the next flush.
    open func flushAddedCaptions(upTo upToTime: CMTime) -> [AVCaptionGroup] {
        lock.withLock {
            let first = added.map(\.timeRange.start).min() ?? upToTime
            let start = max(flushedUpTo, first)
            guard start < upToTime else { return [] }
            let groups = _captionIntervals(added, in: CMTimeRange(start: start, end: upToTime))
                .map { AVCaptionGroup(captions: $0.1, timeRange: $0.0) }
            added.removeAll { $0.timeRange.end <= upToTime }
            flushedUpTo = upToTime
            return groups
        }
    }
}
