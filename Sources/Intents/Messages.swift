// SiriKit's messaging domain: sending, searching, editing and unsending messages, and their parts.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation
import UserNotifications

/// Asks the app to edit message.
open class INEditMessageIntent: INIntent, @unchecked Sendable {
    open internal(set) var messageIdentifier: String?
    open internal(set) var editedContent: String?

    public override init() {
        super.init()
    }

    public init(messageIdentifier: String?, editedContent: String?) {
        super.init()
        self.messageIdentifier = messageIdentifier
        self.editedContent = editedContent
    }
}

/// Handles `INEditMessageIntent`.
public protocol INEditMessageIntentHandling: NSObjectProtocol {
    func handle(intent: INEditMessageIntent, completion: @escaping @Sendable (INEditMessageIntentResponse) -> Void)
    func handle(intent: INEditMessageIntent) async -> INEditMessageIntentResponse
    func confirm(intent: INEditMessageIntent, completion: @escaping @Sendable (INEditMessageIntentResponse) -> Void)
    func confirm(intent: INEditMessageIntent) async -> INEditMessageIntentResponse
    func resolveEditedContent(
        for intent: INEditMessageIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveEditedContent(for intent: INEditMessageIntent) async -> INStringResolutionResult
}

extension INEditMessageIntentHandling {
    public func handle(intent: INEditMessageIntent) async -> INEditMessageIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INEditMessageIntent, completion: @escaping @Sendable (INEditMessageIntentResponse) -> Void
    ) {
        completion(INEditMessageIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INEditMessageIntent) async -> INEditMessageIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveEditedContent(
        for intent: INEditMessageIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveEditedContent(for intent: INEditMessageIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveEditedContent(for: intent, with: $0) }
    }
}

/// The reply to `INEditMessageIntent`, with its result code.
open class INEditMessageIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INEditMessageIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INEditMessageIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INEditMessageIntentResponse`.
public enum INEditMessageIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureMessageNotFound = 6
    case failurePastEditTimeLimit = 7
    case failureMessageTypeUnsupported = 8
    case failureUnsupportedOnService = 9
    case failureMessageServiceNotAvailable = 10
    case failureRequiringInAppAuthentication = 11
}

/// A message, as intents carry it.
open class INMessage: NSObject, @unchecked Sendable {
    open internal(set) var identifier: String = ""
    open internal(set) var conversationIdentifier: String?
    open internal(set) var content: String?
    open internal(set) var dateSent: Date?
    open internal(set) var sender: INPerson?
    open internal(set) var recipients: [INPerson]?
    open internal(set) var groupName: INSpeakableString?
    open internal(set) var messageType: INMessageType = .unspecified
    open internal(set) var serviceName: String?
    open internal(set) var attachmentFiles: [INFile]?
    open internal(set) var numberOfAttachments: NSNumber?
    var _audioMessageFile: INFile?
    @available(*, deprecated)
    open var audioMessageFile: INFile? { _audioMessageFile }
    open internal(set) var linkMetadata: INMessageLinkMetadata?
    open var sticker: INSticker?
    open var reaction: INMessageReaction?
    /// The message this one replies to or reacts to; iOS keeps it private.
    var referencedMessage: INMessage?

    override init() {
        super.init()
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, groupName: INSpeakableString?, messageType: INMessageType, serviceName: String?,
        attachmentFiles: [INFile]?
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.groupName = groupName
        self.messageType = messageType
        self.serviceName = serviceName
        self.attachmentFiles = attachmentFiles
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, groupName: INSpeakableString?, messageType: INMessageType, serviceName: String?,
        audioMessageFile: INFile?
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.groupName = groupName
        self.messageType = messageType
        self.serviceName = serviceName
        self._audioMessageFile = audioMessageFile
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, groupName: INSpeakableString?, messageType: INMessageType, serviceName: String?
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.groupName = groupName
        self.messageType = messageType
        self.serviceName = serviceName
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, groupName: INSpeakableString?, messageType: INMessageType
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.groupName = groupName
        self.messageType = messageType
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, messageType: INMessageType
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.messageType = messageType
    }

    public init(identifier: String, content: String?, dateSent: Date?, sender: INPerson?, recipients: [INPerson]?) {
        super.init()
        self.identifier = identifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, groupName: INSpeakableString?, serviceName: String?,
        linkMetadata: INMessageLinkMetadata?
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.groupName = groupName
        self.serviceName = serviceName
        self.linkMetadata = linkMetadata
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, groupName: INSpeakableString?, serviceName: String?, messageType: INMessageType,
        numberOfAttachments: NSNumber?
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.groupName = groupName
        self.serviceName = serviceName
        self.messageType = messageType
        self.numberOfAttachments = numberOfAttachments
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, groupName: INSpeakableString?, serviceName: String?, messageType: INMessageType,
        referencedMessage: INMessage?, reaction: INMessageReaction?
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.groupName = groupName
        self.serviceName = serviceName
        self.messageType = messageType
        self.referencedMessage = referencedMessage
        self.reaction = reaction
    }

    public init(
        identifier: String, conversationIdentifier: String?, content: String?, dateSent: Date?, sender: INPerson?,
        recipients: [INPerson]?, groupName: INSpeakableString?, serviceName: String?, messageType: INMessageType,
        referencedMessage: INMessage?, sticker: INSticker?, reaction: INMessageReaction?
    ) {
        super.init()
        self.identifier = identifier
        self.conversationIdentifier = conversationIdentifier
        self.content = content
        self.dateSent = dateSent
        self.sender = sender
        self.recipients = recipients
        self.groupName = groupName
        self.serviceName = serviceName
        self.messageType = messageType
        self.referencedMessage = referencedMessage
        self.sticker = sticker
        self.reaction = reaction
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INMessage else { return false }
        return identifier == other.identifier
            && conversationIdentifier == other.conversationIdentifier
            && content == other.content
            && dateSent == other.dateSent
            && sender == other.sender
            && recipients == other.recipients
            && groupName == other.groupName
            && messageType == other.messageType
            && serviceName == other.serviceName
            && attachmentFiles == other.attachmentFiles
            && numberOfAttachments == other.numberOfAttachments
            && _audioMessageFile == other._audioMessageFile
            && linkMetadata == other.linkMetadata
            && sticker == other.sticker
            && reaction == other.reaction
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(identifier)
        hasher.combine(conversationIdentifier)
        hasher.combine(content)
        hasher.combine(dateSent)
        return hasher.finalize()
    }
}

/// The possible message attribute values.
public enum INMessageAttribute: Int, @unchecked Sendable {
    case unknown = 0
    case read = 1
    case unread = 2
    case flagged = 3
    case unflagged = 4
    case played = 5
}

/// A set of message attribute options.
public struct INMessageAttributeOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var read: INMessageAttributeOptions { INMessageAttributeOptions(rawValue: 1) }
    public static var unread: INMessageAttributeOptions { INMessageAttributeOptions(rawValue: 2) }
    public static var flagged: INMessageAttributeOptions { INMessageAttributeOptions(rawValue: 4) }
    public static var unflagged: INMessageAttributeOptions { INMessageAttributeOptions(rawValue: 8) }
    public static var played: INMessageAttributeOptions { INMessageAttributeOptions(rawValue: 16) }
}

/// What a handler decided about a message attribute options parameter.
open class INMessageAttributeOptionsResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedMessageAttributeOptions: INMessageAttributeOptions = []) -> Self {
        make(.success, [resolvedMessageAttributeOptions])
    }

    open class func confirmationRequired(
        with messageAttributeOptionsToConfirm: INMessageAttributeOptions = []
    ) -> Self
    {
        make(.confirmationRequired, [messageAttributeOptionsToConfirm])
    }
}

/// What a handler decided about a message attribute parameter.
open class INMessageAttributeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedMessageAttribute: INMessageAttribute) -> Self {
        make(.success, [resolvedMessageAttribute])
    }

    open class func confirmationRequired(with messageAttributeToConfirm: INMessageAttribute) -> Self {
        make(.confirmationRequired, [messageAttributeToConfirm])
    }
}

/// A message link metadata, as intents carry it.
open class INMessageLinkMetadata: NSObject, @unchecked Sendable {
    open var siteName: String?
    open var summary: String?
    open var title: String?
    open var openGraphType: String?
    open var linkURL: URL?

    public override init() {
        super.init()
    }

    public init(siteName: String?, summary: String?, title: String?, openGraphType: String?, linkURL: URL?) {
        super.init()
        self.siteName = siteName
        self.summary = summary
        self.title = title
        self.openGraphType = openGraphType
        self.linkURL = linkURL
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INMessageLinkMetadata else { return false }
        return siteName == other.siteName
            && summary == other.summary
            && title == other.title
            && openGraphType == other.openGraphType
            && linkURL == other.linkURL
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(siteName)
        hasher.combine(summary)
        hasher.combine(title)
        hasher.combine(openGraphType)
        return hasher.finalize()
    }
}

/// A message reaction, as intents carry it.
open class INMessageReaction: NSObject, @unchecked Sendable {
    open internal(set) var reactionType: INMessageReactionType = .unknown
    open internal(set) var reactionDescription: String?
    open internal(set) var emoji: String?

    public override init() {
        super.init()
    }

    public init(reactionType: INMessageReactionType, reactionDescription: String?, emoji: String?) {
        super.init()
        self.reactionType = reactionType
        self.reactionDescription = reactionDescription
        self.emoji = emoji
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INMessageReaction else { return false }
        return reactionType == other.reactionType
            && reactionDescription == other.reactionDescription
            && emoji == other.emoji
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(reactionType)
        hasher.combine(reactionDescription)
        hasher.combine(emoji)
        return hasher.finalize()
    }
}

/// The possible message reaction type values.
public enum INMessageReactionType: Int, @unchecked Sendable {
    case unknown = 0
    case emoji = 1
    case generic = 2
}

/// The possible message type values.
public enum INMessageType: Int, @unchecked Sendable {
    case unspecified = 0
    case text = 1
    case audio = 2
    case digitalTouch = 3
    case handwriting = 4
    case sticker = 5
    @available(*, deprecated)
    case tapbackLiked = 6
    @available(*, deprecated)
    case tapbackDisliked = 7
    @available(*, deprecated)
    case tapbackEmphasized = 8
    @available(*, deprecated)
    case tapbackLoved = 9
    @available(*, deprecated)
    case tapbackQuestioned = 10
    @available(*, deprecated)
    case tapbackLaughed = 11
    case mediaCalendar = 12
    case mediaLocation = 13
    case mediaAddressCard = 14
    case mediaImage = 15
    case mediaVideo = 16
    case mediaPass = 17
    case mediaAudio = 18
    case paymentSent = 19
    case paymentRequest = 20
    case paymentNote = 21
    case animoji = 22
    case activitySnippet = 23
    case file = 24
    case link = 25
    case reaction = 26
    case mediaAnimatedImage = 27
    case thirdPartyAttachment = 28
}

/// A messages domain handling, as intents carry it.
@available(*, deprecated)
public protocol INMessagesDomainHandling:
    INSearchForMessagesIntentHandling, INSendMessageIntentHandling, INSetMessageAttributeIntentHandling
{
}

/// The possible outgoing message type values.
public enum INOutgoingMessageType: Int, @unchecked Sendable {
    case unknown = 0
    case outgoingMessageText = 1
    case outgoingMessageAudio = 2
}

/// What a handler decided about an outgoing message type parameter.
open class INOutgoingMessageTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedOutgoingMessageType: INOutgoingMessageType) -> Self {
        make(.success, [resolvedOutgoingMessageType])
    }

    open class func confirmationRequired(with outgoingMessageTypeToConfirm: INOutgoingMessageType) -> Self {
        make(.confirmationRequired, [outgoingMessageTypeToConfirm])
    }
}

/// Asks the app to search for messages.
open class INSearchForMessagesIntent: INIntent, @unchecked Sendable {
    var _groupNames: [String]?
    @available(*, deprecated)
    open var groupNames: [String]? { _groupNames }
    var _groupNamesOperator: INConditionalOperator = .all
    @available(*, deprecated)
    open var groupNamesOperator: INConditionalOperator { _groupNamesOperator }
    open internal(set) var recipients: [INPerson]?
    open internal(set) var recipientsOperator: INConditionalOperator = .all
    open internal(set) var senders: [INPerson]?
    open internal(set) var sendersOperator: INConditionalOperator = .all
    open internal(set) var searchTerms: [String]?
    open internal(set) var searchTermsOperator: INConditionalOperator = .all
    open internal(set) var attributes: INMessageAttributeOptions = []
    open internal(set) var dateTimeRange: INDateComponentsRange?
    open internal(set) var identifiers: [String]?
    open internal(set) var identifiersOperator: INConditionalOperator = .all
    open internal(set) var notificationIdentifiers: [String]?
    open internal(set) var notificationIdentifiersOperator: INConditionalOperator = .all
    open internal(set) var speakableGroupNames: [INSpeakableString]?
    open internal(set) var speakableGroupNamesOperator: INConditionalOperator = .all
    open internal(set) var conversationIdentifiers: [String]?
    open internal(set) var conversationIdentifiersOperator: INConditionalOperator = .all

    public override init() {
        super.init()
    }

    @available(*, deprecated)
    public init(
        recipients: [INPerson]?, senders: [INPerson]?, searchTerms: [String]?,
        attributes: INMessageAttributeOptions = [], dateTime dateTimeRange: INDateComponentsRange?,
        identifiers: [String]?, notificationIdentifiers: [String]?, groupNames: [String]?
    ) {
        super.init()
        self.recipients = recipients
        self.senders = senders
        self.searchTerms = searchTerms
        self.attributes = attributes
        self.dateTimeRange = dateTimeRange
        self.identifiers = identifiers
        self.notificationIdentifiers = notificationIdentifiers
        self._groupNames = groupNames
    }

    @available(*, deprecated)
    public init(
        recipients: [INPerson]?, senders: [INPerson]?, searchTerms: [String]?,
        attributes: INMessageAttributeOptions = [], dateTime dateTimeRange: INDateComponentsRange?,
        identifiers: [String]?, notificationIdentifiers: [String]?, speakableGroupNames: [INSpeakableString]?
    ) {
        super.init()
        self.recipients = recipients
        self.senders = senders
        self.searchTerms = searchTerms
        self.attributes = attributes
        self.dateTimeRange = dateTimeRange
        self.identifiers = identifiers
        self.notificationIdentifiers = notificationIdentifiers
        self.speakableGroupNames = speakableGroupNames
    }

    public init(
        recipients: [INPerson]?, senders: [INPerson]?, searchTerms: [String]?,
        attributes: INMessageAttributeOptions = [], dateTime dateTimeRange: INDateComponentsRange?,
        identifiers: [String]?, notificationIdentifiers: [String]?, speakableGroupNames: [INSpeakableString]?,
        conversationIdentifiers: [String]?
    ) {
        super.init()
        self.recipients = recipients
        self.senders = senders
        self.searchTerms = searchTerms
        self.attributes = attributes
        self.dateTimeRange = dateTimeRange
        self.identifiers = identifiers
        self.notificationIdentifiers = notificationIdentifiers
        self.speakableGroupNames = speakableGroupNames
        self.conversationIdentifiers = conversationIdentifiers
    }
}

/// Handles `INSearchForMessagesIntent`.
public protocol INSearchForMessagesIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSearchForMessagesIntent, completion: @escaping @Sendable (INSearchForMessagesIntentResponse) -> Void
    )
    func handle(intent: INSearchForMessagesIntent) async -> INSearchForMessagesIntentResponse
    func confirm(
        intent: INSearchForMessagesIntent, completion: @escaping @Sendable (INSearchForMessagesIntentResponse) -> Void
    )
    func confirm(intent: INSearchForMessagesIntent) async -> INSearchForMessagesIntentResponse
    func resolveRecipients(
        for intent: INSearchForMessagesIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    )
    func resolveRecipients(for intent: INSearchForMessagesIntent) async -> [INPersonResolutionResult]
    func resolveSenders(
        for intent: INSearchForMessagesIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    )
    func resolveSenders(for intent: INSearchForMessagesIntent) async -> [INPersonResolutionResult]
    func resolveAttributes(
        for intent: INSearchForMessagesIntent,
        with completion: @escaping @Sendable (INMessageAttributeOptionsResolutionResult) -> Void
    )
    func resolveAttributes(for intent: INSearchForMessagesIntent) async -> INMessageAttributeOptionsResolutionResult
    func resolveDateTimeRange(
        for intent: INSearchForMessagesIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveDateTimeRange(for intent: INSearchForMessagesIntent) async -> INDateComponentsRangeResolutionResult
    @available(*, deprecated)
    func resolveGroupNames(
        for intent: INSearchForMessagesIntent, with completion: @escaping @Sendable ([INStringResolutionResult]) -> Void
    )
    func resolveSpeakableGroupNames(
        for intent: INSearchForMessagesIntent,
        with completion: @escaping @Sendable ([INSpeakableStringResolutionResult]) -> Void
    )
    func resolveSpeakableGroupNames(for intent: INSearchForMessagesIntent) async -> [INSpeakableStringResolutionResult]
}

extension INSearchForMessagesIntentHandling {
    public func handle(intent: INSearchForMessagesIntent) async -> INSearchForMessagesIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSearchForMessagesIntent, completion: @escaping @Sendable (INSearchForMessagesIntentResponse) -> Void
    ) {
        completion(INSearchForMessagesIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSearchForMessagesIntent) async -> INSearchForMessagesIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveRecipients(
        for intent: INSearchForMessagesIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveRecipients(for intent: INSearchForMessagesIntent) async -> [INPersonResolutionResult] {
        await awaitCompletion { resolveRecipients(for: intent, with: $0) }
    }

    public func resolveSenders(
        for intent: INSearchForMessagesIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveSenders(for intent: INSearchForMessagesIntent) async -> [INPersonResolutionResult] {
        await awaitCompletion { resolveSenders(for: intent, with: $0) }
    }

    public func resolveAttributes(
        for intent: INSearchForMessagesIntent,
        with completion: @escaping @Sendable (INMessageAttributeOptionsResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAttributes(
        for intent: INSearchForMessagesIntent
    ) async -> INMessageAttributeOptionsResolutionResult
    {
        await awaitCompletion { resolveAttributes(for: intent, with: $0) }
    }

    public func resolveDateTimeRange(
        for intent: INSearchForMessagesIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDateTimeRange(
        for intent: INSearchForMessagesIntent
    ) async -> INDateComponentsRangeResolutionResult
    {
        await awaitCompletion { resolveDateTimeRange(for: intent, with: $0) }
    }

    @available(*, deprecated)
    public func resolveGroupNames(
        for intent: INSearchForMessagesIntent, with completion: @escaping @Sendable ([INStringResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveSpeakableGroupNames(
        for intent: INSearchForMessagesIntent,
        with completion: @escaping @Sendable ([INSpeakableStringResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveSpeakableGroupNames(
        for intent: INSearchForMessagesIntent
    ) async -> [INSpeakableStringResolutionResult]
    {
        await awaitCompletion { resolveSpeakableGroupNames(for: intent, with: $0) }
    }
}

/// The reply to `INSearchForMessagesIntent`, with its result code.
open class INSearchForMessagesIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INSearchForMessagesIntentResponseCode = .unspecified
    open var messages: [INMessage]?

    override init() {
        super.init()
    }

    public init(code: INSearchForMessagesIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSearchForMessagesIntentResponse`.
public enum INSearchForMessagesIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureMessageServiceNotAvailable = 6
    case failureMessageTooManyResults = 7
    case failureRequiringInAppAuthentication = 8
}

