// SiriKit's calls domain: starting, answering and ending calls, call history and its records.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation
import UserNotifications

/// Asks the app to answer call.
open class INAnswerCallIntent: INIntent, @unchecked Sendable {
    open internal(set) var audioRoute: INCallAudioRoute = .unknown
    open internal(set) var callIdentifier: String?

    public override init() {
        super.init()
    }

    public init(audioRoute: INCallAudioRoute, callIdentifier: String?) {
        super.init()
        self.audioRoute = audioRoute
        self.callIdentifier = callIdentifier
    }
}

/// Handles `INAnswerCallIntent`.
public protocol INAnswerCallIntentHandling: NSObjectProtocol {
    func handle(intent: INAnswerCallIntent, completion: @escaping @Sendable (INAnswerCallIntentResponse) -> Void)
    func handle(intent: INAnswerCallIntent) async -> INAnswerCallIntentResponse
    func confirm(intent: INAnswerCallIntent, completion: @escaping @Sendable (INAnswerCallIntentResponse) -> Void)
    func confirm(intent: INAnswerCallIntent) async -> INAnswerCallIntentResponse
}

extension INAnswerCallIntentHandling {
    public func handle(intent: INAnswerCallIntent) async -> INAnswerCallIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INAnswerCallIntent, completion: @escaping @Sendable (INAnswerCallIntentResponse) -> Void
    ) {
        completion(INAnswerCallIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INAnswerCallIntent) async -> INAnswerCallIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }
}

