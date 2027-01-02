// The reservations other than restaurants' that apps donate: flights, trains, buses, boats, rental cars,
// lodging and ticketed events.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation
import CoreLocation

/// An airline, as intents carry it.
open class INAirline: NSObject, @unchecked Sendable {
    open internal(set) var name: String?
    open internal(set) var iataCode: String?
    open internal(set) var icaoCode: String?

    override init() {
        super.init()
    }

    public init(name: String?, iataCode: String?, icaoCode: String?) {
        super.init()
        self.name = name
        self.iataCode = iataCode
        self.icaoCode = icaoCode
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INAirline else { return false }
        return name == other.name
            && iataCode == other.iataCode
            && icaoCode == other.icaoCode
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(name)
        hasher.combine(iataCode)
        hasher.combine(icaoCode)
        return hasher.finalize()
    }
}

/// An airport, as intents carry it.
open class INAirport: NSObject, @unchecked Sendable {
    open internal(set) var name: String?
    open internal(set) var iataCode: String?
    open internal(set) var icaoCode: String?

    override init() {
        super.init()
    }

    public init(name: String?, iataCode: String?, icaoCode: String?) {
        super.init()
        self.name = name
        self.iataCode = iataCode
        self.icaoCode = icaoCode
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INAirport else { return false }
        return name == other.name
            && iataCode == other.iataCode
            && icaoCode == other.icaoCode
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(name)
        hasher.combine(iataCode)
        hasher.combine(icaoCode)
        return hasher.finalize()
    }
}

/// An airport gate, as intents carry it.
open class INAirportGate: NSObject, @unchecked Sendable {
    var _airport: INAirport!
    open var airport: INAirport { _airport }
    open internal(set) var terminal: String?
    open internal(set) var gate: String?

    override init() {
        super.init()
    }

    public init(airport: INAirport, terminal: String?, gate: String?) {
        super.init()
        self._airport = airport
        self.terminal = terminal
        self.gate = gate
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INAirportGate else { return false }
        return _airport == other._airport
            && terminal == other.terminal
            && gate == other.gate
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(terminal)
        hasher.combine(gate)
        return hasher.finalize()
    }
}

/// A boat reservation, as intents carry it.
open class INBoatReservation: INReservation, @unchecked Sendable {
    open internal(set) var reservedSeat: INSeat?
    open internal(set) var boatTrip: INBoatTrip?

    override init() {
        super.init()
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        url URL: URL?, reservedSeat: INSeat?, boatTrip: INBoatTrip?
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.url = URL
        self.reservedSeat = reservedSeat
        self.boatTrip = boatTrip
    }
}

/// A boat trip, as intents carry it.
open class INBoatTrip: NSObject, @unchecked Sendable {
    open internal(set) var provider: String?
    open internal(set) var boatName: String?
    open internal(set) var boatNumber: String?
    var _tripDuration: INDateComponentsRange!
    open var tripDuration: INDateComponentsRange { _tripDuration }
    var _departureBoatTerminalLocation: CLPlacemark!
    open var departureBoatTerminalLocation: CLPlacemark { _departureBoatTerminalLocation }
    var _arrivalBoatTerminalLocation: CLPlacemark!
    open var arrivalBoatTerminalLocation: CLPlacemark { _arrivalBoatTerminalLocation }

    override init() {
        super.init()
    }

    public init(
        provider: String?, boatName: String?, boatNumber: String?, tripDuration: INDateComponentsRange,
        departureBoatTerminalLocation: CLPlacemark, arrivalBoatTerminalLocation: CLPlacemark
    ) {
        super.init()
        self.provider = provider
        self.boatName = boatName
        self.boatNumber = boatNumber
        self._tripDuration = tripDuration
        self._departureBoatTerminalLocation = departureBoatTerminalLocation
        self._arrivalBoatTerminalLocation = arrivalBoatTerminalLocation
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INBoatTrip else { return false }
        return provider == other.provider
            && boatName == other.boatName
            && boatNumber == other.boatNumber
            && _tripDuration == other._tripDuration
            && _departureBoatTerminalLocation == other._departureBoatTerminalLocation
            && _arrivalBoatTerminalLocation == other._arrivalBoatTerminalLocation
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(provider)
        hasher.combine(boatName)
        hasher.combine(boatNumber)
        return hasher.finalize()
    }
}

/// A bus reservation, as intents carry it.
open class INBusReservation: INReservation, @unchecked Sendable {
    open internal(set) var reservedSeat: INSeat?
    var _busTrip: INBusTrip!
    open var busTrip: INBusTrip { _busTrip }

    override init() {
        super.init()
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        url URL: URL?, reservedSeat: INSeat?, busTrip: INBusTrip?
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.url = URL
        self.reservedSeat = reservedSeat
        self._busTrip = busTrip
    }
}

