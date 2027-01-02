// What a stream of samples holds: its media type and subtype (four-character codes such as 'vide' and 'avc1') and
// a dictionary of extensions, plus what each kind adds (video dimensions and H.264 or HEVC parameter sets, time
// code frame durations, text styles). Format descriptions are immutable values, compared by content. Pure Swift;
// the H.264 and HEVC sequence parameter sets are parsed here for the picture size.
import Foundation

/// A description of the samples of one stream.
public final class CMFormatDescription: Hashable, @unchecked Sendable, CustomStringConvertible {
    let _mediaType: CMMediaType
    let _mediaSubType: FourCharCode
    /// Property-list values as Foundation objects (see `_plistObject`).
    let _extensions: [String: AnyObject]
    let _dimensions: CMVideoDimensions?
    /// Copies of the parameter sets, kept for the life of the description as `Get…ParameterSetAtIndex` hands out
    /// pointers into them.
    let _parameterSets: [UnsafeMutableBufferPointer<UInt8>]
    let _nalUnitHeaderLength: Int?
    let _timeCode: (frameDuration: CMTime, frameQuanta: UInt32, flags: UInt32)?
    /// An audio description's stream description, channel layout and magic cookie (CMAudioFormatDescription.swift).
    let _audio: _AudioParts?
    /// A tagged buffer group's buffers: each one's tags and format (CMReadySampleBuffer.swift).
    let _taggedGroup: [_TaggedGroupEntry]?