/// A send message attachment, as intents carry it.
open class INSendMessageAttachment: NSObject, @unchecked Sendable {
    open internal(set) var audioMessageFile: INFile?

    public override init() {
        super.init()
    }

    public init(audioMessageFile: INFile) {
        super.init()
        self.audioMessageFile = audioMessageFile
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INSendMessageAttachment else { return false }
        return audioMessageFile == other.audioMessageFile
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine("INSendMessageAttachment")
        return hasher.finalize()
    }
}

/// Asks the app to send message.
open class INSendMessageIntent: INIntent, UNNotificationContentProviding, @unchecked Sendable {
    var _groupName: String?
    @available(*, deprecated)
    open var groupName: String? { _groupName }
    open internal(set) var recipients: [INPerson]?
    open internal(set) var outgoingMessageType: INOutgoingMessageType = .unknown
    open internal(set) var content: String?
    open internal(set) var speakableGroupName: INSpeakableString?
    open internal(set) var conversationIdentifier: String?
    open internal(set) var serviceName: String?
    open internal(set) var sender: INPerson?
    open internal(set) var attachments: [INSendMessageAttachment]?

    public override init() {
        super.init()
    }

    @available(*, deprecated)
    public init(
        recipients: [INPerson]?, content: String?, groupName: String?, serviceName: String?, sender: INPerson?
    ) {
        super.init()
        self.recipients = recipients
        self.content = content
        self._groupName = groupName
        self.serviceName = serviceName
        self.sender = sender
    }

