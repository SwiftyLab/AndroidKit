// Hand-written values: the speakable protocol, the error type, object collections, parameters, media
// destinations, user contexts, rides' completion statuses and drivers, cars, files and Focus status.

import CoreGraphics
import Foundation

// MARK: Speakable

/// Something Siri can say and recognise, with an identifier for the app's own use.
public protocol INSpeakable: NSObjectProtocol {
    var spokenPhrase: String { get }
    var pronunciationHint: String? { get }
    var vocabularyIdentifier: String? { get }
    var alternativeSpeakableMatches: [any INSpeakable]? { get }
    @available(*, deprecated, renamed: "vocabularyIdentifier")
    var identifier: String? { get }
}

extension INSpeakable {
    @available(*, deprecated, renamed: "vocabularyIdentifier")
    public var identifier: String? { vocabularyIdentifier }
}

extension INPerson: INSpeakable {
    /// The display name.
    public var spokenPhrase: String { displayName }
    public var pronunciationHint: String? { nil }
    /// The app's own identifier for the person.
    public var vocabularyIdentifier: String? { customIdentifier }
    /// The people Siri matched along with this one: `siriMatches`.
    public var alternativeSpeakableMatches: [any INSpeakable]? { siriMatches }
}

// MARK: Errors

/// The domain of Intents' `NSError`s.
public let INIntentErrorDomain: String = "IntentsErrorDomain"

