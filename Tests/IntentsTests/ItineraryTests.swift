import CoreLocation
import Foundation
import Intents
import Testing

@Suite struct ItineraryTests {
    private let origin = CLPlacemark(location: nil, name: "North")
    private let destination = CLPlacemark(location: nil, name: "South")
    private let booked = Date(timeIntervalSince1970: 1_750_000_000)
    private let seat = INSeat(seatSection: "Main", seatRow: "6", seatNumber: "B", seatingType: "Window")
    private let holder = "Alex"

    private func reference(_ name: String) -> INSpeakableString {
        INSpeakableString(vocabularyIdentifier: "trip.\(name)", spokenPhrase: name, pronunciationHint: nil)
    }

    private func duration(_ hour: Int) -> INDateComponentsRange {
        INDateComponentsRange(start: DateComponents(year: 2027, month: 6, day: 2, hour: hour),
                              end: DateComponents(year: 2027, month: 6, day: 2, hour: hour + 1))
    }

    /// Use the same index on either side to make sure a response can be matched to the item requested.
    private func details(_ entries: [INReservation]) throws -> INInteraction {
        let request = INGetReservationDetailsIntent(reservationContainerReference: reference("Weekend"),
                                                     reservationItemReferences: entries.map(\.itemReference))
        let response = INGetReservationDetailsIntentResponse(code: .success, userActivity: nil)
        response.reservations = entries
        let interaction = INInteraction(intent: request, response: response)
        let parameter = try #require(INParameter(keyPath: \INGetReservationDetailsIntent.reservationItemReferences))
        for i in entries.indices {
            parameter.setIndex(i, forSubKeyPath: parameter.parameterKeyPath)
            let expected = try #require(interaction.parameterValue(for: parameter) as? INSpeakableString)
            let entry: INReservation = try reservation(in: interaction, at: i)
            #expect(entry.itemReference.vocabularyIdentifier == expected.vocabularyIdentifier)
            #expect(entry.bookingTime == booked && entry.reservationHolderName == holder)
            #expect(entry.reservationStatus == .confirmed && entry.reservationNumber != nil)
        }
        parameter.setIndex(entries.count, forSubKeyPath: parameter.parameterKeyPath)
        #expect(interaction.parameterValue(for: parameter) == nil)
        return interaction
    }

    private func reservation<R: INReservation>(in interaction: INInteraction, at index: Int) throws -> R {
        let parameter = try #require(INParameter(keyPath: \INGetReservationDetailsIntentResponse.reservations))
        parameter.setIndex(index, forSubKeyPath: parameter.parameterKeyPath)
        return try #require(interaction.parameterValue(for: parameter) as? R)
    }

    @Test func connectionDetailsPreserveBoardingAndSeatAssignments() throws {
        let bus = INBusTrip(provider: "City", busName: "Express", busNumber: "5", tripDuration: duration(6),
            departureBusStopLocation: origin, departurePlatform: "4", arrivalBusStopLocation: destination, arrivalPlatform: "1")
        let train = INTrainTrip(provider: "Rail", trainName: "Local", trainNumber: "9", tripDuration: duration(7),
            departureStationLocation: destination, departurePlatform: "2", arrivalStationLocation: origin, arrivalPlatform: "7")
        let boat = INBoatTrip(provider: "Island", boatName: "Ferry", boatNumber: "3", tripDuration: duration(8),
            departureBoatTerminalLocation: origin, arrivalBoatTerminalLocation: destination)
        let journey = try details([
            INBusReservation(itemReference: reference("Bus"), reservationNumber: "B", bookingTime: booked,
                reservationStatus: .confirmed, reservationHolderName: holder, actions: nil, url: nil, reservedSeat: nil, busTrip: bus),
            INTrainReservation(itemReference: reference("Train"), reservationNumber: "T", bookingTime: booked,
                reservationStatus: .confirmed, reservationHolderName: holder, actions: nil, reservedSeat: seat, trainTrip: train),
            INBoatReservation(itemReference: reference("Boat"), reservationNumber: "F", bookingTime: booked,
                reservationStatus: .confirmed, reservationHolderName: holder, actions: nil, url: nil, reservedSeat: nil, boatTrip: boat)
        ])
        let first: INBusReservation = try reservation(in: journey, at: 0)
        let second: INTrainReservation = try reservation(in: journey, at: 1)
        let third: INBoatReservation = try reservation(in: journey, at: 2)
        let crossing = try #require(third.boatTrip)
        #expect(first.busTrip.arrivalBusStopLocation == second.trainTrip.departureStationLocation)
        #expect(first.busTrip.tripDuration.endDateComponents == second.trainTrip.tripDuration.startDateComponents)
        #expect(second.trainTrip.arrivalStationLocation == crossing.departureBoatTerminalLocation)
        #expect(second.trainTrip.tripDuration.endDateComponents == crossing.tripDuration.startDateComponents)
        #expect(crossing.arrivalBoatTerminalLocation == destination && crossing.boatName == "Ferry")
        #expect(first.busTrip.departurePlatform == "4" && first.busTrip.busNumber == "5" && first.reservedSeat == nil)
        #expect(second.trainTrip.arrivalPlatform == "7" && second.trainTrip.trainNumber == "9")
        #expect(second.reservedSeat?.seatRow == "6" && second.reservedSeat?.seatNumber == "B" && third.reservedSeat == nil)
    }

