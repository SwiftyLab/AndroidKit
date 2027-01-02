// SiriKit's restaurant-booking domain, which Apple Maps uses to book a table through an app's intents extension:
// the guest, the bookings and offers, the four intents with their responses, and the protocols that handle them.
// Android has neither Maps' booking flow nor Siri, so nothing sends these intents; the types hold what they're made
// with, so that an extension's handlers compile and an app or a test can call them itself.

import Foundation

// MARK: Guests

/// The person a table is booked for: a name, a phone number and an email address.
open class INRestaurantGuest: INPerson, @unchecked Sendable {
    open var phoneNumber: String?
    open var emailAddress: String?

    public init(nameComponents: PersonNameComponents?, phoneNumber: String?, emailAddress: String?) {
        self.phoneNumber = phoneNumber
        self.emailAddress = emailAddress
        super.init(
            handle: nil, nameComponents: nameComponents, displayName: nil, image: nil, contactIdentifier: nil,
            customIdentifier: nil, isMe: false, aliases: nil, suggestionType: .none
        )
    }

    /// The name's parts joined with spaces, or else the email address or the phone number.
    open override var displayName: String {
        let name = super.displayName
        return name.isEmpty ? emailAddress ?? phoneNumber ?? "" : name
    }

    /// Equal when the person's fields match and, if `object` is a guest too, its phone number and email address do.
    /// A plain `INPerson` compares by the person's fields alone, as it does against a guest, so equality is symmetric.
    open override func isEqual(_ object: Any?) -> Bool {
        guard super.isEqual(object) else { return false }
        guard let other = object as? INRestaurantGuest else { return true }
        return phoneNumber == other.phoneNumber && emailAddress == other.emailAddress
    }

    // The inherited hash, which a plain `INPerson` equal to this guest shares.
}

/// Which of the guest's fields the booking form shows, needs and lets the user change. As on iOS, every field starts
/// shown and editable, and neither name part starts optional.
open class INRestaurantGuestDisplayPreferences: NSObject, @unchecked Sendable {
    open var nameFieldFirstNameOptional = false
    open var nameFieldLastNameOptional = false
    open var nameFieldShouldBeDisplayed = true
    open var emailAddressFieldShouldBeDisplayed = true
    open var phoneNumberFieldShouldBeDisplayed = true
    open var nameEditable = true
    open var emailAddressEditable = true
    open var phoneNumberEditable = true

    public override init() {
        super.init()
    }
}

// MARK: Bookings

/// A deal or set menu that comes with a booking.
open class INRestaurantOffer: NSObject, @unchecked Sendable {
    open var offerTitleText = ""
    open var offerDetailText = ""
    open var offerIdentifier = ""

    public override init() {
        super.init()
    }
}

/// A table that can be booked at a restaurant, at a time, for a party.
open class INRestaurantReservationBooking: NSObject, @unchecked Sendable {
    open var restaurant: INRestaurant
    open var bookingDescription: String?
    open var bookingDate: Date
    open var partySize: Int
    /// The app's own identifier for the booking.
    open var bookingIdentifier: String
    /// True until set, as on iOS; the `requires...` flags start false.
    open var isBookingAvailable = true
    open var offers: [INRestaurantOffer]?
    open var requiresManualRequest = false
    open var requiresEmailAddress = false
    open var requiresName = false
    open var requiresPhoneNumber = false

    public init(restaurant: INRestaurant, booking bookingDate: Date, partySize: Int, bookingIdentifier: String) {
        self.restaurant = restaurant
        self.bookingDate = bookingDate
        self.partySize = partySize
        self.bookingIdentifier = bookingIdentifier
        super.init()
    }
}

/// Where a booking the user made stands.
public enum INRestaurantReservationUserBookingStatus: UInt, Sendable {
    case pending = 0
    case confirmed
    case denied
}

/// A booking the user has made, with its guest and status.
open class INRestaurantReservationUserBooking: INRestaurantReservationBooking, @unchecked Sendable {
    open var guest: INRestaurantGuest
    /// Text for the user about the booking, such as a note from the restaurant.
    open var advisementText: String?
    open var selectedOffer: INRestaurantOffer?
    open var guestProvidedSpecialRequestText: String?
    open var status: INRestaurantReservationUserBookingStatus
    open var dateStatusModified: Date