    init(mediaType: CMMediaType, mediaSubType: FourCharCode, extensions: [String: Any]?, dimensions: CMVideoDimensions? = nil,
         parameterSets: [Data] = [], nalUnitHeaderLength: Int? = nil,
         timeCode: (frameDuration: CMTime, frameQuanta: UInt32, flags: UInt32)? = nil, audio: _AudioParts? = nil,
         taggedGroup: [_TaggedGroupEntry]? = nil) {
        _mediaType = mediaType
        _mediaSubType = mediaSubType
        var ext: [String: AnyObject] = [:]
        for (k, v) in extensions ?? [:] { ext[k] = _plistObject(v) }
        _extensions = ext
        _dimensions = dimensions
        _parameterSets = parameterSets.map { data in
            let buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: max(data.count, 1))
            _ = buffer.initialize(from: data)
            return UnsafeMutableBufferPointer(rebasing: buffer[0..<data.count])
        }
        _nalUnitHeaderLength = nalUnitHeaderLength
        _timeCode = timeCode
        _audio = audio
        _taggedGroup = taggedGroup
    }

    /// Another reference to the description: a copy, which compares equal to it.
    public convenience init(referencing object: CMFormatDescription) {
        self.init(mediaType: object._mediaType, mediaSubType: object._mediaSubType, extensions: object._extensions,
                  dimensions: object._dimensions, parameterSets: object._parameterSets.map { Data(buffer: $0) },
                  nalUnitHeaderLength: object._nalUnitHeaderLength, timeCode: object._timeCode, audio: object._audio,
                  taggedGroup: object._taggedGroup)
    }

    public typealias T = CMFormatDescription

    deinit {
        for set in _parameterSets { set.baseAddress?.deallocate() }
    }

    public static func == (lhs: CMFormatDescription, rhs: CMFormatDescription) -> Bool {
        lhs === rhs || (lhs._mediaType == rhs._mediaType && lhs._mediaSubType == rhs._mediaSubType
            && lhs._dimensions == rhs._dimensions && _sameValues(lhs._extensions, rhs._extensions)
            && lhs._parameterSets.map(Array.init) == rhs._parameterSets.map(Array.init)
            && lhs._timeCode?.frameDuration == rhs._timeCode?.frameDuration
            && lhs._timeCode?.frameQuanta == rhs._timeCode?.frameQuanta && lhs._timeCode?.flags == rhs._timeCode?.flags
            && lhs._audio == rhs._audio && (lhs._taggedGroup == nil) == (rhs._taggedGroup == nil)
            && (lhs._taggedGroup.map { _sameGroup($0, rhs._taggedGroup!) } ?? true))
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(_mediaType)
        hasher.combine(_mediaSubType)
        hasher.combine(_dimensions)
        hasher.combine(_extensions.count)
    }

    public var description: String {
        var s = "CMFormatDescription(mediaType: '\(_fourCCString(_mediaType))', mediaSubType: '\(_fourCCString(_mediaSubType))'"
        if let d = _dimensions { s += ", dimensions: \(d.width)x\(d.height)" }
        if !_extensions.isEmpty { s += ", extensions: \(_extensions.keys.sorted())" }
        return s + ")"
    }

    // MARK: Making

    /// A description of any media type.
    public convenience init(mediaType: CMFormatDescription.MediaType, mediaSubType: CMFormatDescription.MediaSubType,
                            extensions: CMFormatDescription.Extensions? = nil) throws {
        self.init(mediaType: mediaType.rawValue, mediaSubType: mediaSubType.rawValue, extensions: extensions?._storage)
    }

    /// A video description of the codec and picture size.
    public convenience init(videoCodecType: CMFormatDescription.MediaSubType, width: Int, height: Int,
                            extensions: CMFormatDescription.Extensions? = nil) throws {
        guard let w = Int32(exactly: width), let h = Int32(exactly: height), w >= 0, h >= 0 else {
            throw CMFormatDescription.Error.invalidParameter
        }
        self.init(mediaType: kCMMediaType_Video, mediaSubType: videoCodecType.rawValue, extensions: extensions?._storage,
                  dimensions: CMVideoDimensions(width: w, height: h))
    }

    /// An H.264 description from its sequence and picture parameter sets (NAL units without start codes); the
    /// picture size comes from the sequence parameter set.
    public convenience init(h264ParameterSets: [Data], nalUnitHeaderLength: Int = 4) throws {
        var status: OSStatus = 0
        guard let made = _makeH264(h264ParameterSets, nalUnitHeaderLength: nalUnitHeaderLength, status: &status) else {
            throw _error(status)
        }
        self.init(mediaType: kCMMediaType_Video, mediaSubType: kCMVideoCodecType_H264, extensions: made.extensions,
                  dimensions: made.dimensions, parameterSets: h264ParameterSets, nalUnitHeaderLength: nalUnitHeaderLength)
    }

    /// An HEVC description from its video, sequence and picture parameter sets.
    public convenience init(hevcParameterSets: [Data], nalUnitHeaderLength: Int = 4,
                            extensions: CMFormatDescription.Extensions? = nil) throws {
        var status: OSStatus = 0
        guard let dims = _makeHEVC(hevcParameterSets, nalUnitHeaderLength: nalUnitHeaderLength, status: &status) else {
            throw _error(status)
        }
        self.init(mediaType: kCMMediaType_Video, mediaSubType: kCMVideoCodecType_HEVC, extensions: extensions?._storage,
                  dimensions: dims, parameterSets: hevcParameterSets, nalUnitHeaderLength: nalUnitHeaderLength)
    }

    /// A description of a stream that interleaves several media.
    public convenience init(muxedStreamType: CMFormatDescription.MediaSubType,
                            extensions: CMFormatDescription.Extensions? = nil) throws {
        self.init(mediaType: kCMMediaType_Muxed, mediaSubType: muxedStreamType.rawValue, extensions: extensions?._storage)
    }

    /// A time code track's description.
    public convenience init(timeCodeFormatType: CMFormatDescription.MediaSubType, frameDuration: CMTime, frameQuanta: Int,
                            flags: CMTimeCodeFormatDescription.TimeCode.Flag,
                            extensions: CMFormatDescription.Extensions? = nil) throws {
        guard let quanta = UInt32(exactly: frameQuanta), frameDuration.isNumeric else {
            throw CMFormatDescription.Error.invalidParameter
        }
        self.init(mediaType: kCMMediaType_TimeCode, mediaSubType: timeCodeFormatType.rawValue, extensions: extensions?._storage,
                  timeCode: (frameDuration, quanta, flags.rawValue))
    }

    /// A metadata track's description.
    public convenience init(metadataFormatType: CMFormatDescription.MediaSubType) throws {
        self.init(mediaType: kCMMediaType_Metadata, mediaSubType: metadataFormatType.rawValue, extensions: nil)
    }

    // MARK: Reading

    public static var typeID: CFTypeID { 75 }

    public var mediaType: CMFormatDescription.MediaType { MediaType(rawValue: _mediaType) }
    public var mediaSubType: CMFormatDescription.MediaSubType { MediaSubType(rawValue: _mediaSubType) }
    public var extensions: CMFormatDescription.Extensions { Extensions(_storage: _extensions) }

    /// Whether the descriptions are equal once the given extensions (and sample description extension atoms) are
    /// left out.
    public func equalTo(_ otherFormatDescription: CMFormatDescription,
                        extensionKeysToIgnore: [CMFormatDescription.Extensions.Key] = [],
                        sampleDescriptionExtensionAtomKeysToIgnore: [String] = []) -> Bool {
        _equal(self, otherFormatDescription, ignoring: extensionKeysToIgnore.map(\.rawValue),
               atomsIgnoring: sampleDescriptionExtensionAtomKeysToIgnore)
    }

    /// The width and height in pixels; zero for media other than video.
    public var dimensions: CMVideoDimensions { _dimensions ?? CMVideoDimensions() }

    /// The length of the NAL unit length fields of H.264 and HEVC samples.
    public var nalUnitHeaderLength: Int? { _nalUnitHeaderLength }

    /// The H.264 or HEVC parameter sets.
    public var parameterSets: CMFormatDescription.ParameterSetCollection {
        ParameterSetCollection(sets: _parameterSets.map { Data(buffer: $0) })
    }

    public struct ParameterSetCollection: RandomAccessCollection, Sendable {
        public typealias Element = Data
        public typealias Index = Int
        public typealias Indices = Range<CMFormatDescription.ParameterSetCollection.Index>
        public typealias Iterator = IndexingIterator<CMFormatDescription.ParameterSetCollection>
        public typealias SubSequence = Slice<CMFormatDescription.ParameterSetCollection>
        let sets: [Data]
        public var startIndex: Int { 0 }
        public var endIndex: Int { sets.count }
        public subscript(position: Int) -> Data { sets[position] }
    }

    /// The picture size, stretched by the pixel aspect ratio and cut to the clean aperture as asked.
    public func presentationDimensions(usePixelAspectRatio: Bool = true, useCleanAperture: Bool = true) -> CGSize {
        let d = dimensions
        var width = Double(d.width), height = Double(d.height)
        if useCleanAperture, let aperture = _extensions[kCMFormatDescriptionExtension_CleanAperture] as? NSDictionary {
            if let w = _number(aperture[kCMFormatDescriptionKey_CleanApertureWidth]) { width = w }
            if let h = _number(aperture[kCMFormatDescriptionKey_CleanApertureHeight]) { height = h }
        }
        if usePixelAspectRatio, let par = _extensions[kCMFormatDescriptionExtension_PixelAspectRatio] as? NSDictionary,
           let h = _number(par[kCMFormatDescriptionKey_PixelAspectRatioHorizontalSpacing]),
           let v = _number(par[kCMFormatDescriptionKey_PixelAspectRatioVerticalSpacing]), v > 0 {
            width = width * h / v
        }
        return CGSize(width: width, height: height)
    }

    /// The clean aperture: the picture without its edges, centred unless the extension offsets it. The whole
    /// picture when there's no clean aperture extension.
    public func cleanAperture(originIsAtTopLeft: Bool) -> CGRect {
        let d = dimensions
        let full = CGRect(x: 0, y: 0, width: CGFloat(d.width), height: CGFloat(d.height))
        guard let aperture = _extensions[kCMFormatDescriptionExtension_CleanAperture] as? NSDictionary,
              let w = _number(aperture[kCMFormatDescriptionKey_CleanApertureWidth]),
              let h = _number(aperture[kCMFormatDescriptionKey_CleanApertureHeight]) else { return full }
        let hOffset = _number(aperture[kCMFormatDescriptionKey_CleanApertureHorizontalOffset]) ?? 0
        let vOffset = _number(aperture[kCMFormatDescriptionKey_CleanApertureVerticalOffset]) ?? 0
        let x = (Double(d.width) - w) / 2 + hOffset
        // The offset moves the aperture down the picture, so with the origin at the bottom it moves up.
        let yTop = (Double(d.height) - h) / 2 + vOffset
        let y = originIsAtTopLeft ? yTop : Double(d.height) - yTop - h
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// The extensions a video format description shares with the image buffers it describes.
    public static var extensionKeysCommonWithImageBuffers: [CMFormatDescription.Extensions.Key] {
        (CMVideoFormatDescriptionGetExtensionKeysCommonWithImageBuffers() as? [String] ?? []).map(Extensions.Key.init(rawValue:))
    }

    // MARK: Time codes

    public struct TimeCode: Sendable {
        public struct Flag: OptionSet, Sendable {
            public let rawValue: UInt32
            public init(rawValue: UInt32) { self.rawValue = rawValue }
        }
    }

    /// How long a time code frame lasts; invalid for other media.
    public var frameDuration: CMTime { _timeCode?.frameDuration ?? .invalid }
    /// Frames per second, or per tick for counters.
    public var frameQuanta: UInt32 { _timeCode?.frameQuanta ?? 0 }
    public var timeCodeFlags: CMFormatDescription.TimeCode.Flag { TimeCode.Flag(rawValue: _timeCode?.flags ?? 0) }

    // MARK: Text

    /// The text track's display flags.
    public func displayFlags() throws -> CMFormatDescription.Extensions.Value.TextDisplayFlags {
        var flags: CMTextDisplayFlags = 0
        try _check(CMTextFormatDescriptionGetDisplayFlags(self, displayFlagsOut: &flags))
        return .init(rawValue: flags)
    }

    /// The text track's horizontal and vertical justification.
    public func justification() throws -> (horizontal: CMFormatDescription.Extensions.Value.TextJustification,
                                           vertical: CMFormatDescription.Extensions.Value.TextJustification) {
        var h: CMTextJustificationValue = 0, v: CMTextJustificationValue = 0
        try _check(CMTextFormatDescriptionGetJustification(self, horizontalOut: &h, verticalOut: &v))
        return (.init(rawValue: h), .init(rawValue: v))
    }

    /// The default text box, in a track of the given height.
    public func defaultTextBox(originIsAtTopLeft: Bool, heightOfTextTrack: CGFloat) throws -> CGRect {
        var box = CGRect.zero
        try _check(CMTextFormatDescriptionGetDefaultTextBox(self, originIsAtTopLeft: originIsAtTopLeft,
                                                            heightOfTextTrack: heightOfTextTrack, defaultTextBoxOut: &box))
        return box
    }

    /// The default style of the text.
    public func defaultStyle() throws -> (localFontID: Int, bold: Bool, italic: Bool, underline: Bool, fontSize: CGFloat,
                                          colorComponents: [CGFloat]) {
        var font: UInt16 = 0, bold = DarwinBoolean(false), italic = DarwinBoolean(false), underline = DarwinBoolean(false)
        var size: CGFloat = 0
        var color = [CGFloat](repeating: 0, count: 4)
        try _check(CMTextFormatDescriptionGetDefaultStyle(self, localFontIDOut: &font, boldOut: &bold, italicOut: &italic,
                                                          underlineOut: &underline, fontSizeOut: &size, colorComponentsOut: &color))
        return (Int(font), bold.boolValue, italic.boolValue, underline.boolValue, size, color)
    }

    /// The name of a font of the text's font table.
    public func fontName(localFontID: Int) throws -> String {
        guard _mediaType == kCMMediaType_Text || _mediaType == kCMMediaType_Subtitle else {
            throw CMFormatDescription.Error.invalidParameter
        }
        guard let table = _extensions[kCMTextFormatDescriptionExtension_FontTable] as? NSDictionary,
              let name = table[NSString(string: String(localFontID))] ?? table[NSNumber(value: localFontID)] else {
            throw CMFormatDescription.Error.valueNotAvailable
        }
        return String(describing: name)
    }

    public struct Error: Sendable {}
}

