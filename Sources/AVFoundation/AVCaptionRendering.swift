import Foundation
import CoreGraphics
import CoreMedia
import UIKit

/// Keys for caption conversion settings.
public struct AVCaptionSettingsKey: RawRepresentable, Hashable, @unchecked Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let mediaType = AVCaptionSettingsKey(rawValue: "AVCaptionMediaTypeKey")
    public static let mediaSubType = AVCaptionSettingsKey(rawValue: "AVCaptionMediaSubTypeKey")
    public static let timeCodeFrameDuration = AVCaptionSettingsKey(rawValue: "AVCaptionTimeCodeFrameDurationKey")
    public static let useDropFrameTimeCode = AVCaptionSettingsKey(rawValue: "AVCaptionUseDropFrameTimeCodeKey")
}

// MARK: - Rendering

/// Draws captions for a time into a Core Graphics context, using UIKit's text drawing. The context is taken as
/// UIKit's (origin at the top left), as `UIGraphicsImageRenderer` gives one.
open class AVCaptionRenderer: NSObject, @unchecked Sendable {
    /// A span of time during which what's drawn doesn't change.
    open class Scene: NSObject, @unchecked Sendable {
        private let _timeRange: CMTimeRange
        private let _hasActiveCaptions: Bool
        private let _needsPeriodicRefresh: Bool

        init(timeRange: CMTimeRange, hasActiveCaptions: Bool, needsPeriodicRefresh: Bool) {
            _timeRange = timeRange
            _hasActiveCaptions = hasActiveCaptions
            _needsPeriodicRefresh = needsPeriodicRefresh
            super.init()
        }

        open var timeRange: CMTimeRange { _timeRange }
        open var hasActiveCaptions: Bool { _hasActiveCaptions }
        /// Whether a caption in it animates, so it has to be drawn again as time passes.
        open var needsPeriodicRefresh: Bool { _needsPeriodicRefresh }
    }

    private let lock = NSLock()
    private var _captions: [AVCaption] = []
    private var _bounds: CGRect = .zero

    public override init() { super.init() }

    open var captions: [AVCaption] {
        get { lock.withLock { _captions } }
        set { lock.withLock { _captions = newValue.map { ($0.copy() as? AVCaption) ?? $0 } } }
    }

    /// Where the video is in the context.
    open var bounds: CGRect {
        get { lock.withLock { _bounds } }
        set { lock.withLock { _bounds = newValue } }
    }

    open func captionSceneChanges(in consideredTimeRange: CMTimeRange) -> [AVCaptionRenderer.Scene] {
        _captionIntervals(captions, in: consideredTimeRange).map { interval, shown in
            Scene(timeRange: interval, hasActiveCaptions: !shown.isEmpty, needsPeriodicRefresh: shown.contains { $0.animation == .characterReveal })
        }
    }

    /// A sample of how captions look at a render size, for a settings screen.
    open class func captionPreview(forProfileID profileID: String, extendedLanguageTag: String?, renderSize: CGSize) -> NSAttributedString {
        let size = max(12, min(renderSize.width, renderSize.height) / 15)
        return NSAttributedString(string: "Captions look like this.", attributes: [
            .font: UIFont.systemFont(ofSize: size), .foregroundColor: UIColor.white, .backgroundColor: UIColor.black.withAlphaComponent(0.8),
        ])
    }