/// An Intents failure: a `Code`, bridged to `NSError` in `INIntentErrorDomain`.
public struct INIntentError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Hashable, @unchecked Sendable {
        case interactionOperationNotSupported = 1900
        case donatingInteraction = 1901
        case deletingAllInteractions = 1902
        case deletingInteractionWithIdentifiers = 1903
        case deletingInteractionWithGroupIdentifier = 1904
        case intentSupportedByMultipleExtension = 2001
        case restrictedIntentsNotSupportedByExtension = 2002
        case noHandlerProvidedForIntent = 2003
        case invalidIntentName = 2004
        case noAppAvailable = 2005
        case requestTimedOut = 3001
        case missingInformation = 3002
        case invalidUserVocabularyFileLocation = 4000
        case extensionLaunchingTimeout = 5000
        case extensionBringUpFailed = 5001
        case imageGeneric = 6000
        case imageNoServiceAvailable = 6001
        case imageStorageFailed = 6002
        case imageLoadingFailed = 6003
        case imageRetrievalFailed = 6004
        case imageProxyLoop = 6005
        case imageProxyInvalid = 6006
        case imageProxyTimeout = 6007
        case imageServiceFailure = 6008
        case imageScalingFailed = 6009
        case permissionDenied = 6010
        case voiceShortcutCreationFailed = 7000
        case voiceShortcutGetFailed = 7001
        case voiceShortcutDeleteFailed = 7002
        case encodingGeneric = 8000
        case encodingFailed = 8001
        case decodingGeneric = 9000
        case unableToCreateAppIntentRepresentation = 10000
        case noAppIntent = 10001
    }

    public let code: Code
    public let userInfo: [String: Any]

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        self.userInfo = userInfo
    }

    /// The `INIntentError` an `NSError` in `INIntentErrorDomain` stands for; an unknown code becomes
    /// `.missingInformation`.
    public init(_nsError error: NSError) {
        precondition(error.domain == INIntentErrorDomain, "Not an Intents error: \(error.domain)")
        self.init(Code(rawValue: error.code) ?? .missingInformation, userInfo: error.userInfo)
    }

    public static var errorDomain: String { INIntentErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { userInfo }

    public static func == (lhs: INIntentError, rhs: INIntentError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    public static var interactionOperationNotSupported: Code { .interactionOperationNotSupported }
    public static var donatingInteraction: Code { .donatingInteraction }
    public static var deletingAllInteractions: Code { .deletingAllInteractions }
    public static var deletingInteractionWithIdentifiers: Code { .deletingInteractionWithIdentifiers }
    public static var deletingInteractionWithGroupIdentifier: Code { .deletingInteractionWithGroupIdentifier }
    public static var intentSupportedByMultipleExtension: Code { .intentSupportedByMultipleExtension }
    public static var restrictedIntentsNotSupportedByExtension: Code { .restrictedIntentsNotSupportedByExtension }
    public static var noHandlerProvidedForIntent: Code { .noHandlerProvidedForIntent }
    public static var invalidIntentName: Code { .invalidIntentName }
    public static var noAppAvailable: Code { .noAppAvailable }
    public static var requestTimedOut: Code { .requestTimedOut }
    public static var missingInformation: Code { .missingInformation }
    public static var invalidUserVocabularyFileLocation: Code { .invalidUserVocabularyFileLocation }
    public static var extensionLaunchingTimeout: Code { .extensionLaunchingTimeout }
    public static var extensionBringUpFailed: Code { .extensionBringUpFailed }
    public static var imageGeneric: Code { .imageGeneric }
    public static var imageNoServiceAvailable: Code { .imageNoServiceAvailable }
    public static var imageStorageFailed: Code { .imageStorageFailed }
    public static var imageLoadingFailed: Code { .imageLoadingFailed }
    public static var imageRetrievalFailed: Code { .imageRetrievalFailed }
    public static var imageProxyLoop: Code { .imageProxyLoop }
    public static var imageProxyInvalid: Code { .imageProxyInvalid }
    public static var imageProxyTimeout: Code { .imageProxyTimeout }
    public static var imageServiceFailure: Code { .imageServiceFailure }
    public static var imageScalingFailed: Code { .imageScalingFailed }
    public static var permissionDenied: Code { .permissionDenied }
    public static var voiceShortcutCreationFailed: Code { .voiceShortcutCreationFailed }
    public static var voiceShortcutGetFailed: Code { .voiceShortcutGetFailed }
    public static var voiceShortcutDeleteFailed: Code { .voiceShortcutDeleteFailed }
    public static var encodingGeneric: Code { .encodingGeneric }
    public static var encodingFailed: Code { .encodingFailed }
    public static var decodingGeneric: Code { .decodingGeneric }
    public static var unableToCreateAppIntentRepresentation: Code { .unableToCreateAppIntentRepresentation }
    public static var noAppIntent: Code { .noAppIntent }
}

extension INIntentError.Code {
    /// Matches an error against a code, as in `catch INIntentError.Code.X` and `catch INIntentError.X`.
    public static func ~= (code: Self, error: any Error) -> Bool { (error as? INIntentError)?.code == code }
}

// What lets an NSError in the domain cast to INIntentError where there's no Objective-C bridging.
extension INIntentError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError {
        NSError(domain: INIntentErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout INIntentError?) {
        result = INIntentError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout INIntentError?) -> Bool {
        guard source.domain == INIntentErrorDomain else {
            result = nil
            return false
        }
        result = INIntentError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> INIntentError {
        guard let source, source.domain == INIntentErrorDomain else { return INIntentError(.missingInformation) }
        return INIntentError(_nsError: source)
    }
}

// MARK: Object collections

/// A titled group of objects, for a parameter's dynamic options.
open class INObjectSection<ObjectType>: NSObject, @unchecked Sendable where ObjectType: AnyObject {
    open internal(set) var title: String?
    open internal(set) var items: [ObjectType]

    public init(title: String?, items: [ObjectType]) {
        self.title = title
        self.items = items
        super.init()
    }
}

/// The objects a handler offers as a parameter's options, in sections.
open class INObjectCollection<ObjectType>: NSObject, @unchecked Sendable where ObjectType: AnyObject {
    open internal(set) var sections: [INObjectSection<ObjectType>]
    /// Every section's items, in order.
    open var allItems: [ObjectType] { sections.flatMap(\.items) }
    open var usesIndexedCollation = false

    public init(sections: [INObjectSection<ObjectType>]) {
        self.sections = sections
        super.init()
    }

    /// One untitled section of `items`.
    public convenience init(items: [ObjectType]) {
        self.init(sections: [INObjectSection(title: nil, items: items)])
    }
}

// MARK: Parameters

/// One of an intent's parameters, named by a key path, with indexes for its array elements.
open class INParameter: NSObject, @unchecked Sendable {
    open internal(set) var parameterClass: AnyClass
    /// The parameter's dotted property names. For one made from a Swift key path this is the key path's own
    /// description where Swift can't name the property (`open` properties, which all of Intents' are), so read the
    /// value with `INInteraction.parameterValue(for:)` rather than by this name.
    open internal(set) var parameterKeyPath: String
    /// The Swift key path the parameter was made from, which `parameterValue(for:)` reads with.
    let keyPath: AnyKeyPath?
    private var indexes: [String: Int] = [:]

    init(parameterClass: AnyClass, keyPath: String, swiftKeyPath: AnyKeyPath?) {
        self.parameterClass = parameterClass
        parameterKeyPath = keyPath
        self.keyPath = swiftKeyPath
        super.init()
    }

    /// The parameter `keyPath` names. Nil when its root isn't a class.
    public convenience init?<Root, Value>(keyPath: KeyPath<Root, Value>) {
        guard let root = Root.self as? AnyClass else { return nil }
        self.init(
            parameterClass: root, keyPath: INParameter.name(of: keyPath) ?? String(describing: keyPath),
            swiftKeyPath: keyPath
        )
    }

    public convenience init(for aClass: AnyClass, keyPath: String) {
        self.init(parameterClass: aClass, keyPath: keyPath, swiftKeyPath: nil)
    }

    /// The dotted property names of `keyPath`, from a description like `\Type.a.b`; nil where Swift describes a
    /// component as computed.
    static func name(of keyPath: AnyKeyPath) -> String? {
        let text = String(describing: keyPath)
        guard text.hasPrefix("\\"), let dot = text.firstIndex(of: ".") else { return nil }
        let name = String(text[text.index(after: dot)...])
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }) else { return nil }
        return name
    }

    open func isEqual(to parameter: INParameter) -> Bool {
        parameterClass == parameter.parameterClass && parameterKeyPath == parameter.parameterKeyPath
            && keyPath == parameter.keyPath && indexes == parameter.indexes
    }

    /// Picks an element of an array along the key path, such as which recipient of `recipients`.
    open func setIndex(_ index: Int, forSubKeyPath subKeyPath: String) {
        indexes[subKeyPath] = index
    }

    /// The index set for `subKeyPath`, or `NSNotFound`.
    open func index(forSubKeyPath subKeyPath: String) -> Int {
        indexes[subKeyPath] ?? NSNotFound
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INParameter else { return false }
        return isEqual(to: other)
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(ObjectIdentifier(parameterClass))
        hasher.combine(parameterKeyPath)
        return hasher.finalize()
    }
}

