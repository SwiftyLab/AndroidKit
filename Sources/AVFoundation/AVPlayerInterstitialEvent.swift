import Foundation
import CoreMedia

/// An interstitial (an ad break, say) in a primary item's timeline: when it starts, what plays, and how the
/// primary item resumes afterwards.
open class AVPlayerInterstitialEvent: NSObject, NSCopying {
    open private(set) weak var primaryItem: AVPlayerItem?
    open var identifier: String
    open var time: CMTime
    open var date: Date?
    open var templateItems: [AVPlayerItem]
    open var restrictions: Restrictions
    open var resumptionOffset: CMTime
    open var playoutLimit: CMTime
    open var userDefinedAttributes: [AnyHashable: any Sendable]
    open var alignsStartWithPrimarySegmentBoundary = false
    open var alignsResumptionWithPrimarySegmentBoundary = false
    open var cue: Cue = .noCue
    open var willPlayOnce = false
    open var timelineOccupancy: TimelineOccupancy = .singlePoint
    open var supplementsPrimaryContent = false
    open var contentMayVary = true
    open var plannedDuration: CMTime = .indefinite
    open var skipControlTimeRange: CMTimeRange = .invalid
    open var skipControlLocalizedLabelBundleKey: String?
    /// Set for events that come from a stream's own interstitial schedule; nil for events made in code.
    open internal(set) var assetListResponse: [AnyHashable: any Sendable]?
    open internal(set) var scheduleIdentifier: String?

    init(primaryItem: AVPlayerItem?, identifier: String?, time: CMTime, date: Date?, templateItems: [AVPlayerItem], restrictions: Restrictions,
         resumptionOffset: CMTime, playoutLimit: CMTime, userDefinedAttributes: [AnyHashable: any Sendable]) {
        self.primaryItem = primaryItem
        self.identifier = identifier ?? UUID().uuidString
        self.time = time
        self.date = date
        self.templateItems = templateItems
        self.restrictions = restrictions
        self.resumptionOffset = resumptionOffset
        self.playoutLimit = playoutLimit
        self.userDefinedAttributes = userDefinedAttributes
        super.init()
    }

    public convenience init(primaryItem: AVPlayerItem, time: CMTime) {
        self.init(primaryItem: primaryItem, identifier: nil, time: time, date: nil, templateItems: [], restrictions: [],
                  resumptionOffset: .indefinite, playoutLimit: .invalid, userDefinedAttributes: [:])
    }

    public convenience init(primaryItem: AVPlayerItem, date: Date) {
        self.init(primaryItem: primaryItem, identifier: nil, time: .invalid, date: date, templateItems: [], restrictions: [],
                  resumptionOffset: .indefinite, playoutLimit: .invalid, userDefinedAttributes: [:])
    }

    public convenience init(primaryItem: AVPlayerItem, identifier: String?, time: CMTime, templateItems: [AVPlayerItem], restrictions: Restrictions = [],
                            resumptionOffset: CMTime = .indefinite, playoutLimit: CMTime = .invalid, userDefinedAttributes: [String: Any] = [:]) {
        self.init(primaryItem: primaryItem, identifier: identifier, time: time, date: nil, templateItems: templateItems, restrictions: restrictions,
                  resumptionOffset: resumptionOffset, playoutLimit: playoutLimit, userDefinedAttributes: Self._sendable(userDefinedAttributes))
    }

    public convenience init(primaryItem: AVPlayerItem, identifier: String?, date: Date, templateItems: [AVPlayerItem], restrictions: Restrictions = [],
                            resumptionOffset: CMTime = .indefinite, playoutLimit: CMTime = .invalid, userDefinedAttributes: [String: Any] = [:]) {
        self.init(primaryItem: primaryItem, identifier: identifier, time: .invalid, date: date, templateItems: templateItems, restrictions: restrictions,
                  resumptionOffset: resumptionOffset, playoutLimit: playoutLimit, userDefinedAttributes: Self._sendable(userDefinedAttributes))
    }

    private static func _sendable(_ attributes: [String: Any]) -> [AnyHashable: any Sendable] {
        var out: [AnyHashable: any Sendable] = [:]
        // Property-list values, as iOS takes them.
        for (key, value) in attributes { out[key] = _plist(value) }
        return out
    }

    private static func _plist(_ value: Any) -> any Sendable {
        switch value {
        case let v as String: return v
        case let v as Bool: return v
        case let v as Int: return v
        case let v as Double: return v
        case let v as Date: return v
        case let v as Data: return v
        case let v as [Any]: return v.map(_plist)
        case let v as [String: Any]: return v.mapValues(_plist)
        default: return String(describing: value)
        }
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = AVPlayerInterstitialEvent(primaryItem: primaryItem, identifier: identifier, time: time, date: date, templateItems: templateItems,
                                             restrictions: restrictions, resumptionOffset: resumptionOffset, playoutLimit: playoutLimit,
                                             userDefinedAttributes: userDefinedAttributes)
        copy.alignsStartWithPrimarySegmentBoundary = alignsStartWithPrimarySegmentBoundary
        copy.alignsResumptionWithPrimarySegmentBoundary = alignsResumptionWithPrimarySegmentBoundary
        copy.cue = cue
        copy.willPlayOnce = willPlayOnce
        copy.timelineOccupancy = timelineOccupancy
        copy.supplementsPrimaryContent = supplementsPrimaryContent
        copy.contentMayVary = contentMayVary
        copy.plannedDuration = plannedDuration
        copy.skipControlTimeRange = skipControlTimeRange
        copy.skipControlLocalizedLabelBundleKey = skipControlLocalizedLabelBundleKey
        copy.assetListResponse = assetListResponse
        copy.scheduleIdentifier = scheduleIdentifier
        return copy
    }
}
