// Tags: a category (a four-character code) and a 64-bit value, used to label the buffers of a tagged buffer group
// (which eye a view is for, which track or layer it comes from, its pixel format). Typed tags know their value's
// Swift type through their category. Pure Swift.
import Foundation

/// A category and a value that label a buffer or a channel.
public class CMTag: Equatable, CustomStringConvertible, @unchecked Sendable {
    public typealias RawCategory = FourCharCode

    /// A tag's value: one of the four kinds a tag can carry.
    public enum Value: @unchecked Sendable, Equatable {
        case flags(UInt64)
        case float64(Float64)
        case int64(Int64)
        case osType(OSType)

        public static func == (a: Value, b: Value) -> Bool {
            switch (a, b) {
            case let (.flags(x), .flags(y)): return x == y
            case let (.float64(x), .float64(y)): return x == y
            case let (.int64(x), .int64(y)): return x == y
            case let (.osType(x), .osType(y)): return x == y
            default: return false
            }
        }
    }

    public final let rawCategory: CMTag.RawCategory
    public final let rawTagValue: CMTag.Value

    public init(rawCategory: CMTag.RawCategory, rawTagValue: CMTag.Value) {
        self.rawCategory = rawCategory
        self.rawTagValue = rawTagValue
    }

    public static func == (lhs: CMTag, rhs: CMTag) -> Bool {
        lhs.rawCategory == rhs.rawCategory && lhs.rawTagValue == rhs.rawTagValue
    }

    /// The category and the value, with the value's kind: `{category:'mdia' value:'vide' <OSType>}`.
    public var description: String {
        let value: String
        switch rawTagValue {
        case .flags(let v): value = "0x" + String(v, radix: 16) + " <flags>"
        case .float64(let v): value = String(format: "%.2f", v) + " <Flt64>"
        case .int64(let v): value = "\(v) <int64>"
        case .osType(let v): value = "'\(_fourCCString(v))' <OSType>"
        }
        return "{category:'\(_fourCCString(rawCategory))' value:\(value)}"
    }

    /// The value as the category's type, or nil when the tag is of another category.
    public func value<T>(onlyIfMatching category: CMTypedTag<T>.Category) -> T? where T: Sendable {
        rawCategory == category.rawCategory ? category.value(for: rawTagValue) : nil
    }

    public static func mediaType(_ value: CMFormatDescription.MediaType) -> CMTypedTag<CMFormatDescription.MediaType> {
        CMTypedTag(category: .mediaType, value: value)
    }

    public static func mediaSubType(_ value: CMFormatDescription.MediaSubType) -> CMTypedTag<CMFormatDescription.MediaSubType> {
        CMTypedTag(category: .mediaSubType, value: value)
    }

    public static func trackID(_ value: CMPersistentTrackID) -> CMTypedTag<CMPersistentTrackID> {
        CMTypedTag(category: .trackID, value: value)
    }

    public static func channelID(_ value: Int64) -> CMTypedTag<Int64> { CMTypedTag(category: .channelID, value: value) }

    public static func videoLayerID(_ value: Int64) -> CMTypedTag<Int64> { CMTypedTag(category: .videoLayerID, value: value) }

    public static func pixelFormat(_ value: OSType) -> CMTypedTag<OSType> { CMTypedTag(category: .pixelFormat, value: value) }

    public static func packingType(_ value: CMPackingType) -> CMTypedTag<CMPackingType> {
        CMTypedTag(category: .packingType, value: value)
    }

    public static func projectionType(_ value: CMProjectionType) -> CMTypedTag<CMProjectionType> {
        CMTypedTag(category: .projectionType, value: value)
    }

    public static func stereoView(_ value: CMStereoViewComponents) -> CMTypedTag<CMStereoViewComponents> {
        CMTypedTag(category: .stereoView, value: value)
    }

    public static func stereoViewInterpretation(_ value: CMStereoViewInterpretationOptions)
        -> CMTypedTag<CMStereoViewInterpretationOptions> {
        CMTypedTag(category: .stereoViewInterpretation, value: value)
    }
}

/// A tag whose category gives its value a Swift type.
public class CMTypedTag<TypedValue>: CMTag, @unchecked Sendable where TypedValue: Sendable {
    public final let category: CMTypedTag<TypedValue>.Category

    public init(category: CMTypedTag<TypedValue>.Category, value: TypedValue) {
        self.category = category
        super.init(rawCategory: category.rawCategory, rawTagValue: category.tagValue(for: value))
    }

    public var value: TypedValue {
        guard let v = category.value(for: rawTagValue) else {
            preconditionFailure("CMTypedTag: the tag's value isn't one its category can read")
        }
        return v
    }

    /// A category, and how its values convert to and from tag values.
    public struct Category: Sendable {
        public let rawCategory: CMTypedTag<TypedValue>.RawCategory
        let _value: @Sendable (CMTag.Value) -> TypedValue?
        let _tagValue: @Sendable (TypedValue) -> CMTag.Value

        public init(rawCategory: CMTypedTag<TypedValue>.RawCategory,
                    valueForTagValue: @escaping @Sendable (CMTag.Value) -> TypedValue?,
                    tagValueForValue: @escaping @Sendable (TypedValue) -> CMTag.Value) {
            self.rawCategory = rawCategory
            _value = valueForTagValue
            _tagValue = tagValueForValue
        }

        public func value(for tagValue: CMTag.Value) -> TypedValue? { _value(tagValue) }

        public func tagValue(for value: TypedValue) -> CMTag.Value { _tagValue(value) }
    }
}