/// The reply to `INAnswerCallIntent`, with its result code.
open class INAnswerCallIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INAnswerCallIntentResponseCode = .unspecified
    open var callRecords: [INCallRecord]?

    override init() {
        super.init()
    }

    public init(code: INAnswerCallIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INAnswerCallIntentResponse`.
public enum INAnswerCallIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case inProgress = 3
    case success = 4
    case failure = 5
    case failureRequiringAppLaunch = 6
}

/// The possible call audio route values.
public enum INCallAudioRoute: Int, @unchecked Sendable {
    case unknown = 0
    case speakerphoneAudioRoute = 1
    case bluetoothAudioRoute = 2
}

/// The possible call capability values.
public enum INCallCapability: Int, @unchecked Sendable {
    case unknown = 0
    case audioCall = 1
    case videoCall = 2
}

/// A set of call capability options.
public struct INCallCapabilityOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var audioCall: INCallCapabilityOptions { INCallCapabilityOptions(rawValue: 1) }
    public static var videoCall: INCallCapabilityOptions { INCallCapabilityOptions(rawValue: 2) }
}

/// What a handler decided about a call capability parameter.
open class INCallCapabilityResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCallCapability: INCallCapability) -> Self {
        make(.success, [resolvedCallCapability])
    }

    open class func confirmationRequired(with callCapabilityToConfirm: INCallCapability) -> Self {
        make(.confirmationRequired, [callCapabilityToConfirm])
    }
}

/// The possible call destination type values.
public enum INCallDestinationType: Int, @unchecked Sendable {
    case unknown = 0
    case normal = 1
    case emergency = 2
    case voicemail = 3
    case redial = 4
    case callBack = 5
    @available(*, deprecated)
    public static var normalDestination: INCallDestinationType { .normal }
    @available(*, deprecated)
    public static var emergencyDestination: INCallDestinationType { .emergency }
    @available(*, deprecated)
    public static var voicemailDestination: INCallDestinationType { .voicemail }
    @available(*, deprecated)
    public static var redialDestination: INCallDestinationType { .redial }
}

/// What a handler decided about a call destination type parameter.
open class INCallDestinationTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCallDestinationType: INCallDestinationType) -> Self {
        make(.success, [resolvedCallDestinationType])
    }

    open class func confirmationRequired(with callDestinationTypeToConfirm: INCallDestinationType) -> Self {
        make(.confirmationRequired, [callDestinationTypeToConfirm])
    }
}

/// A call group, as intents carry it.
open class INCallGroup: NSObject, @unchecked Sendable {
    open internal(set) var groupName: String?
    open internal(set) var groupId: String?

    override init() {
        super.init()
    }

    public init(groupName: String?, groupId: String?) {
        super.init()
        self.groupName = groupName
        self.groupId = groupId
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INCallGroup else { return false }
        return groupName == other.groupName
            && groupId == other.groupId
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(groupName)
        hasher.combine(groupId)
        return hasher.finalize()
    }
}

/// A call record, as intents carry it.
open class INCallRecord: NSObject, @unchecked Sendable {
    public final internal(set) var callDuration: Double?
    public final internal(set) var unseen: Bool?
    public final internal(set) var numberOfCalls: Int?
    var _caller: INPerson?
    @available(*, deprecated)
    open var caller: INPerson? { _caller }
    open internal(set) var identifier: String = ""
    open internal(set) var dateCreated: Date?
    open internal(set) var callRecordType: INCallRecordType = .unknown
    open internal(set) var callCapability: INCallCapability = .unknown
    open internal(set) var participants: [INPerson]?

    override init() {
        super.init()
    }

    public init(
        identifier: String, dateCreated: Date? = nil, caller: INPerson? = nil,
        callRecordType: INCallRecordType = .unknown, callCapability: INCallCapability = .unknown,
        callDuration: Double? = nil, unseen: Bool? = nil, numberOfCalls: Int? = nil
    ) {
        super.init()
        self.identifier = identifier
        self.dateCreated = dateCreated
        self._caller = caller
        self.callRecordType = callRecordType
        self.callCapability = callCapability
        self.callDuration = callDuration
        self.unseen = unseen
        self.numberOfCalls = numberOfCalls
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INCallRecord else { return false }
        return callDuration == other.callDuration
            && unseen == other.unseen
            && numberOfCalls == other.numberOfCalls
            && _caller == other._caller
            && identifier == other.identifier
            && dateCreated == other.dateCreated
            && callRecordType == other.callRecordType
            && callCapability == other.callCapability
            && participants == other.participants
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(callDuration)
        hasher.combine(unseen)
        hasher.combine(numberOfCalls)
        hasher.combine(identifier)
        return hasher.finalize()
    }
}

/// A call record filter, as intents carry it.
open class INCallRecordFilter: NSObject, @unchecked Sendable {
    open internal(set) var participants: [INPerson]?
    open internal(set) var callTypes: INCallRecordTypeOptions = []
    open internal(set) var callCapability: INCallCapability = .unknown

    override init() {
        super.init()
    }

    public init(participants: [INPerson]?, callTypes: INCallRecordTypeOptions = [], callCapability: INCallCapability) {
        super.init()
        self.participants = participants
        self.callTypes = callTypes
        self.callCapability = callCapability
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INCallRecordFilter else { return false }
        return participants == other.participants
            && callTypes == other.callTypes
            && callCapability == other.callCapability
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(callTypes)
        hasher.combine(callCapability)
        return hasher.finalize()
    }
}

/// What a handler decided about a call record parameter.
open class INCallRecordResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCallRecord: INCallRecord) -> Self {
        make(.success, [resolvedCallRecord])
    }

    open class func disambiguation(with callRecordsToDisambiguate: [INCallRecord]) -> Self {
        make(.disambiguation, callRecordsToDisambiguate)
    }

    open class func confirmationRequired(with callRecordToConfirm: INCallRecord?) -> Self {
        make(.confirmationRequired, callRecordToConfirm.map { [$0] } ?? [])
    }
}

/// The possible call record type values.
public enum INCallRecordType: Int, @unchecked Sendable {
    case unknown = 0
    case outgoing = 1
    case missed = 2
    case received = 3
    case latest = 4
    case voicemail = 5
    case ringing = 6
    case inProgress = 7
    case onHold = 8
}

/// A set of call record type options.
public struct INCallRecordTypeOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var outgoing: INCallRecordTypeOptions { INCallRecordTypeOptions(rawValue: 1) }
    public static var missed: INCallRecordTypeOptions { INCallRecordTypeOptions(rawValue: 2) }
    public static var received: INCallRecordTypeOptions { INCallRecordTypeOptions(rawValue: 4) }
    public static var latest: INCallRecordTypeOptions { INCallRecordTypeOptions(rawValue: 8) }
    public static var voicemail: INCallRecordTypeOptions { INCallRecordTypeOptions(rawValue: 16) }
    public static var ringing: INCallRecordTypeOptions { INCallRecordTypeOptions(rawValue: 32) }
    public static var inProgress: INCallRecordTypeOptions { INCallRecordTypeOptions(rawValue: 64) }
    public static var onHold: INCallRecordTypeOptions { INCallRecordTypeOptions(rawValue: 128) }
}

/// What a handler decided about a call record type options parameter.
open class INCallRecordTypeOptionsResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCallRecordTypeOptions: INCallRecordTypeOptions = []) -> Self {
        make(.success, [resolvedCallRecordTypeOptions])
    }

    open class func confirmationRequired(with callRecordTypeOptionsToConfirm: INCallRecordTypeOptions = []) -> Self {
        make(.confirmationRequired, [callRecordTypeOptionsToConfirm])
    }
}

/// What a handler decided about a call record type parameter.
open class INCallRecordTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedCallRecordType: INCallRecordType) -> Self {
        make(.success, [resolvedCallRecordType])
    }

    open class func confirmationRequired(with callRecordTypeToConfirm: INCallRecordType) -> Self {
        make(.confirmationRequired, [callRecordTypeToConfirm])
    }
}

/// A calls domain handling, as intents carry it.
@available(*, deprecated)
public protocol INCallsDomainHandling:
    INSearchCallHistoryIntentHandling, INStartAudioCallIntentHandling, INStartVideoCallIntentHandling
{
}

/// Asks the app to hang up call.
open class INHangUpCallIntent: INIntent, @unchecked Sendable {
    open internal(set) var callIdentifier: String?

    public override init() {
        super.init()
    }

    public init(callIdentifier: String?) {
        super.init()
        self.callIdentifier = callIdentifier
    }
}

/// Handles `INHangUpCallIntent`.
public protocol INHangUpCallIntentHandling: NSObjectProtocol {
    func handle(intent: INHangUpCallIntent, completion: @escaping @Sendable (INHangUpCallIntentResponse) -> Void)
    func handle(intent: INHangUpCallIntent) async -> INHangUpCallIntentResponse
    func confirm(intent: INHangUpCallIntent, completion: @escaping @Sendable (INHangUpCallIntentResponse) -> Void)
    func confirm(intent: INHangUpCallIntent) async -> INHangUpCallIntentResponse
}

extension INHangUpCallIntentHandling {
    public func handle(intent: INHangUpCallIntent) async -> INHangUpCallIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INHangUpCallIntent, completion: @escaping @Sendable (INHangUpCallIntentResponse) -> Void
    ) {
        completion(INHangUpCallIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INHangUpCallIntent) async -> INHangUpCallIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }
}

/// The reply to `INHangUpCallIntent`, with its result code.
open class INHangUpCallIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INHangUpCallIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INHangUpCallIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INHangUpCallIntentResponse`.
public enum INHangUpCallIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureNoCallToHangUp = 6
}

