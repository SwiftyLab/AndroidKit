// SiriKit's ride booking domain: ride options, requests, status, cancelling and feedback.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation
import CoreLocation

/// Asks the app to cancel ride.
open class INCancelRideIntent: INIntent, @unchecked Sendable {
    open internal(set) var rideIdentifier: String = ""

    override init() {
        super.init()
    }

    public init(rideIdentifier: String) {
        super.init()
        self.rideIdentifier = rideIdentifier
    }
}

/// Handles `INCancelRideIntent`.
public protocol INCancelRideIntentHandling: NSObjectProtocol {
    func handle(
        cancelRide intent: INCancelRideIntent, completion: @escaping @Sendable (INCancelRideIntentResponse) -> Void
    )
    func handle(cancelRide intent: INCancelRideIntent) async -> INCancelRideIntentResponse
    func confirm(
        cancelRide intent: INCancelRideIntent, completion: @escaping @Sendable (INCancelRideIntentResponse) -> Void
    )
    func confirm(cancelRide intent: INCancelRideIntent) async -> INCancelRideIntentResponse
}

extension INCancelRideIntentHandling {
    public func handle(cancelRide intent: INCancelRideIntent) async -> INCancelRideIntentResponse {
        await awaitCompletion { handle(cancelRide: intent, completion: $0) }
    }