public typealias CMVideoFormatDescription = CMFormatDescription
public typealias CMAudioFormatDescription = CMFormatDescription
public typealias CMMuxedFormatDescription = CMFormatDescription
public typealias CMClosedCaptionFormatDescription = CMFormatDescription
public typealias CMTextFormatDescription = CMFormatDescription
public typealias CMTimeCodeFormatDescription = CMFormatDescription
public typealias CMMetadataFormatDescription = CMFormatDescription
public typealias CMTaggedBufferGroupFormatDescription = CMFormatDescription

func _number(_ value: Any?) -> Double? {
    switch value {
    case let n as NSNumber: return n.doubleValue
    case let n as Double: return n
    case let n as Int: return Double(n)
    default: return nil
    }
}

private func _equal(_ a: CMFormatDescription, _ b: CMFormatDescription, ignoring keys: [String], atomsIgnoring atoms: [String]) -> Bool {
    guard a._mediaType == b._mediaType, a._mediaSubType == b._mediaSubType, a._dimensions == b._dimensions else { return false }
    func trimmed(_ d: [String: AnyObject]) -> [String: AnyObject] {
        var d = d
        for k in keys { d[k] = nil }
        if !atoms.isEmpty, let atomDict = d[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms] as? NSDictionary {
            let m = atomDict.mutableCopy() as! NSMutableDictionary
            for k in atoms { m.removeObject(forKey: NSString(string: k)) }
            d[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms] = m
        }
        return d
    }
    return _sameValues(trimmed(a._extensions), trimmed(b._extensions))
}

/// Whether two string-keyed property lists hold equal values.
func _sameValues(_ a: [String: AnyObject], _ b: [String: AnyObject]) -> Bool {
    a.count == b.count && a.allSatisfy { _plistEqual($0.value, b[$0.key]) }
}

// MARK: - Four-character codes

extension CMFormatDescription {
    /// The kind of media: video, audio, text and so on.
    public struct MediaType: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
        public var rawValue: CMMediaType
        public init(rawValue: CMMediaType) { self.rawValue = rawValue }
        /// The code of up to four characters, such as `"vide"`.
        public init(string: String) { rawValue = _fourCC(string) }
        public var description: String { _fourCCString(rawValue) }
    }

    /// The format within the media type: a codec, a pixel format or a stream format.
    public struct MediaSubType: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
        public var rawValue: FourCharCode
        public init(rawValue: FourCharCode) { self.rawValue = rawValue }
        public init(string: String) { rawValue = _fourCC(string) }
        public var description: String { _fourCCString(rawValue) }
    }

    /// Which parts `equalTo(_:equalityMask:)` compares.
    public struct EqualityMask: OptionSet, Sendable {
        public let rawValue: CMAudioFormatDescriptionMask
        public init(rawValue: CMAudioFormatDescriptionMask) { self.rawValue = rawValue }
    }

    /// Which of the asked-for parts are equal: the stream descriptions, magic cookies, channel layouts and extensions.
    public func equalTo(_ otherFormatDescription: CMAudioFormatDescription,
                        equalityMask: CMFormatDescription.EqualityMask = .all) -> (Bool, equalityMask: CMFormatDescription.EqualityMask) {
        var mask: CMAudioFormatDescriptionMask = 0
        let equal = CMAudioFormatDescriptionEqual(self, otherFormatDescription: otherFormatDescription,
                                                  equalityMask: equalityMask.rawValue, equalityMaskOut: &mask)
        return (equal, EqualityMask(rawValue: mask))
    }
}

// MARK: - Extensions

extension CMFormatDescription {
    /// A format description's extensions: a property-list dictionary with string keys.
    public struct Extensions: @unchecked Sendable, Collection, Hashable {
        var _storage: [String: AnyObject]

        init(_storage: [String: AnyObject]) { self._storage = _storage }

        public init() { _storage = [:] }

        public init(base: [CFString: CFPropertyList]?) {
            _storage = [:]
            for (k, v) in base ?? [:] { _storage[k] = _plistObject(v) }
        }

        public subscript(key: CMFormatDescription.Extensions.Key) -> CMFormatDescription.Extensions.Value? {
            get { _storage[key.rawValue].map(Value.init) }
            set { _storage[key.rawValue] = newValue?.propertyListRepresentation }
        }

        public subscript(key: CFString) -> CFPropertyList? {
            get { _storage[key] }
            set { _storage[key] = newValue.map(_plistObject) }
        }

        public struct Index: @unchecked Sendable, Comparable, Hashable {
            let base: Dictionary<String, AnyObject>.Index
            public static func < (lhs: Index, rhs: Index) -> Bool { lhs.base < rhs.base }
            public static func == (lhs: Index, rhs: Index) -> Bool { lhs.base == rhs.base }
            public func hash(into hasher: inout Hasher) { hasher.combine(base) }
        }

        public typealias Element = (key: CFString, value: CFPropertyList)
        public typealias Indices = DefaultIndices<CMFormatDescription.Extensions>
        public typealias Iterator = IndexingIterator<CMFormatDescription.Extensions>
        public typealias SubSequence = Slice<CMFormatDescription.Extensions>
        public var startIndex: Index { Index(base: _storage.startIndex) }
        public var endIndex: Index { Index(base: _storage.endIndex) }
        public subscript(position: Index) -> (key: CFString, value: CFPropertyList) {
            let e = _storage[position.base]
            return (e.key, e.value)
        }
        public func index(after i: Index) -> Index { Index(base: _storage.index(after: i.base)) }

        public static func == (lhs: Extensions, rhs: Extensions) -> Bool {
            _sameValues(lhs._storage, rhs._storage)
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(_storage.count)
            for k in _storage.keys.sorted() { hasher.combine(k) }
        }

        /// The name of an extension.
        public struct Key: RawRepresentable, Hashable, @unchecked Sendable {
            public var rawValue: CFString
            public init(rawValue: CFString) { self.rawValue = rawValue }
        }

        /// An extension's value: a property list, made with the factories below.
        public struct Value: @unchecked Sendable, Hashable {
            public var propertyListRepresentation: CFPropertyList

            public init(_ plist: CFPropertyList) { propertyListRepresentation = _plistObject(plist) }

            init(any: Any) { propertyListRepresentation = _plistObject(any) }

            public static func == (lhs: Value, rhs: Value) -> Bool {
                _plistEqual(lhs.propertyListRepresentation, rhs.propertyListRepresentation)
            }