extension INInteraction {
    /// The value of `parameter` in the interaction's intent or response: read with the Swift key path it was made
    /// from, or else the stored property its key path string names (through `Mirror`), with an index set by
    /// `setIndex(_:forSubKeyPath:)` picking an array's element. Nil when the parameter belongs to neither, or the
    /// path doesn't lead to a value.
    public func parameterValue(for parameter: INParameter) -> Any? {
        let roots: [AnyObject?] = [intent, intentResponse]
        guard let root = roots.compactMap({ $0 }).first(where: { type(of: $0) == parameter.parameterClass })
            ?? roots.compactMap({ $0 }).first(where: { isKind($0, of: parameter.parameterClass) })
        else { return nil }
        if let keyPath = parameter.keyPath {
            let object: Any = root
            guard let read = object[keyPath: keyPath], let value = INInteraction.unwrap(read) else { return nil }
            let index = parameter.index(forSubKeyPath: parameter.parameterKeyPath)
            if index != NSNotFound, let array = value as? [Any] {
                return array.indices.contains(index) ? array[index] : nil
            }
            return value
        }
        var value: Any = root
        var walked: [String] = []
        for component in parameter.parameterKeyPath.split(separator: ".").map(String.init) {
            guard let next = INInteraction.child(named: component, of: value) else { return nil }
            walked.append(component)
            value = next
            let index = parameter.index(forSubKeyPath: walked.joined(separator: "."))
            if index != NSNotFound, let array = value as? [Any] {
                guard array.indices.contains(index) else { return nil }
                value = array[index]
            }
        }
        return value
    }

    private func isKind(_ object: AnyObject, of cls: AnyClass) -> Bool {
        (object as? NSObject)?.isKind(of: cls) ?? false
    }

    /// A stored property's value, by its name or its storage's (`_name`), looking through superclasses and
    /// unwrapping optionals.
    private static func child(named name: String, of value: Any) -> Any? {
        var mirror: Mirror? = Mirror(reflecting: value)
        while let m = mirror {
            for child in m.children where child.label == name || child.label == "_" + name {
                return unwrap(child.value)
            }
            mirror = m.superclassMirror
        }
        return nil
    }

    private static func unwrap(_ value: Any) -> Any? {
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .optional else { return value }
        return mirror.children.first.map { unwrap($0.value) } ?? nil
    }
}

// MARK: Images for parameters