/// A bus trip, as intents carry it.
open class INBusTrip: NSObject, @unchecked Sendable {
    open internal(set) var provider: String?
    open internal(set) var busName: String?
    open internal(set) var busNumber: String?
    var _tripDuration: INDateComponentsRange!
    open var tripDuration: INDateComponentsRange { _tripDuration }
    var _departureBusStopLocation: CLPlacemark!
    open var departureBusStopLocation: CLPlacemark { _departureBusStopLocation }
    open internal(set) var departurePlatform: String?
    var _arrivalBusStopLocation: CLPlacemark!
    open var arrivalBusStopLocation: CLPlacemark { _arrivalBusStopLocation }
    open internal(set) var arrivalPlatform: String?

    override init() {
        super.init()
    }

    public init(
        provider: String?, busName: String?, busNumber: String?, tripDuration: INDateComponentsRange,
        departureBusStopLocation: CLPlacemark, departurePlatform: String?, arrivalBusStopLocation: CLPlacemark,
        arrivalPlatform: String?
    ) {
        super.init()
        self.provider = provider
        self.busName = busName
        self.busNumber = busNumber
        self._tripDuration = tripDuration
        self._departureBusStopLocation = departureBusStopLocation
        self.departurePlatform = departurePlatform
        self._arrivalBusStopLocation = arrivalBusStopLocation
        self.arrivalPlatform = arrivalPlatform
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INBusTrip else { return false }
        return provider == other.provider
            && busName == other.busName
            && busNumber == other.busNumber
            && _tripDuration == other._tripDuration
            && _departureBusStopLocation == other._departureBusStopLocation
            && departurePlatform == other.departurePlatform
            && _arrivalBusStopLocation == other._arrivalBusStopLocation
            && arrivalPlatform == other.arrivalPlatform
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(provider)
        hasher.combine(busName)
        hasher.combine(busNumber)
        hasher.combine(departurePlatform)
        return hasher.finalize()
    }
}

/// A flight, as intents carry it.
open class INFlight: NSObject, @unchecked Sendable {
    var _airline: INAirline!
    open var airline: INAirline { _airline }
    open internal(set) var flightNumber: String = ""
    open internal(set) var boardingTime: INDateComponentsRange?
    var _flightDuration: INDateComponentsRange!
    open var flightDuration: INDateComponentsRange { _flightDuration }
    var _departureAirportGate: INAirportGate!
    open var departureAirportGate: INAirportGate { _departureAirportGate }
    var _arrivalAirportGate: INAirportGate!
    open var arrivalAirportGate: INAirportGate { _arrivalAirportGate }

    override init() {
        super.init()
    }

    public init(
        airline: INAirline, flightNumber: String, boardingTime: INDateComponentsRange?,
        flightDuration: INDateComponentsRange, departureAirportGate: INAirportGate, arrivalAirportGate: INAirportGate
    ) {
        super.init()
        self._airline = airline
        self.flightNumber = flightNumber
        self.boardingTime = boardingTime
        self._flightDuration = flightDuration
        self._departureAirportGate = departureAirportGate
        self._arrivalAirportGate = arrivalAirportGate
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INFlight else { return false }
        return _airline == other._airline
            && flightNumber == other.flightNumber
            && boardingTime == other.boardingTime
            && _flightDuration == other._flightDuration
            && _departureAirportGate == other._departureAirportGate
            && _arrivalAirportGate == other._arrivalAirportGate
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(flightNumber)
        return hasher.finalize()
    }
}

/// A flight reservation, as intents carry it.
open class INFlightReservation: INReservation, @unchecked Sendable {
    open internal(set) var reservedSeat: INSeat?
    var _flight: INFlight!
    open var flight: INFlight { _flight }

    public override init() {
        super.init()
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        url URL: URL?, reservedSeat: INSeat?, flight: INFlight
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.url = URL
        self.reservedSeat = reservedSeat
        self._flight = flight
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        reservedSeat: INSeat?, flight: INFlight
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.reservedSeat = reservedSeat
        self._flight = flight
    }
}

/// A lodging reservation, as intents carry it.
open class INLodgingReservation: INReservation, @unchecked Sendable {
    public final internal(set) var numberOfAdults: Int?
    public final internal(set) var numberOfChildren: Int?
    var _lodgingBusinessLocation: CLPlacemark!
    open var lodgingBusinessLocation: CLPlacemark { _lodgingBusinessLocation }
    var _reservationDuration: INDateComponentsRange!
    open var reservationDuration: INDateComponentsRange { _reservationDuration }