            public func hash(into hasher: inout Hasher) {
                hasher.combine((propertyListRepresentation as? NSObject)?.hash ?? 0)
            }

            public static func number<T>(_ value: T) -> CMFormatDescription.Extensions.Value where T: Numeric {
                Value(any: value)
            }

            public static func string(_ value: String) -> CMFormatDescription.Extensions.Value { Value(any: value) }

            public static func data(_ value: CFData) -> CMFormatDescription.Extensions.Value { Value(any: value) }

            public static func cleanAperture<Width, Height, Horizontal, Vertical>(
                width: Width, height: Height, horizontalOffet: Horizontal, verticalOffset: Vertical
            ) -> CMFormatDescription.Extensions.Value where Width: Numeric, Height: Numeric, Horizontal: Numeric, Vertical: Numeric {
                Value(any: [
                    kCMFormatDescriptionKey_CleanApertureWidth: _plistObject(width),
                    kCMFormatDescriptionKey_CleanApertureHeight: _plistObject(height),
                    kCMFormatDescriptionKey_CleanApertureHorizontalOffset: _plistObject(horizontalOffet),
                    kCMFormatDescriptionKey_CleanApertureVerticalOffset: _plistObject(verticalOffset),
                ] as [String: Any])
            }

            public static func cleanAperture(width: (numerator: Int, denominator: Int), height: (numerator: Int, denominator: Int),
                                             horizontalOffet: (numerator: Int, denominator: Int),
                                             verticalOffset: (numerator: Int, denominator: Int)) -> CMFormatDescription.Extensions.Value {
                func ratio(_ r: (numerator: Int, denominator: Int)) -> [Int] { [r.numerator, r.denominator] }
                func value(_ r: (numerator: Int, denominator: Int)) -> Double {
                    r.denominator == 0 ? 0 : Double(r.numerator) / Double(r.denominator)
                }
                return Value(any: [
                    kCMFormatDescriptionKey_CleanApertureWidthRational: ratio(width),
                    kCMFormatDescriptionKey_CleanApertureHeightRational: ratio(height),
                    kCMFormatDescriptionKey_CleanApertureHorizontalOffsetRational: ratio(horizontalOffet),
                    kCMFormatDescriptionKey_CleanApertureVerticalOffsetRational: ratio(verticalOffset),
                    kCMFormatDescriptionKey_CleanApertureWidth: value(width),
                    kCMFormatDescriptionKey_CleanApertureHeight: value(height),
                    kCMFormatDescriptionKey_CleanApertureHorizontalOffset: value(horizontalOffet),
                    kCMFormatDescriptionKey_CleanApertureVerticalOffset: value(verticalOffset),
                ] as [String: Any])
            }

            public static func pixelAspectRatio<Horizontal, Vertical>(horizontalSpacing: Horizontal, verticalSpacing: Vertical)
                -> CMFormatDescription.Extensions.Value where Horizontal: Numeric, Vertical: Numeric {
                Value(any: [
                    kCMFormatDescriptionKey_PixelAspectRatioHorizontalSpacing: _plistObject(horizontalSpacing),
                    kCMFormatDescriptionKey_PixelAspectRatioVerticalSpacing: _plistObject(verticalSpacing),
                ] as [String: Any])
            }

            public static func fieldDetail(_ fieldDetail: FieldDetail) -> Value { Value(any: fieldDetail.rawValue) }
            public static func colorPrimaries(_ colorPrimaries: ColorPrimaries) -> Value { Value(any: colorPrimaries.rawValue) }
            public static func transferFunction(_ transferFunction: TransferFunction) -> Value { Value(any: transferFunction.rawValue) }
            public static func yCbCrMatrix(_ yCbCrMatrix: YCbCrMatrix) -> Value { Value(any: yCbCrMatrix.rawValue) }
            public static func chromaLocation(_ chromaLocation: ChromaLocation) -> Value { Value(any: chromaLocation.rawValue) }
            public static func mpeg2VideoProfile(_ mpeg2VideoProfile: MPEG2VideoProfile) -> Value {
                Value(any: Int32(bitPattern: mpeg2VideoProfile.rawValue))
            }
            public static func vendor(_ vendor: Vendor) -> Value { Value(any: vendor.rawValue) }
            /// A vendor given by its four-character code.
            public static func vendor(_ fourCC: String) -> Value { Value(any: fourCC) }
            public static func alphaChannelMode(_ alphaChannelMode: AlphaChannelMode) -> Value { Value(any: alphaChannelMode.rawValue) }
            public static func logTransferFunction(_ logTransferFunction: LogTransferFunction) -> Value {
                Value(any: logTransferFunction.rawValue)
            }
            public static func heroEye(_ heroEye: HeroEye) -> Value { Value(any: heroEye.rawValue) }
            public static func projectionKind(_ projectionKind: ProjectionKind) -> Value { Value(any: projectionKind.rawValue) }
            public static func viewPackingKind(_ viewPackingKind: ViewPackingKind) -> Value { Value(any: viewPackingKind.rawValue) }

            /// A QuickTime text colour (16-bit components), from components from 0 to 1.
            public static func qtTextColor(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) -> Value {
                func c(_ v: CGFloat) -> Int { Int((Swift.min(Swift.max(v, 0), 1) * 65535).rounded()) }
                return Value(any: [kCMTextFormatDescriptionColor_Red: c(red), kCMTextFormatDescriptionColor_Green: c(green),
                                   kCMTextFormatDescriptionColor_Blue: c(blue), kCMTextFormatDescriptionColor_Alpha: c(alpha)])
            }

            /// A 3GPP text colour, with 8-bit components, from 0 to 1.
            public static func mobile3GPPTextColor(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) -> Value {
                func c(_ v: CGFloat) -> Int { Int((Swift.min(Swift.max(v, 0), 1) * 255).rounded()) }
                return Value(any: [kCMTextFormatDescriptionColor_Red: c(red), kCMTextFormatDescriptionColor_Green: c(green),
                                   kCMTextFormatDescriptionColor_Blue: c(blue), kCMTextFormatDescriptionColor_Alpha: c(alpha)])
            }

            /// The fonts the text uses, by their local IDs.
            public static func fontTable(_ fontTable: [Int: String]) -> Value {
                var d: [String: String] = [:]
                for (k, v) in fontTable { d[String(k)] = v }
                return Value(any: d)
            }

            public static func qtTextDefaultStyle(startChar: Int, height: Int, ascent: Int, localFontID: Int, fontFace: FontFace,
                                                  fontSize: Int, foregroundColor: Value, defaultFontName: String?) -> Value {
                var d: [String: Any] = [
                    kCMTextFormatDescriptionStyle_StartChar: startChar, kCMTextFormatDescriptionStyle_Height: height,
                    kCMTextFormatDescriptionStyle_Ascent: ascent, kCMTextFormatDescriptionStyle_Font: localFontID,
                    kCMTextFormatDescriptionStyle_FontFace: Int(fontFace.rawValue), kCMTextFormatDescriptionStyle_FontSize: fontSize,
                    kCMTextFormatDescriptionStyle_ForegroundColor: foregroundColor.propertyListRepresentation,
                ]
                if let defaultFontName { d[kCMTextFormatDescriptionExtension_DefaultFontName] = defaultFontName }
                return Value(any: d)
            }

