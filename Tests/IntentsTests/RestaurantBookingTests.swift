// SiriKit's restaurant-booking domain on Android: an intents extension's handlers, written as on iOS, compile and
// can be called directly, and the values they build keep what they're given.

import CoreLocation
import Foundation
@testable import Intents
import Testing

/// A booking service's handler, written the way an iOS intents extension writes one: an `NSObject` that conforms to
/// each handling protocol in an extension, with completions that aren't marked `@Sendable`.
final class SampleBookingHandler: NSObject {
    let venue = INRestaurant(location: CLLocation(latitude: 1, longitude: 2), name: "Sample Bistro", vendorIdentifier: "example", restaurantIdentifier: "42")
    let start = Date(timeIntervalSince1970: 2_000_000)

    func guest() -> INRestaurantGuest {
        var name = PersonNameComponents()
        name.givenName = "Alex"
        name.familyName = "Doe"
        let guest = INRestaurantGuest(nameComponents: name, phoneNumber: "+1 555 0100", emailAddress: "alex@example.com")
        guest.phoneNumber = "5550100"
        return guest
    }

    func userBooking() -> INRestaurantReservationUserBooking {
        let booking = INRestaurantReservationUserBooking(
            restaurant: venue, booking: start, partySize: 2, bookingIdentifier: "b-1", guest: guest(),
            status: .confirmed, dateStatusModified: start
        )
        booking.guestProvidedSpecialRequestText = "Window seat"
        booking.advisementText = "Arrive on time"
        let offer = INRestaurantOffer()
        offer.offerIdentifier = "o-1"
        offer.offerTitleText = "Early bird"
        booking.selectedOffer = offer
        return booking
    }
}

extension SampleBookingHandler: INGetAvailableRestaurantReservationBookingDefaultsIntentHandling {
    public func handle(
        getAvailableRestaurantReservationBookingDefaults intent:
            INGetAvailableRestaurantReservationBookingDefaultsIntent,
        completion: @escaping (INGetAvailableRestaurantReservationBookingDefaultsIntentResponse) -> Void
    ) {
        let response = INGetAvailableRestaurantReservationBookingDefaultsIntentResponse(
            defaultPartySize: 2, defaultBooking: start, code: .success, userActivity: nil
        )
        response.maximumPartySize = 12
        completion(response)
    }
}

extension SampleBookingHandler: INGetAvailableRestaurantReservationBookingsIntentHandling {
    func handle(
        getAvailableRestaurantReservationBookings intent: INGetAvailableRestaurantReservationBookingsIntent,
        completion: @escaping (INGetAvailableRestaurantReservationBookingsIntentResponse) -> Void
    ) {
        let booking = INRestaurantReservationBooking(
            restaurant: intent.restaurant, booking: start, partySize: intent.partySize, bookingIdentifier: "slot-1"
        )
        booking.isBookingAvailable = true
        booking.requiresName = true
        booking.requiresPhoneNumber = true
        booking.requiresEmailAddress = true
        booking.offers = [INRestaurantOffer()]
        let response = INGetAvailableRestaurantReservationBookingsIntentResponse(
            availableBookings: [booking], code: .success, userActivity: NSUserActivity(activityType: "example.browse")
        )
        response.termsAndConditions = INTermsAndConditions(
            localizedTermsAndConditionsText: "Terms apply.",
            privacyPolicyURL: URL(string: "https://example.com/privacy"),
            termsAndConditionsURL: URL(string: "https://example.com/terms")
        )
        response.localizedBookingAdvisementText = ["Busy tonight", "Patio closed"].joined(separator: "\n")
        completion(response)
    }
}

extension SampleBookingHandler: INBookRestaurantReservationIntentHandling {
    func handle(
        bookRestaurantReservation intent: INBookRestaurantReservationIntent,
        completion: @escaping (INBookRestaurantReservationIntentResponse) -> Void
    ) {
        guard intent.guest?.nameComponents != nil, intent.bookingDateComponents.date != nil else {
            completion(INBookRestaurantReservationIntentResponse(code: .failureRequiringAppLaunch, userActivity: nil))
            return
        }
        let response = INBookRestaurantReservationIntentResponse(code: .success, userActivity: nil)
        response.userBooking = userBooking()
        completion(response)
    }

    func resolvePartySize(
        for intent: INBookRestaurantReservationIntent, completion: @escaping (INIntegerResolutionResult) -> Void
    ) {
        completion(intent.partySize > 0 ? .success(with: intent.partySize) : .needsValue())
    }
}