/// What gives `INIntent` its key-path forms of `setImage(_:forParameterNamed:)` and `image(forParameterNamed:)`.
public protocol _INIntentSetImageKeyPath {}

/// The intents whose parameters can each have an image, named by key path.
public protocol INIntentSetImageKeyPath: _INIntentSetImageKeyPath {}

extension _INIntentSetImageKeyPath {
    /// Sets the image shown for the parameter `parameterName` names; nil removes it.
    public func setImage<Value>(_ image: INImage?, forParameterNamed parameterName: KeyPath<Self, Value>) {
        guard let intent = self as? INIntent else { return }
        intent.parameterImages[parameterName] = image
        if image != nil { intent.lastParameterImageKey = parameterName }
    }

    /// The image set for the parameter `parameterName` names.
    public func image<Value>(forParameterNamed parameterName: KeyPath<Self, Value>) -> INImage? {
        (self as? INIntent)?.parameterImages[parameterName]
    }
}

extension INIntent: INIntentSetImageKeyPath {}

// MARK: Media destinations

/// Where a media intent adds an item: the library or a playlist.
public enum INMediaDestination: ReferenceConvertible, @unchecked Sendable {
    public typealias ReferenceType = INMediaDestinationReference

    case library
    case playlist(String)

    public var playlistName: String? {
        if case .playlist(let name) = self { return name }
        return nil
    }

    public var description: String {
        switch self {
        case .library: return "library"
        case .playlist(let name): return "playlist(\(name))"
        }
    }

    public var debugDescription: String { description }

    public static func == (a: INMediaDestination, b: INMediaDestination) -> Bool {
        switch (a, b) {
        case (.library, .library): return true
        case (.playlist(let x), .playlist(let y)): return x == y
        default: return false
        }
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(playlistName)
    }

    public func _bridgeToObjectiveC() -> INMediaDestinationReference {
        switch self {
        case .library: return INMediaDestinationReference.library()
        case .playlist(let name): return INMediaDestinationReference.playlistDestination(withName: name)
        }
    }

    public static func _forceBridgeFromObjectiveC(
        _ source: INMediaDestinationReference, result: inout INMediaDestination?
    ) {
        result = _unconditionallyBridgeFromObjectiveC(source)
    }

    public static func _conditionallyBridgeFromObjectiveC(
        _ source: INMediaDestinationReference, result: inout INMediaDestination?
    ) -> Bool {
        result = _unconditionallyBridgeFromObjectiveC(source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: INMediaDestinationReference?) -> INMediaDestination {
        if source?.mediaDestinationType == .playlist, let name = source?.playlistName { return .playlist(name) }
        return .library
    }
}

/// The class `INMediaDestination` bridges to, as Objective-C code sees it.
open class INMediaDestinationReference: NSObject, NSCopying, @unchecked Sendable {
    open internal(set) var mediaDestinationType: INMediaDestinationType = .unknown
    open internal(set) var playlistName: String?

    public required override init() {
        super.init()
    }

    open class func library() -> Self {
        let destination = self.init()
        destination.mediaDestinationType = .library
        return destination
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = INMediaDestinationReference()
        copy.mediaDestinationType = mediaDestinationType
        copy.playlistName = playlistName
        return copy
    }

    open class func playlistDestination(withName playlistName: String) -> Self {
        let destination = self.init()
        destination.mediaDestinationType = .playlist
        destination.playlistName = playlistName
        return destination
    }
}

// MARK: User contexts

/// What the app tells Siri about the user's state, such as their media subscription.
open class INUserContext: NSObject, @unchecked Sendable {
    override init() {
        super.init()
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri to give the context to")
    open func becomeCurrent() {}
}

/// The user's media library and subscription, for Siri's media requests.
open class INMediaUserContext: INUserContext, @unchecked Sendable {
    /// Whether the user subscribes to the app's media service.
    public enum SubscriptionStatus: Int, @unchecked Sendable {
        case unknown = 0
        case notSubscribed = 1
        case subscribed = 2
    }

    public final var numberOfLibraryItems: Int?
    open var subscriptionStatus: INMediaUserContext.SubscriptionStatus = .unknown