            public static func mobile3GPPTextDefaultStyle(startChar: Int, endChar: Int, localFontID: Int, fontFace: FontFace,
                                                          fontSize: Int, foregroundColor: Value) -> Value {
                Value(any: [
                    kCMTextFormatDescriptionStyle_StartChar: startChar, kCMTextFormatDescriptionStyle_EndChar: endChar,
                    kCMTextFormatDescriptionStyle_Font: localFontID, kCMTextFormatDescriptionStyle_FontFace: Int(fontFace.rawValue),
                    kCMTextFormatDescriptionStyle_FontSize: fontSize,
                    kCMTextFormatDescriptionStyle_ForegroundColor: foregroundColor.propertyListRepresentation,
                ] as [String: Any])
            }

            /// A text box, in pixels from the track's top left.
            public static func textRect(top: Int, left: Int, bottom: Int, right: Int) -> Value {
                Value(any: [kCMTextFormatDescriptionRect_Top: top, kCMTextFormatDescriptionRect_Left: left,
                            kCMTextFormatDescriptionRect_Bottom: bottom, kCMTextFormatDescriptionRect_Right: right])
            }

            public static func textDisplayFlags(_ textDisplayFlags: Set<TextDisplayFlags>) -> Value {
                Value(any: textDisplayFlags.reduce(UInt32(0)) { $0 | $1.rawValue })
            }

            public static func textJustification(_ textJustification: TextJustification) -> Value {
                Value(any: Int(textJustification.rawValue))
            }

            /// A time code track's source name and its language code.
            public static func sourceReferenceName(value: String, langCode: Int) -> Value {
                Value(any: [kCMTimeCodeFormatDescriptionKey_Value: value, kCMTimeCodeFormatDescriptionKey_LangCode: langCode] as [String: Any])
            }

            public struct FieldDetail: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct ColorPrimaries: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct TransferFunction: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct YCbCrMatrix: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct ChromaLocation: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct Vendor: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct AlphaChannelMode: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct LogTransferFunction: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct HeroEye: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct ProjectionKind: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct ViewPackingKind: RawRepresentable, Hashable, @unchecked Sendable {
                public var rawValue: CFString
                public init(rawValue: CFString) { self.rawValue = rawValue }
            }
            public struct MPEG2VideoProfile: RawRepresentable, Hashable, @unchecked Sendable, CustomStringConvertible {
                public var rawValue: FourCharCode
                public init(rawValue: FourCharCode) { self.rawValue = rawValue }
                public init(rawValue: Int32) { self.rawValue = FourCharCode(bitPattern: rawValue) }
                public init(string: String) { rawValue = _fourCC(string) }
                public var description: String { _fourCCString(rawValue) }
            }
            public struct FontFace: OptionSet, Hashable, Sendable {
                public var rawValue: UInt8
                public init(rawValue: UInt8) { self.rawValue = rawValue }
            }
            public struct TextDisplayFlags: RawRepresentable, Hashable, Sendable {
                public var rawValue: CMTextDisplayFlags
                public init(rawValue: CMTextDisplayFlags) { self.rawValue = rawValue }
                /// Just the scroll direction bits.
                public var scrollDirection: TextDisplayFlags { TextDisplayFlags(rawValue: rawValue & kCMTextDisplayFlag_scrollDirectionMask) }
            }
            public struct TextJustification: RawRepresentable, Hashable, Sendable {
                public var rawValue: Int8
                public init(rawValue: Int8) { self.rawValue = rawValue }
            }
        }
    }
}

// MARK: - Functions

public func CMFormatDescriptionGetTypeID() -> CFTypeID { CMFormatDescription.typeID }

public func CMFormatDescriptionCreate(allocator: CFAllocator?, mediaType: CMMediaType, mediaSubType: FourCharCode,
                                      extensions: CFDictionary?,
                                      formatDescriptionOut: UnsafeMutablePointer<CMFormatDescription?>) -> OSStatus {
    formatDescriptionOut.pointee = CMFormatDescription(mediaType: mediaType, mediaSubType: mediaSubType,
                                                       extensions: _stringKeyed(extensions))
    return _noErr
}

public func CMFormatDescriptionEqual(_ formatDescription: CMFormatDescription?,
                                     otherFormatDescription: CMFormatDescription?) -> Bool {
    switch (formatDescription, otherFormatDescription) {
    case (nil, nil): return true
    case let (a?, b?): return a == b
    default: return false
    }
}

public func CMFormatDescriptionEqualIgnoringExtensionKeys(_ formatDescription: CMFormatDescription?,
                                                          otherFormatDescription: CMFormatDescription?,
                                                          extensionKeysToIgnore formatDescriptionExtensionKeysToIgnore: CFTypeRef?,
                                                          sampleDescriptionExtensionAtomKeysToIgnore: CFTypeRef?) -> Bool {
    guard let a = formatDescription, let b = otherFormatDescription else { return formatDescription == nil && otherFormatDescription == nil }
    func keys(_ ref: CFTypeRef?) -> [String] {
        if let s = ref as? String { return [s] }
        if let s = ref as? NSString { return [String(describing: s)] }
        if let a = ref as? [String] { return a }
        if let a = ref as? NSArray { return a.compactMap { ($0 as? String) ?? ($0 as? NSString).map { String(describing: $0) } } }
        return []
    }
    return _equal(a, b, ignoring: keys(formatDescriptionExtensionKeysToIgnore),
                  atomsIgnoring: keys(sampleDescriptionExtensionAtomKeysToIgnore))
}

public func CMFormatDescriptionGetExtension(_ desc: CMFormatDescription, extensionKey: CFString) -> CFPropertyList? {
    desc._extensions[extensionKey]
}

public func CMFormatDescriptionGetExtensions(_ desc: CMFormatDescription) -> CFDictionary? {
    desc._extensions.isEmpty ? nil : desc._extensions
}

public func CMFormatDescriptionGetMediaSubType(_ desc: CMFormatDescription) -> FourCharCode { desc._mediaSubType }

public func CMFormatDescriptionGetMediaType(_ desc: CMFormatDescription) -> CMMediaType { desc._mediaType }

public func CMVideoFormatDescriptionCreate(allocator: CFAllocator?, codecType: CMVideoCodecType, width: Int32, height: Int32,
                                           extensions: CFDictionary?,
                                           formatDescriptionOut: UnsafeMutablePointer<CMVideoFormatDescription?>) -> OSStatus {
    guard width >= 0, height >= 0 else { return kCMFormatDescriptionError_InvalidParameter }
    formatDescriptionOut.pointee = CMFormatDescription(mediaType: kCMMediaType_Video, mediaSubType: codecType,
                                                       extensions: _stringKeyed(extensions),
                                                       dimensions: CMVideoDimensions(width: width, height: height))
    return _noErr
}

public func CMVideoFormatDescriptionGetDimensions(_ videoDesc: CMVideoFormatDescription) -> CMVideoDimensions { videoDesc.dimensions }

public func CMVideoFormatDescriptionGetPresentationDimensions(_ videoDesc: CMVideoFormatDescription, usePixelAspectRatio: Bool,
                                                              useCleanAperture: Bool) -> CGSize {
    videoDesc.presentationDimensions(usePixelAspectRatio: usePixelAspectRatio, useCleanAperture: useCleanAperture)
}

public func CMVideoFormatDescriptionGetCleanAperture(_ videoDesc: CMVideoFormatDescription, originIsAtTopLeft: Bool) -> CGRect {
    videoDesc.cleanAperture(originIsAtTopLeft: originIsAtTopLeft)
}