    public override init() {
        super.init()
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String? = nil, bookingTime: Date? = nil,
        reservationStatus: INReservationStatus = .unknown, reservationHolderName: String? = nil,
        actions: [INReservationAction]? = nil, lodgingBusinessLocation: CLPlacemark,
        reservationDuration: INDateComponentsRange, numberOfAdults: Int? = nil, numberOfChildren: Int? = nil
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self._lodgingBusinessLocation = lodgingBusinessLocation
        self._reservationDuration = reservationDuration
        self.numberOfAdults = numberOfAdults
        self.numberOfChildren = numberOfChildren
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String? = nil, bookingTime: Date? = nil,
        reservationStatus: INReservationStatus = .unknown, reservationHolderName: String? = nil,
        actions: [INReservationAction]? = nil, url: URL? = nil, lodgingBusinessLocation: CLPlacemark,
        reservationDuration: INDateComponentsRange, numberOfAdults: Int? = nil, numberOfChildren: Int? = nil
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.url = url
        self._lodgingBusinessLocation = lodgingBusinessLocation
        self._reservationDuration = reservationDuration
        self.numberOfAdults = numberOfAdults
        self.numberOfChildren = numberOfChildren
    }
}

/// A ticketed event, as intents carry it.
open class INTicketedEvent: NSObject, @unchecked Sendable {
    open internal(set) var category: INTicketedEventCategory = .unknown
    open internal(set) var name: String = ""
    var _eventDuration: INDateComponentsRange!
    open var eventDuration: INDateComponentsRange { _eventDuration }
    open internal(set) var location: CLPlacemark?

    override init() {
        super.init()
    }

    public init(
        category: INTicketedEventCategory, name: String, eventDuration: INDateComponentsRange, location: CLPlacemark?
    ) {
        super.init()
        self.category = category
        self.name = name
        self._eventDuration = eventDuration
        self.location = location
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INTicketedEvent else { return false }
        return category == other.category
            && name == other.name
            && _eventDuration == other._eventDuration
            && location == other.location
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(category)
        hasher.combine(name)
        return hasher.finalize()
    }
}

/// The possible ticketed event category values.
public enum INTicketedEventCategory: Int, @unchecked Sendable {
    case unknown = 0
    case movie = 1
}

/// A ticketed event reservation, as intents carry it.
open class INTicketedEventReservation: INReservation, @unchecked Sendable {
    var _event: INTicketedEvent!
    open var event: INTicketedEvent { _event }
    open internal(set) var reservedSeat: INSeat?

    public override init() {
        super.init()
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        url URL: URL?, reservedSeat: INSeat?, event: INTicketedEvent
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.url = URL
        self.reservedSeat = reservedSeat
        self._event = event
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        reservedSeat: INSeat?, event: INTicketedEvent
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.reservedSeat = reservedSeat
        self._event = event
    }
}

/// A train reservation, as intents carry it.
open class INTrainReservation: INReservation, @unchecked Sendable {
    open internal(set) var reservedSeat: INSeat?
    var _trainTrip: INTrainTrip!
    open var trainTrip: INTrainTrip { _trainTrip }

    public override init() {
        super.init()
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        url URL: URL?, reservedSeat: INSeat?, trainTrip: INTrainTrip
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.url = URL
        self.reservedSeat = reservedSeat
        self._trainTrip = trainTrip
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        reservedSeat: INSeat?, trainTrip: INTrainTrip
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.reservedSeat = reservedSeat
        self._trainTrip = trainTrip
    }
}

/// A train trip, as intents carry it.
open class INTrainTrip: NSObject, @unchecked Sendable {
    open internal(set) var provider: String?
    open internal(set) var trainName: String?
    open internal(set) var trainNumber: String?
    var _tripDuration: INDateComponentsRange!
    open var tripDuration: INDateComponentsRange { _tripDuration }
    var _departureStationLocation: CLPlacemark!
    open var departureStationLocation: CLPlacemark { _departureStationLocation }
    open internal(set) var departurePlatform: String?
    var _arrivalStationLocation: CLPlacemark!
    open var arrivalStationLocation: CLPlacemark { _arrivalStationLocation }
    open internal(set) var arrivalPlatform: String?

    override init() {
        super.init()
    }

    public init(
        provider: String?, trainName: String?, trainNumber: String?, tripDuration: INDateComponentsRange,
        departureStationLocation: CLPlacemark, departurePlatform: String?, arrivalStationLocation: CLPlacemark,
        arrivalPlatform: String?
    ) {
        super.init()
        self.provider = provider
        self.trainName = trainName
        self.trainNumber = trainNumber
        self._tripDuration = tripDuration
        self._departureStationLocation = departureStationLocation
        self.departurePlatform = departurePlatform
        self._arrivalStationLocation = arrivalStationLocation
        self.arrivalPlatform = arrivalPlatform
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INTrainTrip else { return false }
        return provider == other.provider
            && trainName == other.trainName
            && trainNumber == other.trainNumber
            && _tripDuration == other._tripDuration
            && _departureStationLocation == other._departureStationLocation
            && departurePlatform == other.departurePlatform
            && _arrivalStationLocation == other._arrivalStationLocation
            && arrivalPlatform == other.arrivalPlatform
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(provider)
        hasher.combine(trainName)
        hasher.combine(trainNumber)
        hasher.combine(departurePlatform)
        return hasher.finalize()
    }
}
