// SiriKit's car domains: CarPlay's climate, seat, radio and audio controls, and the car commands (locks,
// signals, power level) with the cars they name.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation
import CoreLocation

/// Asks the app to activate car signal.
open class INActivateCarSignalIntent: INIntent, @unchecked Sendable {
    open internal(set) var carName: INSpeakableString?
    open internal(set) var signals: INCarSignalOptions = []

    public override init() {
        super.init()
    }

    public init(carName: INSpeakableString?, signals: INCarSignalOptions = []) {
        super.init()
        self.carName = carName
        self.signals = signals
    }
}

/// Handles `INActivateCarSignalIntent`.
public protocol INActivateCarSignalIntentHandling: NSObjectProtocol {
    func handle(
        intent: INActivateCarSignalIntent, completion: @escaping @Sendable (INActivateCarSignalIntentResponse) -> Void
    )
    func handle(intent: INActivateCarSignalIntent) async -> INActivateCarSignalIntentResponse
    func confirm(
        intent: INActivateCarSignalIntent, completion: @escaping @Sendable (INActivateCarSignalIntentResponse) -> Void
    )
    func confirm(intent: INActivateCarSignalIntent) async -> INActivateCarSignalIntentResponse
    func resolveCarName(
        for intent: INActivateCarSignalIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveCarName(for intent: INActivateCarSignalIntent) async -> INSpeakableStringResolutionResult
    func resolveSignals(
        for intent: INActivateCarSignalIntent,
        with completion: @escaping @Sendable (INCarSignalOptionsResolutionResult) -> Void
    )
    func resolveSignals(for intent: INActivateCarSignalIntent) async -> INCarSignalOptionsResolutionResult
}

extension INActivateCarSignalIntentHandling {
    public func handle(intent: INActivateCarSignalIntent) async -> INActivateCarSignalIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INActivateCarSignalIntent, completion: @escaping @Sendable (INActivateCarSignalIntentResponse) -> Void
    ) {
        completion(INActivateCarSignalIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INActivateCarSignalIntent) async -> INActivateCarSignalIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveCarName(
        for intent: INActivateCarSignalIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCarName(for intent: INActivateCarSignalIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveCarName(for: intent, with: $0) }
    }

    public func resolveSignals(
        for intent: INActivateCarSignalIntent,
        with completion: @escaping @Sendable (INCarSignalOptionsResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveSignals(for intent: INActivateCarSignalIntent) async -> INCarSignalOptionsResolutionResult {
        await awaitCompletion { resolveSignals(for: intent, with: $0) }
    }
}

/// The reply to `INActivateCarSignalIntent`, with its result code.
open class INActivateCarSignalIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INActivateCarSignalIntentResponseCode = .unspecified
    open var signals: INCarSignalOptions = []

    override init() {
        super.init()
    }

    public init(code: INActivateCarSignalIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INActivateCarSignalIntentResponse`.
public enum INActivateCarSignalIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// The possible car air circulation mode values.
@available(*, deprecated)
public enum INCarAirCirculationMode: Int, @unchecked Sendable {
    case unknown = 0
    case freshAir = 1
    case recirculateAir = 2
}

/// What a handler decided about a car air circulation mode parameter.
@available(*, deprecated)
open class INCarAirCirculationModeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCarAirCirculationMode: INCarAirCirculationMode) -> Self {
        make(.success, [resolvedCarAirCirculationMode])
    }

    open class func confirmationRequired(with carAirCirculationModeToConfirm: INCarAirCirculationMode) -> Self {
        make(.confirmationRequired, [carAirCirculationModeToConfirm])
    }
}

/// The possible car audio source values.
@available(*, deprecated)
public enum INCarAudioSource: Int, @unchecked Sendable {
    case sourceUnknown = 0
    case sourceCarPlay = 1
    case sourceiPod = 2
    case sourceRadio = 3
    case sourceBluetooth = 4
    case sourceAUX = 5
    case sourceUSB = 6
    case sourceMemoryCard = 7
    case sourceOpticalDrive = 8
    case sourceHardDrive = 9
}

/// What a handler decided about a car audio source parameter.
@available(*, deprecated)
open class INCarAudioSourceResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCarAudioSource: INCarAudioSource) -> Self {
        make(.success, [resolvedCarAudioSource])
    }

    open class func confirmationRequired(with carAudioSourceToConfirm: INCarAudioSource) -> Self {
        make(.confirmationRequired, [carAudioSourceToConfirm])
    }
}

/// A car commands domain handling, as intents carry it.
@available(*, deprecated)
public protocol INCarCommandsDomainHandling:
    INActivateCarSignalIntentHandling, INGetCarLockStatusIntentHandling, INGetCarPowerLevelStatusIntentHandling,
    INSetCarLockStatusIntentHandling
{
}

/// The possible car defroster values.
@available(*, deprecated)
public enum INCarDefroster: Int, @unchecked Sendable {
    case unknown = 0
    case front = 1
    case rear = 2
    case all = 3
}

/// What a handler decided about a car defroster parameter.
@available(*, deprecated)
open class INCarDefrosterResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCarDefroster: INCarDefroster) -> Self {
        make(.success, [resolvedCarDefroster])
    }

    open class func confirmationRequired(with carDefrosterToConfirm: INCarDefroster) -> Self {
        make(.confirmationRequired, [carDefrosterToConfirm])
    }
}

/// A car play domain handling, as intents carry it.
@available(*, deprecated)
public protocol INCarPlayDomainHandling:
    INSaveProfileInCarIntentHandling, INSetAudioSourceInCarIntentHandling, INSetClimateSettingsInCarIntentHandling,
    INSetDefrosterSettingsInCarIntentHandling, INSetProfileInCarIntentHandling, INSetSeatSettingsInCarIntentHandling
{
}

/// The possible car seat values.
@available(*, deprecated)
public enum INCarSeat: Int, @unchecked Sendable {
    case unknown = 0
    case driver = 1
    case passenger = 2
    case frontLeft = 3
    case frontRight = 4
    case front = 5
    case rearLeft = 6
    case rearRight = 7
    case rear = 8
    case thirdRowLeft = 9
    case thirdRowRight = 10
    case thirdRow = 11
    case all = 12
}

/// What a handler decided about a car seat parameter.
@available(*, deprecated)
open class INCarSeatResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCarSeat: INCarSeat) -> Self {
        make(.success, [resolvedCarSeat])
    }

    open class func confirmationRequired(with carSeatToConfirm: INCarSeat) -> Self {
        make(.confirmationRequired, [carSeatToConfirm])
    }
}

/// A set of car signal options.
public struct INCarSignalOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var audible: INCarSignalOptions { INCarSignalOptions(rawValue: 1) }
    public static var visible: INCarSignalOptions { INCarSignalOptions(rawValue: 2) }
}

/// What a handler decided about a car signal options parameter.
open class INCarSignalOptionsResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCarSignalOptions: INCarSignalOptions = []) -> Self {
        make(.success, [resolvedCarSignalOptions])
    }

    open class func confirmationRequired(with carSignalOptionsToConfirm: INCarSignalOptions = []) -> Self {
        make(.confirmationRequired, [carSignalOptionsToConfirm])
    }
}

/// Asks the app to get car lock status.
open class INGetCarLockStatusIntent: INIntent, @unchecked Sendable {
    open internal(set) var carName: INSpeakableString?

    public override init() {
        super.init()
    }

    public init(carName: INSpeakableString?) {
        super.init()
        self.carName = carName
    }
}

/// Handles `INGetCarLockStatusIntent`.
public protocol INGetCarLockStatusIntentHandling: NSObjectProtocol {
    func handle(
        intent: INGetCarLockStatusIntent, completion: @escaping @Sendable (INGetCarLockStatusIntentResponse) -> Void
    )
    func handle(intent: INGetCarLockStatusIntent) async -> INGetCarLockStatusIntentResponse
    func confirm(
        intent: INGetCarLockStatusIntent, completion: @escaping @Sendable (INGetCarLockStatusIntentResponse) -> Void
    )
    func confirm(intent: INGetCarLockStatusIntent) async -> INGetCarLockStatusIntentResponse
    func resolveCarName(
        for intent: INGetCarLockStatusIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveCarName(for intent: INGetCarLockStatusIntent) async -> INSpeakableStringResolutionResult
}

extension INGetCarLockStatusIntentHandling {
    public func handle(intent: INGetCarLockStatusIntent) async -> INGetCarLockStatusIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INGetCarLockStatusIntent, completion: @escaping @Sendable (INGetCarLockStatusIntentResponse) -> Void
    ) {
        completion(INGetCarLockStatusIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INGetCarLockStatusIntent) async -> INGetCarLockStatusIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveCarName(
        for intent: INGetCarLockStatusIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCarName(for intent: INGetCarLockStatusIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveCarName(for: intent, with: $0) }
    }
}

/// The reply to `INGetCarLockStatusIntent`, with its result code.
open class INGetCarLockStatusIntentResponse: INIntentResponse, @unchecked Sendable {
    public final var locked: Bool?
    open internal(set) var code: INGetCarLockStatusIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INGetCarLockStatusIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INGetCarLockStatusIntentResponse`.
public enum INGetCarLockStatusIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Asks the app to get car power level status.
open class INGetCarPowerLevelStatusIntent: INIntent, @unchecked Sendable {
    open internal(set) var carName: INSpeakableString?

    public override init() {
        super.init()
    }

    public init(carName: INSpeakableString?) {
        super.init()
        self.carName = carName
    }
}

/// Handles `INGetCarPowerLevelStatusIntent`.
public protocol INGetCarPowerLevelStatusIntentHandling: NSObjectProtocol {
    func handle(
        intent: INGetCarPowerLevelStatusIntent,
        completion: @escaping @Sendable (INGetCarPowerLevelStatusIntentResponse) -> Void
    )
    func handle(intent: INGetCarPowerLevelStatusIntent) async -> INGetCarPowerLevelStatusIntentResponse
    func startSendingUpdates(
        for intent: INGetCarPowerLevelStatusIntent, to observer: any INGetCarPowerLevelStatusIntentResponseObserver
    )
    func stopSendingUpdates(for intent: INGetCarPowerLevelStatusIntent)
    func confirm(
        intent: INGetCarPowerLevelStatusIntent,
        completion: @escaping @Sendable (INGetCarPowerLevelStatusIntentResponse) -> Void
    )
    func confirm(intent: INGetCarPowerLevelStatusIntent) async -> INGetCarPowerLevelStatusIntentResponse
    func resolveCarName(
        for intent: INGetCarPowerLevelStatusIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveCarName(for intent: INGetCarPowerLevelStatusIntent) async -> INSpeakableStringResolutionResult
}

extension INGetCarPowerLevelStatusIntentHandling {
    public func handle(intent: INGetCarPowerLevelStatusIntent) async -> INGetCarPowerLevelStatusIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func startSendingUpdates(
        for intent: INGetCarPowerLevelStatusIntent, to observer: any INGetCarPowerLevelStatusIntentResponseObserver
    ) {}

    public func stopSendingUpdates(for intent: INGetCarPowerLevelStatusIntent) {}

    public func confirm(
        intent: INGetCarPowerLevelStatusIntent,
        completion: @escaping @Sendable (INGetCarPowerLevelStatusIntentResponse) -> Void
    ) {
        completion(INGetCarPowerLevelStatusIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INGetCarPowerLevelStatusIntent) async -> INGetCarPowerLevelStatusIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveCarName(
        for intent: INGetCarPowerLevelStatusIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCarName(for intent: INGetCarPowerLevelStatusIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveCarName(for: intent, with: $0) }
    }
}

/// The reply to `INGetCarPowerLevelStatusIntent`, with its result code.
open class INGetCarPowerLevelStatusIntentResponse: INIntentResponse, @unchecked Sendable {
    public final var fuelPercentRemaining: Float?
    public final var chargePercentRemaining: Float?
    public final var charging: Bool?
    public final var minutesToFull: Int?
    open internal(set) var code: INGetCarPowerLevelStatusIntentResponseCode = .unspecified
    open var carIdentifier: String?
    open var distanceRemaining: Measurement<UnitLength>?
    open var maximumDistance: Measurement<UnitLength>?
    open var distanceRemainingElectric: Measurement<UnitLength>?
    open var maximumDistanceElectric: Measurement<UnitLength>?
    open var distanceRemainingFuel: Measurement<UnitLength>?
    open var maximumDistanceFuel: Measurement<UnitLength>?
    open var consumptionFormulaArguments: [String : Any]?
    open var chargingFormulaArguments: [String : Any]?
    open var dateOfLastStateUpdate: DateComponents?
    open var activeConnector: INCar.ChargingConnectorType?
    open var maximumBatteryCapacity: Measurement<UnitEnergy>?
    open var currentBatteryCapacity: Measurement<UnitEnergy>?
    open var minimumBatteryCapacity: Measurement<UnitEnergy>?

    override init() {
        super.init()
    }

    public init(code: INGetCarPowerLevelStatusIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INGetCarPowerLevelStatusIntentResponse`.
public enum INGetCarPowerLevelStatusIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// A get car power level status intent response observer, as intents carry it.
public protocol INGetCarPowerLevelStatusIntentResponseObserver: NSObjectProtocol {
    func didUpdate(getCarPowerLevelStatus response: INGetCarPowerLevelStatusIntentResponse)
}

/// Asks the app to list cars.
open class INListCarsIntent: INIntent, @unchecked Sendable {
    public override init() {
        super.init()
    }
}

/// Handles `INListCarsIntent`.
public protocol INListCarsIntentHandling: NSObjectProtocol {
    func handle(intent: INListCarsIntent, completion: @escaping @Sendable (INListCarsIntentResponse) -> Void)
    func handle(intent: INListCarsIntent) async -> INListCarsIntentResponse
    func confirm(intent: INListCarsIntent, completion: @escaping @Sendable (INListCarsIntentResponse) -> Void)
    func confirm(intent: INListCarsIntent) async -> INListCarsIntentResponse
}

extension INListCarsIntentHandling {
    public func handle(intent: INListCarsIntent) async -> INListCarsIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(intent: INListCarsIntent, completion: @escaping @Sendable (INListCarsIntentResponse) -> Void) {
        completion(INListCarsIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INListCarsIntent) async -> INListCarsIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }
}

/// The reply to `INListCarsIntent`, with its result code.
open class INListCarsIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INListCarsIntentResponseCode = .unspecified
    open var cars: [INCar]?

    override init() {
        super.init()
    }

    public init(code: INListCarsIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INListCarsIntentResponse`.
public enum INListCarsIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// A radio domain handling, as intents carry it.
@available(*, deprecated)
public protocol INRadioDomainHandling: INSetRadioStationIntentHandling {
}

/// The possible radio type values.
@available(*, deprecated)
public enum INRadioType: Int, @unchecked Sendable {
    case unknown = 0
    case AM = 1
    case FM = 2
    case HD = 3
    case satellite = 4
    case DAB = 5
}

/// What a handler decided about a radio type parameter.
@available(*, deprecated)
open class INRadioTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedRadioType: INRadioType) -> Self {
        make(.success, [resolvedRadioType])
    }

    open class func confirmationRequired(with radioTypeToConfirm: INRadioType) -> Self {
        make(.confirmationRequired, [radioTypeToConfirm])
    }
}

/// The possible relative reference values.
@available(*, deprecated)
public enum INRelativeReference: Int, @unchecked Sendable {
    case unknown = 0
    case next = 1
    case previous = 2
}

/// What a handler decided about a relative reference parameter.
@available(*, deprecated)
open class INRelativeReferenceResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedRelativeReference: INRelativeReference) -> Self {
        make(.success, [resolvedRelativeReference])
    }

    open class func confirmationRequired(with relativeReferenceToConfirm: INRelativeReference) -> Self {
        make(.confirmationRequired, [relativeReferenceToConfirm])
    }
}

/// The possible relative setting values.
@available(*, deprecated)
public enum INRelativeSetting: Int, @unchecked Sendable {
    case unknown = 0
    case lowest = 1
    case lower = 2
    case higher = 3
    case highest = 4
}

/// What a handler decided about a relative setting parameter.
@available(*, deprecated)
open class INRelativeSettingResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedRelativeSetting: INRelativeSetting) -> Self {
        make(.success, [resolvedRelativeSetting])
    }

    open class func confirmationRequired(with relativeSettingToConfirm: INRelativeSetting) -> Self {
        make(.confirmationRequired, [relativeSettingToConfirm])
    }
}

/// A rental car, as intents carry it.
open class INRentalCar: NSObject, @unchecked Sendable {
    open internal(set) var rentalCompanyName: String = ""
    open internal(set) var type: String?
    open internal(set) var make: String?
    open internal(set) var model: String?
    open internal(set) var rentalCarDescription: String?

    override init() {
        super.init()
    }

    public init(
        rentalCompanyName: String, type: String?, make: String?, model: String?, rentalCarDescription: String?
    ) {
        super.init()
        self.rentalCompanyName = rentalCompanyName
        self.type = type
        self.make = make
        self.model = model
        self.rentalCarDescription = rentalCarDescription
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INRentalCar else { return false }
        return rentalCompanyName == other.rentalCompanyName
            && type == other.type
            && make == other.make
            && model == other.model
            && rentalCarDescription == other.rentalCarDescription
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(rentalCompanyName)
        hasher.combine(type)
        hasher.combine(make)
        hasher.combine(model)
        return hasher.finalize()
    }
}

/// A rental car reservation, as intents carry it.
open class INRentalCarReservation: INReservation, @unchecked Sendable {
    var _rentalCar: INRentalCar!
    open var rentalCar: INRentalCar { _rentalCar }
    var _rentalDuration: INDateComponentsRange!
    open var rentalDuration: INDateComponentsRange { _rentalDuration }
    open internal(set) var pickupLocation: CLPlacemark?
    open internal(set) var dropOffLocation: CLPlacemark?

    public override init() {
        super.init()
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        url URL: URL?, rentalCar: INRentalCar, rentalDuration: INDateComponentsRange, pickupLocation: CLPlacemark?,
        dropOffLocation: CLPlacemark?
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self.url = URL
        self._rentalCar = rentalCar
        self._rentalDuration = rentalDuration
        self.pickupLocation = pickupLocation
        self.dropOffLocation = dropOffLocation
    }

    public init(
        itemReference: INSpeakableString, reservationNumber: String?, bookingTime: Date?,
        reservationStatus: INReservationStatus, reservationHolderName: String?, actions: [INReservationAction]?,
        rentalCar: INRentalCar, rentalDuration: INDateComponentsRange, pickupLocation: CLPlacemark?,
        dropOffLocation: CLPlacemark?
    ) {
        super.init()
        self.itemReference = itemReference
        self.reservationNumber = reservationNumber
        self.bookingTime = bookingTime
        self.reservationStatus = reservationStatus
        self.reservationHolderName = reservationHolderName
        self.actions = actions
        self._rentalCar = rentalCar
        self._rentalDuration = rentalDuration
        self.pickupLocation = pickupLocation
        self.dropOffLocation = dropOffLocation
    }
}

/// Asks the app to save profile in car.
@available(*, deprecated)
open class INSaveProfileInCarIntent: INIntent, @unchecked Sendable {
    var _profileNumber: Int?
    public final var profileNumber: Int? { _profileNumber }
    var _profileName: String?
    open var profileName: String? { _profileName }
    var _profileLabel: String?
    open var profileLabel: String? { _profileLabel }

    public override init() {
        super.init()
    }

    public init(profileNumber: Int? = nil, profileLabel: String? = nil) {
        super.init()
        self._profileNumber = profileNumber
        self._profileLabel = profileLabel
    }
}

/// Handles `INSaveProfileInCarIntent`.
@available(*, deprecated)
public protocol INSaveProfileInCarIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSaveProfileInCarIntent, completion: @escaping @Sendable (INSaveProfileInCarIntentResponse) -> Void
    )
    func handle(intent: INSaveProfileInCarIntent) async -> INSaveProfileInCarIntentResponse
    func confirm(
        intent: INSaveProfileInCarIntent, completion: @escaping @Sendable (INSaveProfileInCarIntentResponse) -> Void
    )
    func confirm(intent: INSaveProfileInCarIntent) async -> INSaveProfileInCarIntentResponse
    func resolveProfileNumber(
        for intent: INSaveProfileInCarIntent, with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    )
    func resolveProfileNumber(for intent: INSaveProfileInCarIntent) async -> INIntegerResolutionResult
    func resolveProfileName(
        for intent: INSaveProfileInCarIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveProfileName(for intent: INSaveProfileInCarIntent) async -> INStringResolutionResult
}

@available(*, deprecated)
extension INSaveProfileInCarIntentHandling {
    public func handle(intent: INSaveProfileInCarIntent) async -> INSaveProfileInCarIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSaveProfileInCarIntent, completion: @escaping @Sendable (INSaveProfileInCarIntentResponse) -> Void
    ) {
        completion(INSaveProfileInCarIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSaveProfileInCarIntent) async -> INSaveProfileInCarIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveProfileNumber(
        for intent: INSaveProfileInCarIntent, with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveProfileNumber(for intent: INSaveProfileInCarIntent) async -> INIntegerResolutionResult {
        await awaitCompletion { resolveProfileNumber(for: intent, with: $0) }
    }

    public func resolveProfileName(
        for intent: INSaveProfileInCarIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveProfileName(for intent: INSaveProfileInCarIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveProfileName(for: intent, with: $0) }
    }
}

/// The reply to `INSaveProfileInCarIntent`, with its result code.
@available(*, deprecated)
open class INSaveProfileInCarIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSaveProfileInCarIntentResponseCode = .unspecified
    open var code: INSaveProfileInCarIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INSaveProfileInCarIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSaveProfileInCarIntentResponse`.
@available(*, deprecated)
public enum INSaveProfileInCarIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// A seat, as intents carry it.
open class INSeat: NSObject, @unchecked Sendable {
    open internal(set) var seatSection: String?
    open internal(set) var seatRow: String?
    open internal(set) var seatNumber: String?
    open internal(set) var seatingType: String?

    override init() {
        super.init()
    }

    public init(seatSection: String?, seatRow: String?, seatNumber: String?, seatingType: String?) {
        super.init()
        self.seatSection = seatSection
        self.seatRow = seatRow
        self.seatNumber = seatNumber
        self.seatingType = seatingType
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INSeat else { return false }
        return seatSection == other.seatSection
            && seatRow == other.seatRow
            && seatNumber == other.seatNumber
            && seatingType == other.seatingType
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(seatSection)
        hasher.combine(seatRow)
        hasher.combine(seatNumber)
        hasher.combine(seatingType)
        return hasher.finalize()
    }
}

/// Asks the app to set audio source in car.
@available(*, deprecated)
open class INSetAudioSourceInCarIntent: INIntent, @unchecked Sendable {
    var _audioSource: INCarAudioSource = .sourceUnknown
    open var audioSource: INCarAudioSource { _audioSource }
    var _relativeAudioSourceReference: INRelativeReference = .unknown
    open var relativeAudioSourceReference: INRelativeReference { _relativeAudioSourceReference }

    public override init() {
        super.init()
    }

    public init(audioSource: INCarAudioSource, relativeAudioSourceReference: INRelativeReference) {
        super.init()
        self._audioSource = audioSource
        self._relativeAudioSourceReference = relativeAudioSourceReference
    }
}

/// Handles `INSetAudioSourceInCarIntent`.
@available(*, deprecated)
public protocol INSetAudioSourceInCarIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetAudioSourceInCarIntent,
        completion: @escaping @Sendable (INSetAudioSourceInCarIntentResponse) -> Void
    )
    func handle(intent: INSetAudioSourceInCarIntent) async -> INSetAudioSourceInCarIntentResponse
    func confirm(
        intent: INSetAudioSourceInCarIntent,
        completion: @escaping @Sendable (INSetAudioSourceInCarIntentResponse) -> Void
    )
    func confirm(intent: INSetAudioSourceInCarIntent) async -> INSetAudioSourceInCarIntentResponse
    func resolveAudioSource(
        for intent: INSetAudioSourceInCarIntent,
        with completion: @escaping @Sendable (INCarAudioSourceResolutionResult) -> Void
    )
    func resolveAudioSource(for intent: INSetAudioSourceInCarIntent) async -> INCarAudioSourceResolutionResult
    func resolveRelativeAudioSourceReference(
        for intent: INSetAudioSourceInCarIntent,
        with completion: @escaping @Sendable (INRelativeReferenceResolutionResult) -> Void
    )
    func resolveRelativeAudioSourceReference(
        for intent: INSetAudioSourceInCarIntent
    ) async -> INRelativeReferenceResolutionResult
}

@available(*, deprecated)
extension INSetAudioSourceInCarIntentHandling {
    public func handle(intent: INSetAudioSourceInCarIntent) async -> INSetAudioSourceInCarIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetAudioSourceInCarIntent,
        completion: @escaping @Sendable (INSetAudioSourceInCarIntentResponse) -> Void
    ) {
        completion(INSetAudioSourceInCarIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetAudioSourceInCarIntent) async -> INSetAudioSourceInCarIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveAudioSource(
        for intent: INSetAudioSourceInCarIntent,
        with completion: @escaping @Sendable (INCarAudioSourceResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAudioSource(for intent: INSetAudioSourceInCarIntent) async -> INCarAudioSourceResolutionResult {
        await awaitCompletion { resolveAudioSource(for: intent, with: $0) }
    }

    public func resolveRelativeAudioSourceReference(
        for intent: INSetAudioSourceInCarIntent,
        with completion: @escaping @Sendable (INRelativeReferenceResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveRelativeAudioSourceReference(
        for intent: INSetAudioSourceInCarIntent
    ) async -> INRelativeReferenceResolutionResult
    {
        await awaitCompletion { resolveRelativeAudioSourceReference(for: intent, with: $0) }
    }
}

/// The reply to `INSetAudioSourceInCarIntent`, with its result code.
@available(*, deprecated)
open class INSetAudioSourceInCarIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSetAudioSourceInCarIntentResponseCode = .unspecified
    open var code: INSetAudioSourceInCarIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INSetAudioSourceInCarIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetAudioSourceInCarIntentResponse`.
@available(*, deprecated)
public enum INSetAudioSourceInCarIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Asks the app to set car lock status.
open class INSetCarLockStatusIntent: INIntent, @unchecked Sendable {
    public final internal(set) var locked: Bool?
    open internal(set) var carName: INSpeakableString?

    public override init() {
        super.init()
    }

    public init(locked: Bool?, carName: INSpeakableString?) {
        super.init()
        self.locked = locked
        self.carName = carName
    }
}

/// Handles `INSetCarLockStatusIntent`.
public protocol INSetCarLockStatusIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetCarLockStatusIntent, completion: @escaping @Sendable (INSetCarLockStatusIntentResponse) -> Void
    )
    func handle(intent: INSetCarLockStatusIntent) async -> INSetCarLockStatusIntentResponse
    func confirm(
        intent: INSetCarLockStatusIntent, completion: @escaping @Sendable (INSetCarLockStatusIntentResponse) -> Void
    )
    func confirm(intent: INSetCarLockStatusIntent) async -> INSetCarLockStatusIntentResponse
    func resolveLocked(
        for intent: INSetCarLockStatusIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveLocked(for intent: INSetCarLockStatusIntent) async -> INBooleanResolutionResult
    func resolveCarName(
        for intent: INSetCarLockStatusIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveCarName(for intent: INSetCarLockStatusIntent) async -> INSpeakableStringResolutionResult
}

extension INSetCarLockStatusIntentHandling {
    public func handle(intent: INSetCarLockStatusIntent) async -> INSetCarLockStatusIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetCarLockStatusIntent, completion: @escaping @Sendable (INSetCarLockStatusIntentResponse) -> Void
    ) {
        completion(INSetCarLockStatusIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetCarLockStatusIntent) async -> INSetCarLockStatusIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveLocked(
        for intent: INSetCarLockStatusIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveLocked(for intent: INSetCarLockStatusIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveLocked(for: intent, with: $0) }
    }

    public func resolveCarName(
        for intent: INSetCarLockStatusIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCarName(for intent: INSetCarLockStatusIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveCarName(for: intent, with: $0) }
    }
}

/// The reply to `INSetCarLockStatusIntent`, with its result code.
open class INSetCarLockStatusIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INSetCarLockStatusIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INSetCarLockStatusIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetCarLockStatusIntentResponse`.
public enum INSetCarLockStatusIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Asks the app to set climate settings in car.
@available(*, deprecated)
open class INSetClimateSettingsInCarIntent: INIntent, @unchecked Sendable {
    var _enableFan: Bool?
    public final var enableFan: Bool? { _enableFan }
    var _enableAirConditioner: Bool?
    public final var enableAirConditioner: Bool? { _enableAirConditioner }
    var _enableClimateControl: Bool?
    public final var enableClimateControl: Bool? { _enableClimateControl }
    var _enableAutoMode: Bool?
    public final var enableAutoMode: Bool? { _enableAutoMode }
    var _fanSpeedIndex: Int?
    public final var fanSpeedIndex: Int? { _fanSpeedIndex }
    var _fanSpeedPercentage: Double?
    public final var fanSpeedPercentage: Double? { _fanSpeedPercentage }
    var _airCirculationMode: INCarAirCirculationMode = .unknown
    open var airCirculationMode: INCarAirCirculationMode { _airCirculationMode }
    var _relativeFanSpeedSetting: INRelativeSetting = .unknown
    open var relativeFanSpeedSetting: INRelativeSetting { _relativeFanSpeedSetting }
    var _temperature: Measurement<UnitTemperature>?
    open var temperature: Measurement<UnitTemperature>? { _temperature }
    var _relativeTemperatureSetting: INRelativeSetting = .unknown
    open var relativeTemperatureSetting: INRelativeSetting { _relativeTemperatureSetting }
    var _climateZone: INCarSeat = .unknown
    open var climateZone: INCarSeat { _climateZone }
    var _carName: INSpeakableString?
    open var carName: INSpeakableString? { _carName }

    public override init() {
        super.init()
    }

    public init(
        enableFan: Bool? = nil, enableAirConditioner: Bool? = nil, enableClimateControl: Bool? = nil,
        enableAutoMode: Bool? = nil, airCirculationMode: INCarAirCirculationMode = .unknown, fanSpeedIndex: Int? = nil,
        fanSpeedPercentage: Double? = nil, relativeFanSpeedSetting: INRelativeSetting = .unknown,
        temperature: Measurement<UnitTemperature>? = nil, relativeTemperatureSetting: INRelativeSetting = .unknown,
        climateZone: INCarSeat = .unknown, carName: INSpeakableString? = nil
    ) {
        super.init()
        self._enableFan = enableFan
        self._enableAirConditioner = enableAirConditioner
        self._enableClimateControl = enableClimateControl
        self._enableAutoMode = enableAutoMode
        self._airCirculationMode = airCirculationMode
        self._fanSpeedIndex = fanSpeedIndex
        self._fanSpeedPercentage = fanSpeedPercentage
        self._relativeFanSpeedSetting = relativeFanSpeedSetting
        self._temperature = temperature
        self._relativeTemperatureSetting = relativeTemperatureSetting
        self._climateZone = climateZone
        self._carName = carName
    }
}

/// Handles `INSetClimateSettingsInCarIntent`.
@available(*, deprecated)
public protocol INSetClimateSettingsInCarIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetClimateSettingsInCarIntent,
        completion: @escaping @Sendable (INSetClimateSettingsInCarIntentResponse) -> Void
    )
    func handle(intent: INSetClimateSettingsInCarIntent) async -> INSetClimateSettingsInCarIntentResponse
    func confirm(
        intent: INSetClimateSettingsInCarIntent,
        completion: @escaping @Sendable (INSetClimateSettingsInCarIntentResponse) -> Void
    )
    func confirm(intent: INSetClimateSettingsInCarIntent) async -> INSetClimateSettingsInCarIntentResponse
    func resolveEnableFan(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveEnableFan(for intent: INSetClimateSettingsInCarIntent) async -> INBooleanResolutionResult
    func resolveEnableAirConditioner(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveEnableAirConditioner(for intent: INSetClimateSettingsInCarIntent) async -> INBooleanResolutionResult
    func resolveEnableClimateControl(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveEnableClimateControl(for intent: INSetClimateSettingsInCarIntent) async -> INBooleanResolutionResult
    func resolveEnableAutoMode(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveEnableAutoMode(for intent: INSetClimateSettingsInCarIntent) async -> INBooleanResolutionResult
    func resolveAirCirculationMode(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INCarAirCirculationModeResolutionResult) -> Void
    )
    func resolveAirCirculationMode(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INCarAirCirculationModeResolutionResult
    func resolveFanSpeedIndex(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    )
    func resolveFanSpeedIndex(for intent: INSetClimateSettingsInCarIntent) async -> INIntegerResolutionResult
    func resolveFanSpeedPercentage(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INDoubleResolutionResult) -> Void
    )
    func resolveFanSpeedPercentage(for intent: INSetClimateSettingsInCarIntent) async -> INDoubleResolutionResult
    func resolveRelativeFanSpeedSetting(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INRelativeSettingResolutionResult) -> Void
    )
    func resolveRelativeFanSpeedSetting(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INRelativeSettingResolutionResult
    func resolveTemperature(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INTemperatureResolutionResult) -> Void
    )
    func resolveTemperature(for intent: INSetClimateSettingsInCarIntent) async -> INTemperatureResolutionResult
    func resolveRelativeTemperatureSetting(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INRelativeSettingResolutionResult) -> Void
    )
    func resolveRelativeTemperatureSetting(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INRelativeSettingResolutionResult
    func resolveClimateZone(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INCarSeatResolutionResult) -> Void
    )
    func resolveClimateZone(for intent: INSetClimateSettingsInCarIntent) async -> INCarSeatResolutionResult
    func resolveCarName(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveCarName(for intent: INSetClimateSettingsInCarIntent) async -> INSpeakableStringResolutionResult
}

@available(*, deprecated)
extension INSetClimateSettingsInCarIntentHandling {
    public func handle(intent: INSetClimateSettingsInCarIntent) async -> INSetClimateSettingsInCarIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetClimateSettingsInCarIntent,
        completion: @escaping @Sendable (INSetClimateSettingsInCarIntentResponse) -> Void
    ) {
        completion(INSetClimateSettingsInCarIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetClimateSettingsInCarIntent) async -> INSetClimateSettingsInCarIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveEnableFan(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEnableFan(for intent: INSetClimateSettingsInCarIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveEnableFan(for: intent, with: $0) }
    }

    public func resolveEnableAirConditioner(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEnableAirConditioner(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INBooleanResolutionResult
    {
        await awaitCompletion { resolveEnableAirConditioner(for: intent, with: $0) }
    }

    public func resolveEnableClimateControl(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEnableClimateControl(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INBooleanResolutionResult
    {
        await awaitCompletion { resolveEnableClimateControl(for: intent, with: $0) }
    }

    public func resolveEnableAutoMode(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEnableAutoMode(for intent: INSetClimateSettingsInCarIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveEnableAutoMode(for: intent, with: $0) }
    }

    public func resolveAirCirculationMode(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INCarAirCirculationModeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAirCirculationMode(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INCarAirCirculationModeResolutionResult
    {
        await awaitCompletion { resolveAirCirculationMode(for: intent, with: $0) }
    }

    public func resolveFanSpeedIndex(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveFanSpeedIndex(for intent: INSetClimateSettingsInCarIntent) async -> INIntegerResolutionResult {
        await awaitCompletion { resolveFanSpeedIndex(for: intent, with: $0) }
    }

    public func resolveFanSpeedPercentage(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INDoubleResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveFanSpeedPercentage(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INDoubleResolutionResult
    {
        await awaitCompletion { resolveFanSpeedPercentage(for: intent, with: $0) }
    }

    public func resolveRelativeFanSpeedSetting(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INRelativeSettingResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveRelativeFanSpeedSetting(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INRelativeSettingResolutionResult
    {
        await awaitCompletion { resolveRelativeFanSpeedSetting(for: intent, with: $0) }
    }

    public func resolveTemperature(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INTemperatureResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTemperature(for intent: INSetClimateSettingsInCarIntent) async -> INTemperatureResolutionResult {
        await awaitCompletion { resolveTemperature(for: intent, with: $0) }
    }

    public func resolveRelativeTemperatureSetting(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INRelativeSettingResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveRelativeTemperatureSetting(
        for intent: INSetClimateSettingsInCarIntent
    ) async -> INRelativeSettingResolutionResult
    {
        await awaitCompletion { resolveRelativeTemperatureSetting(for: intent, with: $0) }
    }

    public func resolveClimateZone(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INCarSeatResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveClimateZone(for intent: INSetClimateSettingsInCarIntent) async -> INCarSeatResolutionResult {
        await awaitCompletion { resolveClimateZone(for: intent, with: $0) }
    }

    public func resolveCarName(
        for intent: INSetClimateSettingsInCarIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCarName(for intent: INSetClimateSettingsInCarIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveCarName(for: intent, with: $0) }
    }
}

/// The reply to `INSetClimateSettingsInCarIntent`, with its result code.
@available(*, deprecated)
open class INSetClimateSettingsInCarIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSetClimateSettingsInCarIntentResponseCode = .unspecified
    open var code: INSetClimateSettingsInCarIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INSetClimateSettingsInCarIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetClimateSettingsInCarIntentResponse`.
@available(*, deprecated)
public enum INSetClimateSettingsInCarIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Asks the app to set defroster settings in car.
@available(*, deprecated)
open class INSetDefrosterSettingsInCarIntent: INIntent, @unchecked Sendable {
    var _enable: Bool?
    public final var enable: Bool? { _enable }
    var _defroster: INCarDefroster = .unknown
    open var defroster: INCarDefroster { _defroster }
    var _carName: INSpeakableString?
    open var carName: INSpeakableString? { _carName }

    public override init() {
        super.init()
    }

    public init(enable: Bool? = nil, defroster: INCarDefroster = .unknown, carName: INSpeakableString? = nil) {
        super.init()
        self._enable = enable
        self._defroster = defroster
        self._carName = carName
    }
}

/// Handles `INSetDefrosterSettingsInCarIntent`.
@available(*, deprecated)
public protocol INSetDefrosterSettingsInCarIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetDefrosterSettingsInCarIntent,
        completion: @escaping @Sendable (INSetDefrosterSettingsInCarIntentResponse) -> Void
    )
    func handle(intent: INSetDefrosterSettingsInCarIntent) async -> INSetDefrosterSettingsInCarIntentResponse
    func confirm(
        intent: INSetDefrosterSettingsInCarIntent,
        completion: @escaping @Sendable (INSetDefrosterSettingsInCarIntentResponse) -> Void
    )
    func confirm(intent: INSetDefrosterSettingsInCarIntent) async -> INSetDefrosterSettingsInCarIntentResponse
    func resolveEnable(
        for intent: INSetDefrosterSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveEnable(for intent: INSetDefrosterSettingsInCarIntent) async -> INBooleanResolutionResult
    func resolveDefroster(
        for intent: INSetDefrosterSettingsInCarIntent,
        with completion: @escaping @Sendable (INCarDefrosterResolutionResult) -> Void
    )
    func resolveDefroster(for intent: INSetDefrosterSettingsInCarIntent) async -> INCarDefrosterResolutionResult
    func resolveCarName(
        for intent: INSetDefrosterSettingsInCarIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveCarName(for intent: INSetDefrosterSettingsInCarIntent) async -> INSpeakableStringResolutionResult
}

@available(*, deprecated)
extension INSetDefrosterSettingsInCarIntentHandling {
    public func handle(intent: INSetDefrosterSettingsInCarIntent) async -> INSetDefrosterSettingsInCarIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetDefrosterSettingsInCarIntent,
        completion: @escaping @Sendable (INSetDefrosterSettingsInCarIntentResponse) -> Void
    ) {
        completion(INSetDefrosterSettingsInCarIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetDefrosterSettingsInCarIntent) async -> INSetDefrosterSettingsInCarIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveEnable(
        for intent: INSetDefrosterSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEnable(for intent: INSetDefrosterSettingsInCarIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveEnable(for: intent, with: $0) }
    }

    public func resolveDefroster(
        for intent: INSetDefrosterSettingsInCarIntent,
        with completion: @escaping @Sendable (INCarDefrosterResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDefroster(
        for intent: INSetDefrosterSettingsInCarIntent
    ) async -> INCarDefrosterResolutionResult
    {
        await awaitCompletion { resolveDefroster(for: intent, with: $0) }
    }

    public func resolveCarName(
        for intent: INSetDefrosterSettingsInCarIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCarName(
        for intent: INSetDefrosterSettingsInCarIntent
    ) async -> INSpeakableStringResolutionResult
    {
        await awaitCompletion { resolveCarName(for: intent, with: $0) }
    }
}

/// The reply to `INSetDefrosterSettingsInCarIntent`, with its result code.
@available(*, deprecated)
open class INSetDefrosterSettingsInCarIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSetDefrosterSettingsInCarIntentResponseCode = .unspecified
    open var code: INSetDefrosterSettingsInCarIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INSetDefrosterSettingsInCarIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetDefrosterSettingsInCarIntentResponse`.
@available(*, deprecated)
public enum INSetDefrosterSettingsInCarIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Asks the app to set profile in car.
@available(*, deprecated)
open class INSetProfileInCarIntent: INIntent, @unchecked Sendable {
    var _isDefaultProfile: Bool?
    open var isDefaultProfile: Bool? { _isDefaultProfile }
    var _defaultProfile: Int?
    open var defaultProfile: Int? { _defaultProfile }
    var _profileNumber: Int?
    public final var profileNumber: Int? { _profileNumber }
    var _profileLabel: String?
    open var profileLabel: String? { _profileLabel }
    var _profileName: String?
    open var profileName: String? { _profileName }
    var _carName: INSpeakableString?
    open var carName: INSpeakableString? { _carName }

    public override init() {
        super.init()
    }

    public init(
        profileNumber: Int? = nil, profileName: String? = nil, isDefaultProfile: Bool? = nil,
        carName: INSpeakableString? = nil
    ) {
        super.init()
        self._profileNumber = profileNumber
        self._profileName = profileName
        self._isDefaultProfile = isDefaultProfile
        self._carName = carName
    }

    public init(defaultProfile: Int?) {
        super.init()
        self._defaultProfile = defaultProfile
    }

    public init(profileLabel: String?) {
        super.init()
        self._profileLabel = profileLabel
    }

    public init(profileLabel: String?, defaultProfile: Int?) {
        super.init()
        self._profileLabel = profileLabel
        self._defaultProfile = defaultProfile
    }

    public init(profileLabel: String?, isDefaultProfile: Bool?) {
        super.init()
        self._profileLabel = profileLabel
        self._isDefaultProfile = isDefaultProfile
    }

    public init(profileName: String?, defaultProfile: Int?) {
        super.init()
        self._profileName = profileName
        self._defaultProfile = defaultProfile
    }

    public init(profileNumber: Int?, defaultProfile: Int?) {
        super.init()
        self._profileNumber = profileNumber
        self._defaultProfile = defaultProfile
    }

    public init(profileNumber: Int?, profileLabel: String?) {
        super.init()
        self._profileNumber = profileNumber
        self._profileLabel = profileLabel
    }

    public init(profileNumber: Int?, profileLabel: String?, defaultProfile: Int?) {
        super.init()
        self._profileNumber = profileNumber
        self._profileLabel = profileLabel
        self._defaultProfile = defaultProfile
    }

    public init(profileNumber: Int?, profileLabel: String?, isDefaultProfile: Bool?) {
        super.init()
        self._profileNumber = profileNumber
        self._profileLabel = profileLabel
        self._isDefaultProfile = isDefaultProfile
    }

    public init(profileNumber: Int?, profileName: String?, defaultProfile: Int?) {
        super.init()
        self._profileNumber = profileNumber
        self._profileName = profileName
        self._defaultProfile = defaultProfile
    }
}

/// Handles `INSetProfileInCarIntent`.
@available(*, deprecated)
public protocol INSetProfileInCarIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetProfileInCarIntent, completion: @escaping @Sendable (INSetProfileInCarIntentResponse) -> Void
    )
    func handle(intent: INSetProfileInCarIntent) async -> INSetProfileInCarIntentResponse
    func confirm(
        intent: INSetProfileInCarIntent, completion: @escaping @Sendable (INSetProfileInCarIntentResponse) -> Void
    )
    func confirm(intent: INSetProfileInCarIntent) async -> INSetProfileInCarIntentResponse
    func resolveProfileNumber(
        for intent: INSetProfileInCarIntent, with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    )
    func resolveProfileNumber(for intent: INSetProfileInCarIntent) async -> INIntegerResolutionResult
    func resolveProfileName(
        for intent: INSetProfileInCarIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveProfileName(for intent: INSetProfileInCarIntent) async -> INStringResolutionResult
    func resolveCarName(
        for intent: INSetProfileInCarIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveCarName(for intent: INSetProfileInCarIntent) async -> INSpeakableStringResolutionResult
    func resolveDefaultProfile(
        forSetProfileInCar intent: INSetProfileInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
}

@available(*, deprecated)
extension INSetProfileInCarIntentHandling {
    public func handle(intent: INSetProfileInCarIntent) async -> INSetProfileInCarIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetProfileInCarIntent, completion: @escaping @Sendable (INSetProfileInCarIntentResponse) -> Void
    ) {
        completion(INSetProfileInCarIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetProfileInCarIntent) async -> INSetProfileInCarIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveProfileNumber(
        for intent: INSetProfileInCarIntent, with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveProfileNumber(for intent: INSetProfileInCarIntent) async -> INIntegerResolutionResult {
        await awaitCompletion { resolveProfileNumber(for: intent, with: $0) }
    }

    public func resolveProfileName(
        for intent: INSetProfileInCarIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveProfileName(for intent: INSetProfileInCarIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveProfileName(for: intent, with: $0) }
    }

    public func resolveCarName(
        for intent: INSetProfileInCarIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCarName(for intent: INSetProfileInCarIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveCarName(for: intent, with: $0) }
    }

    public func resolveDefaultProfile(
        forSetProfileInCar intent: INSetProfileInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }
}

/// The reply to `INSetProfileInCarIntent`, with its result code.
@available(*, deprecated)
open class INSetProfileInCarIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSetProfileInCarIntentResponseCode = .unspecified
    open var code: INSetProfileInCarIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INSetProfileInCarIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetProfileInCarIntentResponse`.
@available(*, deprecated)
public enum INSetProfileInCarIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Asks the app to set radio station.
@available(*, deprecated)
open class INSetRadioStationIntent: INIntent, @unchecked Sendable {
    var _frequency: Double?
    public final var frequency: Double? { _frequency }
    var _presetNumber: Int?
    public final var presetNumber: Int? { _presetNumber }
    var _radioType: INRadioType = .unknown
    open var radioType: INRadioType { _radioType }
    var _stationName: String?
    open var stationName: String? { _stationName }
    var _channel: String?
    open var channel: String? { _channel }

    public override init() {
        super.init()
    }

    public init(
        radioType: INRadioType = .unknown, frequency: Double? = nil, stationName: String? = nil, channel: String? = nil,
        presetNumber: Int? = nil
    ) {
        super.init()
        self._radioType = radioType
        self._frequency = frequency
        self._stationName = stationName
        self._channel = channel
        self._presetNumber = presetNumber
    }
}

/// Handles `INSetRadioStationIntent`.
@available(*, deprecated)
public protocol INSetRadioStationIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetRadioStationIntent, completion: @escaping @Sendable (INSetRadioStationIntentResponse) -> Void
    )
    func handle(intent: INSetRadioStationIntent) async -> INSetRadioStationIntentResponse
    func confirm(
        intent: INSetRadioStationIntent, completion: @escaping @Sendable (INSetRadioStationIntentResponse) -> Void
    )
    func confirm(intent: INSetRadioStationIntent) async -> INSetRadioStationIntentResponse
    func resolveRadioType(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INRadioTypeResolutionResult) -> Void
    )
    func resolveRadioType(for intent: INSetRadioStationIntent) async -> INRadioTypeResolutionResult
    func resolveFrequency(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INDoubleResolutionResult) -> Void
    )
    func resolveFrequency(for intent: INSetRadioStationIntent) async -> INDoubleResolutionResult
    func resolveStationName(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveStationName(for intent: INSetRadioStationIntent) async -> INStringResolutionResult
    func resolveChannel(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveChannel(for intent: INSetRadioStationIntent) async -> INStringResolutionResult
    func resolvePresetNumber(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    )
    func resolvePresetNumber(for intent: INSetRadioStationIntent) async -> INIntegerResolutionResult
}

@available(*, deprecated)
extension INSetRadioStationIntentHandling {
    public func handle(intent: INSetRadioStationIntent) async -> INSetRadioStationIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetRadioStationIntent, completion: @escaping @Sendable (INSetRadioStationIntentResponse) -> Void
    ) {
        completion(INSetRadioStationIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetRadioStationIntent) async -> INSetRadioStationIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveRadioType(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INRadioTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveRadioType(for intent: INSetRadioStationIntent) async -> INRadioTypeResolutionResult {
        await awaitCompletion { resolveRadioType(for: intent, with: $0) }
    }

    public func resolveFrequency(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INDoubleResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveFrequency(for intent: INSetRadioStationIntent) async -> INDoubleResolutionResult {
        await awaitCompletion { resolveFrequency(for: intent, with: $0) }
    }

    public func resolveStationName(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveStationName(for intent: INSetRadioStationIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveStationName(for: intent, with: $0) }
    }

    public func resolveChannel(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveChannel(for intent: INSetRadioStationIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveChannel(for: intent, with: $0) }
    }

    public func resolvePresetNumber(
        for intent: INSetRadioStationIntent, with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePresetNumber(for intent: INSetRadioStationIntent) async -> INIntegerResolutionResult {
        await awaitCompletion { resolvePresetNumber(for: intent, with: $0) }
    }
}

/// The reply to `INSetRadioStationIntent`, with its result code.
@available(*, deprecated)
open class INSetRadioStationIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSetRadioStationIntentResponseCode = .unspecified
    open var code: INSetRadioStationIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INSetRadioStationIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetRadioStationIntentResponse`.
@available(*, deprecated)
public enum INSetRadioStationIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureNotSubscribed = 6
}

/// Asks the app to set seat settings in car.
@available(*, deprecated)
open class INSetSeatSettingsInCarIntent: INIntent, @unchecked Sendable {
    var _enableHeating: Bool?
    public final var enableHeating: Bool? { _enableHeating }
    var _enableCooling: Bool?
    public final var enableCooling: Bool? { _enableCooling }
    var _enableMassage: Bool?
    public final var enableMassage: Bool? { _enableMassage }
    var _level: Int?
    public final var level: Int? { _level }
    var _seat: INCarSeat = .unknown
    open var seat: INCarSeat { _seat }
    var _relativeLevelSetting: INRelativeSetting = .unknown
    open var relativeLevelSetting: INRelativeSetting { _relativeLevelSetting }
    var _carName: INSpeakableString?
    open var carName: INSpeakableString? { _carName }

    public override init() {
        super.init()
    }

    public init(
        enableHeating: Bool? = nil, enableCooling: Bool? = nil, enableMassage: Bool? = nil, seat: INCarSeat = .unknown,
        level: Int? = nil, relativeLevel: INRelativeSetting = .unknown, carName: INSpeakableString? = nil
    ) {
        super.init()
        self._enableHeating = enableHeating
        self._enableCooling = enableCooling
        self._enableMassage = enableMassage
        self._seat = seat
        self._level = level
        self._relativeLevelSetting = relativeLevel
        self._carName = carName
    }
}

/// Handles `INSetSeatSettingsInCarIntent`.
@available(*, deprecated)
public protocol INSetSeatSettingsInCarIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetSeatSettingsInCarIntent,
        completion: @escaping @Sendable (INSetSeatSettingsInCarIntentResponse) -> Void
    )
    func handle(intent: INSetSeatSettingsInCarIntent) async -> INSetSeatSettingsInCarIntentResponse
    func confirm(
        intent: INSetSeatSettingsInCarIntent,
        completion: @escaping @Sendable (INSetSeatSettingsInCarIntentResponse) -> Void
    )
    func confirm(intent: INSetSeatSettingsInCarIntent) async -> INSetSeatSettingsInCarIntentResponse
    func resolveEnableHeating(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveEnableHeating(for intent: INSetSeatSettingsInCarIntent) async -> INBooleanResolutionResult
    func resolveEnableCooling(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveEnableCooling(for intent: INSetSeatSettingsInCarIntent) async -> INBooleanResolutionResult
    func resolveEnableMassage(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveEnableMassage(for intent: INSetSeatSettingsInCarIntent) async -> INBooleanResolutionResult
    func resolveSeat(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INCarSeatResolutionResult) -> Void
    )
    func resolveSeat(for intent: INSetSeatSettingsInCarIntent) async -> INCarSeatResolutionResult
    func resolveLevel(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    )
    func resolveLevel(for intent: INSetSeatSettingsInCarIntent) async -> INIntegerResolutionResult
    func resolveRelativeLevelSetting(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INRelativeSettingResolutionResult) -> Void
    )
    func resolveRelativeLevelSetting(
        for intent: INSetSeatSettingsInCarIntent
    ) async -> INRelativeSettingResolutionResult
    func resolveCarName(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveCarName(for intent: INSetSeatSettingsInCarIntent) async -> INSpeakableStringResolutionResult
}

@available(*, deprecated)
extension INSetSeatSettingsInCarIntentHandling {
    public func handle(intent: INSetSeatSettingsInCarIntent) async -> INSetSeatSettingsInCarIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetSeatSettingsInCarIntent,
        completion: @escaping @Sendable (INSetSeatSettingsInCarIntentResponse) -> Void
    ) {
        completion(INSetSeatSettingsInCarIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetSeatSettingsInCarIntent) async -> INSetSeatSettingsInCarIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveEnableHeating(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEnableHeating(for intent: INSetSeatSettingsInCarIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveEnableHeating(for: intent, with: $0) }
    }

    public func resolveEnableCooling(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEnableCooling(for intent: INSetSeatSettingsInCarIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveEnableCooling(for: intent, with: $0) }
    }

    public func resolveEnableMassage(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEnableMassage(for intent: INSetSeatSettingsInCarIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveEnableMassage(for: intent, with: $0) }
    }

    public func resolveSeat(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INCarSeatResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveSeat(for intent: INSetSeatSettingsInCarIntent) async -> INCarSeatResolutionResult {
        await awaitCompletion { resolveSeat(for: intent, with: $0) }
    }

    public func resolveLevel(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INIntegerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveLevel(for intent: INSetSeatSettingsInCarIntent) async -> INIntegerResolutionResult {
        await awaitCompletion { resolveLevel(for: intent, with: $0) }
    }

    public func resolveRelativeLevelSetting(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INRelativeSettingResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveRelativeLevelSetting(
        for intent: INSetSeatSettingsInCarIntent
    ) async -> INRelativeSettingResolutionResult
    {
        await awaitCompletion { resolveRelativeLevelSetting(for: intent, with: $0) }
    }

    public func resolveCarName(
        for intent: INSetSeatSettingsInCarIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCarName(for intent: INSetSeatSettingsInCarIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveCarName(for: intent, with: $0) }
    }
}

/// The reply to `INSetSeatSettingsInCarIntent`, with its result code.
@available(*, deprecated)
open class INSetSeatSettingsInCarIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSetSeatSettingsInCarIntentResponseCode = .unspecified
    open var code: INSetSeatSettingsInCarIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INSetSeatSettingsInCarIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetSeatSettingsInCarIntentResponse`.
@available(*, deprecated)
public enum INSetSeatSettingsInCarIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}