public func CMVideoFormatDescriptionGetExtensionKeysCommonWithImageBuffers() -> CFArray {
    [
        kCMFormatDescriptionExtension_CleanAperture, kCMFormatDescriptionExtension_FieldCount,
        kCMFormatDescriptionExtension_FieldDetail, kCMFormatDescriptionExtension_PixelAspectRatio,
        kCMFormatDescriptionExtension_ColorPrimaries, kCMFormatDescriptionExtension_TransferFunction,
        kCMFormatDescriptionExtension_GammaLevel, kCMFormatDescriptionExtension_YCbCrMatrix,
        kCMFormatDescriptionExtension_ICCProfile, kCMFormatDescriptionExtension_ChromaLocationTopField,
        kCMFormatDescriptionExtension_ChromaLocationBottomField, kCMFormatDescriptionExtension_MasteringDisplayColorVolume,
        kCMFormatDescriptionExtension_ContentLightLevelInfo, kCMFormatDescriptionExtension_AlphaChannelMode,
    ]
}

private func _collectParameterSets(_ count: Int, _ pointers: UnsafePointer<UnsafePointer<UInt8>>, _ sizes: UnsafePointer<Int>) -> [Data] {
    (0..<count).map { Data(bytes: pointers[$0], count: sizes[$0]) }
}

public func CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: CFAllocator?, parameterSetCount: Int,
                                                                parameterSetPointers: UnsafePointer<UnsafePointer<UInt8>>,
                                                                parameterSetSizes: UnsafePointer<Int>,
                                                                nalUnitHeaderLength NALUnitHeaderLength: Int32,
                                                                formatDescriptionOut: UnsafeMutablePointer<CMFormatDescription?>) -> OSStatus {
    let sets = _collectParameterSets(parameterSetCount, parameterSetPointers, parameterSetSizes)
    var status: OSStatus = 0
    guard let made = _makeH264(sets, nalUnitHeaderLength: Int(NALUnitHeaderLength), status: &status) else { return status }
    formatDescriptionOut.pointee = CMFormatDescription(mediaType: kCMMediaType_Video, mediaSubType: kCMVideoCodecType_H264,
                                                       extensions: made.extensions, dimensions: made.dimensions,
                                                       parameterSets: sets, nalUnitHeaderLength: Int(NALUnitHeaderLength))
    return _noErr
}

public func CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: CFAllocator?, parameterSetCount: Int,
                                                                parameterSetPointers: UnsafePointer<UnsafePointer<UInt8>>,
                                                                parameterSetSizes: UnsafePointer<Int>,
                                                                nalUnitHeaderLength NALUnitHeaderLength: Int32, extensions: CFDictionary?,
                                                                formatDescriptionOut: UnsafeMutablePointer<CMFormatDescription?>) -> OSStatus {
    let sets = _collectParameterSets(parameterSetCount, parameterSetPointers, parameterSetSizes)
    var status: OSStatus = 0
    guard let dims = _makeHEVC(sets, nalUnitHeaderLength: Int(NALUnitHeaderLength), status: &status) else { return status }
    formatDescriptionOut.pointee = CMFormatDescription(mediaType: kCMMediaType_Video, mediaSubType: kCMVideoCodecType_HEVC,
                                                       extensions: _stringKeyed(extensions), dimensions: dims,
                                                       parameterSets: sets, nalUnitHeaderLength: Int(NALUnitHeaderLength))
    return _noErr
}

private func _parameterSetAtIndex(_ desc: CMFormatDescription, _ subType: FourCharCode, _ index: Int,
                                  _ pointerOut: UnsafeMutablePointer<UnsafePointer<UInt8>?>?, _ sizeOut: UnsafeMutablePointer<Int>?,
                                  _ countOut: UnsafeMutablePointer<Int>?, _ lengthOut: UnsafeMutablePointer<Int32>?) -> OSStatus {
    guard desc._mediaSubType == subType, let length = desc._nalUnitHeaderLength else { return kCMFormatDescriptionError_InvalidParameter }
    countOut?.pointee = desc._parameterSets.count
    lengthOut?.pointee = Int32(length)
    if pointerOut != nil || sizeOut != nil {
        guard desc._parameterSets.indices.contains(index) else { return kCMFormatDescriptionError_InvalidParameter }
        pointerOut?.pointee = UnsafePointer(desc._parameterSets[index].baseAddress)
        sizeOut?.pointee = desc._parameterSets[index].count
    }
    return _noErr
}

public func CMVideoFormatDescriptionGetH264ParameterSetAtIndex(_ videoDesc: CMFormatDescription, parameterSetIndex: Int,
                                                               parameterSetPointerOut: UnsafeMutablePointer<UnsafePointer<UInt8>?>?,
                                                               parameterSetSizeOut: UnsafeMutablePointer<Int>?,
                                                               parameterSetCountOut: UnsafeMutablePointer<Int>?,
                                                               nalUnitHeaderLengthOut NALUnitHeaderLengthOut: UnsafeMutablePointer<Int32>?) -> OSStatus {
    _parameterSetAtIndex(videoDesc, kCMVideoCodecType_H264, parameterSetIndex, parameterSetPointerOut, parameterSetSizeOut,
                         parameterSetCountOut, NALUnitHeaderLengthOut)
}

public func CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(_ videoDesc: CMFormatDescription, parameterSetIndex: Int,
                                                               parameterSetPointerOut: UnsafeMutablePointer<UnsafePointer<UInt8>?>?,
                                                               parameterSetSizeOut: UnsafeMutablePointer<Int>?,
                                                               parameterSetCountOut: UnsafeMutablePointer<Int>?,
                                                               nalUnitHeaderLengthOut NALUnitHeaderLengthOut: UnsafeMutablePointer<Int32>?) -> OSStatus {
    _parameterSetAtIndex(videoDesc, kCMVideoCodecType_HEVC, parameterSetIndex, parameterSetPointerOut, parameterSetSizeOut,
                         parameterSetCountOut, NALUnitHeaderLengthOut)
}

public func CMMuxedFormatDescriptionCreate(allocator: CFAllocator?, muxType: CMMuxedStreamType, extensions: CFDictionary?,
                                           formatDescriptionOut: UnsafeMutablePointer<CMMuxedFormatDescription?>) -> OSStatus {
    formatDescriptionOut.pointee = CMFormatDescription(mediaType: kCMMediaType_Muxed, mediaSubType: muxType,
                                                       extensions: _stringKeyed(extensions))
    return _noErr
}

public func CMTimeCodeFormatDescriptionCreate(allocator: CFAllocator?, timeCodeFormatType: CMTimeCodeFormatType, frameDuration: CMTime,
                                              frameQuanta: UInt32, flags: UInt32, extensions: CFDictionary?,
                                              formatDescriptionOut: UnsafeMutablePointer<CMTimeCodeFormatDescription?>) -> OSStatus {
    guard frameDuration.isNumeric else { return kCMFormatDescriptionError_InvalidParameter }
    formatDescriptionOut.pointee = CMFormatDescription(mediaType: kCMMediaType_TimeCode, mediaSubType: timeCodeFormatType,
                                                       extensions: _stringKeyed(extensions),
                                                       timeCode: (frameDuration, frameQuanta, flags))
    return _noErr
}

public func CMTimeCodeFormatDescriptionGetFrameDuration(_ timeCodeFormatDescription: CMTimeCodeFormatDescription) -> CMTime {
    timeCodeFormatDescription.frameDuration
}

public func CMTimeCodeFormatDescriptionGetFrameQuanta(_ timeCodeFormatDescription: CMTimeCodeFormatDescription) -> UInt32 {
    timeCodeFormatDescription.frameQuanta
}

public func CMTimeCodeFormatDescriptionGetTimeCodeFlags(_ desc: CMTimeCodeFormatDescription) -> UInt32 { desc._timeCode?.flags ?? 0 }

