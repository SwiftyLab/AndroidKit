import Foundation

/// The activity type of a web page the app is asked to open (a universal link), with the page in `webpageURL`.
public let NSUserActivityTypeBrowsingWeb = "NSUserActivityTypeBrowsingWeb"

/// An app state to hand back later: what a scene gives for state restoration. swift-corelibs-foundation has no
/// `NSUserActivity`; this one keeps the properties and archives to a property list, without Handoff,
/// Spotlight or Siri (`becomeCurrent()` and the eligibility flags do nothing).
open class NSUserActivity: NSObject, @unchecked Sendable {
    open var activityType: String
    open var title: String?
    open var userInfo: [AnyHashable: Any]?
    open var requiredUserInfoKeys: Set<String>?
    open var needsSave = false
    open var webpageURL: URL?
    open var referrerURL: URL?
    open var expirationDate: Date?
    open var keywords: Set<String> = []
    open var supportsContinuationStreams = false
    open weak var delegate: (any NSUserActivityDelegate)?
    open var targetContentIdentifier: String?
    open var isEligibleForHandoff = true
    open var isEligibleForSearch = false
    open var isEligibleForPublicIndexing = false
    open var isEligibleForPrediction = false
    open var persistentIdentifier: String?

    public init(activityType: String) {
        self.activityType = activityType
        super.init()
    }

    public override convenience init() {
        self.init(activityType: Bundle.main.bundleIdentifier.map { $0 + ".activity" } ?? "NSUserActivity")
    }

    open func addUserInfoEntries(from otherDictionary: [AnyHashable: Any]) {
        var info = userInfo ?? [:]
        for (key, value) in otherDictionary { info[key] = value }
        userInfo = info
    }

    open func becomeCurrent() {}
    open func resignCurrent() {}
    open func invalidate() {}

    /// The activity as a property list (string keys and property-list values only), or nil if `userInfo` holds
    /// something else.
    public func _propertyList() -> [String: Any]? {
        var plist: [String: Any] = ["activityType": activityType]
        if let title { plist["title"] = title }
        if let persistentIdentifier { plist["persistentIdentifier"] = persistentIdentifier }
        if let targetContentIdentifier { plist["targetContentIdentifier"] = targetContentIdentifier }
        if let webpageURL { plist["webpageURL"] = webpageURL.absoluteString }
        if let expirationDate { plist["expirationDate"] = expirationDate }
        if !keywords.isEmpty { plist["keywords"] = keywords.sorted() }
        if let userInfo {
            var info: [String: Any] = [:]
            for (key, value) in userInfo {
                guard let key = key as? String else { return nil }
                info[key] = value
            }
            guard PropertyListSerialization.propertyList(info, isValidFor: .binary) else { return nil }
            plist["userInfo"] = info
        }
        return plist
    }

    /// Makes an activity from `_propertyList()`'s output.
    public convenience init?(_propertyList plist: [String: Any]) {
        guard let type = plist["activityType"] as? String else { return nil }
        self.init(activityType: type)
        title = plist["title"] as? String
        persistentIdentifier = plist["persistentIdentifier"] as? String
        targetContentIdentifier = plist["targetContentIdentifier"] as? String
        webpageURL = (plist["webpageURL"] as? String).flatMap(URL.init(string:))
        expirationDate = plist["expirationDate"] as? Date
        keywords = Set(plist["keywords"] as? [String] ?? [])
        if let info = plist["userInfo"] as? [String: Any] {
            userInfo = Dictionary(uniqueKeysWithValues: info.map { (AnyHashable($0.key), $0.value) })
        }
    }
}

public protocol NSUserActivityDelegate: NSObjectProtocol {
    func userActivityWillSave(_ userActivity: NSUserActivity)
    func userActivityWasContinued(_ userActivity: NSUserActivity)
}

extension NSUserActivityDelegate {
    public func userActivityWillSave(_ userActivity: NSUserActivity) {}
    public func userActivityWasContinued(_ userActivity: NSUserActivity) {}
}