    /// The caption's text with its styles, as far as UIKit draws them.
    static func attributed(_ caption: AVCaption, fontSize: CGFloat, upTo time: CMTime) -> NSAttributedString {
        var text = caption.text
        if caption.animation == .characterReveal, caption.timeRange.duration.seconds > 0 {
            let fraction = (time - caption.timeRange.start).seconds / caption.timeRange.duration.seconds
            text = String(text.prefix(Int((Double(text.count) * min(1, max(0, fraction))).rounded(.up))))
        }
        let result = NSMutableAttributedString(string: "")
        var index = text.startIndex
        while index < text.endIndex {
            let full = String.Index(utf16Offset: index.utf16Offset(in: text), in: caption.text)
            let (color, colorRun) = caption.textColor(at: full)
            let (background, backgroundRun) = caption.backgroundColor(at: full)
            let (weight, weightRun) = caption.fontWeight(at: full)
            let (style, styleRun) = caption.fontStyle(at: full)
            let (decoration, decorationRun) = caption.decoration(at: full)
            let end = [colorRun, backgroundRun, weightRun, styleRun, decorationRun].map { $0.upperBound.utf16Offset(in: caption.text) }
                .filter { $0 > index.utf16Offset(in: text) }.min() ?? text.utf16.count
            let stop = String.Index(utf16Offset: min(end, text.utf16.count), in: text)
            var font = weight == .bold ? UIFont.boldSystemFont(ofSize: fontSize) : UIFont.systemFont(ofSize: fontSize)
            if style == .italic { font = UIFont.italicSystemFont(ofSize: fontSize) }
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color.map { UIColor(cgColor: $0) } ?? UIColor.white]
            if let background { attributes[.backgroundColor] = UIColor(cgColor: background) }
            if decoration.contains(.underline) { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            if decoration.contains(.lineThrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            result.append(NSAttributedString(string: String(text[index..<stop]), attributes: attributes))
            index = stop > index ? stop : text.index(after: index)
        }
        let paragraph = NSMutableParagraphStyle()
        switch caption.textAlignment {
        case .center: paragraph.alignment = .center
        case .end, .right: paragraph.alignment = .right
        case .start, .left: paragraph.alignment = .left
        }
        result.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: result.length))
        return result
    }

    /// Draws the captions shown at the time into their regions in `bounds` (the bottom fifth without a region).
    open func render(in ctx: CGContext, for time: CMTime) {
        let bounds = self.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        let shown = captions.filter { $0.timeRange.containsTime(time) }
        guard !shown.isEmpty else { return }
        let fontSize = max(10, bounds.height / 18)
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }
        for caption in shown {
            let region = caption.region ?? AVCaptionRegion.subRipTextBottom
            let frame = region._frame(in: bounds).insetBy(dx: bounds.width * 0.02, dy: 0)
            let text = Self.attributed(caption, fontSize: fontSize, upTo: time)
            let size = text.boundingRect(with: CGSize(width: frame.width, height: .greatestFiniteMagnitude),
                                         options: [.usesLineFragmentOrigin], context: nil).size
            var y = frame.minY
            switch region.displayAlignment {
            case .center: y = frame.midY - size.height / 2
            case .after: y = frame.maxY - size.height
            case .before: break
            }
            text.draw(with: CGRect(x: frame.minX, y: y, width: frame.width, height: size.height), options: [.usesLineFragmentOrigin], context: nil)
        }
    }
}

// MARK: - Conversion

/// A change a conversion would make to captions.
open class AVCaptionConversionAdjustment: NSObject, @unchecked Sendable {
    public struct AdjustmentType: RawRepresentable, Hashable, @unchecked Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let timeRange = AdjustmentType(rawValue: "AVCaptionConversionAdjustmentTypeTimeRange")
    }

    private let _type: AdjustmentType

    init(type: AdjustmentType) {
        _type = type
        super.init()
    }

    open var adjustmentType: AVCaptionConversionAdjustment.AdjustmentType { _type }
}

/// Moving or shortening captions so they fit the conversion's time range.
open class AVCaptionConversionTimeRangeAdjustment: AVCaptionConversionAdjustment, @unchecked Sendable {
    private let _start: CMTime
    private let _duration: CMTime

    init(startTimeOffset: CMTime, durationOffset: CMTime) {
        _start = startTimeOffset
        _duration = durationOffset
        super.init(type: .timeRange)
    }

    open var startTimeOffset: CMTime { _start }
    open var durationOffset: CMTime { _duration }
}

/// Something a conversion would lose or change.
open class AVCaptionConversionWarning: NSObject, @unchecked Sendable {
    public struct WarningType: RawRepresentable, Hashable, @unchecked Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        /// Caption data outside the time range.
        public static let excessMediaData = WarningType(rawValue: "AVCaptionConversionWarningTypeExcessMediaData")
    }

    private let _type: WarningType
    private let _range: NSRange
    private let _adjustment: AVCaptionConversionAdjustment?

    init(type: WarningType, rangeOfCaptions: NSRange, adjustment: AVCaptionConversionAdjustment?) {
        _type = type
        _range = rangeOfCaptions
        _adjustment = adjustment
        super.init()
    }

    open var warningType: AVCaptionConversionWarning.WarningType { _type }
    /// Which of the validator's captions it concerns.
    open var rangeOfCaptions: NSRange { _range }
    open var adjustment: AVCaptionConversionAdjustment? { _adjustment }
}