    public init(
        restaurant: INRestaurant, booking bookingDate: Date, partySize: Int, bookingIdentifier: String,
        guest: INRestaurantGuest, status: INRestaurantReservationUserBookingStatus, dateStatusModified: Date
    ) {
        self.guest = guest
        self.status = status
        self.dateStatusModified = dateStatusModified
        super.init(restaurant: restaurant, booking: bookingDate, partySize: partySize, bookingIdentifier: bookingIdentifier)
    }
}

/// The terms a booking is made under, with links to the full terms and the privacy policy.
open class INTermsAndConditions: NSObject, @unchecked Sendable {
    public let localizedTermsAndConditionsText: String
    public let privacyPolicyURL: URL?
    public let termsAndConditionsURL: URL?

    public init(localizedTermsAndConditionsText: String, privacyPolicyURL: URL?, termsAndConditionsURL: URL?) {
        self.localizedTermsAndConditionsText = localizedTermsAndConditionsText
        self.privacyPolicyURL = privacyPolicyURL
        self.termsAndConditionsURL = termsAndConditionsURL
        super.init()
    }
}

// MARK: Booking a table

/// Asks the app to book a table.
open class INBookRestaurantReservationIntent: INIntent, @unchecked Sendable {
    open var restaurant: INRestaurant
    open var bookingDateComponents: DateComponents
    open var partySize: Int
    /// The identifier of the booking chosen from the available ones.
    open var bookingIdentifier: String?
    open var guest: INRestaurantGuest?
    open var selectedOffer: INRestaurantOffer?
    open var guestProvidedSpecialRequestText: String?

    public init(
        restaurant: INRestaurant, booking bookingDateComponents: DateComponents, partySize: Int,
        bookingIdentifier: String?, guest: INRestaurantGuest?, selectedOffer: INRestaurantOffer?,
        guestProvidedSpecialRequestText: String?
    ) {
        self.restaurant = restaurant
        self.bookingDateComponents = bookingDateComponents
        self.partySize = partySize
        self.bookingIdentifier = bookingIdentifier
        self.guest = guest
        self.selectedOffer = selectedOffer
        self.guestProvidedSpecialRequestText = guestProvidedSpecialRequestText
        super.init()
    }

    /// An intent for an empty restaurant, no date and a party of none, to fill in.
    public override convenience init() {
        self.init(
            restaurant: INRestaurant(), booking: DateComponents(), partySize: 0, bookingIdentifier: nil, guest: nil,
            selectedOffer: nil, guestProvidedSpecialRequestText: nil
        )
    }
}

/// The result codes of an `INBookRestaurantReservationIntentResponse`.
public enum INBookRestaurantReservationIntentCode: Int, Sendable {
    case success = 0
    case denied
    case failure
    case failureRequiringAppLaunch
    case failureRequiringAppLaunchMustVerifyCredentials
    case failureRequiringAppLaunchServiceTemporarilyUnavailable
}

/// How booking a table went, with the booking made.
open class INBookRestaurantReservationIntentResponse: INIntentResponse, @unchecked Sendable {
    public let code: INBookRestaurantReservationIntentCode
    open var userBooking: INRestaurantReservationUserBooking?

    public init(code: INBookRestaurantReservationIntentCode, userActivity: NSUserActivity?) {
        self.code = code
        super.init()
        self.userActivity = userActivity
    }
}

/// Handles `INBookRestaurantReservationIntent`. Only `handle(bookRestaurantReservation:completion:)` is required;
/// the others have defaults, and each `async` form calls its completion form.
public protocol INBookRestaurantReservationIntentHandling: NSObjectProtocol {
    func handle(
        bookRestaurantReservation intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INBookRestaurantReservationIntentResponse) -> Void
    )
    /// Calls back with a `.success` response that has no booking, unless implemented.
    func confirm(
        bookRestaurantReservation intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INBookRestaurantReservationIntentResponse) -> Void
    )
    /// Calls back with `notRequired()`, unless implemented, as do the other resolve methods.
    func resolveRestaurant(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INRestaurantResolutionResult) -> Void
    )
    func resolveBookingDateComponents(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INDateComponentsResolutionResult) -> Void
    )
    func resolvePartySize(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    )
    func resolveGuest(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INRestaurantGuestResolutionResult) -> Void
    )
    func resolveGuestProvidedSpecialRequestText(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    /// The `async` forms, which call the completion forms unless implemented.
    func handle(bookRestaurantReservation intent: INBookRestaurantReservationIntent) async
        -> INBookRestaurantReservationIntentResponse
    func confirm(bookRestaurantReservation intent: INBookRestaurantReservationIntent) async
        -> INBookRestaurantReservationIntentResponse
    func resolveRestaurant(for intent: INBookRestaurantReservationIntent) async -> INRestaurantResolutionResult
    func resolveBookingDateComponents(for intent: INBookRestaurantReservationIntent) async
        -> INDateComponentsResolutionResult
    func resolvePartySize(for intent: INBookRestaurantReservationIntent) async -> INIntegerResolutionResult
    func resolveGuest(for intent: INBookRestaurantReservationIntent) async -> INRestaurantGuestResolutionResult
    func resolveGuestProvidedSpecialRequestText(for intent: INBookRestaurantReservationIntent) async
        -> INStringResolutionResult
}

