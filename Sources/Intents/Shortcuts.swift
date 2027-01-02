// Shortcuts and Siri's own stores: the shortcut an intent or activity makes, relevant shortcuts with their
// relevance providers, and the system-wide stores (voice shortcuts, vocabulary, upcoming media, relevant shortcuts)
// that only Siri reads. Android has no Siri, so those stores are unavailable; the values are real.

import Foundation
import ObjectiveC

// MARK: Shortcuts

/// A shortcut: an intent or a user activity the user can run again.
public enum INShortcut: ReferenceConvertible, @unchecked Sendable {
    public typealias ReferenceType = INShortcutReference

    case intent(INIntent)
    case userActivity(NSUserActivity)

    /// A shortcut for `intent`. As on iOS it's nil for an intent with no subclass of its own (a bare `INIntent`),
    /// which Siri couldn't run.
    public init?(intent: INIntent) {
        guard type(of: intent) != INIntent.self else { return nil }
        self = .intent(intent)
    }

    public init(userActivity: NSUserActivity) {
        self = .userActivity(userActivity)
    }

    public var intent: INIntent? {
        if case .intent(let intent) = self { return intent }
        return nil
    }

    public var userActivity: NSUserActivity? {
        if case .userActivity(let activity) = self { return activity }
        return nil
    }

    public var description: String {
        switch self {
        case .intent(let intent): return "INShortcut(intent: \(intent))"
        case .userActivity(let activity): return "INShortcut(userActivity: \(activity.activityType))"
        }
    }

    public var debugDescription: String { description }

    /// Equal when both wrap the same object.
    public static func == (a: INShortcut, b: INShortcut) -> Bool {
        switch (a, b) {
        case (.intent(let x), .intent(let y)): return x === y || x.isEqual(y)
        case (.userActivity(let x), .userActivity(let y)): return x === y
        default: return false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .intent(let intent): hasher.combine(0); hasher.combine(ObjectIdentifier(intent))
        case .userActivity(let activity): hasher.combine(1); hasher.combine(ObjectIdentifier(activity))
        }
    }
}

/// The class `INShortcut` bridges to, as Objective-C code sees it.
open class INShortcutReference: NSObject, NSCopying, @unchecked Sendable {
    open internal(set) var intent: INIntent?
    open internal(set) var userActivity: NSUserActivity?

    public init?(intent: INIntent) {
        guard type(of: intent) != INIntent.self else { return nil }
        self.intent = intent
        super.init()
    }

    public init(userActivity: NSUserActivity) {
        self.userActivity = userActivity
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        shortcut._bridgeToObjectiveC()
    }

    var shortcut: INShortcut {
        if let intent { return .intent(intent) }
        return .userActivity(userActivity ?? NSUserActivity(activityType: ""))
    }
}

// What lets an `INShortcut` pass as its reference class, as `ReferenceConvertible` asks.
extension INShortcut {
    public func _bridgeToObjectiveC() -> INShortcutReference {
        switch self {
        case .intent(let intent):
            let reference = INShortcutReference(userActivity: NSUserActivity(activityType: ""))
            reference.userActivity = nil
            reference.intent = intent
            return reference
        case .userActivity(let activity): return INShortcutReference(userActivity: activity)
        }
    }

    public static func _forceBridgeFromObjectiveC(_ source: INShortcutReference, result: inout INShortcut?) {
        result = source.shortcut
    }

    public static func _conditionallyBridgeFromObjectiveC(
        _ source: INShortcutReference, result: inout INShortcut?
    ) -> Bool {
        result = source.shortcut
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: INShortcutReference?) -> INShortcut {
        source?.shortcut ?? .userActivity(NSUserActivity(activityType: ""))
    }
}

/// A shortcut the user recorded a phrase for. Only Siri makes these, so Android never hands one out.
open class INVoiceShortcut: NSObject, @unchecked Sendable {
    open internal(set) var identifier: UUID
    open internal(set) var invocationPhrase: String
    open internal(set) var shortcut: INShortcut

    init(identifier: UUID, invocationPhrase: String, shortcut: INShortcut) {
        self.identifier = identifier
        self.invocationPhrase = invocationPhrase
        self.shortcut = shortcut
        super.init()
    }
}

/// The user's voice shortcuts, as Siri keeps them.
open class INVoiceShortcutCenter: NSObject, @unchecked Sendable {
    @available(Android, unavailable, message: "Not available on Android: there are no Siri voice shortcuts")
    open class var shared: INVoiceShortcutCenter { INVoiceShortcutCenter() }

    override init() {
        super.init()
    }

    @available(Android, unavailable, message: "Not available on Android: there are no Siri voice shortcuts")
    open func getAllVoiceShortcuts(
        completion completionHandler: @escaping @Sendable ([INVoiceShortcut]?, (any Error)?) -> Void
    ) {
        completionHandler([], nil)
    }

    @available(Android, unavailable, message: "Not available on Android: there are no Siri voice shortcuts")
    open func allVoiceShortcuts() async throws -> [INVoiceShortcut] { [] }

    @available(Android, unavailable, message: "Not available on Android: there are no Siri voice shortcuts")
    open func getVoiceShortcut(
        with identifier: UUID, completion completionHandler: @escaping @Sendable (INVoiceShortcut?, (any Error)?) -> Void
    ) {
        completionHandler(nil, INIntentError(.voiceShortcutGetFailed))
    }