    @available(*, deprecated)
    public init(
        recipients: [INPerson]?, content: String?, speakableGroupName: INSpeakableString?,
        conversationIdentifier: String?, serviceName: String?, sender: INPerson?
    ) {
        super.init()
        self.recipients = recipients
        self.content = content
        self.speakableGroupName = speakableGroupName
        self.conversationIdentifier = conversationIdentifier
        self.serviceName = serviceName
        self.sender = sender
    }

    @available(*, deprecated)
    public init(
        recipients: [INPerson]?, outgoingMessageType: INOutgoingMessageType, content: String?,
        speakableGroupName: INSpeakableString?, conversationIdentifier: String?, serviceName: String?, sender: INPerson?
    ) {
        super.init()
        self.recipients = recipients
        self.outgoingMessageType = outgoingMessageType
        self.content = content
        self.speakableGroupName = speakableGroupName
        self.conversationIdentifier = conversationIdentifier
        self.serviceName = serviceName
        self.sender = sender
    }

    public init(
        recipients: [INPerson]?, outgoingMessageType: INOutgoingMessageType, content: String?,
        speakableGroupName: INSpeakableString?, conversationIdentifier: String?, serviceName: String?,
        sender: INPerson?, attachments: [INSendMessageAttachment]?
    ) {
        super.init()
        self.recipients = recipients
        self.outgoingMessageType = outgoingMessageType
        self.content = content
        self.speakableGroupName = speakableGroupName
        self.conversationIdentifier = conversationIdentifier
        self.serviceName = serviceName
        self.sender = sender
        self.attachments = attachments
    }
}