    public override init() {
        super.init()
    }
}

// MARK: Rides

/// How a ride ended: completed (paid, owing, or with feedback to give), or canceled.
open class INRideCompletionStatus: NSObject, @unchecked Sendable {
    open var completionUserActivity: NSUserActivity?
    open internal(set) var isCompleted = false
    open internal(set) var isCanceled = false
    open internal(set) var isMissedPickup = false
    open internal(set) var paymentAmount: INCurrencyAmount?
    open internal(set) var feedbackType: INRideFeedbackTypeOptions = []
    /// Whether `paymentAmount` is still owed.
    open internal(set) var isOutstanding = false
    open var defaultTippingOptions: Set<INCurrencyAmount>?

    override init() {
        super.init()
    }

    private static func make(_ body: (INRideCompletionStatus) -> Void) -> Self {
        let status = INRideCompletionStatus()
        body(status)
        // A subclass's factories hand back a plain status, as nothing here can make the subclass.
        return status as! Self
    }

    open class func completed() -> Self { make { $0.isCompleted = true } }

    open class func completed(settled settledPaymentAmount: INCurrencyAmount) -> Self {
        make {
            $0.isCompleted = true
            $0.paymentAmount = settledPaymentAmount
        }
    }

    open class func completed(outstanding outstandingPaymentAmount: INCurrencyAmount) -> Self {
        make {
            $0.isCompleted = true
            $0.paymentAmount = outstandingPaymentAmount
            $0.isOutstanding = true
        }
    }

    open class func completed(feedbackType: INRideFeedbackTypeOptions = []) -> Self {
        make {
            $0.isCompleted = true
            $0.feedbackType = feedbackType
        }
    }

    open class func canceledByService() -> Self { make { $0.isCanceled = true } }

    open class func canceledByUser() -> Self { make { $0.isCanceled = true } }

    open class func canceledMissedPickup() -> Self {
        make {
            $0.isCanceled = true
            $0.isMissedPickup = true
        }
    }
}

/// The driver of a ride, with a rating and a phone number.
open class INRideDriver: INPerson, @unchecked Sendable {
    open internal(set) var rating: String?
    open internal(set) var phoneNumber: String?

    public init(
        phoneNumber: String, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        rating: String?
    ) {
        self.phoneNumber = phoneNumber
        self.rating = rating
        super.init(
            handle: INPersonHandle(value: phoneNumber, type: .phoneNumber), nameComponents: nameComponents,
            displayName: displayName, image: image, contactIdentifier: nil, customIdentifier: nil, isMe: false,
            aliases: nil, suggestionType: .none
        )
    }

    @available(*, deprecated)
    public init(
        personHandle: INPersonHandle, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        rating: String?, phoneNumber: String?
    ) {
        self.phoneNumber = phoneNumber
        self.rating = rating
        super.init(
            handle: personHandle, nameComponents: nameComponents, displayName: displayName, image: image,
            contactIdentifier: nil, customIdentifier: nil, isMe: false, aliases: nil, suggestionType: .none
        )
    }

    @available(*, deprecated)
    public convenience init(handle: String, displayName: String?, image: INImage?, rating: String?, phoneNumber: String?) {
        self.init(
            personHandle: INPersonHandle(value: handle, type: .unknown), nameComponents: nil, displayName: displayName,
            image: image, rating: rating, phoneNumber: phoneNumber
        )
    }

    @available(*, deprecated)
    public convenience init(
        handle: String, nameComponents: PersonNameComponents, image: INImage?, rating: String?, phoneNumber: String?
    ) {
        self.init(
            personHandle: INPersonHandle(value: handle, type: .unknown), nameComponents: nameComponents,
            displayName: nil, image: image, rating: rating, phoneNumber: phoneNumber
        )
    }
}

// MARK: Cars

/// A car the user has, for the car commands and electric-vehicle routing.
open class INCar: NSObject, @unchecked Sendable {
    /// The head unit a car connects to the phone with.
    open class HeadUnit: NSObject, @unchecked Sendable {
        open internal(set) var bluetoothIdentifier: String?
        open internal(set) var iAP2Identifier: String?

        public init(bluetoothIdentifier: String?, iAP2Identifier: String?) {
            self.bluetoothIdentifier = bluetoothIdentifier
            self.iAP2Identifier = iAP2Identifier
            super.init()
        }
    }

