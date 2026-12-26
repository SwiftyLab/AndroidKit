// The values most intents share: identifiers, resolution results for plain values, objects, files,
// recurrence rules and the relevance providers of relevant shortcuts.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation
import CoreLocation

/// The names Siri gives its intents, as `INIntent` subclasses are known in an extension's Info.plist.
public let INAnswerCallIntentIdentifier: String = "INAnswerCallIntent"
public let INCancelWorkoutIntentIdentifier: String = "INCancelWorkoutIntent"
public let INEndWorkoutIntentIdentifier: String = "INEndWorkoutIntent"
public let INGetRideStatusIntentIdentifier: String = "INGetRideStatusIntent"
public let INHangUpCallIntentIdentifier: String = "INHangUpCallIntent"
public let INListRideOptionsIntentIdentifier: String = "INListRideOptionsIntent"
public let INPauseWorkoutIntentIdentifier: String = "INPauseWorkoutIntent"
public let INRequestPaymentIntentIdentifier: String = "INRequestPaymentIntent"
public let INRequestRideIntentIdentifier: String = "INRequestRideIntent"
public let INResumeWorkoutIntentIdentifier: String = "INResumeWorkoutIntent"
public let INSaveProfileInCarIntentIdentifier: String = "INSaveProfileInCarIntent"
public let INSearchCallHistoryIntentIdentifier: String = "INSearchCallHistoryIntent"
public let INSearchForMessagesIntentIdentifier: String = "INSearchForMessagesIntent"
public let INSearchForPhotosIntentIdentifier: String = "INSearchForPhotosIntent"
public let INSendMessageIntentIdentifier: String = "INSendMessageIntent"
public let INSendPaymentIntentIdentifier: String = "INSendPaymentIntent"
public let INSetAudioSourceInCarIntentIdentifier: String = "INSetAudioSourceInCarIntent"
public let INSetClimateSettingsInCarIntentIdentifier: String = "INSetClimateSettingsInCarIntent"
public let INSetDefrosterSettingsInCarIntentIdentifier: String = "INSetDefrosterSettingsInCarIntent"
public let INSetMessageAttributeIntentIdentifier: String = "INSetMessageAttributeIntent"
public let INSetProfileInCarIntentIdentifier: String = "INSetProfileInCarIntent"
public let INSetRadioStationIntentIdentifier: String = "INSetRadioStationIntent"
public let INSetSeatSettingsInCarIntentIdentifier: String = "INSetSeatSettingsInCarIntent"
@available(*, deprecated)
public let INStartAudioCallIntentIdentifier: String = "INStartAudioCallIntent"
public let INStartCallIntentIdentifier: String = "INStartCallIntent"
public let INStartPhotoPlaybackIntentIdentifier: String = "INStartPhotoPlaybackIntent"
@available(*, deprecated)
public let INStartVideoCallIntentIdentifier: String = "INStartVideoCallIntent"
public let INStartWorkoutIntentIdentifier: String = "INStartWorkoutIntent"

/// What a handler decided about a boolean parameter.
open class INBooleanResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    public static func confirmationRequired(with valueToConfirm: Bool?) -> Self {
        make(.confirmationRequired, valueToConfirm.map { [$0] } ?? [])
    }

    open class func success(with resolvedValue: Bool) -> Self {
        make(.success, [resolvedValue])
    }
}

/// The possible conditional operator values.
public enum INConditionalOperator: Int, @unchecked Sendable {
    case all = 0
    case `any` = 1
    case none = 2
}

/// A daily routine relevance provider, as intents carry it.
open class INDailyRoutineRelevanceProvider: INRelevanceProvider, @unchecked Sendable {
    /// The possible situation values.
    public enum Situation: Int, @unchecked Sendable {
        case morning = 0
        case evening = 1
        case home = 2
        case work = 3
        case school = 4
        case gym = 5
        case commute = 6
        case headphonesConnected = 7
        case activeWorkout = 8
        case physicalActivityIncomplete = 9
    }

    var _situation: INDailyRoutineRelevanceProvider.Situation!
    open var situation: INDailyRoutineRelevanceProvider.Situation { _situation }

    public override init() {
        super.init()
    }

    public init(situation: INDailyRoutineRelevanceProvider.Situation) {
        super.init()
        self._situation = situation
    }
}

/// What a handler decided about a date components range parameter.
open class INDateComponentsRangeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedDateComponentsRange: INDateComponentsRange) -> Self {
        make(.success, [resolvedDateComponentsRange])
    }

    open class func disambiguation(with dateComponentsRangesToDisambiguate: [INDateComponentsRange]) -> Self {
        make(.disambiguation, dateComponentsRangesToDisambiguate)
    }

    open class func confirmationRequired(with dateComponentsRangeToConfirm: INDateComponentsRange?) -> Self {
        make(.confirmationRequired, dateComponentsRangeToConfirm.map { [$0] } ?? [])
    }
}