/// Checks whether captions can be converted to a format as they are.
open class AVCaptionConversionValidator: NSObject, @unchecked Sendable {
    public enum Status: Int, @unchecked Sendable {
        case unknown = 0, validating = 1, completed = 2, stopped = 3
    }

    private let lock = NSLock()
    private let _captions: [AVCaption]
    private let _timeRange: CMTimeRange
    private let settings: [AVCaptionSettingsKey: Any]
    private var _status: Status = .unknown
    private var _warnings: [AVCaptionConversionWarning] = []

    public init(captions: [AVCaption], timeRange: CMTimeRange, conversionSettings: [AVCaptionSettingsKey: Any]) {
        _captions = captions
        _timeRange = timeRange
        settings = conversionSettings
        super.init()
    }

    open var status: AVCaptionConversionValidator.Status { lock.withLock { _status } }
    open var captions: [AVCaption] { _captions }
    open var timeRange: CMTimeRange { _timeRange }
    open var warnings: [AVCaptionConversionWarning] { lock.withLock { _warnings } }

    /// The warnings for the captions, one per caption that reaches outside the time range.
    func _validate() -> [AVCaptionConversionWarning] {
        _captions.enumerated().compactMap { i, caption in
            let r = caption.timeRange
            guard _timeRange.isValid, r.isValid, !_timeRange.containsTimeRange(r) else { return nil }
            let start = max(r.start, _timeRange.start)
            let end = min(r.end, _timeRange.end)
            let adjustment = AVCaptionConversionTimeRangeAdjustment(startTimeOffset: start - r.start,
                                                                    durationOffset: max(.zero, end - start) - r.duration)
            return AVCaptionConversionWarning(type: .excessMediaData, rangeOfCaptions: NSRange(location: i, length: 1), adjustment: adjustment)
        }
    }

    /// Checks on a background queue; the handler gets each warning, then nil when done (or stopped).
    open func validateCaptionConversion(warningHandler handler: @escaping @Sendable (AVCaptionConversionWarning?) -> Void) {
        lock.withLock { _status = .validating }
        DispatchQueue.global().async { [self] in
            for warning in _validate() {
                guard status == .validating else { break }
                lock.withLock { _warnings.append(warning) }
                handler(warning)
            }
            lock.withLock { if _status == .validating { _status = .completed } }
            handler(nil)
        }
    }

    open func stopValidating() { lock.withLock { if _status == .validating || _status == .unknown { _status = .stopped } } }
}

/// Fits captions to a format's rules: here, to the conversion's time range when `conformsCaptionsToTimeRange`.
open class AVCaptionFormatConformer: NSObject, @unchecked Sendable {
    private let settings: [AVCaptionSettingsKey: Any]

    public init(conversionSettings: [AVCaptionSettingsKey: Any]) {
        settings = conversionSettings
        super.init()
    }

    open var conformsCaptionsToTimeRange: Bool = false

    /// A copy of the caption that the format can hold: whole frames of `timeCodeFrameDuration`, when given.
    open func conformedCaption(for caption: AVCaption) throws -> AVCaption {
        guard let copy = caption.mutableCopy() as? AVMutableCaption else { return caption }
        if let frame = settings[.timeCodeFrameDuration] as? CMTime, frame.isNumeric, frame.seconds > 0 {
            func snap(_ t: CMTime) -> CMTime {
                CMTime(value: CMTimeValue((t.seconds / frame.seconds).rounded()) * frame.value, timescale: frame.timescale)
            }
            copy.timeRange = CMTimeRange(start: snap(caption.timeRange.start), end: snap(caption.timeRange.end))
        }
        return (copy.copy() as? AVCaption) ?? copy
    }
}