extension SampleBookingHandler: INGetUserCurrentRestaurantReservationBookingsIntentHandling {
    func handle(
        getUserCurrentRestaurantReservationBookings intent: INGetUserCurrentRestaurantReservationBookingsIntent,
        completion: @escaping (INGetUserCurrentRestaurantReservationBookingsIntentResponse) -> Void
    ) {
        let bookings = [userBooking()].filter {
            intent.restaurant?.restaurantIdentifier == nil
                || $0.restaurant.restaurantIdentifier == intent.restaurant?.restaurantIdentifier
        }
        let response = INGetUserCurrentRestaurantReservationBookingsIntentResponse(
            userCurrentBookings: bookings, code: .success, userActivity: nil
        )
        completion(response)
    }
}

extension SampleBookingHandler: INGetRestaurantGuestIntentHandling {
    public func handle(
        getRestaurantGuest intent: INGetRestaurantGuestIntent,
        completion: @escaping (INGetRestaurantGuestIntentResponse) -> Void
    ) {
        let response = INGetRestaurantGuestIntentResponse(code: .success, userActivity: nil)
        response.guest = guest()
        let preferences = INRestaurantGuestDisplayPreferences()
        preferences.nameEditable = false
        preferences.phoneNumberEditable = true
        preferences.emailAddressFieldShouldBeDisplayed = true
        response.guestDisplayPreferences = preferences
        completion(response)
    }
}

/// An extension's principal class, as on iOS.
final class SampleIntentsExtension: INExtension {
    private(set) var prepared = false

    override init() {
        super.init()
        prepared = true
    }

    override func handler(for intent: INIntent) -> Any? {
        SampleBookingHandler()
    }
}

@Suite struct RestaurantBookingTests {
    let handler = SampleBookingHandler()

    @Test func extensionHandsOutHandlers() {
        let principal = SampleIntentsExtension()
        #expect(principal.prepared)
        #expect(principal.handler(for: INGetRestaurantGuestIntent()) is INGetRestaurantGuestIntentHandling)
        #expect(INExtension().handler(for: INIntent()) == nil)
        let provider: any INIntentHandlerProviding = principal
        #expect(provider.handler(for: INBookRestaurantReservationIntent()) is INBookRestaurantReservationIntentHandling)
    }

    @Test func bookingDefaults() async {
        let response = await handler.handle(
            getAvailableRestaurantReservationBookingDefaults: INGetAvailableRestaurantReservationBookingDefaultsIntent(
                restaurant: handler.venue
            )
        )
        #expect(response.code == .success)
        #expect(response.defaultPartySize == 2)
        #expect(response.defaultBookingDate == handler.start)
        #expect(response.maximumPartySize == 12)
        #expect(response.minimumPartySize == nil)
        #expect(INGetAvailableRestaurantReservationBookingDefaultsIntent().restaurant == nil)
    }

    @Test func availableBookings() async throws {
        var preferred = DateComponents()
        preferred.timeZone = TimeZone(identifier: "UTC")
        preferred.hour = 19
        let intent = INGetAvailableRestaurantReservationBookingsIntent(
            restaurant: handler.venue, partySize: 4, preferredBooking: preferred, maximumNumberOfResults: 5,
            earliestBookingDateForResults: nil, latestBookingDateForResults: nil
        )
        #expect(intent.preferredBookingDateComponents?.timeZone?.secondsFromGMT() == 0)
        let response = await handler.handle(getAvailableRestaurantReservationBookings: intent)
        #expect(response.code == .success)
        #expect(response.userActivity?.activityType == "example.browse")
        let booking = try #require(response.availableBookings.first)
        #expect(booking.restaurant.restaurantIdentifier == "42")
        #expect(booking.partySize == 4)
        #expect(booking.bookingIdentifier == "slot-1")
        #expect(booking.isBookingAvailable && booking.requiresName && booking.requiresEmailAddress)
        #expect(!booking.requiresManualRequest)
        #expect(booking.offers?.first?.offerTitleText == "")
        #expect(response.termsAndConditions?.termsAndConditionsURL?.host == "example.com")
        #expect(response.localizedBookingAdvisementText == "Busy tonight\nPatio closed")
        #expect(response.localizedRestaurantDescriptionText == nil)
        let failed = INGetAvailableRestaurantReservationBookingsIntentResponse(
            availableBookings: [], code: .failureRequestUnsatisfiable, userActivity: nil
        )
        #expect(failed.availableBookings.isEmpty && failed.code.rawValue == 2)
    }