extension INBookRestaurantReservationIntentHandling {
    public func confirm(
        bookRestaurantReservation intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INBookRestaurantReservationIntentResponse) -> Void
    ) {
        completion(INBookRestaurantReservationIntentResponse(code: .success, userActivity: nil))
    }

    public func resolveRestaurant(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INRestaurantResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveBookingDateComponents(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INDateComponentsResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePartySize(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveGuest(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INRestaurantGuestResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveGuestProvidedSpecialRequestText(
        for intent: INBookRestaurantReservationIntent,
        completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func handle(bookRestaurantReservation intent: INBookRestaurantReservationIntent) async
        -> INBookRestaurantReservationIntentResponse
    {
        await awaitCompletion { handle(bookRestaurantReservation: intent, completion: $0) }
    }

    public func confirm(bookRestaurantReservation intent: INBookRestaurantReservationIntent) async
        -> INBookRestaurantReservationIntentResponse
    {
        await awaitCompletion { confirm(bookRestaurantReservation: intent, completion: $0) }
    }

    public func resolveRestaurant(for intent: INBookRestaurantReservationIntent) async
        -> INRestaurantResolutionResult
    {
        await awaitCompletion { resolveRestaurant(for: intent, completion: $0) }
    }

    public func resolveBookingDateComponents(for intent: INBookRestaurantReservationIntent) async
        -> INDateComponentsResolutionResult
    {
        await awaitCompletion { resolveBookingDateComponents(for: intent, completion: $0) }
    }

    public func resolvePartySize(for intent: INBookRestaurantReservationIntent) async -> INIntegerResolutionResult {
        await awaitCompletion { resolvePartySize(for: intent, completion: $0) }
    }

    public func resolveGuest(for intent: INBookRestaurantReservationIntent) async
        -> INRestaurantGuestResolutionResult
    {
        await awaitCompletion { resolveGuest(for: intent, completion: $0) }
    }

    public func resolveGuestProvidedSpecialRequestText(for intent: INBookRestaurantReservationIntent) async
        -> INStringResolutionResult
    {
        await awaitCompletion { resolveGuestProvidedSpecialRequestText(for: intent, completion: $0) }
    }
}

// MARK: Available bookings

/// The result codes of an `INGetAvailableRestaurantReservationBookingsIntentResponse`.
public enum INGetAvailableRestaurantReservationBookingsIntentCode: Int, Sendable {
    case success = 0
    case failure
    case failureRequestUnsatisfiable
    case failureRequestUnspecified
}

/// A restaurant's available tables, with the text and terms shown beside them.
open class INGetAvailableRestaurantReservationBookingsIntentResponse: INIntentResponse, @unchecked Sendable {
    public let code: INGetAvailableRestaurantReservationBookingsIntentCode
    public let availableBookings: [INRestaurantReservationBooking]
    /// About the restaurant, such as its history.
    open var localizedRestaurantDescriptionText: String?
    /// About the bookings, such as specials.
    open var localizedBookingAdvisementText: String?
    open var termsAndConditions: INTermsAndConditions?

    public init(
        availableBookings: [INRestaurantReservationBooking],
        code: INGetAvailableRestaurantReservationBookingsIntentCode, userActivity: NSUserActivity?
    ) {
        self.availableBookings = availableBookings
        self.code = code
        super.init()
        self.userActivity = userActivity
    }
}

/// Handles `INGetAvailableRestaurantReservationBookingsIntent`. Only the completion form of `handle` is required.
public protocol INGetAvailableRestaurantReservationBookingsIntentHandling: NSObjectProtocol {
    func handle(
        getAvailableRestaurantReservationBookings intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INGetAvailableRestaurantReservationBookingsIntentResponse) -> Void
    )
    /// Calls back with a `.success` response with no bookings, unless implemented.
    func confirm(
        getAvailableRestaurantReservationBookings intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INGetAvailableRestaurantReservationBookingsIntentResponse) -> Void
    )
    /// Calls back with `notRequired()`, unless implemented, as do the other resolve methods.
    func resolveRestaurant(
        for intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INRestaurantResolutionResult) -> Void
    )
    func resolvePartySize(
        for intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    )
    func resolvePreferredBookingDateComponents(
        for intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INDateComponentsResolutionResult) -> Void
    )
    /// The `async` forms, which call the completion forms unless implemented.
    func handle(getAvailableRestaurantReservationBookings intent: INGetAvailableRestaurantReservationBookingsIntent)
        async
        -> INGetAvailableRestaurantReservationBookingsIntentResponse
    func confirm(getAvailableRestaurantReservationBookings intent: INGetAvailableRestaurantReservationBookingsIntent)
        async
        -> INGetAvailableRestaurantReservationBookingsIntentResponse
    func resolveRestaurant(for intent: INGetAvailableRestaurantReservationBookingsIntent) async
        -> INRestaurantResolutionResult
    func resolvePartySize(for intent: INGetAvailableRestaurantReservationBookingsIntent) async
        -> INIntegerResolutionResult
    func resolvePreferredBookingDateComponents(for intent: INGetAvailableRestaurantReservationBookingsIntent)
        async
        -> INDateComponentsResolutionResult
}