// The categories' codes, as the SDK's `kCMTagCategory_*` constants have them.
let _kTagCategoryMediaType: FourCharCode = 0x6d64_6961 // 'mdia'
let _kTagCategoryMediaSubType: FourCharCode = 0x6d73_7562 // 'msub'
let _kTagCategoryTrackID: FourCharCode = 0x7472_616b // 'trak'
let _kTagCategoryChannelID: FourCharCode = 0x7663_686e // 'vchn'
let _kTagCategoryVideoLayerID: FourCharCode = 0x766c_6179 // 'vlay'
let _kTagCategoryPixelFormat: FourCharCode = 0x7069_7866 // 'pixf'
let _kTagCategoryPackingType: FourCharCode = 0x7061_636b // 'pack'
let _kTagCategoryProjectionType: FourCharCode = 0x7072_6f6a // 'proj'
let _kTagCategoryStereoView: FourCharCode = 0x6579_6573 // 'eyes'
let _kTagCategoryStereoViewInterpretation: FourCharCode = 0x6579_6970 // 'eyip'

private func _osType(_ v: CMTag.Value) -> OSType? {
    if case .osType(let x) = v { return x }
    return nil
}

private func _int64(_ v: CMTag.Value) -> Int64? {
    if case .int64(let x) = v { return x }
    return nil
}

private func _flags(_ v: CMTag.Value) -> UInt64? {
    if case .flags(let x) = v { return x }
    return nil
}

extension CMTypedTag.Category {
    public static var mediaType: CMTypedTag<CMFormatDescription.MediaType>.Category {
        .init(rawCategory: _kTagCategoryMediaType, valueForTagValue: { _osType($0).map(CMFormatDescription.MediaType.init(rawValue:)) },
              tagValueForValue: { .osType($0.rawValue) })
    }

    public static var mediaSubType: CMTypedTag<CMFormatDescription.MediaSubType>.Category {
        .init(rawCategory: _kTagCategoryMediaSubType,
              valueForTagValue: { _osType($0).map(CMFormatDescription.MediaSubType.init(rawValue:)) },
              tagValueForValue: { .osType($0.rawValue) })
    }

    public static var trackID: CMTypedTag<CMPersistentTrackID>.Category {
        .init(rawCategory: _kTagCategoryTrackID, valueForTagValue: { _int64($0).map { CMPersistentTrackID($0) } },
              tagValueForValue: { .int64(Int64($0)) })
    }

    public static var channelID: CMTypedTag<Int64>.Category {
        .init(rawCategory: _kTagCategoryChannelID, valueForTagValue: _int64, tagValueForValue: { .int64($0) })
    }

    public static var videoLayerID: CMTypedTag<Int64>.Category {
        .init(rawCategory: _kTagCategoryVideoLayerID, valueForTagValue: _int64, tagValueForValue: { .int64($0) })
    }

    public static var pixelFormat: CMTypedTag<OSType>.Category {
        .init(rawCategory: _kTagCategoryPixelFormat, valueForTagValue: _osType, tagValueForValue: { .osType($0) })
    }

    public static var packingType: CMTypedTag<CMPackingType>.Category {
        .init(rawCategory: _kTagCategoryPackingType, valueForTagValue: { _osType($0).flatMap { CMPackingType(rawValue: UInt64($0)) } },
              tagValueForValue: { .osType(OSType(truncatingIfNeeded: $0.rawValue)) })
    }

    public static var projectionType: CMTypedTag<CMProjectionType>.Category {
        .init(rawCategory: _kTagCategoryProjectionType,
              valueForTagValue: { _osType($0).flatMap { CMProjectionType(rawValue: UInt64($0)) } },
              tagValueForValue: { .osType(OSType(truncatingIfNeeded: $0.rawValue)) })
    }

    public static var stereoView: CMTypedTag<CMStereoViewComponents>.Category {
        .init(rawCategory: _kTagCategoryStereoView, valueForTagValue: { _flags($0).map(CMStereoViewComponents.init(rawValue:)) },
              tagValueForValue: { .flags($0.rawValue) })
    }

    public static var stereoViewInterpretation: CMTypedTag<CMStereoViewInterpretationOptions>.Category {
        .init(rawCategory: _kTagCategoryStereoViewInterpretation,
              valueForTagValue: { _flags($0).map(CMStereoViewInterpretationOptions.init(rawValue:)) },
              tagValueForValue: { .flags($0.rawValue) })
    }
}

extension Sequence where Self.Element: CMTag {
    /// The tags of the category, typed.
    public func filter<T>(matchingCategory category: CMTypedTag<T>.Category) -> [CMTypedTag<T>] where T: Sendable {
        compactMap { tag in
            if let typed = tag as? CMTypedTag<T>, typed.rawCategory == category.rawCategory { return typed }
            guard tag.rawCategory == category.rawCategory, let v = category.value(for: tag.rawTagValue) else { return nil }
            return CMTypedTag(category: category, value: v)
        }
    }

    public func first<T>(matchingCategory category: CMTypedTag<T>.Category) -> CMTypedTag<T>? where T: Sendable {
        for tag in self where tag.rawCategory == category.rawCategory {
            if let typed = tag as? CMTypedTag<T> { return typed }
            if let v = category.value(for: tag.rawTagValue) { return CMTypedTag(category: category, value: v) }
        }
        return nil
    }

    public func firstValue<T>(matchingCategory category: CMTypedTag<T>.Category) -> T? where T: Sendable {
        first(matchingCategory: category)?.value
    }
}