/// Asks the app to search call history.
@available(*, deprecated)
open class INSearchCallHistoryIntent: INIntent, @unchecked Sendable {
    var _unseen: Bool?
    public final var unseen: Bool? { _unseen }
    var _dateCreated: INDateComponentsRange?
    open var dateCreated: INDateComponentsRange? { _dateCreated }
    var _recipient: INPerson?
    open var recipient: INPerson? { _recipient }
    var _callCapabilities: INCallCapabilityOptions = []
    open var callCapabilities: INCallCapabilityOptions { _callCapabilities }
    var _callTypes: INCallRecordTypeOptions = []
    open var callTypes: INCallRecordTypeOptions { _callTypes }
    var _callType: INCallRecordType = .unknown
    open var callType: INCallRecordType { _callType }

    public override init() {
        super.init()
    }

    public init(
        dateCreated: INDateComponentsRange? = nil, recipient: INPerson? = nil,
        callCapabilities: INCallCapabilityOptions, callTypes: INCallRecordTypeOptions, unseen: Bool? = nil
    ) {
        super.init()
        self._dateCreated = dateCreated
        self._recipient = recipient
        self._callCapabilities = callCapabilities
        self._callTypes = callTypes
        self._unseen = unseen
    }

    public init(
        call callType: INCallRecordType, dateCreated: INDateComponentsRange?, recipient: INPerson?,
        callCapabilities: INCallCapabilityOptions = []
    ) {
        super.init()
        self._callType = callType
        self._dateCreated = dateCreated
        self._recipient = recipient
        self._callCapabilities = callCapabilities
    }
}