public func CMAudioFormatDescriptionEqual(_ formatDescription: CMAudioFormatDescription,
                                          otherFormatDescription: CMAudioFormatDescription,
                                          equalityMask: CMAudioFormatDescriptionMask,
                                          equalityMaskOut: UnsafeMutablePointer<CMAudioFormatDescriptionMask>?) -> Bool {
    let sameKind = formatDescription._mediaType == otherFormatDescription._mediaType
        && formatDescription._mediaSubType == otherFormatDescription._mediaSubType
    var equal: CMAudioFormatDescriptionMask = 0
    if sameKind {
        let a = formatDescription._audio, b = otherFormatDescription._audio
        if a?.streamDescription == b?.streamDescription { equal |= kCMAudioFormatDescriptionMask_StreamBasicDescription }
        if a?.magicCookie == b?.magicCookie { equal |= kCMAudioFormatDescriptionMask_MagicCookie }
        if a?.layoutBytes == b?.layoutBytes { equal |= kCMAudioFormatDescriptionMask_ChannelLayout }
    }
    if _sameValues(formatDescription._extensions, otherFormatDescription._extensions) {
        equal |= kCMAudioFormatDescriptionMask_Extensions
    }
    equal &= equalityMask
    equalityMaskOut?.pointee = equal
    return equal == equalityMask
}

// MARK: Text descriptions

private func _textExtensions(_ desc: CMFormatDescription) -> [String: AnyObject]? {
    desc._mediaType == kCMMediaType_Text || desc._mediaType == kCMMediaType_Subtitle ? desc._extensions : nil
}

public func CMTextFormatDescriptionGetDisplayFlags(_ desc: CMFormatDescription,
                                                   displayFlagsOut: UnsafeMutablePointer<CMTextDisplayFlags>) -> OSStatus {
    guard let ext = _textExtensions(desc) else { return kCMFormatDescriptionError_InvalidParameter }
    displayFlagsOut.pointee = CMTextDisplayFlags(truncatingIfNeeded: Int64(_number(ext[kCMTextFormatDescriptionExtension_DisplayFlags]) ?? 0))
    return _noErr
}

public func CMTextFormatDescriptionGetJustification(_ desc: CMFormatDescription,
                                                    horizontalOut horizontaJustificationlOut: UnsafeMutablePointer<CMTextJustificationValue>?,
                                                    verticalOut verticalJustificationOut: UnsafeMutablePointer<CMTextJustificationValue>?) -> OSStatus {
    guard let ext = _textExtensions(desc) else { return kCMFormatDescriptionError_InvalidParameter }
    func value(_ key: String) -> CMTextJustificationValue {
        CMTextJustificationValue(truncatingIfNeeded: Int(_number(ext[key]) ?? 0))
    }
    let single = ext[kCMTextFormatDescriptionExtension_TextJustification].map { _ in value(kCMTextFormatDescriptionExtension_TextJustification) }
    horizontaJustificationlOut?.pointee = single ?? value(kCMTextFormatDescriptionExtension_HorizontalJustification)
    verticalJustificationOut?.pointee = single ?? value(kCMTextFormatDescriptionExtension_VerticalJustification)
    return _noErr
}

public func CMTextFormatDescriptionGetDefaultTextBox(_ desc: CMFormatDescription, originIsAtTopLeft: Bool, heightOfTextTrack: CGFloat,
                                                     defaultTextBoxOut: UnsafeMutablePointer<CGRect>) -> OSStatus {
    guard let ext = _textExtensions(desc) else { return kCMFormatDescriptionError_InvalidParameter }
    guard let box = ext[kCMTextFormatDescriptionExtension_DefaultTextBox] as? NSDictionary else {
        defaultTextBoxOut.pointee = .zero
        return _noErr
    }
    let top = _number(box[kCMTextFormatDescriptionRect_Top]) ?? 0, left = _number(box[kCMTextFormatDescriptionRect_Left]) ?? 0
    let bottom = _number(box[kCMTextFormatDescriptionRect_Bottom]) ?? 0, right = _number(box[kCMTextFormatDescriptionRect_Right]) ?? 0
    let y = originIsAtTopLeft ? top : Double(heightOfTextTrack) - bottom
    defaultTextBoxOut.pointee = CGRect(x: left, y: y, width: right - left, height: bottom - top)
    return _noErr
}

public func CMTextFormatDescriptionGetFontName(_ desc: CMFormatDescription, localFontID: UInt16,
                                               fontNameOut: AutoreleasingUnsafeMutablePointer<CFString?>) -> OSStatus {
    do {
        fontNameOut.pointee = try desc.fontName(localFontID: Int(localFontID))
        return _noErr
    } catch {
        return kCMFormatDescriptionError_InvalidParameter
    }
}

public func CMTextFormatDescriptionGetDefaultStyle(_ desc: CMFormatDescription, localFontIDOut: UnsafeMutablePointer<UInt16>?,
                                                   boldOut: UnsafeMutablePointer<DarwinBoolean>?,
                                                   italicOut: UnsafeMutablePointer<DarwinBoolean>?,
                                                   underlineOut: UnsafeMutablePointer<DarwinBoolean>?,
                                                   fontSizeOut: UnsafeMutablePointer<CGFloat>?,
                                                   colorComponentsOut: UnsafeMutablePointer<CGFloat>?) -> OSStatus {
    guard let ext = _textExtensions(desc) else { return kCMFormatDescriptionError_InvalidParameter }
    let style = ext[kCMTextFormatDescriptionExtension_DefaultStyle] as? NSDictionary
    let face = UInt8(truncatingIfNeeded: Int(_number(style?[kCMTextFormatDescriptionStyle_FontFace]) ?? 0))
    localFontIDOut?.pointee = UInt16(truncatingIfNeeded: Int(_number(style?[kCMTextFormatDescriptionStyle_Font]) ?? 0))
    boldOut?.pointee = DarwinBoolean(face & 1 != 0)
    italicOut?.pointee = DarwinBoolean(face & 2 != 0)
    underlineOut?.pointee = DarwinBoolean(face & 4 != 0)
    fontSizeOut?.pointee = CGFloat(_number(style?[kCMTextFormatDescriptionStyle_FontSize]) ?? 0)
    if let colorComponentsOut {
        let color = style?[kCMTextFormatDescriptionStyle_ForegroundColor] as? NSDictionary
        // 3GPP colours are 8-bit, QuickTime's 16-bit.
        let scale: Double = desc._mediaSubType == kCMTextFormatType_3GText ? 255 : 65535
        let keys = [kCMTextFormatDescriptionColor_Red, kCMTextFormatDescriptionColor_Green, kCMTextFormatDescriptionColor_Blue,
                    kCMTextFormatDescriptionColor_Alpha]
        for (i, k) in keys.enumerated() {
            colorComponentsOut[i] = CGFloat((_number(color?[k]) ?? (k == kCMTextFormatDescriptionColor_Alpha ? scale : 0)) / scale)
        }
    }
    return _noErr
}

// MARK: - Parameter sets

/// A reader of exp-Golomb coded bits, with the emulation prevention bytes taken out.
private struct _BitReader {
    var bytes: [UInt8]
    var bit = 0

    init(nal: Data, headerLength: Int) {
        var out: [UInt8] = []
        var zeros = 0
        for (i, b) in nal.enumerated() where i >= headerLength {
            if zeros >= 2 && b == 3 { zeros = 0; continue }
            zeros = b == 0 ? zeros + 1 : 0
            out.append(b)
        }
        bytes = out
    }