/// A send message intent donation metadata, as intents carry it.
open class INSendMessageIntentDonationMetadata: INIntentDonationMetadata, @unchecked Sendable {
    open var mentionsCurrentUser: Bool = false
    open var isReplyToCurrentUser: Bool = false
    open var notifyRecipientAnyway: Bool = false
    open var recipientCount: Int = 0

    public override init() {
        super.init()
    }
}

/// Handles `INSendMessageIntent`.
public protocol INSendMessageIntentHandling: NSObjectProtocol {
    func handle(intent: INSendMessageIntent, completion: @escaping @Sendable (INSendMessageIntentResponse) -> Void)
    func handle(intent: INSendMessageIntent) async -> INSendMessageIntentResponse
    func confirm(intent: INSendMessageIntent, completion: @escaping @Sendable (INSendMessageIntentResponse) -> Void)
    func confirm(intent: INSendMessageIntent) async -> INSendMessageIntentResponse
    @available(*, deprecated)
    func resolveRecipients(
        for intent: INSendMessageIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    )
    func resolveRecipients(
        for intent: INSendMessageIntent,
        with completion: @escaping @Sendable ([INSendMessageRecipientResolutionResult]) -> Void
    )
    func resolveRecipients(for intent: INSendMessageIntent) async -> [INSendMessageRecipientResolutionResult]
    @available(*, deprecated)
    func resolveGroupName(
        for intent: INSendMessageIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveOutgoingMessageType(
        for intent: INSendMessageIntent,
        with completion: @escaping @Sendable (INOutgoingMessageTypeResolutionResult) -> Void
    )
    func resolveOutgoingMessageType(for intent: INSendMessageIntent) async -> INOutgoingMessageTypeResolutionResult
    func resolveContent(
        for intent: INSendMessageIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveContent(for intent: INSendMessageIntent) async -> INStringResolutionResult
    func resolveSpeakableGroupName(
        for intent: INSendMessageIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveSpeakableGroupName(for intent: INSendMessageIntent) async -> INSpeakableStringResolutionResult
}

extension INSendMessageIntentHandling {
    public func handle(intent: INSendMessageIntent) async -> INSendMessageIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSendMessageIntent, completion: @escaping @Sendable (INSendMessageIntentResponse) -> Void
    ) {
        completion(INSendMessageIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSendMessageIntent) async -> INSendMessageIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    @available(*, deprecated)
    public func resolveRecipients(
        for intent: INSendMessageIntent, with completion: @escaping @Sendable ([INPersonResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveRecipients(
        for intent: INSendMessageIntent,
        with completion: @escaping @Sendable ([INSendMessageRecipientResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveRecipients(for intent: INSendMessageIntent) async -> [INSendMessageRecipientResolutionResult] {
        await awaitCompletion { resolveRecipients(for: intent, with: $0) }
    }

    @available(*, deprecated)
    public func resolveGroupName(
        for intent: INSendMessageIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveOutgoingMessageType(
        for intent: INSendMessageIntent,
        with completion: @escaping @Sendable (INOutgoingMessageTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveOutgoingMessageType(
        for intent: INSendMessageIntent
    ) async -> INOutgoingMessageTypeResolutionResult
    {
        await awaitCompletion { resolveOutgoingMessageType(for: intent, with: $0) }
    }

    public func resolveContent(
        for intent: INSendMessageIntent, with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveContent(for intent: INSendMessageIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveContent(for: intent, with: $0) }
    }

    public func resolveSpeakableGroupName(
        for intent: INSendMessageIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveSpeakableGroupName(for intent: INSendMessageIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveSpeakableGroupName(for: intent, with: $0) }
    }
}

/// The reply to `INSendMessageIntent`, with its result code.
open class INSendMessageIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INSendMessageIntentResponseCode = .unspecified
    open var sentMessages: [INMessage]?
    var _sentMessage: INMessage?
    @available(*, deprecated)
    open var sentMessage: INMessage? {
        get { _sentMessage }
        set { _sentMessage = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INSendMessageIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSendMessageIntentResponse`.
public enum INSendMessageIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureMessageServiceNotAvailable = 6
    case failureRequiringInAppAuthentication = 7
}

/// What a handler decided about a send message recipient parameter.
open class INSendMessageRecipientResolutionResult: INPersonResolutionResult, @unchecked Sendable {
    public convenience init(personResolutionResult: INPersonResolutionResult) {
        self.init()
        outcome = personResolutionResult.outcome
        values = personResolutionResult.values
        reason = personResolutionResult.reason
    }

    open class func unsupported(forReason reason: INSendMessageRecipientUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a send message recipient value.
public enum INSendMessageRecipientUnsupportedReason: Int, @unchecked Sendable {
    case noAccount = 1
    case offline = 2
    case messagingServiceNotEnabledForRecipient = 3
    case noValidHandle = 4
    case requestedHandleInvalid = 5
    case noHandleForLabel = 6
    case requiringInAppAuthentication = 7
}

/// Asks the app to set message attribute.
open class INSetMessageAttributeIntent: INIntent, @unchecked Sendable {
    open internal(set) var identifiers: [String]?
    open internal(set) var attribute: INMessageAttribute = .unknown

    public override init() {
        super.init()
    }

    public init(identifiers: [String]?, attribute: INMessageAttribute) {
        super.init()
        self.identifiers = identifiers
        self.attribute = attribute
    }
}

/// Handles `INSetMessageAttributeIntent`.
public protocol INSetMessageAttributeIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetMessageAttributeIntent,
        completion: @escaping @Sendable (INSetMessageAttributeIntentResponse) -> Void
    )
    func handle(intent: INSetMessageAttributeIntent) async -> INSetMessageAttributeIntentResponse
    func confirm(
        intent: INSetMessageAttributeIntent,
        completion: @escaping @Sendable (INSetMessageAttributeIntentResponse) -> Void
    )
    func confirm(intent: INSetMessageAttributeIntent) async -> INSetMessageAttributeIntentResponse
    func resolveAttribute(
        for intent: INSetMessageAttributeIntent,
        with completion: @escaping @Sendable (INMessageAttributeResolutionResult) -> Void
    )
    func resolveAttribute(for intent: INSetMessageAttributeIntent) async -> INMessageAttributeResolutionResult
}

extension INSetMessageAttributeIntentHandling {
    public func handle(intent: INSetMessageAttributeIntent) async -> INSetMessageAttributeIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetMessageAttributeIntent,
        completion: @escaping @Sendable (INSetMessageAttributeIntentResponse) -> Void
    ) {
        completion(INSetMessageAttributeIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetMessageAttributeIntent) async -> INSetMessageAttributeIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveAttribute(
        for intent: INSetMessageAttributeIntent,
        with completion: @escaping @Sendable (INMessageAttributeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveAttribute(for intent: INSetMessageAttributeIntent) async -> INMessageAttributeResolutionResult {
        await awaitCompletion { resolveAttribute(for: intent, with: $0) }
    }
}

/// The reply to `INSetMessageAttributeIntent`, with its result code.
open class INSetMessageAttributeIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INSetMessageAttributeIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INSetMessageAttributeIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetMessageAttributeIntentResponse`.
public enum INSetMessageAttributeIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureMessageNotFound = 6
    case failureMessageAttributeNotSet = 7
}

/// A sticker, as intents carry it.
open class INSticker: NSObject, @unchecked Sendable {
    /// The possible sticker type values.
    public enum StickerType: Int, @unchecked Sendable {
        case unknown = 0
        case emoji = 1
        case generic = 2
    }

    var _type: INSticker.StickerType!
    open var type: INSticker.StickerType { _type }
    open internal(set) var emoji: String?

    public override init() {
        super.init()
    }

    public init(type: INSticker.StickerType, emoji: String?) {
        super.init()
        self._type = type
        self.emoji = emoji
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INSticker else { return false }
        return _type == other._type
            && emoji == other.emoji
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(emoji)
        return hasher.finalize()
    }
}

/// Asks the app to unsend messages.
open class INUnsendMessagesIntent: INIntent, @unchecked Sendable {
    open internal(set) var messageIdentifiers: [String]?

    public override init() {
        super.init()
    }

    public init(messageIdentifiers: [String]?) {
        super.init()
        self.messageIdentifiers = messageIdentifiers
    }
}

/// Handles `INUnsendMessagesIntent`.
public protocol INUnsendMessagesIntentHandling: NSObjectProtocol {
    func handle(
        intent: INUnsendMessagesIntent, completion: @escaping @Sendable (INUnsendMessagesIntentResponse) -> Void
    )
    func handle(intent: INUnsendMessagesIntent) async -> INUnsendMessagesIntentResponse
    func confirm(
        intent: INUnsendMessagesIntent, completion: @escaping @Sendable (INUnsendMessagesIntentResponse) -> Void
    )
    func confirm(intent: INUnsendMessagesIntent) async -> INUnsendMessagesIntentResponse
}

extension INUnsendMessagesIntentHandling {
    public func handle(intent: INUnsendMessagesIntent) async -> INUnsendMessagesIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INUnsendMessagesIntent, completion: @escaping @Sendable (INUnsendMessagesIntentResponse) -> Void
    ) {
        completion(INUnsendMessagesIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INUnsendMessagesIntent) async -> INUnsendMessagesIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }
}

/// The reply to `INUnsendMessagesIntent`, with its result code.
open class INUnsendMessagesIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INUnsendMessagesIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INUnsendMessagesIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INUnsendMessagesIntentResponse`.
public enum INUnsendMessagesIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureMessageNotFound = 6
    case failurePastUnsendTimeLimit = 7
    case failureMessageTypeUnsupported = 8
    case failureUnsupportedOnService = 9
    case failureMessageServiceNotAvailable = 10
    case failureRequiringInAppAuthentication = 11
}