    @Test func bookingATable() async throws {
        var when = DateComponents()
        when.calendar = Calendar(identifier: .gregorian)
        when.timeZone = TimeZone(identifier: "UTC")
        when.year = 2030
        when.month = 6
        when.day = 1
        when.hour = 20
        let offer = INRestaurantOffer()
        offer.offerIdentifier = "o-1"
        let intent = INBookRestaurantReservationIntent(
            restaurant: handler.venue, booking: when, partySize: 2, bookingIdentifier: "slot-1",
            guest: handler.guest(), selectedOffer: offer, guestProvidedSpecialRequestText: "Quiet table"
        )
        #expect(intent.selectedOffer?.offerIdentifier == "o-1")
        #expect(intent.guestProvidedSpecialRequestText == "Quiet table")
        let response = await handler.handle(bookRestaurantReservation: intent)
        #expect(response.code == .success)
        let booking = try #require(response.userBooking)
        #expect(booking.status == .confirmed)
        #expect(booking.guest.emailAddress == "alex@example.com")
        #expect(booking.selectedOffer?.offerTitleText == "Early bird")
        #expect(booking.advisementText == "Arrive on time")

        let incomplete = await handler.handle(bookRestaurantReservation: INBookRestaurantReservationIntent())
        #expect(incomplete.code == .failureRequiringAppLaunch)
        #expect(INBookRestaurantReservationIntentCode.failureRequiringAppLaunchServiceTemporarilyUnavailable.rawValue == 5)
    }

    @Test func resolutionAndConfirmationDefaults() async {
        let intent = INBookRestaurantReservationIntent()
        // Implemented by the handler.
        let partySize = await handler.resolvePartySize(for: intent)
        #expect(partySize.outcome == .needsValue)
        intent.partySize = 3
        let resolved = await handler.resolvePartySize(for: intent)
        #expect(resolved.outcome == .success && resolved.values.first as? Int == 3)
        // Left to the protocol's defaults.
        #expect(await handler.resolveRestaurant(for: intent).outcome == .notRequired)
        #expect(await handler.resolveGuest(for: intent).outcome == .notRequired)
        #expect(await handler.confirm(bookRestaurantReservation: intent).code == .success)
        #expect(await handler.confirm(getRestaurantGuest: INGetRestaurantGuestIntent()).guest == nil)
        let defaults = await handler.confirm(
            getAvailableRestaurantReservationBookingDefaults: INGetAvailableRestaurantReservationBookingDefaultsIntent()
        )
        #expect(defaults.code == .unspecified)
    }

    @Test func resolutionResultsKeepTheirValues() {
        let venue = handler.venue
        let restaurant = INRestaurantResolutionResult.success(with: venue)
        #expect(restaurant.outcome == .success && restaurant.values.first as? INRestaurant === venue)
        #expect(INRestaurantResolutionResult.disambiguation(with: [venue, venue]).values.count == 2)
        #expect(INRestaurantResolutionResult.confirmationRequired(with: nil).values.isEmpty)
        #expect(INRestaurantGuestResolutionResult.unsupported().outcome == .unsupported)
        #expect(INIntegerResolutionResult.confirmationRequired(with: 4).outcome == .confirmationRequired)
        #expect(INStringResolutionResult.success(with: "Hi").values.first as? String == "Hi")
        let date = INDateComponentsResolutionResult.disambiguation(with: [DateComponents(hour: 18), DateComponents(hour: 19)])
        #expect(date.outcome == .disambiguation && date.values.count == 2)
        let typed: INRestaurantGuestResolutionResult = .notRequired()
        #expect(type(of: typed) == INRestaurantGuestResolutionResult.self)
    }

