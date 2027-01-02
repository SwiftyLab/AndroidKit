import CoreLocation
import Foundation
@testable import Intents
import Testing

private final class DirectBooking: NSObject, INBookRestaurantReservationIntentHandling {
    func handle(bookRestaurantReservation intent: INBookRestaurantReservationIntent,
                completion: @escaping @Sendable (INBookRestaurantReservationIntentResponse) -> Void) {
        completion(INBookRestaurantReservationIntentResponse(code: .success, userActivity: nil))
    }
}

@Suite struct ReservationWorkflowJourneyTests {
    @Test func optionalResolversAllowBrowsingWithoutGuestDetails() async {
        let handler = SampleBookingHandler()
        let defaults = INGetAvailableRestaurantReservationBookingDefaultsIntent()
        #expect(await handler.resolveRestaurant(for: defaults).outcome == .notRequired)
        let search = INGetAvailableRestaurantReservationBookingsIntent(
            restaurant: handler.venue, partySize: 2, preferredBooking: nil, maximumNumberOfResults: nil,
            earliestBookingDateForResults: nil, latestBookingDateForResults: nil)
        #expect(await handler.resolveRestaurant(for: search).outcome == .notRequired)
        #expect(await handler.resolvePartySize(for: search).outcome == .notRequired)
        #expect(await handler.resolvePreferredBookingDateComponents(for: search).outcome == .notRequired)
        let preview = await handler.confirm(getAvailableRestaurantReservationBookings: search)
        #expect(preview.code == .success && preview.availableBookings.isEmpty)
        let results = await handler.handle(getAvailableRestaurantReservationBookings: search)
        #expect(results.availableBookings.first?.partySize == 2)
        let direct = DirectBooking()
        let request = INBookRestaurantReservationIntent()
        #expect(await direct.resolveBookingDateComponents(for: request).outcome == .notRequired)
        #expect(await direct.resolvePartySize(for: request).outcome == .notRequired)
        #expect(await direct.resolveGuestProvidedSpecialRequestText(for: request).outcome == .notRequired)
        #expect(await direct.handle(bookRestaurantReservation: request).code == .success)
        let current = INGetUserCurrentRestaurantReservationBookingsIntent()
        #expect(await handler.resolveRestaurant(for: current).outcome == .notRequired)
        let confirmation = await handler.confirm(getUserCurrentRestaurantReservationBookings: current)
        #expect(confirmation.code == .success && confirmation.userCurrentBookings.isEmpty)
    }

    private func equivalent<T: NSObject>(_ make: () -> T) -> T {
        let first = make(), second = make()
        #expect(first.isEqual(second))
        #expect(first.hash == second.hash)
        return first
    }