/// A date relevance provider, as intents carry it.
open class INDateRelevanceProvider: INRelevanceProvider, @unchecked Sendable {
    open internal(set) var startDate: Date = Date()
    open internal(set) var endDate: Date?

    public override init() {
        super.init()
    }

    public init(start startDate: Date, end endDate: Date?) {
        super.init()
        self.startDate = startDate
        self.endDate = endDate
    }
}

/// A set of day of week options.
public struct INDayOfWeekOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var monday: INDayOfWeekOptions { INDayOfWeekOptions(rawValue: 1) }
    public static var tuesday: INDayOfWeekOptions { INDayOfWeekOptions(rawValue: 2) }
    public static var wednesday: INDayOfWeekOptions { INDayOfWeekOptions(rawValue: 4) }
    public static var thursday: INDayOfWeekOptions { INDayOfWeekOptions(rawValue: 8) }
    public static var friday: INDayOfWeekOptions { INDayOfWeekOptions(rawValue: 16) }
    public static var saturday: INDayOfWeekOptions { INDayOfWeekOptions(rawValue: 32) }
    public static var sunday: INDayOfWeekOptions { INDayOfWeekOptions(rawValue: 64) }
}

/// A default card template, as intents carry it.
open class INDefaultCardTemplate: NSObject, @unchecked Sendable {
    open var title: String = ""
    open var subtitle: String?
    open var image: INImage?

    override init() {
        super.init()
    }

    public init(title: String) {
        super.init()
        self.title = title
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INDefaultCardTemplate else { return false }
        return title == other.title
            && subtitle == other.subtitle
            && image == other.image
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(title)
        hasher.combine(subtitle)
        return hasher.finalize()
    }
}

/// What a handler decided about a double parameter.
open class INDoubleResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    public static func confirmationRequired(with valueToConfirm: Double?) -> Self {
        make(.confirmationRequired, valueToConfirm.map { [$0] } ?? [])
    }

    open class func success(with resolvedValue: Double) -> Self {
        make(.success, [resolvedValue])
    }
}

/// What a handler decided about an energy parameter.
open class INEnergyResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedEnergy: Measurement<UnitEnergy>) -> Self {
        make(.success, [resolvedEnergy])
    }

    open class func disambiguation(with energyToDisambiguate: [Measurement<UnitEnergy>]) -> Self {
        make(.disambiguation, energyToDisambiguate)
    }

    open class func confirmationRequired(with energyToConfirm: Measurement<UnitEnergy>?) -> Self {
        make(.confirmationRequired, energyToConfirm.map { [$0] } ?? [])
    }
}

/// What a handler decided about an enum parameter.
open class INEnumResolutionResult: INIntentResolutionResult, @unchecked Sendable {
}

/// What a handler decided about a file parameter.
open class INFileResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedFile: INFile) -> Self {
        make(.success, [resolvedFile])
    }

    open class func disambiguation(with filesToDisambiguate: [INFile]) -> Self {
        make(.disambiguation, filesToDisambiguate)
    }

    open class func confirmationRequired(with fileToConfirm: INFile?) -> Self {
        make(.confirmationRequired, fileToConfirm.map { [$0] } ?? [])
    }
}

/// An intent donation metadata, as intents carry it.
open class INIntentDonationMetadata: NSObject, @unchecked Sendable {
    override init() {
        super.init()
    }
}

/// What a handler decided about a length parameter.
open class INLengthResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedLength: Measurement<UnitLength>) -> Self {
        make(.success, [resolvedLength])
    }

    open class func disambiguation(with lengthsToDisambiguate: [Measurement<UnitLength>]) -> Self {
        make(.disambiguation, lengthsToDisambiguate)
    }

    open class func confirmationRequired(with lengthToConfirm: Measurement<UnitLength>?) -> Self {
        make(.confirmationRequired, lengthToConfirm.map { [$0] } ?? [])
    }
}

/// A location relevance provider, as intents carry it.
open class INLocationRelevanceProvider: INRelevanceProvider, @unchecked Sendable {
    var _region: CLRegion!
    open var region: CLRegion { _region }

    public override init() {
        super.init()
    }

    public init(region: CLRegion) {
        super.init()
        self._region = region
    }
}