    @Test func usersBookingsAndGuest() async throws {
        let all = await handler.handle(getUserCurrentRestaurantReservationBookings: INGetUserCurrentRestaurantReservationBookingsIntent())
        #expect(all.code == .success)
        #expect(all.userCurrentBookings.count == 1)
        let elsewhere = INGetUserCurrentRestaurantReservationBookingsIntent(
            restaurant: INRestaurant(location: CLLocation(latitude: 1, longitude: 2), name: "Other", vendorIdentifier: "example", restaurantIdentifier: "7"),
            reservationIdentifier: "b-1", maximumNumberOfResults: nil, earliestBookingDateForResults: nil
        )
        let none = await handler.handle(getUserCurrentRestaurantReservationBookings: elsewhere)
        #expect(none.userCurrentBookings.isEmpty)
        none.userCurrentBookings = all.userCurrentBookings
        #expect(none.userCurrentBookings.first?.bookingIdentifier == "b-1")

        let response = await handler.handle(getRestaurantGuest: INGetRestaurantGuestIntent())
        let guest = try #require(response.guest)
        #expect(guest.nameComponents?.givenName == "Alex")
        #expect(guest.phoneNumber == "5550100")
        #expect(guest.displayName == "Alex Doe")
        #expect(guest == handler.guest())
        #expect(response.guestDisplayPreferences?.phoneNumberEditable == true)
        #expect(response.guestDisplayPreferences?.nameEditable == false)
        #expect(response.guestDisplayPreferences?.nameFieldShouldBeDisplayed == true)
        let nameless = INRestaurantGuest(nameComponents: nil, phoneNumber: nil, emailAddress: "a@example.com")
        #expect(nameless.displayName == "a@example.com")
    }

    @Test func peopleAndImages() {
        let handle = INPersonHandle(value: "a@example.com", type: .emailAddress, label: .work)
        let person = INPerson(
            personHandle: handle, nameComponents: nil, displayName: nil, image: INImage(named: "avatar"),
            contactIdentifier: nil, customIdentifier: "p-1"
        )
        #expect(person.displayName == "a@example.com")
        #expect(person.personHandle == INPersonHandle(value: "a@example.com", type: .emailAddress, label: .work))
        #expect(person.suggestionType == .none)
        #expect(person.image == INImage(named: "avatar"))
        #expect(INImage(named: "a") != INImage(imageData: Data([1])))
        #expect(INImage.systemImageNamed("star").source == .systemImage("star"))
        #expect(INImage(url: URL(string: "https://example.com/a.png")!, width: 10, height: 10) != nil)
        #expect(!person.isMe)
        let me = INPerson(
            personHandle: handle, nameComponents: nil, displayName: nil, image: nil, contactIdentifier: nil,
            customIdentifier: nil, isMe: true
        )
        #expect(me.isMe)
    }

    @Test func defaultsMatchIOS() {
        let preferences = INRestaurantGuestDisplayPreferences()
        #expect(preferences.nameFieldShouldBeDisplayed)
        #expect(preferences.emailAddressFieldShouldBeDisplayed)
        #expect(preferences.phoneNumberFieldShouldBeDisplayed)
        #expect(preferences.nameEditable)
        #expect(preferences.emailAddressEditable)
        #expect(preferences.phoneNumberEditable)
        #expect(!preferences.nameFieldFirstNameOptional)
        #expect(!preferences.nameFieldLastNameOptional)

        let booking = INRestaurantReservationBooking(
            restaurant: INRestaurant(), booking: Date(timeIntervalSince1970: 0), partySize: 2, bookingIdentifier: "b"
        )
        #expect(booking.isBookingAvailable)
        #expect(!booking.requiresManualRequest)
        #expect(!booking.requiresEmailAddress)
        #expect(!booking.requiresName)
        #expect(!booking.requiresPhoneNumber)
    }

    @Test func guestEqualityIsSymmetric() {
        var name = PersonNameComponents()
        name.givenName = "Sam"
        let guest = INRestaurantGuest(nameComponents: name, phoneNumber: "1", emailAddress: nil)
        let person = INPerson(
            handle: nil, nameComponents: name, displayName: nil, image: nil, contactIdentifier: nil,
            customIdentifier: nil, isMe: false, aliases: nil, suggestionType: .none
        )
        #expect(person.isEqual(guest))
        #expect(guest.isEqual(person))
        #expect(person.hash == guest.hash)
        #expect(guest == INRestaurantGuest(nameComponents: name, phoneNumber: "1", emailAddress: nil))
        #expect(guest != INRestaurantGuest(nameComponents: name, phoneNumber: "2", emailAddress: nil))
        #expect(guest.hash == INRestaurantGuest(nameComponents: name, phoneNumber: "1", emailAddress: nil).hash)
    }

    @Test func asyncFormIgnoresExtraCallbacks() async {
        let value: Int = await awaitCompletion { completion in
            completion(1)
            completion(2)
        }
        #expect(value == 1)
    }
}