extension INGetAvailableRestaurantReservationBookingsIntentHandling {
    public func confirm(
        getAvailableRestaurantReservationBookings intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INGetAvailableRestaurantReservationBookingsIntentResponse) -> Void
    ) {
        completion(INGetAvailableRestaurantReservationBookingsIntentResponse(
            availableBookings: [], code: .success, userActivity: nil
        ))
    }

    public func resolveRestaurant(
        for intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INRestaurantResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePartySize(
        for intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePreferredBookingDateComponents(
        for intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INDateComponentsResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func handle(getAvailableRestaurantReservationBookings intent: INGetAvailableRestaurantReservationBookingsIntent)
        async -> INGetAvailableRestaurantReservationBookingsIntentResponse
    {
        await awaitCompletion { handle(getAvailableRestaurantReservationBookings: intent, completion: $0) }
    }

    public func confirm(getAvailableRestaurantReservationBookings intent: INGetAvailableRestaurantReservationBookingsIntent)
        async -> INGetAvailableRestaurantReservationBookingsIntentResponse
    {
        await awaitCompletion { confirm(getAvailableRestaurantReservationBookings: intent, completion: $0) }
    }

    public func resolveRestaurant(for intent: INGetAvailableRestaurantReservationBookingsIntent) async
        -> INRestaurantResolutionResult
    {
        await awaitCompletion { resolveRestaurant(for: intent, completion: $0) }
    }

    public func resolvePartySize(for intent: INGetAvailableRestaurantReservationBookingsIntent) async
        -> INIntegerResolutionResult
    {
        await awaitCompletion { resolvePartySize(for: intent, completion: $0) }
    }

    public func resolvePreferredBookingDateComponents(for intent: INGetAvailableRestaurantReservationBookingsIntent)
        async -> INDateComponentsResolutionResult
    {
        await awaitCompletion { resolvePreferredBookingDateComponents(for: intent, completion: $0) }
    }
}

// MARK: Booking defaults

/// Asks for the party size and time a booking form starts with.
open class INGetAvailableRestaurantReservationBookingDefaultsIntent: INIntent, @unchecked Sendable {
    /// The restaurant the defaults are for, if any.
    open var restaurant: INRestaurant?

    public init(restaurant: INRestaurant?) {
        self.restaurant = restaurant
        super.init()
    }

    public override convenience init() {
        self.init(restaurant: nil)
    }
}

/// The result codes of an `INGetAvailableRestaurantReservationBookingDefaultsIntentResponse`.
public enum INGetAvailableRestaurantReservationBookingDefaultsIntentResponseCode: Int, Sendable {
    case success = 0
    case failure
    case unspecified
}

/// The party size and time a booking form starts with, and the party sizes it allows.
open class INGetAvailableRestaurantReservationBookingDefaultsIntentResponse: INIntentResponse, @unchecked Sendable {
    public let defaultPartySize: Int
    public let defaultBookingDate: Date
    open var maximumPartySize: NSNumber?
    open var minimumPartySize: NSNumber?
    /// The booking provider's logo. An image with an empty name until set.
    open var providerImage = INImage(named: "")
    public let code: INGetAvailableRestaurantReservationBookingDefaultsIntentResponseCode

    public init(
        defaultPartySize: Int, defaultBooking defaultBookingDate: Date,
        code: INGetAvailableRestaurantReservationBookingDefaultsIntentResponseCode, userActivity: NSUserActivity?
    ) {
        self.defaultPartySize = defaultPartySize
        self.defaultBookingDate = defaultBookingDate
        self.code = code
        super.init()
        self.userActivity = userActivity
    }
}

/// Handles `INGetAvailableRestaurantReservationBookingDefaultsIntent`. Only the completion form of `handle` is
/// required.
public protocol INGetAvailableRestaurantReservationBookingDefaultsIntentHandling: NSObjectProtocol {
    func handle(
        getAvailableRestaurantReservationBookingDefaults intent: INGetAvailableRestaurantReservationBookingDefaultsIntent,
        completion: @escaping @Sendable (INGetAvailableRestaurantReservationBookingDefaultsIntentResponse) -> Void
    )
    /// Calls back with an `.unspecified` response for a party of none now, unless implemented.
    func confirm(
        getAvailableRestaurantReservationBookingDefaults intent: INGetAvailableRestaurantReservationBookingDefaultsIntent,
        completion: @escaping @Sendable (INGetAvailableRestaurantReservationBookingDefaultsIntentResponse) -> Void
    )
    /// Calls back with `notRequired()`, unless implemented.
    func resolveRestaurant(
        for intent: INGetAvailableRestaurantReservationBookingDefaultsIntent,
        completion: @escaping @Sendable (INRestaurantResolutionResult) -> Void
    )
    /// The `async` forms, which call the completion forms unless implemented.
    func handle(
        getAvailableRestaurantReservationBookingDefaults intent: INGetAvailableRestaurantReservationBookingDefaultsIntent
    ) async
        -> INGetAvailableRestaurantReservationBookingDefaultsIntentResponse
    func confirm(
        getAvailableRestaurantReservationBookingDefaults intent: INGetAvailableRestaurantReservationBookingDefaultsIntent
    ) async
        -> INGetAvailableRestaurantReservationBookingDefaultsIntentResponse
    func resolveRestaurant(for intent: INGetAvailableRestaurantReservationBookingDefaultsIntent) async
        -> INRestaurantResolutionResult
}

extension INGetAvailableRestaurantReservationBookingDefaultsIntentHandling {
    public func confirm(
        getAvailableRestaurantReservationBookingDefaults intent: INGetAvailableRestaurantReservationBookingDefaultsIntent,
        completion: @escaping @Sendable (INGetAvailableRestaurantReservationBookingDefaultsIntentResponse) -> Void
    ) {
        completion(INGetAvailableRestaurantReservationBookingDefaultsIntentResponse(
            defaultPartySize: 0, defaultBooking: Date(), code: .unspecified, userActivity: nil
        ))
    }

    public func resolveRestaurant(
        for intent: INGetAvailableRestaurantReservationBookingDefaultsIntent,
        completion: @escaping @Sendable (INRestaurantResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func handle(
        getAvailableRestaurantReservationBookingDefaults intent: INGetAvailableRestaurantReservationBookingDefaultsIntent
    ) async -> INGetAvailableRestaurantReservationBookingDefaultsIntentResponse {
        await awaitCompletion { handle(getAvailableRestaurantReservationBookingDefaults: intent, completion: $0) }
    }

    public func confirm(
        getAvailableRestaurantReservationBookingDefaults intent: INGetAvailableRestaurantReservationBookingDefaultsIntent
    ) async -> INGetAvailableRestaurantReservationBookingDefaultsIntentResponse {
        await awaitCompletion { confirm(getAvailableRestaurantReservationBookingDefaults: intent, completion: $0) }
    }

    public func resolveRestaurant(for intent: INGetAvailableRestaurantReservationBookingDefaultsIntent) async
        -> INRestaurantResolutionResult
    {
        await awaitCompletion { resolveRestaurant(for: intent, completion: $0) }
    }
}

// MARK: The user's bookings

/// Asks for the user's current bookings, optionally at one restaurant or with one identifier.
open class INGetUserCurrentRestaurantReservationBookingsIntent: INIntent, @unchecked Sendable {
    open var restaurant: INRestaurant?
    open var reservationIdentifier: String?
    open var maximumNumberOfResults: NSNumber?
    /// The earliest booking time wanted, which may be in the past.
    open var earliestBookingDateForResults: Date?

    public init(
        restaurant: INRestaurant?, reservationIdentifier: String?, maximumNumberOfResults: NSNumber?,
        earliestBookingDateForResults: Date?
    ) {
        self.restaurant = restaurant
        self.reservationIdentifier = reservationIdentifier
        self.maximumNumberOfResults = maximumNumberOfResults
        self.earliestBookingDateForResults = earliestBookingDateForResults
        super.init()
    }

    public override convenience init() {
        self.init(restaurant: nil, reservationIdentifier: nil, maximumNumberOfResults: nil, earliestBookingDateForResults: nil)
    }
}

/// The result codes of an `INGetUserCurrentRestaurantReservationBookingsIntentResponse`.
public enum INGetUserCurrentRestaurantReservationBookingsIntentResponseCode: Int, Sendable {
    case success = 0
    case failure
    case failureRequestUnsatisfiable
    case unspecified
}

/// The user's current bookings.
open class INGetUserCurrentRestaurantReservationBookingsIntentResponse: INIntentResponse, @unchecked Sendable {
    public let code: INGetUserCurrentRestaurantReservationBookingsIntentResponseCode
    open var userCurrentBookings: [INRestaurantReservationUserBooking]

    public init(
        userCurrentBookings: [INRestaurantReservationUserBooking],
        code: INGetUserCurrentRestaurantReservationBookingsIntentResponseCode, userActivity: NSUserActivity?
    ) {
        self.userCurrentBookings = userCurrentBookings
        self.code = code
        super.init()
        self.userActivity = userActivity
    }
}

/// Handles `INGetUserCurrentRestaurantReservationBookingsIntent`. Only the completion form of `handle` is required.
public protocol INGetUserCurrentRestaurantReservationBookingsIntentHandling: NSObjectProtocol {
    func handle(
        getUserCurrentRestaurantReservationBookings intent: INGetUserCurrentRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INGetUserCurrentRestaurantReservationBookingsIntentResponse) -> Void
    )
    /// Calls back with a `.success` response with no bookings, unless implemented.
    func confirm(
        getUserCurrentRestaurantReservationBookings intent: INGetUserCurrentRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INGetUserCurrentRestaurantReservationBookingsIntentResponse) -> Void
    )
    /// Calls back with `notRequired()`, unless implemented.
    func resolveRestaurant(
        for intent: INGetUserCurrentRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INRestaurantResolutionResult) -> Void
    )
    /// The `async` forms, which call the completion forms unless implemented.
    func handle(
        getUserCurrentRestaurantReservationBookings intent: INGetUserCurrentRestaurantReservationBookingsIntent
    ) async
        -> INGetUserCurrentRestaurantReservationBookingsIntentResponse
    func confirm(
        getUserCurrentRestaurantReservationBookings intent: INGetUserCurrentRestaurantReservationBookingsIntent
    ) async
        -> INGetUserCurrentRestaurantReservationBookingsIntentResponse
    func resolveRestaurant(for intent: INGetUserCurrentRestaurantReservationBookingsIntent) async
        -> INRestaurantResolutionResult
}

extension INGetUserCurrentRestaurantReservationBookingsIntentHandling {
    public func confirm(
        getUserCurrentRestaurantReservationBookings intent: INGetUserCurrentRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INGetUserCurrentRestaurantReservationBookingsIntentResponse) -> Void
    ) {
        completion(INGetUserCurrentRestaurantReservationBookingsIntentResponse(
            userCurrentBookings: [], code: .success, userActivity: nil
        ))
    }

    public func resolveRestaurant(
        for intent: INGetUserCurrentRestaurantReservationBookingsIntent,
        completion: @escaping @Sendable (INRestaurantResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func handle(
        getUserCurrentRestaurantReservationBookings intent: INGetUserCurrentRestaurantReservationBookingsIntent
    ) async -> INGetUserCurrentRestaurantReservationBookingsIntentResponse {
        await awaitCompletion { handle(getUserCurrentRestaurantReservationBookings: intent, completion: $0) }
    }

    public func confirm(
        getUserCurrentRestaurantReservationBookings intent: INGetUserCurrentRestaurantReservationBookingsIntent
    ) async -> INGetUserCurrentRestaurantReservationBookingsIntentResponse {
        await awaitCompletion { confirm(getUserCurrentRestaurantReservationBookings: intent, completion: $0) }
    }

    public func resolveRestaurant(for intent: INGetUserCurrentRestaurantReservationBookingsIntent) async
        -> INRestaurantResolutionResult
    {
        await awaitCompletion { resolveRestaurant(for: intent, completion: $0) }
    }
}

// MARK: The guest

/// Asks for the guest a booking is made for, and which of the guest's fields the booking form shows.
open class INGetRestaurantGuestIntent: INIntent, @unchecked Sendable {
    public override init() {
        super.init()
    }
}

/// The result codes of an `INGetRestaurantGuestIntentResponse`.
public enum INGetRestaurantGuestIntentResponseCode: Int, Sendable {
    case success = 0
    case failure
}

/// The guest a booking is made for, and how the booking form shows the guest's fields.
open class INGetRestaurantGuestIntentResponse: INIntentResponse, @unchecked Sendable {
    public let code: INGetRestaurantGuestIntentResponseCode
    open var guest: INRestaurantGuest?
    open var guestDisplayPreferences: INRestaurantGuestDisplayPreferences?

    public init(code: INGetRestaurantGuestIntentResponseCode, userActivity: NSUserActivity?) {
        self.code = code
        super.init()
        self.userActivity = userActivity
    }
}

/// Handles `INGetRestaurantGuestIntent`. Only the completion form of `handle` is required.
public protocol INGetRestaurantGuestIntentHandling: NSObjectProtocol {
    func handle(
        getRestaurantGuest intent: INGetRestaurantGuestIntent,
        completion: @escaping @Sendable (INGetRestaurantGuestIntentResponse) -> Void
    )
    /// Calls back with a `.success` response with no guest, unless implemented.
    func confirm(
        getRestaurantGuest guestIntent: INGetRestaurantGuestIntent,
        completion: @escaping @Sendable (INGetRestaurantGuestIntentResponse) -> Void
    )
    /// The `async` forms, which call the completion forms unless implemented.
    func handle(getRestaurantGuest intent: INGetRestaurantGuestIntent) async -> INGetRestaurantGuestIntentResponse
    func confirm(getRestaurantGuest guestIntent: INGetRestaurantGuestIntent) async -> INGetRestaurantGuestIntentResponse
}

extension INGetRestaurantGuestIntentHandling {
    public func confirm(
        getRestaurantGuest guestIntent: INGetRestaurantGuestIntent,
        completion: @escaping @Sendable (INGetRestaurantGuestIntentResponse) -> Void
    ) {
        completion(INGetRestaurantGuestIntentResponse(code: .success, userActivity: nil))
    }

    public func handle(getRestaurantGuest intent: INGetRestaurantGuestIntent) async
        -> INGetRestaurantGuestIntentResponse
    {
        await awaitCompletion { handle(getRestaurantGuest: intent, completion: $0) }
    }

    public func confirm(getRestaurantGuest guestIntent: INGetRestaurantGuestIntent) async
        -> INGetRestaurantGuestIntentResponse
    {
        await awaitCompletion { confirm(getRestaurantGuest: guestIntent, completion: $0) }
    }
}

// MARK: Helpers

/// Waits for a handler's completion form to call back, for the `async` forms. The first call back wins; later ones are
/// ignored rather than trapping. A handler that never calls back leaves the caller waiting.
func awaitCompletion<Result: Sendable>(
    _ body: (@escaping @Sendable (Result) -> Void) -> Void
) async -> Result {
    await withCheckedContinuation { continuation in
        let once = CompletionOnce(continuation)
        body { once.resume(returning: $0) }
    }
}

/// Resumes a continuation once, however often it's called.
private final class CompletionOnce<Result: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Result, Never>?

    init(_ continuation: CheckedContinuation<Result, Never>) {
        self.continuation = continuation
    }

    func resume(returning result: Result) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: result)
    }
}