/// What a handler decided about a mass parameter.
open class INMassResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedMass: Measurement<UnitMass>) -> Self {
        make(.success, [resolvedMass])
    }

    open class func disambiguation(with massToDisambiguate: [Measurement<UnitMass>]) -> Self {
        make(.disambiguation, massToDisambiguate)
    }

    open class func confirmationRequired(with massToConfirm: Measurement<UnitMass>?) -> Self {
        make(.confirmationRequired, massToConfirm.map { [$0] } ?? [])
    }
}

/// An object, as intents carry it.
open class INObject: NSObject, @unchecked Sendable {
    open internal(set) var identifier: String?
    open internal(set) var displayString: String = ""
    open internal(set) var pronunciationHint: String?
    open var subtitleString: String?
    open var displayImage: INImage?
    open var alternativeSpeakableMatches: [INSpeakableString]?

    override init() {
        super.init()
    }

    public init(identifier: String?, display displayString: String, pronunciationHint: String?) {
        super.init()
        self.identifier = identifier
        self.displayString = displayString
        self.pronunciationHint = pronunciationHint
    }

    public init(identifier: String?, display displayString: String) {
        super.init()
        self.identifier = identifier
        self.displayString = displayString
    }

    public init(
        identifier: String?, display displayString: String, subtitle subtitleString: String?,
        image displayImage: INImage?
    ) {
        super.init()
        self.identifier = identifier
        self.displayString = displayString
        self.subtitleString = subtitleString
        self.displayImage = displayImage
    }

    public init(
        identifier: String?, display displayString: String, pronunciationHint: String?,
        subtitle subtitleString: String?, image displayImage: INImage?
    ) {
        super.init()
        self.identifier = identifier
        self.displayString = displayString
        self.pronunciationHint = pronunciationHint
        self.subtitleString = subtitleString
        self.displayImage = displayImage
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INObject else { return false }
        return identifier == other.identifier
            && displayString == other.displayString
            && pronunciationHint == other.pronunciationHint
            && subtitleString == other.subtitleString
            && displayImage == other.displayImage
            && alternativeSpeakableMatches == other.alternativeSpeakableMatches
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(identifier)
        hasher.combine(displayString)
        hasher.combine(pronunciationHint)
        hasher.combine(subtitleString)
        return hasher.finalize()
    }
}

/// What a handler decided about an object parameter.
open class INObjectResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedObject: INObject) -> Self {
        make(.success, [resolvedObject])
    }

    open class func disambiguation(with objectsToDisambiguate: [INObject]) -> Self {
        make(.disambiguation, objectsToDisambiguate)
    }

    open class func confirmationRequired(with objectToConfirm: INObject?) -> Self {
        make(.confirmationRequired, objectToConfirm.map { [$0] } ?? [])
    }
}

/// A person relationship, as intents carry it.
public struct INPersonRelationship: RawRepresentable, Hashable, @unchecked Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public static let father = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Father")
    public static let mother = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Mother")
    public static let parent = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Parent")
    public static let brother = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Brother")
    public static let sister = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Sister")
    public static let child = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Child")
    public static let friend = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Friend")
    public static let spouse = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Spouse")
    public static let partner = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Partner")
    public static let assistant = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Assistant")
    public static let manager = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Manager")
    public static let son = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Son")
    public static let daughter = INPersonRelationship(rawValue: "com.apple.intents.PersonRelationship.Daughter")
}

/// What a handler decided about a person parameter.
open class INPersonResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedPerson: INPerson) -> Self {
        make(.success, [resolvedPerson])
    }

    open class func disambiguation(with peopleToDisambiguate: [INPerson]) -> Self {
        make(.disambiguation, peopleToDisambiguate)
    }

    open class func confirmationRequired(with personToConfirm: INPerson?) -> Self {
        make(.confirmationRequired, personToConfirm.map { [$0] } ?? [])
    }
}

/// What a handler decided about a placemark parameter.
open class INPlacemarkResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedPlacemark: CLPlacemark) -> Self {
        make(.success, [resolvedPlacemark])
    }

    open class func disambiguation(with placemarksToDisambiguate: [CLPlacemark]) -> Self {
        make(.disambiguation, placemarksToDisambiguate)
    }

    open class func confirmationRequired(with placemarkToConfirm: CLPlacemark?) -> Self {
        make(.confirmationRequired, placemarkToConfirm.map { [$0] } ?? [])
    }
}

/// A relevance provider, as intents carry it.
open class INRelevanceProvider: NSObject, @unchecked Sendable {
    override init() {
        super.init()
    }
}

/// The possible relevant shortcut role values.
public enum INRelevantShortcutRole: Int, @unchecked Sendable {
    case action = 0
    case information = 1
}