    mutating func u(_ n: Int) -> UInt32? {
        var v: UInt32 = 0
        for _ in 0..<n {
            guard bit / 8 < bytes.count else { return nil }
            v = v << 1 | UInt32((bytes[bit / 8] >> (7 - UInt8(bit % 8))) & 1)
            bit += 1
        }
        return v
    }

    mutating func skip(_ n: Int) -> Bool {
        guard bit + n <= bytes.count * 8 else { return false }
        bit += n
        return true
    }

    mutating func ue() -> UInt32? {
        var zeros = 0
        while true {
            guard let b = u(1) else { return nil }
            if b == 1 { break }
            zeros += 1
            if zeros > 31 { return nil }
        }
        guard let rest = u(zeros) else { return nil }
        return (1 << zeros) - 1 + rest
    }

    mutating func se() -> Int32? {
        guard let k = ue() else { return nil }
        return k % 2 == 1 ? Int32((k + 1) / 2) : -Int32(k / 2)
    }
}

/// The picture size an H.264 sequence parameter set gives.
func _h264Dimensions(_ sps: Data) -> CMVideoDimensions? {
    var r = _BitReader(nal: sps, headerLength: 1)
    guard let profile = r.u(8), r.skip(16), r.ue() != nil else { return nil }
    var chroma: UInt32 = 1, separate = false
    if [100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135].contains(profile) {
        guard let c = r.ue() else { return nil }
        chroma = c
        if c == 3 { separate = r.u(1) == 1 }
        guard r.ue() != nil, r.ue() != nil, r.skip(1), let scaling = r.u(1) else { return nil }
        if scaling == 1 {
            for i in 0..<(chroma == 3 ? 12 : 8) {
                guard let present = r.u(1) else { return nil }
                guard present == 1 else { continue }
                var last: Int32 = 8, next: Int32 = 8
                for _ in 0..<(i < 6 ? 16 : 64) {
                    if next != 0 {
                        guard let delta = r.se() else { return nil }
                        next = (last + delta + 256) % 256
                    }
                    if next != 0 { last = next }
                }
            }
        }
    }
    guard r.ue() != nil, let pocType = r.ue() else { return nil }
    if pocType == 0 {
        guard r.ue() != nil else { return nil }
    } else if pocType == 1 {
        guard r.skip(1), r.se() != nil, r.se() != nil, let n = r.ue() else { return nil }
        for _ in 0..<n { guard r.se() != nil else { return nil } }
    }
    guard r.ue() != nil, r.skip(1), let wMbs = r.ue(), let hMaps = r.ue(), let frameMbsOnly = r.u(1) else { return nil }
    if frameMbsOnly == 0 { guard r.skip(1) else { return nil } }
    guard r.skip(1), let cropping = r.u(1) else { return nil }
    var crop: (l: UInt32, r: UInt32, t: UInt32, b: UInt32) = (0, 0, 0, 0)
    if cropping == 1 {
        guard let l = r.ue(), let rr = r.ue(), let t = r.ue(), let b = r.ue() else { return nil }
        crop = (l, rr, t, b)
    }
    let fieldFactor = 2 - Int(frameMbsOnly)
    let arrayType = separate ? 0 : chroma
    let cropX = arrayType == 0 ? 1 : (chroma == 3 ? 1 : 2)
    let cropY = arrayType == 0 ? fieldFactor : (chroma == 1 ? 2 : 1) * fieldFactor
    let width = Int(wMbs + 1) * 16 - cropX * Int(crop.l + crop.r)
    let height = fieldFactor * Int(hMaps + 1) * 16 - cropY * Int(crop.t + crop.b)
    guard width > 0, height > 0 else { return nil }
    return CMVideoDimensions(width: Int32(width), height: Int32(height))
}

/// The picture size an HEVC sequence parameter set gives.
func _hevcDimensions(_ sps: Data) -> CMVideoDimensions? {
    var r = _BitReader(nal: sps, headerLength: 2)
    guard r.skip(4), let maxSubLayers = r.u(3), r.skip(1) else { return nil }
    // profile_tier_level: the general profile (88 bits) and level (8 bits), then the sub-layers'.
    guard r.skip(96) else { return nil }
    var profilePresent: [Bool] = [], levelPresent: [Bool] = []
    for _ in 0..<maxSubLayers {
        guard let p = r.u(1), let l = r.u(1) else { return nil }
        profilePresent.append(p == 1)
        levelPresent.append(l == 1)
    }
    if maxSubLayers > 0 { for _ in maxSubLayers..<8 { guard r.skip(2) else { return nil } } }
    for i in 0..<Int(maxSubLayers) {
        if profilePresent[i] { guard r.skip(88) else { return nil } }
        if levelPresent[i] { guard r.skip(8) else { return nil } }
    }
    guard r.ue() != nil, let chroma = r.ue() else { return nil }
    if chroma == 3 { guard r.skip(1) else { return nil } }
    guard let w = r.ue(), let h = r.ue(), let window = r.u(1) else { return nil }
    var width = Int(w), height = Int(h)
    if window == 1 {
        guard let l = r.ue(), let rr = r.ue(), let t = r.ue(), let b = r.ue() else { return nil }
        let subW = chroma == 1 || chroma == 2 ? 2 : 1, subH = chroma == 1 ? 2 : 1
        width -= subW * Int(l + rr)
        height -= subH * Int(t + b)
    }
    guard width > 0, height > 0 else { return nil }
    return CMVideoDimensions(width: Int32(width), height: Int32(height))
}

private func _validNALLength(_ n: Int) -> Bool { n == 1 || n == 2 || n == 4 }

/// The dimensions and extensions (with the `avcC` record iOS writes) of an H.264 description.
private func _makeH264(_ sets: [Data], nalUnitHeaderLength: Int, status: inout OSStatus)
    -> (dimensions: CMVideoDimensions, extensions: [String: Any])? {
    guard _validNALLength(nalUnitHeaderLength) else { status = kCMFormatDescriptionError_InvalidParameter; return nil }
    let sps = sets.filter { ($0.first ?? 0) & 0x1f == 7 }, pps = sets.filter { ($0.first ?? 0) & 0x1f == 8 }
    guard let first = sps.first, first.count >= 4, !pps.isEmpty, let dims = _h264Dimensions(first) else {
        status = kCMFormatDescriptionError_InvalidParameter
        return nil
    }
    var avcC: [UInt8] = [1, first[first.startIndex + 1], first[first.startIndex + 2], first[first.startIndex + 3],
                         0xfc | UInt8(nalUnitHeaderLength - 1), 0xe0 | UInt8(sps.count & 0x1f)]
    for s in sps { avcC += [UInt8(s.count >> 8), UInt8(s.count & 0xff)] + s }
    avcC.append(UInt8(pps.count & 0xff))
    for p in pps { avcC += [UInt8(p.count >> 8), UInt8(p.count & 0xff)] + p }
    let ext: [String: Any] = [kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: ["avcC": Data(avcC)]]
    return (dims, ext)
}

private func _makeHEVC(_ sets: [Data], nalUnitHeaderLength: Int, status: inout OSStatus) -> CMVideoDimensions? {
    guard _validNALLength(nalUnitHeaderLength) else { status = kCMFormatDescriptionError_InvalidParameter; return nil }
    func type(_ d: Data) -> UInt8 { ((d.first ?? 0) >> 1) & 0x3f }
    guard sets.contains(where: { type($0) == 32 }), sets.contains(where: { type($0) == 34 }),
          let sps = sets.first(where: { type($0) == 33 }), let dims = _hevcDimensions(sps) else {
        status = kCMFormatDescriptionError_InvalidParameter
        return nil
    }
    return dims
}
