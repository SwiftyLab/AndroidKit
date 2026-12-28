// lint-allow: platform: donations are unavailable on Android (no Siri); the Linux run keeps the check.
// SiriKit intents on Android: reservations and donations as apps build them, and activities without an
// interaction.

import Contacts
import CoreLocation
import Foundation
import Intents
import Testing

/// A placemark as code shared with an intents extension builds one: a location, a name and an address.
func samplePlace() -> CLPlacemark {
    let address = CNMutablePostalAddress()
    address.street = "1 Main Street"
    address.city = "Anytown"
    address.postalCode = "12345"
    address.isoCountryCode = "US"
    return CLPlacemark(location: CLLocation(latitude: 10, longitude: 20), name: "Sample", postalAddress: address)
}

@Suite struct IntentsTests {
    private func reservation(status: INReservationStatus) -> INReservation {
        let reference = INSpeakableString(vocabularyIdentifier: "r1-c9", spokenPhrase: "Dinner at Sample", pronunciationHint: nil)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = Date(timeIntervalSince1970: 1_000_000)
        let duration = INDateComponentsRange(
            start: calendar.dateComponents(in: calendar.timeZone, from: start),
            end: calendar.dateComponents(in: calendar.timeZone, from: start.addingTimeInterval(7200))
        )
        return INRestaurantReservation(
            itemReference: reference, reservationNumber: "c9", bookingTime: start, reservationStatus: status,
            reservationHolderName: nil, actions: nil, reservationDuration: duration, partySize: 4,
            restaurantLocation: samplePlace()
        )
    }

    @Test func restaurantReservationKeepsItsDetails() throws {
        let made = reservation(status: .confirmed)
        let restaurant = try #require(made as? INRestaurantReservation)
        #expect(restaurant.partySize == 4)
        #expect(restaurant.reservationStatus == .confirmed)
        #expect(restaurant.itemReference.vocabularyIdentifier == "r1-c9")
        #expect(restaurant.reservationDuration.endDateComponents?.hour != nil)
        #expect(restaurant.restaurantLocation.name == "Sample")
        #expect(restaurant.restaurantLocation.thoroughfare == "1 Main Street")
        #expect(restaurant.restaurantLocation.locality == "Anytown")
        #expect(restaurant.restaurantLocation.postalCode == "12345")
        #expect(restaurant.restaurantLocation.postalAddress?.city == "Anytown")
        #expect(restaurant.restaurantLocation.postalAddress?.street == "1 Main Street")
        #expect(restaurant.restaurantLocation.administrativeArea == nil)
        #expect(restaurant.restaurantLocation.location?.coordinate.latitude == 10)
        #expect(reservation(status: .canceled).reservationStatus == .canceled)
        let brief = INRestaurantReservation(
            itemReference: restaurant.itemReference, reservationDuration: restaurant.reservationDuration,
            restaurantLocation: samplePlace()
        )
        #expect(brief.reservationStatus == .unknown)
        #expect(brief.reservationNumber == nil && brief.bookingTime == nil && brief.url == nil)
        #expect(brief.partySize == nil)
    }

    @Test func donationCallsBack() async {
        let made = reservation(status: .confirmed)
        let intent = INGetReservationDetailsIntent(
            reservationContainerReference: made.itemReference, reservationItemReferences: [made.itemReference]
        )
        let response = INGetReservationDetailsIntentResponse(code: .success, userActivity: nil)
        response.reservations = [made]
        let interaction = INInteraction(intent: intent, response: response)
        if let identifier = made.itemReference.vocabularyIdentifier {
            interaction.identifier = identifier
        }
        #expect(interaction.identifier == "r1-c9")
        #expect(interaction.intentHandlingStatus == .success)
        #if !os(Android)
        interaction.donate(completion: nil)
        let error: (any Error)? = await withCheckedContinuation { continuation in
            interaction.donate { continuation.resume(returning: $0) }
        }
        #expect(error == nil)
        try? await INInteraction.deleteAll()
        #endif
    }

    @Test func activitiesCarryNoInteraction() {
        let activity = NSUserActivity(activityType: "INGetReservationDetailsIntent")
        #expect(activity.interaction == nil)
        let references = (activity.interaction?.intent as? INGetReservationDetailsIntent)?.reservationItemReferences
        #expect(references == nil)
    }

    @Test func bookingIntentsAreFilledIn() {
        let intent = INGetAvailableRestaurantReservationBookingsIntent()
        let restaurant = INRestaurant()
        restaurant.restaurantIdentifier = "12345"
        intent.restaurant = restaurant
        intent.partySize = 2
        #expect(intent.restaurant.restaurantIdentifier == "12345")
        #expect(INSpeakableString(spokenPhrase: "Hi").vocabularyIdentifier == nil)
        #expect(INSpeakableString(spokenPhrase: "Hi") == INSpeakableString(spokenPhrase: "Hi"))
    }
}