    /// A kind of charging connector.
    public struct ChargingConnectorType: RawRepresentable, Hashable, @unchecked Sendable {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let j1772 = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.J1772")
        public static let ccs1 = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.CCS1")
        public static let ccs2 = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.CCS2")
        public static let chaDeMo = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.CHAdeMO")
        public static let gbtAC = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.GBTAC")
        public static let gbtDC = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.GBTDC")
        @available(*, deprecated)
        public static let tesla = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.Tesla")
        public static let mennekes = ChargingConnectorType(
            rawValue: "com.apple.intents.CarChargingConnectorType.Mennekes")
        public static let nacsDC = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.NACSDC")
        public static let nacsAC = ChargingConnectorType(rawValue: "com.apple.intents.CarChargingConnectorType.NACSAC")
    }

    open internal(set) var carIdentifier: String
    open internal(set) var displayName: String?
    open internal(set) var year: String?
    open internal(set) var make: String?
    open internal(set) var model: String?
    open internal(set) var color: CGColor?
    open internal(set) var headUnit: INCar.HeadUnit?
    open internal(set) var supportedChargingConnectors: [INCar.ChargingConnectorType]
    private var maximumPowers: [ChargingConnectorType: Measurement<UnitPower>] = [:]

    public init(
        carIdentifier: String, displayName: String?, year: String?, make: String?, model: String?, color: CGColor?,
        headUnit: INCar.HeadUnit?, supportedChargingConnectors: [INCar.ChargingConnectorType]
    ) {
        self.carIdentifier = carIdentifier
        self.displayName = displayName
        self.year = year
        self.make = make
        self.model = model
        self.color = color
        self.headUnit = headUnit
        self.supportedChargingConnectors = supportedChargingConnectors
        super.init()
    }

    open func setMaximumPower(_ power: Measurement<UnitPower>, for chargingConnectorType: INCar.ChargingConnectorType) {
        maximumPowers[chargingConnectorType] = power
    }

    open func maximumPower(for chargingConnectorType: INCar.ChargingConnectorType) -> Measurement<UnitPower>? {
        maximumPowers[chargingConnectorType]
    }
}

// MARK: Files

/// A file an intent carries: data in memory or a file on disk, with a name and a type.
open class INFile: NSObject, @unchecked Sendable {
    private var storedData: Data?
    /// The file's contents: the data it was made with, or else what's at `fileURL` (empty if that can't be read).
    open var data: Data {
        if let storedData { return storedData }
        return fileURL.flatMap { try? Data(contentsOf: $0) } ?? Data()
    }
    open var filename: String
    open internal(set) var typeIdentifier: String?
    open internal(set) var fileURL: URL?
    /// Whether the file at `fileURL` should be deleted once the intent is handled. Nothing deletes it here.
    open var removedOnCompletion = false

    public init(data: Data, filename: String, typeIdentifier: String?) {
        storedData = data
        self.filename = filename
        self.typeIdentifier = typeIdentifier
        super.init()
    }

    /// A file on disk; a nil `filename` takes the URL's last path component.
    public init(fileURL: URL, filename: String?, typeIdentifier: String?) {
        self.fileURL = fileURL
        self.filename = filename ?? fileURL.lastPathComponent
        self.typeIdentifier = typeIdentifier
        super.init()
    }
}

// MARK: Focus

/// Whether the user has a Focus (Do Not Disturb) on, as the app last heard.
open class INFocusStatus: NSObject, @unchecked Sendable {
    public final let isFocused: Bool?

    public convenience init(isFocused: Bool? = nil) {
        self.init(focused: isFocused)
    }

    init(focused: Bool?) {
        isFocused = focused
        super.init()
    }
}

// MARK: Localized strings

extension NSString {
    /// `format` localized from the app's `Localizable` strings, with `args` put in. iOS defers the lookup to when
    /// Siri shows the string in the user's language; here it's looked up at once, in the app's.
    public class func deferredLocalizedIntentsString(with format: String, _ args: any CVarArg...) -> NSString {
        NSString(string: String(format: Bundle.main.localizedString(forKey: format, value: nil, table: nil), arguments: args))
    }

    /// `format` localized from the strings table `table`, with `args` put in.
    public class func deferredLocalizedIntentsString(with format: String, table: String, _ args: any CVarArg...)
        -> NSString
    {
        NSString(string: String(format: Bundle.main.localizedString(forKey: format, value: nil, table: table), arguments: args))
    }

    /// `format` localized from the strings table `table`, with the arguments in `arguments` put in.
    public class func deferredLocalizedIntentsString(
        with format: String, table: String, arguments: CVaListPointer
    ) -> NSString {
        NSString(format: Bundle.main.localizedString(forKey: format, value: nil, table: table), arguments: arguments)
    }
}