    @Test func flightCheckInAndDestinationBookingsRemainDistinct() throws {
        let link = try #require(URL(string: "example://trip/flight"))
        let activity = NSUserActivity(activityType: "trip.checkIn")
        let action = INReservationAction(type: .checkIn, validDuration: duration(8), userActivity: activity)
        let departure = INAirport(name: "North Airport", iataCode: "NOA", icaoCode: "TNOA")
        let arrival = INAirport(name: "South Airport", iataCode: "SOA", icaoCode: "TSOA")
        let flight = INFlight(airline: INAirline(name: "Cloud", iataCode: "C5", icaoCode: "CLO"),
            flightNumber: "71", boardingTime: duration(9), flightDuration: duration(10),
            departureAirportGate: INAirportGate(airport: departure, terminal: "1", gate: "A"),
            arrivalAirportGate: INAirportGate(airport: arrival, terminal: "2", gate: "F"))
        let rental = INRentalCar(rentalCompanyName: "City", type: "Coupe", make: "Classic", model: "C",
                                 rentalCarDescription: "Blue")
        let event = INTicketedEvent(category: .movie, name: "Sea", eventDuration: duration(17), location: destination)
        let stay = INDateComponentsRange(start: duration(13).startDateComponents, end: DateComponents(year: 2027, month: 6, day: 3))
        let trip = try details([
            INFlightReservation(itemReference: reference("Flight"), reservationNumber: "A", bookingTime: booked,
                reservationStatus: .confirmed, reservationHolderName: holder, actions: [action], url: link, reservedSeat: seat, flight: flight),
            INRentalCarReservation(itemReference: reference("Rental"), reservationNumber: "C", bookingTime: booked,
                reservationStatus: .confirmed, reservationHolderName: holder, actions: nil, rentalCar: rental,
                rentalDuration: duration(11), pickupLocation: origin, dropOffLocation: destination),
            INLodgingReservation(itemReference: reference("Hotel"), reservationNumber: "H", bookingTime: booked,
                reservationStatus: .confirmed, reservationHolderName: holder, actions: nil, url: nil,
                lodgingBusinessLocation: destination, reservationDuration: stay, numberOfAdults: 2, numberOfChildren: 1),
            INTicketedEventReservation(itemReference: reference("Movie"), reservationNumber: "M", bookingTime: booked,
                reservationStatus: .confirmed, reservationHolderName: holder, actions: nil, reservedSeat: seat, event: event)
        ])
        let ticket: INFlightReservation = try reservation(in: trip, at: 0)
        let ride: INRentalCarReservation = try reservation(in: trip, at: 1)
        let hotel: INLodgingReservation = try reservation(in: trip, at: 2)
        let movie: INTicketedEventReservation = try reservation(in: trip, at: 3)
        let checkIn = try #require(ticket.actions?.first)
        #expect(ticket.url == link && checkIn.type == .checkIn && checkIn.userActivity === activity)
        #expect(checkIn.validDuration.endDateComponents == ticket.flight.boardingTime?.startDateComponents)
        #expect(ticket.flight.airline.iataCode == "C5" && ticket.flight.flightNumber == "71")
        #expect(ticket.flight.departureAirportGate.airport.icaoCode == "TNOA" && ticket.flight.arrivalAirportGate.gate == "F")
        #expect(ticket.reservedSeat?.seatingType == "Window" && ticket.reservedSeat?.seatSection == "Main")
        #expect(ride.rentalDuration.startDateComponents == ticket.flight.flightDuration.endDateComponents)
        #expect(ride.rentalCar.rentalCompanyName == "City" && ride.rentalCar.rentalCarDescription == "Blue")
        #expect(ride.pickupLocation == origin && ride.dropOffLocation == hotel.lodgingBusinessLocation)
        #expect(hotel.numberOfAdults == 2 && hotel.numberOfChildren == 1 && hotel.reservationDuration.endDateComponents?.day == 3)
        #expect(movie.event.category == .movie && movie.event.location == destination && movie.event.name == "Sea")
        #expect(movie.event.eventDuration.startDateComponents?.hour == 17 && movie.reservedSeat == ticket.reservedSeat)
    }
}
