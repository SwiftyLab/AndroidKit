// SiriKit's Intents for Android: the base intent, response and interaction types, speakable strings, date ranges
// and the reservation types apps make. Android has no Siri: donating is unavailable, and no activity carries an
// interaction.

@_exported import Foundation
@_exported import FoundationNetworking
@_exported import UIKitFoundationShims
// iOS's Intents brings CoreLocation (`CLPlacemark`) and Core Graphics along, but not Contacts.
@_exported import CoreGraphics
@_exported import CoreLocation
import Contacts

// MARK: Base types

/// A request for the app to do something, made by Siri or donated by the app.
open class INIntent: NSObject, @unchecked Sendable {
    /// Made up when the intent is made, as on iOS.
    open internal(set) var identifier: String? = UUID().uuidString
    /// A description of the intent for the user, from the app's own intent definitions. Nil here, as Android has
    /// no intent definition files.
    open internal(set) var intentDescription: String?
    /// A phrase Siri suggests for running the intent.
    open var suggestedInvocationPhrase: String?
    /// When the intent is offered as a shortcut, such as at bedtime.
    open var shortcutAvailability: INShortcutAvailabilityOptions = []
    /// What the app knows about the intent's donation, such as whether a message mentions the user.
    open var donationMetadata: INIntentDonationMetadata?
    /// The images set for the parameters, by key path, and the key path set last.
    var parameterImages: [AnyKeyPath: INImage] = [:]
    var lastParameterImageKey: AnyKeyPath?

    public override init() {
        super.init()
    }

    /// The image that stands for the intent: the one set for a parameter with `setImage(_:forParameterNamed:)`,
    /// the most recently set one if there are several. iOS picks the image of the intent type's key parameter.
    open func keyImage() -> INImage? {
        lastParameterImage
    }

    var lastParameterImage: INImage? {
        lastParameterImageKey.flatMap { parameterImages[$0] } ?? parameterImages.values.first
    }
}

/// An app's reply to an intent.
open class INIntentResponse: NSObject, @unchecked Sendable {
    /// An activity for opening the app to carry on.
    open var userActivity: NSUserActivity?

    public override init() {
        super.init()
    }
}

/// How handling an intent went.
public enum INIntentHandlingStatus: Int, Sendable {
    case unspecified = 0
    case ready
    case inProgress
    case success
    case failure
    case deferredToApplication
    case userConfirmationRequired
}

/// Whether the user made the interaction or received it.
public enum INInteractionDirection: Int, Sendable {
    case unspecified = 0
    case outgoing
    case incoming
}

/// An intent and its response, donated so that Siri learns what the user does. Android has no Siri to donate to, so
/// `donate` and the deletes are unavailable there (on Linux they call back with no error on a background queue).
open class INInteraction: NSObject, @unchecked Sendable {
    public let intent: INIntent
    public let intentResponse: INIntentResponse?
    open var intentHandlingStatus: INIntentHandlingStatus { intentResponse == nil ? .unspecified : .success }
    open var direction: INInteractionDirection = .unspecified
    open var dateInterval: DateInterval?
    /// Made up when the interaction is made, as on iOS.
    open var identifier: String = UUID().uuidString
    open var groupIdentifier: String?