    @Test func travelLegsSurviveReconstructionBySeparateProviders() throws {
        let departure = CLPlacemark(location: nil, name: "Harbor")
        let arrival = CLPlacemark(location: nil, name: "Hill")
        let time = INDateComponentsRange(start: DateComponents(hour: 9), end: DateComponents(hour: 11))
        let link = try #require(URL(string: "example://trip/day"))
        let seat = equivalent { INSeat(seatSection: "Main", seatRow: "1", seatNumber: "C", seatingType: "Aisle") }
        let ref = INSpeakableString(spokenPhrase: "Day trip")
        let bus = equivalent {
            INBusTrip(provider: "Day", busName: nil, busNumber: "2", tripDuration: time,
                      departureBusStopLocation: departure, departurePlatform: nil, arrivalBusStopLocation: arrival,
                      arrivalPlatform: nil)
        }
        let boat = equivalent {
            INBoatTrip(provider: "Bay", boatName: "Sky", boatNumber: nil, tripDuration: time,
                       departureBoatTerminalLocation: arrival, arrivalBoatTerminalLocation: departure)
        }
        #expect(bus.departureBusStopLocation == boat.arrivalBoatTerminalLocation)
        let train = equivalent {
            INTrainTrip(provider: "Metro", trainName: "Coast", trainNumber: "5", tripDuration: time,
                        departureStationLocation: departure, departurePlatform: "2",
                        arrivalStationLocation: arrival, arrivalPlatform: "4")
        }
        let ticket = INTrainReservation(itemReference: ref, reservationNumber: "T", bookingTime: nil,
            reservationStatus: .confirmed, reservationHolderName: nil, actions: nil, url: link,
            reservedSeat: seat, trainTrip: train)
        let airport = equivalent { INAirport(name: "Hill", iataCode: "HIL", icaoCode: "THIL") }
        let gate = equivalent { INAirportGate(airport: airport, terminal: "A", gate: "1") }
        let line = equivalent { INAirline(name: "Wings", iataCode: "WW", icaoCode: "WNG") }
        let flight = equivalent {
            INFlight(airline: line, flightNumber: "7", boardingTime: nil, flightDuration: time,
                     departureAirportGate: gate, arrivalAirportGate: gate)
        }
        let boarding = INFlightReservation(itemReference: ref, reservationNumber: "F", bookingTime: nil,
            reservationStatus: .confirmed, reservationHolderName: nil, actions: nil, reservedSeat: seat, flight: flight)
        #expect(boarding.flight.airline == line && boarding.reservedSeat == ticket.reservedSeat)
        let car = equivalent {
            INRentalCar(rentalCompanyName: "Blue", type: "Van", make: "City", model: "X", rentalCarDescription: nil)
        }
        let rental = INRentalCarReservation(itemReference: ref, reservationNumber: "R", bookingTime: nil,
            reservationStatus: .confirmed, reservationHolderName: nil, actions: nil, url: link,
            rentalCar: car, rentalDuration: time, pickupLocation: departure, dropOffLocation: arrival)
        let event = equivalent { INTicketedEvent(category: .movie, name: "Summer", eventDuration: time, location: arrival) }
        let admission = INTicketedEventReservation(itemReference: ref, reservationNumber: "E", bookingTime: nil,
            reservationStatus: .confirmed, reservationHolderName: nil, actions: nil, url: link, reservedSeat: seat, event: event)
        let hotel = INLodgingReservation(itemReference: ref, reservationNumber: "H", bookingTime: nil,
            reservationStatus: .confirmed, reservationHolderName: nil, actions: nil, lodgingBusinessLocation: arrival,
            reservationDuration: time, numberOfAdults: 2, numberOfChildren: nil)
        #expect(rental.dropOffLocation == admission.event.location && admission.event.location == hotel.lodgingBusinessLocation)
        #expect(ticket.url == link && rental.url == link && admission.url == link)
        #expect(INGetReservationDetailsIntent().reservationItemReferences == nil)
        let drafts: [INReservation] = [INTrainReservation(), INFlightReservation(), INRentalCarReservation(),
                                       INLodgingReservation(), INTicketedEventReservation()]
        #expect(drafts.allSatisfy { $0.reservationNumber == nil && $0.url == nil })
    }

    @Test func fareAndVehicleStayLinkedUntilCancellation() {
        let rate = equivalent { INPriceRange(price: 18, currencyCode: "USD") }
        let min = INPriceRange(minimumPrice: 18, currencyCode: "USD")
        let max = INPriceRange(maximumPrice: 18, currencyCode: "USD")
        #expect(min.minimumPrice == rate.minimumPrice && max.maximumPrice == rate.maximumPrice)
        #expect(min.maximumPrice == nil && max.minimumPrice == nil)
        let option = equivalent {
            INRidePartySizeOption(partySizeRange: NSRange(location: 1, length: 2), sizeDescription: "Pair", priceRange: rate)
        }
        let item = equivalent { INRideFareLineItem(title: "Base", price: 18, currencyCode: "USD")! }
        #expect(option.priceRange?.minimumPrice == item.price)
        let vehicle: INRideVehicle = equivalent {
            let car = INRideVehicle()
            car.registrationPlate = "ABC123"
            return car
        }
        let trip: INRideStatus = equivalent {
            let trip = INRideStatus()
            trip.rideIdentifier = "pickup"
            trip.vehicle = vehicle
            return trip
        }
        let cancel = INCancelRideIntent(rideIdentifier: "pickup")
        #expect(cancel.rideIdentifier == trip.rideIdentifier)
        trip.completionStatus = .canceledByUser()
        #expect(trip.completionStatus?.isCanceled == true)
        #expect(INRideCompletionStatus.canceledByService().isCanceled)
        #expect(INRideCompletionStatus.completed().isCompleted)
    }

    @available(*, deprecated)
    @Test func legacyDriverHandlesKeepTheirIdentity() {
        var name = PersonNameComponents()
        name.givenName = "Lee"
        let drivers = [
            INRideDriver(handle: "7", displayName: "Lee", image: nil, rating: "5", phoneNumber: nil),
            INRideDriver(handle: "7", nameComponents: name, image: nil, rating: "5", phoneNumber: nil),
            INRideDriver(personHandle: INPersonHandle(value: "7", type: .unknown), nameComponents: name,
                         displayName: "Lee", image: nil, rating: "5", phoneNumber: nil)
        ]
        #expect(drivers.allSatisfy { $0.personHandle?.value == "7" && $0.rating == "5" })
    }
}