/// Handles `INSearchCallHistoryIntent`.
@available(*, deprecated)
public protocol INSearchCallHistoryIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSearchCallHistoryIntent, completion: @escaping @Sendable (INSearchCallHistoryIntentResponse) -> Void
    )
    func handle(intent: INSearchCallHistoryIntent) async -> INSearchCallHistoryIntentResponse
    func confirm(
        intent: INSearchCallHistoryIntent, completion: @escaping @Sendable (INSearchCallHistoryIntentResponse) -> Void
    )
    func confirm(intent: INSearchCallHistoryIntent) async -> INSearchCallHistoryIntentResponse
    func resolveCallType(
        for intent: INSearchCallHistoryIntent,
        with completion: @escaping @Sendable (INCallRecordTypeResolutionResult) -> Void
    )
    func resolveCallType(for intent: INSearchCallHistoryIntent) async -> INCallRecordTypeResolutionResult
    func resolveDateCreated(
        for intent: INSearchCallHistoryIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveDateCreated(for intent: INSearchCallHistoryIntent) async -> INDateComponentsRangeResolutionResult
    func resolveRecipient(
        for intent: INSearchCallHistoryIntent, with completion: @escaping @Sendable (INPersonResolutionResult) -> Void
    )
    func resolveRecipient(for intent: INSearchCallHistoryIntent) async -> INPersonResolutionResult
    func resolveCallTypes(
        for intent: INSearchCallHistoryIntent,
        with completion: @escaping @Sendable (INCallRecordTypeOptionsResolutionResult) -> Void
    )
    func resolveCallTypes(for intent: INSearchCallHistoryIntent) async -> INCallRecordTypeOptionsResolutionResult
    func resolveUnseen(
        for intent: INSearchCallHistoryIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveUnseen(for intent: INSearchCallHistoryIntent) async -> INBooleanResolutionResult
}

@available(*, deprecated)
extension INSearchCallHistoryIntentHandling {
    public func handle(intent: INSearchCallHistoryIntent) async -> INSearchCallHistoryIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSearchCallHistoryIntent, completion: @escaping @Sendable (INSearchCallHistoryIntentResponse) -> Void
    ) {
        completion(INSearchCallHistoryIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSearchCallHistoryIntent) async -> INSearchCallHistoryIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveCallType(
        for intent: INSearchCallHistoryIntent,
        with completion: @escaping @Sendable (INCallRecordTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCallType(for intent: INSearchCallHistoryIntent) async -> INCallRecordTypeResolutionResult {
        await awaitCompletion { resolveCallType(for: intent, with: $0) }
    }

    public func resolveDateCreated(
        for intent: INSearchCallHistoryIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDateCreated(
        for intent: INSearchCallHistoryIntent
    ) async -> INDateComponentsRangeResolutionResult
    {
        await awaitCompletion { resolveDateCreated(for: intent, with: $0) }
    }

    public func resolveRecipient(
        for intent: INSearchCallHistoryIntent, with completion: @escaping @Sendable (INPersonResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveRecipient(for intent: INSearchCallHistoryIntent) async -> INPersonResolutionResult {
        await awaitCompletion { resolveRecipient(for: intent, with: $0) }
    }

    public func resolveCallTypes(
        for intent: INSearchCallHistoryIntent,
        with completion: @escaping @Sendable (INCallRecordTypeOptionsResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCallTypes(
        for intent: INSearchCallHistoryIntent
    ) async -> INCallRecordTypeOptionsResolutionResult
    {
        await awaitCompletion { resolveCallTypes(for: intent, with: $0) }
    }

    public func resolveUnseen(
        for intent: INSearchCallHistoryIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveUnseen(for intent: INSearchCallHistoryIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveUnseen(for: intent, with: $0) }
    }
}

/// The reply to `INSearchCallHistoryIntent`, with its result code.
@available(*, deprecated)
open class INSearchCallHistoryIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSearchCallHistoryIntentResponseCode = .unspecified
    open var code: INSearchCallHistoryIntentResponseCode { _code }
    var _callRecords: [INCallRecord]?
    open var callRecords: [INCallRecord]? {
        get { _callRecords }
        set { _callRecords = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INSearchCallHistoryIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSearchCallHistoryIntentResponse`.
@available(*, deprecated)
public enum INSearchCallHistoryIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureAppConfigurationRequired = 5
    case inProgress = 6
    case success = 7
}

/// Asks the app to start audio call.
@available(*, deprecated)
open class INStartAudioCallIntent: INIntent, @unchecked Sendable {
    var _destinationType: INCallDestinationType = .unknown
    open var destinationType: INCallDestinationType { _destinationType }
    var _contacts: [INPerson]?
    open var contacts: [INPerson]? { _contacts }

    public override init() {
        super.init()
    }

    public init(destinationType: INCallDestinationType, contacts: [INPerson]?) {
        super.init()
        self._destinationType = destinationType
        self._contacts = contacts
    }

    public init(contacts: [INPerson]?) {
        super.init()
        self._contacts = contacts
    }
}

/// Handles `INStartAudioCallIntent`.
@available(*, deprecated)
public protocol INStartAudioCallIntentHandling: NSObjectProtocol {
    func handle(
        intent: INStartAudioCallIntent, completion: @escaping @Sendable (INStartAudioCallIntentResponse) -> Void
    )
    func handle(intent: INStartAudioCallIntent) async -> INStartAudioCallIntentResponse
    func confirm(
        intent: INStartAudioCallIntent, completion: @escaping @Sendable (INStartAudioCallIntentResponse) -> Void
    )
    func confirm(intent: INStartAudioCallIntent) async -> INStartAudioCallIntentResponse
    func resolveDestinationType(
        for intent: INStartAudioCallIntent,
        with completion: @escaping @Sendable (INCallDestinationTypeResolutionResult) -> Void
    )
    func resolveDestinationType(for intent: INStartAudioCallIntent) async -> INCallDestinationTypeResolutionResult
    func resolveContacts(
        for intent: INStartAudioCallIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    )
    func resolveContacts(for intent: INStartAudioCallIntent) async -> [INPersonResolutionResult]
}

@available(*, deprecated)
extension INStartAudioCallIntentHandling {
    public func handle(intent: INStartAudioCallIntent) async -> INStartAudioCallIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INStartAudioCallIntent, completion: @escaping @Sendable (INStartAudioCallIntentResponse) -> Void
    ) {
        completion(INStartAudioCallIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INStartAudioCallIntent) async -> INStartAudioCallIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveDestinationType(
        for intent: INStartAudioCallIntent,
        with completion: @escaping @Sendable (INCallDestinationTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDestinationType(
        for intent: INStartAudioCallIntent
    ) async -> INCallDestinationTypeResolutionResult
    {
        await awaitCompletion { resolveDestinationType(for: intent, with: $0) }
    }

    public func resolveContacts(
        for intent: INStartAudioCallIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveContacts(for intent: INStartAudioCallIntent) async -> [INPersonResolutionResult] {
        await awaitCompletion { resolveContacts(for: intent, with: $0) }
    }
}

/// The reply to `INStartAudioCallIntent`, with its result code.
@available(*, deprecated)
open class INStartAudioCallIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INStartAudioCallIntentResponseCode = .unspecified
    open var code: INStartAudioCallIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INStartAudioCallIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INStartAudioCallIntentResponse`.
@available(*, deprecated)
public enum INStartAudioCallIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureAppConfigurationRequired = 5
    case failureCallingServiceNotAvailable = 6
    case failureContactNotSupportedByApp = 7
    case failureNoValidNumber = 8
}

/// What a handler decided about a start call call capability parameter.
open class INStartCallCallCapabilityResolutionResult: INCallCapabilityResolutionResult, @unchecked Sendable {
    public convenience init(callCapabilityResolutionResult: INCallCapabilityResolutionResult) {
        self.init()
        outcome = callCapabilityResolutionResult.outcome
        values = callCapabilityResolutionResult.values
        reason = callCapabilityResolutionResult.reason
    }

    open class func unsupported(forReason reason: INStartCallCallCapabilityUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a start call call capability value.
public enum INStartCallCallCapabilityUnsupportedReason: Int, @unchecked Sendable {
    case videoCallUnsupported = 1
    case microphoneNotAccessible = 2
    case cameraNotAccessible = 3
}

/// What a handler decided about a start call call record to call back parameter.
open class INStartCallCallRecordToCallBackResolutionResult: INCallRecordResolutionResult, @unchecked Sendable {
    public convenience init(callRecordResolutionResult: INCallRecordResolutionResult) {
        self.init()
        outcome = callRecordResolutionResult.outcome
        values = callRecordResolutionResult.values
        reason = callRecordResolutionResult.reason
    }

    open class func unsupported(forReason reason: INStartCallCallRecordToCallBackUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a start call call record to call back value.
public enum INStartCallCallRecordToCallBackUnsupportedReason: Int, @unchecked Sendable {
    case noMatchingCall = 1
}

/// What a handler decided about a start call contact parameter.
open class INStartCallContactResolutionResult: INPersonResolutionResult, @unchecked Sendable {
    public convenience init(personResolutionResult: INPersonResolutionResult) {
        self.init()
        outcome = personResolutionResult.outcome
        values = personResolutionResult.values
        reason = personResolutionResult.reason
    }

    open class func unsupported(forReason reason: INStartCallContactUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a start call contact value.
public enum INStartCallContactUnsupportedReason: Int, @unchecked Sendable {
    case noContactFound = 1
    case multipleContactsUnsupported = 2
    case noHandleForLabel = 3
    case invalidHandle = 4
    case unsupportedMmiUssd = 5
    @available(*, deprecated)
    case noCallHistoryForRedial = 6
    case noUsableHandleForRedial = 7
    case requiringInAppAuthentication = 8
}

/// Asks the app to start call.
open class INStartCallIntent: INIntent, UNNotificationContentProviding, @unchecked Sendable {
    open internal(set) var callRecordFilter: INCallRecordFilter?
    open internal(set) var callRecordToCallBack: INCallRecord?
    open internal(set) var audioRoute: INCallAudioRoute = .unknown
    open internal(set) var destinationType: INCallDestinationType = .unknown
    open internal(set) var contacts: [INPerson]?
    open internal(set) var callCapability: INCallCapability = .unknown
    var _recordTypeForRedialing: INCallRecordType = .unknown
    @available(*, deprecated)
    open var recordTypeForRedialing: INCallRecordType { _recordTypeForRedialing }

    public override init() {
        super.init()
    }

    public init(
        callRecordFilter: INCallRecordFilter?, callRecordToCallBack: INCallRecord?, audioRoute: INCallAudioRoute,
        destinationType: INCallDestinationType, contacts: [INPerson]?, callCapability: INCallCapability
    ) {
        super.init()
        self.callRecordFilter = callRecordFilter
        self.callRecordToCallBack = callRecordToCallBack
        self.audioRoute = audioRoute
        self.destinationType = destinationType
        self.contacts = contacts
        self.callCapability = callCapability
    }

    @available(*, deprecated)
    public init(
        audioRoute: INCallAudioRoute, destinationType: INCallDestinationType, contacts: [INPerson]?,
        recordTypeForRedialing: INCallRecordType, callCapability: INCallCapability
    ) {
        super.init()
        self.audioRoute = audioRoute
        self.destinationType = destinationType
        self.contacts = contacts
        self._recordTypeForRedialing = recordTypeForRedialing
        self.callCapability = callCapability
    }
}

/// Handles `INStartCallIntent`.
public protocol INStartCallIntentHandling: NSObjectProtocol {
    func handle(intent: INStartCallIntent, completion: @escaping @Sendable (INStartCallIntentResponse) -> Void)
    func handle(intent: INStartCallIntent) async -> INStartCallIntentResponse
    func confirm(intent: INStartCallIntent, completion: @escaping @Sendable (INStartCallIntentResponse) -> Void)
    func confirm(intent: INStartCallIntent) async -> INStartCallIntentResponse
    func resolveCallRecordToCallBack(
        for intent: INStartCallIntent, with completion: @escaping @Sendable (INCallRecordResolutionResult) -> Void
    )
    func resolveCallRecordToCallBack(for intent: INStartCallIntent) async -> INCallRecordResolutionResult
    func resolveDestinationType(
        for intent: INStartCallIntent,
        with completion: @escaping @Sendable (INCallDestinationTypeResolutionResult) -> Void
    )
    func resolveDestinationType(for intent: INStartCallIntent) async -> INCallDestinationTypeResolutionResult
    func resolveContacts(
        for intent: INStartCallIntent,
        with completion: @escaping @Sendable ([INStartCallContactResolutionResult]) -> Void
    )
    func resolveContacts(for intent: INStartCallIntent) async -> [INStartCallContactResolutionResult]
    func resolveCallCapability(
        for intent: INStartCallIntent,
        with completion: @escaping @Sendable (INStartCallCallCapabilityResolutionResult) -> Void
    )
    func resolveCallCapability(for intent: INStartCallIntent) async -> INStartCallCallCapabilityResolutionResult
}

extension INStartCallIntentHandling {
    public func handle(intent: INStartCallIntent) async -> INStartCallIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INStartCallIntent, completion: @escaping @Sendable (INStartCallIntentResponse) -> Void
    ) {
        completion(INStartCallIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INStartCallIntent) async -> INStartCallIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveCallRecordToCallBack(
        for intent: INStartCallIntent, with completion: @escaping @Sendable (INCallRecordResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCallRecordToCallBack(for intent: INStartCallIntent) async -> INCallRecordResolutionResult {
        await awaitCompletion { resolveCallRecordToCallBack(for: intent, with: $0) }
    }

    public func resolveDestinationType(
        for intent: INStartCallIntent,
        with completion: @escaping @Sendable (INCallDestinationTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDestinationType(for intent: INStartCallIntent) async -> INCallDestinationTypeResolutionResult {
        await awaitCompletion { resolveDestinationType(for: intent, with: $0) }
    }

    public func resolveContacts(
        for intent: INStartCallIntent,
        with completion: @escaping @Sendable ([INStartCallContactResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveContacts(for intent: INStartCallIntent) async -> [INStartCallContactResolutionResult] {
        await awaitCompletion { resolveContacts(for: intent, with: $0) }
    }

    public func resolveCallCapability(
        for intent: INStartCallIntent,
        with completion: @escaping @Sendable (INStartCallCallCapabilityResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveCallCapability(
        for intent: INStartCallIntent
    ) async -> INStartCallCallCapabilityResolutionResult
    {
        await awaitCompletion { resolveCallCapability(for: intent, with: $0) }
    }
}

/// The reply to `INStartCallIntent`, with its result code.
open class INStartCallIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INStartCallIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INStartCallIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INStartCallIntentResponse`.
public enum INStartCallIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case userConfirmationRequired = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureCallingServiceNotAvailable = 6
    case failureContactNotSupportedByApp = 7
    case failureAirplaneModeEnabled = 8
    case failureUnableToHandOff = 9
    case failureAppConfigurationRequired = 10
    case failureCallInProgress = 11
    case failureRequiringInAppAuthentication = 13
}

/// Asks the app to start video call.
@available(*, deprecated)
open class INStartVideoCallIntent: INIntent, @unchecked Sendable {
    var _contacts: [INPerson]?
    open var contacts: [INPerson]? { _contacts }

    public override init() {
        super.init()
    }

    public init(contacts: [INPerson]?) {
        super.init()
        self._contacts = contacts
    }
}

/// Handles `INStartVideoCallIntent`.
@available(*, deprecated)
public protocol INStartVideoCallIntentHandling: NSObjectProtocol {
    func handle(
        intent: INStartVideoCallIntent, completion: @escaping @Sendable (INStartVideoCallIntentResponse) -> Void
    )
    func handle(intent: INStartVideoCallIntent) async -> INStartVideoCallIntentResponse
    func confirm(
        intent: INStartVideoCallIntent, completion: @escaping @Sendable (INStartVideoCallIntentResponse) -> Void
    )
    func confirm(intent: INStartVideoCallIntent) async -> INStartVideoCallIntentResponse
    func resolveContacts(
        for intent: INStartVideoCallIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    )
    func resolveContacts(for intent: INStartVideoCallIntent) async -> [INPersonResolutionResult]
}

@available(*, deprecated)
extension INStartVideoCallIntentHandling {
    public func handle(intent: INStartVideoCallIntent) async -> INStartVideoCallIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INStartVideoCallIntent, completion: @escaping @Sendable (INStartVideoCallIntentResponse) -> Void
    ) {
        completion(INStartVideoCallIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INStartVideoCallIntent) async -> INStartVideoCallIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveContacts(
        for intent: INStartVideoCallIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveContacts(for intent: INStartVideoCallIntent) async -> [INPersonResolutionResult] {
        await awaitCompletion { resolveContacts(for: intent, with: $0) }
    }
}

/// The reply to `INStartVideoCallIntent`, with its result code.
@available(*, deprecated)
open class INStartVideoCallIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INStartVideoCallIntentResponseCode = .unspecified
    open var code: INStartVideoCallIntentResponseCode { _code }

    override init() {
        super.init()
    }

    public init(code: INStartVideoCallIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INStartVideoCallIntentResponse`.
@available(*, deprecated)
public enum INStartVideoCallIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureAppConfigurationRequired = 5
    case failureCallingServiceNotAvailable = 6
    case failureContactNotSupportedByApp = 7
    case failureInvalidNumber = 8
}