    public init(intent: INIntent, response: INIntentResponse?) {
        self.intent = intent
        intentResponse = response
        super.init()
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri to learn from donations")
    open func donate(completion: (@Sendable ((any Error)?) -> Void)? = nil) {
        INInteraction.succeed(completion)
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri to learn from donations")
    open func donate() async throws {}

    @available(Android, unavailable, message: "Not available on Android: there is no Siri that keeps donations")
    open class func deleteAll(completion: (@Sendable ((any Error)?) -> Void)? = nil) {
        succeed(completion)
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri that keeps donations")
    open class func deleteAll() async throws {}

    @available(Android, unavailable, message: "Not available on Android: there is no Siri that keeps donations")
    open class func delete(with identifiers: [String], completion: (@Sendable ((any Error)?) -> Void)? = nil) {
        succeed(completion)
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri that keeps donations")
    open class func delete(with identifiers: [String]) async throws {}

    @available(Android, unavailable, message: "Not available on Android: there is no Siri that keeps donations")
    open class func delete(with groupIdentifier: String, completion: (@Sendable ((any Error)?) -> Void)? = nil) {
        succeed(completion)
    }

    @available(Android, unavailable, message: "Not available on Android: there is no Siri that keeps donations")
    open class func delete(with groupIdentifier: String) async throws {}

    private static func succeed(_ completion: (@Sendable ((any Error)?) -> Void)?) {
        guard let completion else { return }
        DispatchQueue.global().async { completion(nil) }
    }
}

extension NSUserActivity {
    /// The interaction Siri opened the app with. Always nil on Android, where Siri never opens it.
    public var interaction: INInteraction? { nil }
}

// MARK: Values

/// A string Siri can say and recognise, with an identifier for the app's own use.
open class INSpeakableString: NSObject, INSpeakable, @unchecked Sendable {
    public let vocabularyIdentifier: String?
    public let spokenPhrase: String
    public let pronunciationHint: String?

    public init(vocabularyIdentifier: String, spokenPhrase: String, pronunciationHint: String?) {
        self.vocabularyIdentifier = vocabularyIdentifier
        self.spokenPhrase = spokenPhrase
        self.pronunciationHint = pronunciationHint
        super.init()
    }

    public convenience init(spokenPhrase: String) {
        self.init(vocabularyIdentifier: nil, spokenPhrase: spokenPhrase, pronunciationHint: nil)
    }

    @available(*, deprecated, renamed: "init(vocabularyIdentifier:spokenPhrase:pronunciationHint:)")
    public convenience init(identifier: String, spokenPhrase: String, pronunciationHint: String?) {
        self.init(vocabularyIdentifier: identifier, spokenPhrase: spokenPhrase, pronunciationHint: pronunciationHint)
    }

    /// None: a plain string has no alternatives.
    open var alternativeSpeakableMatches: [any INSpeakable]? { nil }

    private init(vocabularyIdentifier: String?, spokenPhrase: String, pronunciationHint: String?) {
        self.vocabularyIdentifier = vocabularyIdentifier
        self.spokenPhrase = spokenPhrase
        self.pronunciationHint = pronunciationHint
        super.init()
    }

    open override var description: String { spokenPhrase }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INSpeakableString else { return false }
        return vocabularyIdentifier == other.vocabularyIdentifier && spokenPhrase == other.spokenPhrase
            && pronunciationHint == other.pronunciationHint
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(vocabularyIdentifier)
        hasher.combine(spokenPhrase)
        return hasher.finalize()
    }
}

/// A span of time given as date components, which can repeat.
open class INDateComponentsRange: NSObject, @unchecked Sendable {
    open internal(set) var startDateComponents: DateComponents?
    open internal(set) var endDateComponents: DateComponents?
    open internal(set) var recurrenceRule: INRecurrenceRule?

    public convenience init(start startDateComponents: DateComponents?, end endDateComponents: DateComponents?) {
        self.init(start: startDateComponents, end: endDateComponents, recurrenceRule: nil)
    }

    public init(
        start startDateComponents: DateComponents?, end endDateComponents: DateComponents?,
        recurrenceRule: INRecurrenceRule?
    ) {
        self.startDateComponents = startDateComponents
        self.endDateComponents = endDateComponents
        self.recurrenceRule = recurrenceRule
        super.init()
    }

    /// For the types that need one before setting it.
    override convenience init() {
        self.init(start: nil, end: nil, recurrenceRule: nil)
    }
}

// MARK: Reservations

/// Where a reservation stands.
public enum INReservationStatus: Int, Sendable {
    case unknown = 0
    case canceled
    case pending
    case hold
    case confirmed
}

/// What the user can do with a reservation, such as check in.
public enum INReservationActionType: Int, Sendable {
    case unknown = 0
    case checkIn
}

/// An action on a reservation, and when it can be taken.
open class INReservationAction: NSObject, @unchecked Sendable {
    public let type: INReservationActionType
    public let validDuration: INDateComponentsRange
    public let userActivity: NSUserActivity

    public init(type: INReservationActionType, validDuration: INDateComponentsRange, userActivity: NSUserActivity) {
        self.type = type
        self.validDuration = validDuration
        self.userActivity = userActivity
        super.init()
    }
}

/// A reservation the app tells Siri about. Make one of its subclasses, such as `INRestaurantReservation`.
open class INReservation: NSObject, @unchecked Sendable {
    var _itemReference: INSpeakableString!
    open internal(set) var itemReference: INSpeakableString {
        get { _itemReference }
        set { _itemReference = newValue }
    }
    open internal(set) var reservationNumber: String?
    open internal(set) var bookingTime: Date?
    open internal(set) var reservationStatus: INReservationStatus = .unknown
    open internal(set) var reservationHolderName: String?
    open internal(set) var actions: [INReservationAction]?
    open internal(set) var url: URL?

    /// For the subclasses, which set the fields themselves.
    override init() {
        super.init()
    }

    init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        url: URL?
    ) {
        super.init()
        _itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.url = url
    }
}

/// A table booked at a restaurant.
open class INRestaurantReservation: INReservation, @unchecked Sendable {
    public let reservationDuration: INDateComponentsRange
    public let partySize: Int?
    public let restaurantLocation: CLPlacemark

    public init(
        itemReference: INSpeakableString, reservationNumber: String? = nil, bookingTime: Date? = nil,
        reservationStatus: INReservationStatus = .unknown, reservationHolderName: String? = nil,
        actions: [INReservationAction]? = nil, url: URL? = nil, reservationDuration: INDateComponentsRange,
        partySize: Int? = nil, restaurantLocation: CLPlacemark
    ) {
        self.reservationDuration = reservationDuration
        self.partySize = partySize
        self.restaurantLocation = restaurantLocation
        super.init(
            itemReference: itemReference, reservationNumber: reservationNumber, bookingTime: bookingTime,
            reservationStatus: reservationStatus, reservationHolderName: reservationHolderName, actions: actions,
            url: url
        )
    }

    public convenience init(
        itemReference: INSpeakableString, reservationNumber: String? = nil, bookingTime: Date? = nil,
        reservationStatus: INReservationStatus = .unknown, reservationHolderName: String? = nil,
        actions: [INReservationAction]? = nil, reservationDuration: INDateComponentsRange, partySize: Int? = nil,
        restaurantLocation: CLPlacemark
    ) {
        self.init(
            itemReference: itemReference, reservationNumber: reservationNumber, bookingTime: bookingTime,
            reservationStatus: reservationStatus, reservationHolderName: reservationHolderName, actions: actions,
            url: nil, reservationDuration: reservationDuration, partySize: partySize,
            restaurantLocation: restaurantLocation
        )
    }
}

/// A restaurant, as the restaurant-booking intents (from Apple Maps) name it.
open class INRestaurant: NSObject, @unchecked Sendable {
    open var location: CLLocation
    open var name: String
    open var vendorIdentifier: String
    open var restaurantIdentifier: String

    public init(location: CLLocation, name: String, vendorIdentifier: String, restaurantIdentifier: String) {
        self.location = location
        self.name = name
        self.vendorIdentifier = vendorIdentifier
        self.restaurantIdentifier = restaurantIdentifier
        super.init()
    }

    /// A restaurant with empty names and a location at 0, 0, to fill in.
    public override convenience init() {
        self.init(location: CLLocation(), name: "", vendorIdentifier: "", restaurantIdentifier: "")
    }
}

// MARK: Intents

/// Asks for the details of the user's reservations; donated with the reservations as its response.
open class INGetReservationDetailsIntent: INIntent, @unchecked Sendable {
    public let reservationContainerReference: INSpeakableString?
    public let reservationItemReferences: [INSpeakableString]?

    public init(
        reservationContainerReference: INSpeakableString?, reservationItemReferences: [INSpeakableString]?
    ) {
        self.reservationContainerReference = reservationContainerReference
        self.reservationItemReferences = reservationItemReferences
        super.init()
    }

    public override convenience init() {
        self.init(reservationContainerReference: nil, reservationItemReferences: nil)
    }
}

/// The result codes of an `INGetReservationDetailsIntentResponse`.
public enum INGetReservationDetailsIntentResponseCode: Int, Sendable {
    case unspecified = 0
    case ready
    case inProgress
    case success
    case failure
    case failureRequiringAppLaunch
}

/// The reservations an `INGetReservationDetailsIntent` asked for.
open class INGetReservationDetailsIntentResponse: INIntentResponse, @unchecked Sendable {
    public let code: INGetReservationDetailsIntentResponseCode
    open var reservations: [INReservation]?

    public init(code: INGetReservationDetailsIntentResponseCode, userActivity: NSUserActivity?) {
        self.code = code
        super.init()
        self.userActivity = userActivity
    }
}

/// Asks for a restaurant's available tables (Apple Maps' booking flow).
open class INGetAvailableRestaurantReservationBookingsIntent: INIntent, @unchecked Sendable {
    open var restaurant: INRestaurant
    open var partySize: Int
    open var preferredBookingDateComponents: DateComponents?
    open var maximumNumberOfResults: NSNumber?
    open var earliestBookingDateForResults: Date?
    open var latestBookingDateForResults: Date?

    public init(
        restaurant: INRestaurant, partySize: Int, preferredBooking preferredBookingDateComponents: DateComponents?,
        maximumNumberOfResults: NSNumber?, earliestBookingDateForResults: Date?, latestBookingDateForResults: Date?
    ) {
        self.restaurant = restaurant
        self.partySize = partySize
        self.preferredBookingDateComponents = preferredBookingDateComponents
        self.maximumNumberOfResults = maximumNumberOfResults
        self.earliestBookingDateForResults = earliestBookingDateForResults
        self.latestBookingDateForResults = latestBookingDateForResults
        super.init()
    }

    /// An intent for an empty restaurant and a party of none, to fill in.
    public override convenience init() {
        self.init(
            restaurant: INRestaurant(), partySize: 0, preferredBooking: nil,
            maximumNumberOfResults: nil, earliestBookingDateForResults: nil, latestBookingDateForResults: nil
        )
    }
}