/// A set of shortcut availability options.
public struct INShortcutAvailabilityOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var sleepMindfulness: INShortcutAvailabilityOptions { INShortcutAvailabilityOptions(rawValue: 1) }
    public static var sleepJournaling: INShortcutAvailabilityOptions { INShortcutAvailabilityOptions(rawValue: 2) }
    public static var sleepMusic: INShortcutAvailabilityOptions { INShortcutAvailabilityOptions(rawValue: 4) }
    public static var sleepPodcasts: INShortcutAvailabilityOptions { INShortcutAvailabilityOptions(rawValue: 8) }
    public static var sleepReading: INShortcutAvailabilityOptions { INShortcutAvailabilityOptions(rawValue: 16) }
    public static var sleepWrapUpYourDay: INShortcutAvailabilityOptions { INShortcutAvailabilityOptions(rawValue: 32) }
    public static var sleepYogaAndStretching: INShortcutAvailabilityOptions { INShortcutAvailabilityOptions(
        rawValue: 64
    ) }
}

/// The possible siri authorization status values.
public enum INSiriAuthorizationStatus: Int, @unchecked Sendable {
    case notDetermined = 0
    case restricted = 1
    case denied = 2
    case authorized = 3
}

/// What a handler decided about a speakable string parameter.
open class INSpeakableStringResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedString: INSpeakableString) -> Self {
        make(.success, [resolvedString])
    }

    open class func disambiguation(with stringsToDisambiguate: [INSpeakableString]) -> Self {
        make(.disambiguation, stringsToDisambiguate)
    }

    open class func confirmationRequired(with stringToConfirm: INSpeakableString?) -> Self {
        make(.confirmationRequired, stringToConfirm.map { [$0] } ?? [])
    }
}

/// What a handler decided about a speed parameter.
open class INSpeedResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedSpeed: Measurement<UnitSpeed>) -> Self {
        make(.success, [resolvedSpeed])
    }

    open class func disambiguation(with speedToDisambiguate: [Measurement<UnitSpeed>]) -> Self {
        make(.disambiguation, speedToDisambiguate)
    }

    open class func confirmationRequired(with speedToConfirm: Measurement<UnitSpeed>?) -> Self {
        make(.confirmationRequired, speedToConfirm.map { [$0] } ?? [])
    }
}

/// What a handler decided about a temperature parameter.
open class INTemperatureResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedTemperature: Measurement<UnitTemperature>) -> Self {
        make(.success, [resolvedTemperature])
    }

    open class func disambiguation(with temperaturesToDisambiguate: [Measurement<UnitTemperature>]) -> Self {
        make(.disambiguation, temperaturesToDisambiguate)
    }

    open class func confirmationRequired(with temperatureToConfirm: Measurement<UnitTemperature>?) -> Self {
        make(.confirmationRequired, temperatureToConfirm.map { [$0] } ?? [])
    }
}

/// What a handler decided about a time interval parameter.
open class INTimeIntervalResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedTimeInterval: TimeInterval) -> Self {
        make(.success, [resolvedTimeInterval])
    }

    open class func confirmationRequired(with timeIntervalToConfirm: TimeInterval) -> Self {
        make(.confirmationRequired, [timeIntervalToConfirm])
    }
}

/// What a handler decided about an URL parameter.
open class INURLResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedURL: URL) -> Self {
        make(.success, [resolvedURL])
    }

    open class func disambiguation(with urlsToDisambiguate: [URL]) -> Self {
        make(.disambiguation, urlsToDisambiguate)
    }

    open class func confirmationRequired(with urlToConfirm: URL?) -> Self {
        make(.confirmationRequired, urlToConfirm.map { [$0] } ?? [])
    }
}

/// The possible vocabulary string type values.
public enum INVocabularyStringType: Int, @unchecked Sendable {
    case contactName = 1
    case contactGroupName = 2
    case photoTag = 100
    case photoAlbumName = 101
    case workoutActivityName = 200
    case carProfileName = 300
    case carName = 301
    case paymentsOrganizationName = 400
    case paymentsAccountNickname = 401
    case notebookItemTitle = 500
    case notebookItemGroupName = 501
    case mediaPlaylistTitle = 700
    case mediaMusicArtistName = 701
    case mediaAudiobookTitle = 702
    case mediaAudiobookAuthorName = 703
    case mediaShowTitle = 704
}

/// What a handler decided about a volume parameter.
open class INVolumeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedVolume: Measurement<UnitVolume>) -> Self {
        make(.success, [resolvedVolume])
    }

    open class func disambiguation(with volumeToDisambiguate: [Measurement<UnitVolume>]) -> Self {
        make(.disambiguation, volumeToDisambiguate)
    }

    open class func confirmationRequired(with volumeToConfirm: Measurement<UnitVolume>?) -> Self {
        make(.confirmationRequired, volumeToConfirm.map { [$0] } ?? [])
    }
}