    @available(Android, unavailable, message: "Not available on Android: there are no Siri voice shortcuts")
    open func getVoiceShortcut(with identifier: UUID) async throws -> INVoiceShortcut {
        throw INIntentError(.voiceShortcutGetFailed)
    }

    @available(Android, unavailable, message: "Not available on Android: there are no Siri shortcut suggestions")
    open func setShortcutSuggestions(_ suggestions: [INShortcut]) {}
}

// MARK: Relevant shortcuts

/// A shortcut with the times, places or routines it's relevant at, for the Siri watch face and Smart Stacks.
open class INRelevantShortcut: NSObject, @unchecked Sendable {
    open var relevanceProviders: [INRelevanceProvider] = []
    open var watchTemplate: INDefaultCardTemplate?
    open var widgetKind: String?
    open var shortcutRole: INRelevantShortcutRole = .action
    open internal(set) var shortcut: INShortcut

    public init(shortcut: INShortcut) {
        self.shortcut = shortcut
        super.init()
    }
}

/// Where an app gives Siri its relevant shortcuts.
open class INRelevantShortcutStore: NSObject, @unchecked Sendable {
    @available(Android, unavailable, message: "Not available on Android: there is no Siri watch face or Smart Stack")
    open class var `default`: INRelevantShortcutStore { INRelevantShortcutStore() }

    override init() {
        super.init()
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri watch face or Smart Stack")
    open func setRelevantShortcuts(
        _ shortcuts: [INRelevantShortcut], completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        completionHandler?(nil)
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri watch face or Smart Stack")
    open func setRelevantShortcuts(_ shortcuts: [INRelevantShortcut]) async throws {}
}

// MARK: Siri's stores

/// The words of the app's own that Siri should recognise, such as contact or playlist names.
open class INVocabulary: NSObject, @unchecked Sendable {
    override init() {
        super.init()
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri to teach words to")
    open class func shared() -> Self { INVocabulary() as! Self }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri to teach words to")
    open func setVocabularyStrings(_ vocabulary: NSOrderedSet, of type: INVocabularyStringType) {}

    @available(Android, unavailable, message: "Not available on Android: there is no Siri to teach words to")
    open func setVocabulary(_ vocabulary: NSOrderedSet, of type: INVocabularyStringType) {}

    @available(Android, unavailable, message: "Not available on Android: there is no Siri to teach words to")
    open func removeAllVocabularyStrings() {}
}

/// The media intents Siri should suggest next, such as a new episode.
open class INUpcomingMediaManager: NSObject, @unchecked Sendable {
    @available(Android, unavailable, message: "Not available on Android: there are no Siri media suggestions")
    open class var shared: INUpcomingMediaManager { INUpcomingMediaManager() }

    override init() {
        super.init()
    }

    @available(Android, unavailable, message: "Not available on Android: there are no Siri media suggestions")
    open func setSuggestedMediaIntents(_ intents: NSOrderedSet) {}

    @available(Android, unavailable, message: "Not available on Android: there are no Siri media suggestions")
    open func setPredictionMode(_ mode: INUpcomingMediaPredictionMode, for type: INMediaItemType) {}
}

/// The user's Siri settings, as far as the app may see them.
open class INPreferences: NSObject, @unchecked Sendable {
    /// Always `.restricted`: Android has no Siri, as on a device where Siri is turned off by policy.
    open class func siriAuthorizationStatus() -> INSiriAuthorizationStatus { .restricted }

    /// Calls back with `.restricted` on the main queue, without asking the user.
    open class func requestSiriAuthorization(_ handler: @escaping (INSiriAuthorizationStatus) -> Void) {
        nonisolated(unsafe) let handler = handler
        DispatchQueue.main.async { handler(.restricted) }
    }

    /// The language the user speaks to the device in: the preferred language, as a BCP 47 code like `en-US`.
    open class func siriLanguageCode() -> String {
        let identifier = Locale.preferredLanguages.first ?? Locale.current.identifier
        return identifier.replacingOccurrences(of: "_", with: "-")
    }
}

// MARK: User activities

nonisolated(unsafe) private var suggestedInvocationPhraseKey: UInt8 = 0
nonisolated(unsafe) private var shortcutAvailabilityKey: UInt8 = 0

extension NSUserActivity {
    /// A phrase Siri suggests for running the activity as a shortcut; kept with the activity.
    public var suggestedInvocationPhrase: String? {
        get { objc_getAssociatedObject(self, &suggestedInvocationPhraseKey) as? String }
        set { objc_setAssociatedObject(self, &suggestedInvocationPhraseKey, newValue, .OBJC_ASSOCIATION_COPY) }
    }

    /// When the activity is offered as a shortcut, such as at bedtime; kept with the activity.
    public var shortcutAvailability: INShortcutAvailabilityOptions {
        get { objc_getAssociatedObject(self, &shortcutAvailabilityKey) as? INShortcutAvailabilityOptions ?? [] }
        set { objc_setAssociatedObject(self, &shortcutAvailabilityKey, newValue, .OBJC_ASSOCIATION_RETAIN) }
    }
}

extension NSExtensionContext {
    /// The intent an intents UI extension was opened for. Always nil: Android runs no app extensions.
    public var intent: INIntent? { nil }
}