    public func confirm(
        cancelRide intent: INCancelRideIntent, completion: @escaping @Sendable (INCancelRideIntentResponse) -> Void
    ) {
        completion(INCancelRideIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(cancelRide intent: INCancelRideIntent) async -> INCancelRideIntentResponse {
        await awaitCompletion { confirm(cancelRide: intent, completion: $0) }
    }
}

/// The reply to `INCancelRideIntent`, with its result code.
open class INCancelRideIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INCancelRideIntentResponseCode = .unspecified
    open var cancellationFee: INCurrencyAmount?
    open var cancellationFeeThreshold: DateComponents?

    override init() {
        super.init()
    }

    public init(code: INCancelRideIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INCancelRideIntentResponse`.
public enum INCancelRideIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case success = 2
    case failure = 3
}

/// Asks the app to get ride status.
open class INGetRideStatusIntent: INIntent, @unchecked Sendable {
    public override init() {
        super.init()
    }
}

/// Handles `INGetRideStatusIntent`.
public protocol INGetRideStatusIntentHandling: NSObjectProtocol {
    func handle(intent: INGetRideStatusIntent, completion: @escaping @Sendable (INGetRideStatusIntentResponse) -> Void)
    func handle(intent: INGetRideStatusIntent) async -> INGetRideStatusIntentResponse
    func startSendingUpdates(for intent: INGetRideStatusIntent, to observer: any INGetRideStatusIntentResponseObserver)
    func stopSendingUpdates(for intent: INGetRideStatusIntent)
    func confirm(intent: INGetRideStatusIntent, completion: @escaping @Sendable (INGetRideStatusIntentResponse) -> Void)
    func confirm(intent: INGetRideStatusIntent) async -> INGetRideStatusIntentResponse
}

extension INGetRideStatusIntentHandling {
    public func handle(intent: INGetRideStatusIntent) async -> INGetRideStatusIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INGetRideStatusIntent, completion: @escaping @Sendable (INGetRideStatusIntentResponse) -> Void
    ) {
        completion(INGetRideStatusIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INGetRideStatusIntent) async -> INGetRideStatusIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }
}

/// The reply to `INGetRideStatusIntent`, with its result code.
open class INGetRideStatusIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INGetRideStatusIntentResponseCode = .unspecified
    open var rideStatus: INRideStatus?

    override init() {
        super.init()
    }

    public init(code: INGetRideStatusIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INGetRideStatusIntentResponse`.
public enum INGetRideStatusIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    @available(*, deprecated)
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureRequiringAppLaunchMustVerifyCredentials = 6
    case failureRequiringAppLaunchServiceTemporarilyUnavailable = 7
}

/// A get ride status intent response observer, as intents carry it.
public protocol INGetRideStatusIntentResponseObserver: NSObjectProtocol {
    func didUpdate(getRideStatus response: INGetRideStatusIntentResponse)
}

/// Asks the app to list ride options.
open class INListRideOptionsIntent: INIntent, @unchecked Sendable {
    open internal(set) var pickupLocation: CLPlacemark?
    open internal(set) var dropOffLocation: CLPlacemark?

    public override init() {
        super.init()
    }

    public init(pickupLocation: CLPlacemark?, dropOffLocation: CLPlacemark?) {
        super.init()
        self.pickupLocation = pickupLocation
        self.dropOffLocation = dropOffLocation
    }
}

/// Handles `INListRideOptionsIntent`.
public protocol INListRideOptionsIntentHandling: NSObjectProtocol {
    func handle(
        intent: INListRideOptionsIntent, completion: @escaping @Sendable (INListRideOptionsIntentResponse) -> Void
    )
    func handle(intent: INListRideOptionsIntent) async -> INListRideOptionsIntentResponse
    func confirm(
        intent: INListRideOptionsIntent, completion: @escaping @Sendable (INListRideOptionsIntentResponse) -> Void
    )
    func confirm(intent: INListRideOptionsIntent) async -> INListRideOptionsIntentResponse
    func resolvePickupLocation(
        for intent: INListRideOptionsIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    )
    func resolvePickupLocation(for intent: INListRideOptionsIntent) async -> INPlacemarkResolutionResult
    func resolveDropOffLocation(
        for intent: INListRideOptionsIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    )
    func resolveDropOffLocation(for intent: INListRideOptionsIntent) async -> INPlacemarkResolutionResult
}

extension INListRideOptionsIntentHandling {
    public func handle(intent: INListRideOptionsIntent) async -> INListRideOptionsIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INListRideOptionsIntent, completion: @escaping @Sendable (INListRideOptionsIntentResponse) -> Void
    ) {
        completion(INListRideOptionsIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INListRideOptionsIntent) async -> INListRideOptionsIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolvePickupLocation(
        for intent: INListRideOptionsIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePickupLocation(for intent: INListRideOptionsIntent) async -> INPlacemarkResolutionResult {
        await awaitCompletion { resolvePickupLocation(for: intent, with: $0) }
    }

    public func resolveDropOffLocation(
        for intent: INListRideOptionsIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDropOffLocation(for intent: INListRideOptionsIntent) async -> INPlacemarkResolutionResult {
        await awaitCompletion { resolveDropOffLocation(for: intent, with: $0) }
    }
}

/// The reply to `INListRideOptionsIntent`, with its result code.
open class INListRideOptionsIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INListRideOptionsIntentResponseCode = .unspecified
    open var rideOptions: [INRideOption]?
    open var paymentMethods: [INPaymentMethod]?
    open var expirationDate: Date?

    override init() {
        super.init()
    }

    public init(code: INListRideOptionsIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INListRideOptionsIntentResponse`.
public enum INListRideOptionsIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    @available(*, deprecated)
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureRequiringAppLaunchMustVerifyCredentials = 6
    case failureRequiringAppLaunchNoServiceInArea = 7
    case failureRequiringAppLaunchServiceTemporarilyUnavailable = 8
    case failureRequiringAppLaunchPreviousRideNeedsCompletion = 9
    case failurePreviousRideNeedsFeedback = 10
}

/// A price range, as intents carry it.
open class INPriceRange: NSObject, @unchecked Sendable {
    open internal(set) var minimumPrice: NSDecimalNumber?
    open internal(set) var maximumPrice: NSDecimalNumber?
    open internal(set) var currencyCode: String = ""

    override init() {
        super.init()
    }

    public init(firstPrice: NSDecimalNumber, secondPrice: NSDecimalNumber, currencyCode: String) {
        super.init()
        self.minimumPrice = firstPrice.compare(secondPrice) == .orderedDescending ? secondPrice : firstPrice
        self.maximumPrice = firstPrice.compare(secondPrice) == .orderedDescending ? firstPrice : secondPrice
        self.currencyCode = currencyCode
    }

    public init(maximumPrice: NSDecimalNumber, currencyCode: String) {
        super.init()
        self.maximumPrice = maximumPrice
        self.currencyCode = currencyCode
    }

    public init(minimumPrice: NSDecimalNumber, currencyCode: String) {
        super.init()
        self.minimumPrice = minimumPrice
        self.currencyCode = currencyCode
    }

    public init(price: NSDecimalNumber, currencyCode: String) {
        super.init()
        self.minimumPrice = price
        self.maximumPrice = price
        self.currencyCode = currencyCode
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INPriceRange else { return false }
        return minimumPrice == other.minimumPrice
            && maximumPrice == other.maximumPrice
            && currencyCode == other.currencyCode
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(currencyCode)
        return hasher.finalize()
    }
}

/// Asks the app to request ride.
open class INRequestRideIntent: INIntent, @unchecked Sendable {
    public final internal(set) var partySize: Int?
    open internal(set) var pickupLocation: CLPlacemark?
    open internal(set) var dropOffLocation: CLPlacemark?
    open internal(set) var rideOptionName: INSpeakableString?
    open internal(set) var paymentMethod: INPaymentMethod?
    open internal(set) var scheduledPickupTime: INDateComponentsRange?

    public override init() {
        super.init()
    }

    public init(
        pickupLocation: CLPlacemark? = nil, dropOffLocation: CLPlacemark? = nil,
        rideOptionName: INSpeakableString? = nil, partySize: Int? = nil, paymentMethod: INPaymentMethod? = nil,
        scheduledPickupTime: INDateComponentsRange? = nil
    ) {
        super.init()
        self.pickupLocation = pickupLocation
        self.dropOffLocation = dropOffLocation
        self.rideOptionName = rideOptionName
        self.partySize = partySize
        self.paymentMethod = paymentMethod
        self.scheduledPickupTime = scheduledPickupTime
    }
}

/// Handles `INRequestRideIntent`.
public protocol INRequestRideIntentHandling: NSObjectProtocol {
    func handle(intent: INRequestRideIntent, completion: @escaping @Sendable (INRequestRideIntentResponse) -> Void)
    func handle(intent: INRequestRideIntent) async -> INRequestRideIntentResponse
    func confirm(intent: INRequestRideIntent, completion: @escaping @Sendable (INRequestRideIntentResponse) -> Void)
    func confirm(intent: INRequestRideIntent) async -> INRequestRideIntentResponse
    func resolvePickupLocation(
        for intent: INRequestRideIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    )
    func resolvePickupLocation(for intent: INRequestRideIntent) async -> INPlacemarkResolutionResult
    func resolveDropOffLocation(
        for intent: INRequestRideIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    )
    func resolveDropOffLocation(for intent: INRequestRideIntent) async -> INPlacemarkResolutionResult
    func resolveRideOptionName(
        for intent: INRequestRideIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveRideOptionName(for intent: INRequestRideIntent) async -> INSpeakableStringResolutionResult
    func resolvePartySize(
        for intent: INRequestRideIntent, with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    )
    func resolvePartySize(for intent: INRequestRideIntent) async -> INIntegerResolutionResult
    func resolveScheduledPickupTime(
        for intent: INRequestRideIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveScheduledPickupTime(for intent: INRequestRideIntent) async -> INDateComponentsRangeResolutionResult
}

extension INRequestRideIntentHandling {
    public func handle(intent: INRequestRideIntent) async -> INRequestRideIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INRequestRideIntent, completion: @escaping @Sendable (INRequestRideIntentResponse) -> Void
    ) {
        completion(INRequestRideIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INRequestRideIntent) async -> INRequestRideIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolvePickupLocation(
        for intent: INRequestRideIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePickupLocation(for intent: INRequestRideIntent) async -> INPlacemarkResolutionResult {
        await awaitCompletion { resolvePickupLocation(for: intent, with: $0) }
    }

    public func resolveDropOffLocation(
        for intent: INRequestRideIntent, with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDropOffLocation(for intent: INRequestRideIntent) async -> INPlacemarkResolutionResult {
        await awaitCompletion { resolveDropOffLocation(for: intent, with: $0) }
    }

    public func resolveRideOptionName(
        for intent: INRequestRideIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveRideOptionName(for intent: INRequestRideIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveRideOptionName(for: intent, with: $0) }
    }

    public func resolvePartySize(
        for intent: INRequestRideIntent, with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePartySize(for intent: INRequestRideIntent) async -> INIntegerResolutionResult {
        await awaitCompletion { resolvePartySize(for: intent, with: $0) }
    }

    public func resolveScheduledPickupTime(
        for intent: INRequestRideIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveScheduledPickupTime(
        for intent: INRequestRideIntent
    ) async -> INDateComponentsRangeResolutionResult
    {
        await awaitCompletion { resolveScheduledPickupTime(for: intent, with: $0) }
    }
}

/// The reply to `INRequestRideIntent`, with its result code.
open class INRequestRideIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INRequestRideIntentResponseCode = .unspecified
    open var rideStatus: INRideStatus?

    override init() {
        super.init()
    }

    public init(code: INRequestRideIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INRequestRideIntentResponse`.
public enum INRequestRideIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    @available(*, deprecated)
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureRequiringAppLaunchMustVerifyCredentials = 6
    case failureRequiringAppLaunchNoServiceInArea = 7
    case failureRequiringAppLaunchServiceTemporarilyUnavailable = 8
    case failureRequiringAppLaunchPreviousRideNeedsCompletion = 9
    case failureRequiringAppLaunchRideScheduledTooFar = 10
}

/// A ride fare line item, as intents carry it.
open class INRideFareLineItem: NSObject, @unchecked Sendable {
    open internal(set) var title: String!
    open internal(set) var price: NSDecimalNumber!
    open internal(set) var currencyCode: String!

    override init() {
        super.init()
    }

    public init!(title: String!, price: NSDecimalNumber!, currencyCode: String!) {
        super.init()
        self.title = title
        self.price = price
        self.currencyCode = currencyCode
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INRideFareLineItem else { return false }
        return title == other.title
            && price == other.price
            && currencyCode == other.currencyCode
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(title)
        hasher.combine(currencyCode)
        return hasher.finalize()
    }
}

/// A set of ride feedback type options.
public struct INRideFeedbackTypeOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var rate: INRideFeedbackTypeOptions { INRideFeedbackTypeOptions(rawValue: 1) }
    public static var tip: INRideFeedbackTypeOptions { INRideFeedbackTypeOptions(rawValue: 2) }
}

/// A ride option, as intents carry it.
open class INRideOption: NSObject, NSSecureCoding, @unchecked Sendable {
    open var usesMeteredFare: Bool?
    open var name: String = ""
    open var estimatedPickupDate: Date = Date()
    open var priceRange: INPriceRange?
    open var disclaimerMessage: String?
    open var availablePartySizeOptions: [INRidePartySizeOption]?
    open var availablePartySizeOptionsSelectionPrompt: String?
    open var specialPricing: String?
    open var specialPricingBadgeImage: INImage?
    open var fareLineItems: [INRideFareLineItem]?
    open var userActivityForBookingInApplication: NSUserActivity?
    open var identifier: String?

    override init() {
        super.init()
    }

    public init(name: String, estimatedPickupDate: Date) {
        super.init()
        self.name = name
        self.estimatedPickupDate = estimatedPickupDate
    }

    // MARK: Coding

    public static var supportsSecureCoding: Bool { true }

    /// Writes the option's name, pickup date, metered fare flag, texts and identifier. Its price range, party size
    /// options, fare lines, badge image and booking activity aren't coded.
    open func encode(with coder: NSCoder) {
        coder.encode(name, forKey: "name")
        coder.encode(estimatedPickupDate, forKey: "estimatedPickupDate")
        if let usesMeteredFare { coder.encode(usesMeteredFare, forKey: "usesMeteredFare") }
        coder.encode(disclaimerMessage, forKey: "disclaimerMessage")
        coder.encode(availablePartySizeOptionsSelectionPrompt, forKey: "availablePartySizeOptionsSelectionPrompt")
        coder.encode(specialPricing, forKey: "specialPricing")
        coder.encode(identifier, forKey: "identifier")
    }

    /// An option read back from what `encode(with:)` wrote; nil without a name or a pickup date.
    public required init?(coder decoder: NSCoder) {
        guard let name = decoder.decodeObject(of: NSString.self, forKey: "name"),
              let date = decoder.decodeObject(of: NSDate.self, forKey: "estimatedPickupDate") else { return nil }
        self.name = name as String
        estimatedPickupDate = date as Date
        if decoder.containsValue(forKey: "usesMeteredFare") {
            usesMeteredFare = decoder.decodeBool(forKey: "usesMeteredFare")
        }
        disclaimerMessage = decoder.decodeObject(of: NSString.self, forKey: "disclaimerMessage") as String?
        availablePartySizeOptionsSelectionPrompt =
            decoder.decodeObject(of: NSString.self, forKey: "availablePartySizeOptionsSelectionPrompt") as String?
        specialPricing = decoder.decodeObject(of: NSString.self, forKey: "specialPricing") as String?
        identifier = decoder.decodeObject(of: NSString.self, forKey: "identifier") as String?
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INRideOption else { return false }
        return usesMeteredFare == other.usesMeteredFare
            && name == other.name
            && estimatedPickupDate == other.estimatedPickupDate
            && priceRange == other.priceRange
            && disclaimerMessage == other.disclaimerMessage
            && availablePartySizeOptions == other.availablePartySizeOptions
            && availablePartySizeOptionsSelectionPrompt == other.availablePartySizeOptionsSelectionPrompt
            && specialPricing == other.specialPricing
            && specialPricingBadgeImage == other.specialPricingBadgeImage
            && fareLineItems == other.fareLineItems
            && userActivityForBookingInApplication == other.userActivityForBookingInApplication
            && identifier == other.identifier
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(usesMeteredFare)
        hasher.combine(name)
        hasher.combine(estimatedPickupDate)
        hasher.combine(disclaimerMessage)
        return hasher.finalize()
    }
}

/// A ride party size option, as intents carry it.
open class INRidePartySizeOption: NSObject, @unchecked Sendable {
    open internal(set) var partySizeRange: NSRange = NSRange(location: 0, length: 0)
    open internal(set) var sizeDescription: String = ""
    open internal(set) var priceRange: INPriceRange?

    override init() {
        super.init()
    }

    public init(partySizeRange: NSRange, sizeDescription: String, priceRange: INPriceRange?) {
        super.init()
        self.partySizeRange = partySizeRange
        self.sizeDescription = sizeDescription
        self.priceRange = priceRange
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INRidePartySizeOption else { return false }
        return partySizeRange == other.partySizeRange
            && sizeDescription == other.sizeDescription
            && priceRange == other.priceRange
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(sizeDescription)
        return hasher.finalize()
    }
}

/// The possible ride phase values.
public enum INRidePhase: Int, @unchecked Sendable {
    case unknown = 0
    case received = 1
    case confirmed = 2
    case ongoing = 3
    case completed = 4
    case approachingPickup = 5
    case pickup = 6
}

/// A ride status, as intents carry it.
open class INRideStatus: NSObject, @unchecked Sendable {
    open var rideIdentifier: String?
    open var phase: INRidePhase = .unknown
    open var completionStatus: INRideCompletionStatus?
    open var vehicle: INRideVehicle?
    open var driver: INRideDriver?
    open var estimatedPickupDate: Date?
    open var estimatedDropOffDate: Date?
    open var estimatedPickupEndDate: Date?
    open var scheduledPickupTime: INDateComponentsRange?
    open var pickupLocation: CLPlacemark?
    open var waypoints: [CLPlacemark]?
    open var dropOffLocation: CLPlacemark?
    open var rideOption: INRideOption?
    open var userActivityForCancelingInApplication: NSUserActivity?
    open var additionalActionActivities: [NSUserActivity]?

    public override init() {
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INRideStatus else { return false }
        return rideIdentifier == other.rideIdentifier
            && phase == other.phase
            && completionStatus == other.completionStatus
            && vehicle == other.vehicle
            && driver == other.driver
            && estimatedPickupDate == other.estimatedPickupDate
            && estimatedDropOffDate == other.estimatedDropOffDate
            && estimatedPickupEndDate == other.estimatedPickupEndDate
            && scheduledPickupTime == other.scheduledPickupTime
            && pickupLocation == other.pickupLocation
            && waypoints == other.waypoints
            && dropOffLocation == other.dropOffLocation
            && rideOption == other.rideOption
            && userActivityForCancelingInApplication == other.userActivityForCancelingInApplication
            && additionalActionActivities == other.additionalActionActivities
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(rideIdentifier)
        hasher.combine(phase)
        hasher.combine(estimatedPickupDate)
        hasher.combine(estimatedDropOffDate)
        return hasher.finalize()
    }
}

/// A ride vehicle, as intents carry it.
open class INRideVehicle: NSObject, @unchecked Sendable {
    open var location: CLLocation?
    open var registrationPlate: String?
    open var manufacturer: String?
    open var model: String?
    open var mapAnnotationImage: INImage?

    public override init() {
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INRideVehicle else { return false }
        return location == other.location
            && registrationPlate == other.registrationPlate
            && manufacturer == other.manufacturer
            && model == other.model
            && mapAnnotationImage == other.mapAnnotationImage
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(registrationPlate)
        hasher.combine(manufacturer)
        hasher.combine(model)
        return hasher.finalize()
    }
}

/// A ridesharing domain handling, as intents carry it.
@available(*, deprecated)
public protocol INRidesharingDomainHandling:
    INCancelRideIntentHandling, INGetRideStatusIntentHandling, INListRideOptionsIntentHandling,
    INRequestRideIntentHandling, INSendRideFeedbackIntentHandling
{
}

/// Asks the app to send ride feedback.
open class INSendRideFeedbackIntent: INIntent, @unchecked Sendable {
    open internal(set) var rideIdentifier: String = ""
    open var rating: NSNumber?
    open var tip: INCurrencyAmount?

    override init() {
        super.init()
    }

    public init(rideIdentifier: String) {
        super.init()
        self.rideIdentifier = rideIdentifier
    }
}

/// Handles `INSendRideFeedbackIntent`.
public protocol INSendRideFeedbackIntentHandling: NSObjectProtocol {
    func handle(
        sendRideFeedback sendRideFeedbackintent: INSendRideFeedbackIntent,
        completion: @escaping @Sendable (INSendRideFeedbackIntentResponse) -> Void
    )
    func handle(
        sendRideFeedback sendRideFeedbackintent: INSendRideFeedbackIntent
    ) async -> INSendRideFeedbackIntentResponse
    func confirm(
        sendRideFeedback sendRideFeedbackIntent: INSendRideFeedbackIntent,
        completion: @escaping @Sendable (INSendRideFeedbackIntentResponse) -> Void
    )
    func confirm(
        sendRideFeedback sendRideFeedbackIntent: INSendRideFeedbackIntent
    ) async -> INSendRideFeedbackIntentResponse
}

extension INSendRideFeedbackIntentHandling {
    public func handle(
        sendRideFeedback sendRideFeedbackintent: INSendRideFeedbackIntent
    ) async -> INSendRideFeedbackIntentResponse
    {
        await awaitCompletion { handle(sendRideFeedback: sendRideFeedbackintent, completion: $0) }
    }

    public func confirm(
        sendRideFeedback sendRideFeedbackIntent: INSendRideFeedbackIntent,
        completion: @escaping @Sendable (INSendRideFeedbackIntentResponse) -> Void
    ) {
        completion(INSendRideFeedbackIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(
        sendRideFeedback sendRideFeedbackIntent: INSendRideFeedbackIntent
    ) async -> INSendRideFeedbackIntentResponse
    {
        await awaitCompletion { confirm(sendRideFeedback: sendRideFeedbackIntent, completion: $0) }
    }
}

/// The reply to `INSendRideFeedbackIntent`, with its result code.
open class INSendRideFeedbackIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INSendRideFeedbackIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INSendRideFeedbackIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSendRideFeedbackIntentResponse`.
public enum INSendRideFeedbackIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case success = 2
    case failure = 3
}
