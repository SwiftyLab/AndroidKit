// SiriKit's lists and notes domain: notes, task lists, tasks and their reminders.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation
import CoreLocation

/// Asks the app to add tasks.
@available(*, deprecated)
open class INAddTasksIntent: INIntent, @unchecked Sendable {
    var _targetTaskList: INTaskList?
    open var targetTaskList: INTaskList? { _targetTaskList }
    var _taskTitles: [INSpeakableString]?
    open var taskTitles: [INSpeakableString]? { _taskTitles }
    var _spatialEventTrigger: INSpatialEventTrigger?
    open var spatialEventTrigger: INSpatialEventTrigger? { _spatialEventTrigger }
    var _temporalEventTrigger: INTemporalEventTrigger?
    open var temporalEventTrigger: INTemporalEventTrigger? { _temporalEventTrigger }
    var _priority: INTaskPriority = .unknown
    open var priority: INTaskPriority { _priority }

    public override init() {
        super.init()
    }

    public init(
        targetTaskList: INTaskList?, taskTitles: [INSpeakableString]?, spatialEventTrigger: INSpatialEventTrigger?,
        temporalEventTrigger: INTemporalEventTrigger?
    ) {
        super.init()
        self._targetTaskList = targetTaskList
        self._taskTitles = taskTitles
        self._spatialEventTrigger = spatialEventTrigger
        self._temporalEventTrigger = temporalEventTrigger
    }

    public init(
        targetTaskList: INTaskList?, taskTitles: [INSpeakableString]?, spatialEventTrigger: INSpatialEventTrigger?,
        temporalEventTrigger: INTemporalEventTrigger?, priority: INTaskPriority
    ) {
        super.init()
        self._targetTaskList = targetTaskList
        self._taskTitles = taskTitles
        self._spatialEventTrigger = spatialEventTrigger
        self._temporalEventTrigger = temporalEventTrigger
        self._priority = priority
    }
}

/// Handles `INAddTasksIntent`.
@available(*, deprecated)
public protocol INAddTasksIntentHandling: NSObjectProtocol {
    func handle(intent: INAddTasksIntent, completion: @escaping @Sendable (INAddTasksIntentResponse) -> Void)
    func handle(intent: INAddTasksIntent) async -> INAddTasksIntentResponse
    func confirm(intent: INAddTasksIntent, completion: @escaping @Sendable (INAddTasksIntentResponse) -> Void)
    func confirm(intent: INAddTasksIntent) async -> INAddTasksIntentResponse
    func resolveTargetTaskList(
        for intent: INAddTasksIntent, with completion: @escaping @Sendable (INTaskListResolutionResult) -> Void
    )
    func resolveTargetTaskList(for intent: INAddTasksIntent) async -> INTaskListResolutionResult
    func resolveTargetTaskList(
        for intent: INAddTasksIntent,
        with completion: @escaping @Sendable (INAddTasksTargetTaskListResolutionResult) -> Void
    )
    func resolveTargetTaskList(for intent: INAddTasksIntent) async -> INAddTasksTargetTaskListResolutionResult
    func resolveTaskTitles(
        for intent: INAddTasksIntent, with completion: @escaping @Sendable ([INSpeakableStringResolutionResult]) -> Void
    )
    func resolveTaskTitles(for intent: INAddTasksIntent) async -> [INSpeakableStringResolutionResult]
    func resolveSpatialEventTrigger(
        for intent: INAddTasksIntent,
        with completion: @escaping @Sendable (INSpatialEventTriggerResolutionResult) -> Void
    )
    func resolveSpatialEventTrigger(for intent: INAddTasksIntent) async -> INSpatialEventTriggerResolutionResult
    func resolveTemporalEventTrigger(
        for intent: INAddTasksIntent,
        with completion: @escaping @Sendable (INTemporalEventTriggerResolutionResult) -> Void
    )
    func resolveTemporalEventTrigger(for intent: INAddTasksIntent) async -> INTemporalEventTriggerResolutionResult
    func resolveTemporalEventTrigger(
        for intent: INAddTasksIntent,
        with completion: @escaping @Sendable (INAddTasksTemporalEventTriggerResolutionResult) -> Void
    )
    func resolveTemporalEventTrigger(
        for intent: INAddTasksIntent
    ) async -> INAddTasksTemporalEventTriggerResolutionResult
    func resolvePriority(
        for intent: INAddTasksIntent, with completion: @escaping @Sendable (INTaskPriorityResolutionResult) -> Void
    )
    func resolvePriority(for intent: INAddTasksIntent) async -> INTaskPriorityResolutionResult
}

@available(*, deprecated)
extension INAddTasksIntentHandling {
    public func handle(intent: INAddTasksIntent) async -> INAddTasksIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(intent: INAddTasksIntent, completion: @escaping @Sendable (INAddTasksIntentResponse) -> Void) {
        completion(INAddTasksIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INAddTasksIntent) async -> INAddTasksIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveTargetTaskList(
        for intent: INAddTasksIntent, with completion: @escaping @Sendable (INTaskListResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTargetTaskList(for intent: INAddTasksIntent) async -> INTaskListResolutionResult {
        await awaitCompletion { resolveTargetTaskList(for: intent, with: $0) }
    }

    public func resolveTargetTaskList(
        for intent: INAddTasksIntent,
        with completion: @escaping @Sendable (INAddTasksTargetTaskListResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTargetTaskList(for intent: INAddTasksIntent) async -> INAddTasksTargetTaskListResolutionResult {
        await awaitCompletion { resolveTargetTaskList(for: intent, with: $0) }
    }

    public func resolveTaskTitles(
        for intent: INAddTasksIntent, with completion: @escaping @Sendable ([INSpeakableStringResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveTaskTitles(for intent: INAddTasksIntent) async -> [INSpeakableStringResolutionResult] {
        await awaitCompletion { resolveTaskTitles(for: intent, with: $0) }
    }

    public func resolveSpatialEventTrigger(
        for intent: INAddTasksIntent,
        with completion: @escaping @Sendable (INSpatialEventTriggerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveSpatialEventTrigger(
        for intent: INAddTasksIntent
    ) async -> INSpatialEventTriggerResolutionResult
    {
        await awaitCompletion { resolveSpatialEventTrigger(for: intent, with: $0) }
    }

    public func resolveTemporalEventTrigger(
        for intent: INAddTasksIntent,
        with completion: @escaping @Sendable (INTemporalEventTriggerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTemporalEventTrigger(
        for intent: INAddTasksIntent
    ) async -> INTemporalEventTriggerResolutionResult
    {
        await awaitCompletion { resolveTemporalEventTrigger(for: intent, with: $0) }
    }

    public func resolveTemporalEventTrigger(
        for intent: INAddTasksIntent,
        with completion: @escaping @Sendable (INAddTasksTemporalEventTriggerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTemporalEventTrigger(
        for intent: INAddTasksIntent
    ) async -> INAddTasksTemporalEventTriggerResolutionResult
    {
        await awaitCompletion { resolveTemporalEventTrigger(for: intent, with: $0) }
    }

    public func resolvePriority(
        for intent: INAddTasksIntent, with completion: @escaping @Sendable (INTaskPriorityResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePriority(for intent: INAddTasksIntent) async -> INTaskPriorityResolutionResult {
        await awaitCompletion { resolvePriority(for: intent, with: $0) }
    }
}

/// The reply to `INAddTasksIntent`, with its result code.
@available(*, deprecated)
open class INAddTasksIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INAddTasksIntentResponseCode = .unspecified
    open var code: INAddTasksIntentResponseCode { _code }
    var _modifiedTaskList: INTaskList?
    open var modifiedTaskList: INTaskList? {
        get { _modifiedTaskList }
        set { _modifiedTaskList = newValue }
    }
    var _addedTasks: [INTask]?
    open var addedTasks: [INTask]? {
        get { _addedTasks }
        set { _addedTasks = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INAddTasksIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INAddTasksIntentResponse`.
@available(*, deprecated)
public enum INAddTasksIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Why a handler wants the user to confirm an add tasks target task list value.
@available(*, deprecated)
public enum INAddTasksTargetTaskListConfirmationReason: Int, @unchecked Sendable {
    case listShouldBeCreated = 1
}

/// What a handler decided about an add tasks target task list parameter.
@available(*, deprecated)
open class INAddTasksTargetTaskListResolutionResult: INTaskListResolutionResult, @unchecked Sendable {
    public convenience init(taskListResolutionResult: INTaskListResolutionResult) {
        self.init()
        outcome = taskListResolutionResult.outcome
        values = taskListResolutionResult.values
        reason = taskListResolutionResult.reason
    }

    open class func confirmationRequired(
        with taskListToConfirm: INTaskList?, forReason reason: INAddTasksTargetTaskListConfirmationReason
    ) -> Self
    {
        make(.confirmationRequired, taskListToConfirm.map { [$0] } ?? [], reason: reason.rawValue)
    }
}

/// What a handler decided about an add tasks temporal event trigger parameter.
@available(*, deprecated)
open class INAddTasksTemporalEventTriggerResolutionResult: INTemporalEventTriggerResolutionResult, @unchecked Sendable {
    public convenience init(temporalEventTriggerResolutionResult: INTemporalEventTriggerResolutionResult) {
        self.init()
        outcome = temporalEventTriggerResolutionResult.outcome
        values = temporalEventTriggerResolutionResult.values
        reason = temporalEventTriggerResolutionResult.reason
    }

    open class func unsupported(forReason reason: INAddTasksTemporalEventTriggerUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take an add tasks temporal event trigger value.
@available(*, deprecated)
public enum INAddTasksTemporalEventTriggerUnsupportedReason: Int, @unchecked Sendable {
    case timeInPast = 1
    case invalidRecurrence = 2
}

/// Asks the app to append to note.
@available(*, deprecated)
open class INAppendToNoteIntent: INIntent, @unchecked Sendable {
    var _targetNote: INNote?
    open var targetNote: INNote? { _targetNote }
    var _content: INNoteContent?
    open var content: INNoteContent? { _content }

    public override init() {
        super.init()
    }

    public init(targetNote: INNote?, content: INNoteContent?) {
        super.init()
        self._targetNote = targetNote
        self._content = content
    }
}

/// Handles `INAppendToNoteIntent`.
@available(*, deprecated)
public protocol INAppendToNoteIntentHandling: NSObjectProtocol {
    func handle(intent: INAppendToNoteIntent, completion: @escaping @Sendable (INAppendToNoteIntentResponse) -> Void)
    func handle(intent: INAppendToNoteIntent) async -> INAppendToNoteIntentResponse
    func confirm(intent: INAppendToNoteIntent, completion: @escaping @Sendable (INAppendToNoteIntentResponse) -> Void)
    func confirm(intent: INAppendToNoteIntent) async -> INAppendToNoteIntentResponse
    func resolveTargetNote(
        for intent: INAppendToNoteIntent, with completion: @escaping @Sendable (INNoteResolutionResult) -> Void
    )
    func resolveTargetNote(for intent: INAppendToNoteIntent) async -> INNoteResolutionResult
    func resolveContent(
        for intent: INAppendToNoteIntent, with completion: @escaping @Sendable (INNoteContentResolutionResult) -> Void
    )
    func resolveContent(for intent: INAppendToNoteIntent) async -> INNoteContentResolutionResult
}

@available(*, deprecated)
extension INAppendToNoteIntentHandling {
    public func handle(intent: INAppendToNoteIntent) async -> INAppendToNoteIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INAppendToNoteIntent, completion: @escaping @Sendable (INAppendToNoteIntentResponse) -> Void
    ) {
        completion(INAppendToNoteIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INAppendToNoteIntent) async -> INAppendToNoteIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveTargetNote(
        for intent: INAppendToNoteIntent, with completion: @escaping @Sendable (INNoteResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTargetNote(for intent: INAppendToNoteIntent) async -> INNoteResolutionResult {
        await awaitCompletion { resolveTargetNote(for: intent, with: $0) }
    }

    public func resolveContent(
        for intent: INAppendToNoteIntent, with completion: @escaping @Sendable (INNoteContentResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveContent(for intent: INAppendToNoteIntent) async -> INNoteContentResolutionResult {
        await awaitCompletion { resolveContent(for: intent, with: $0) }
    }
}

/// The reply to `INAppendToNoteIntent`, with its result code.
@available(*, deprecated)
open class INAppendToNoteIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INAppendToNoteIntentResponseCode = .unspecified
    open var code: INAppendToNoteIntentResponseCode { _code }
    var _note: INNote?
    open var note: INNote? {
        get { _note }
        set { _note = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INAppendToNoteIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INAppendToNoteIntentResponse`.
@available(*, deprecated)
public enum INAppendToNoteIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
    case failureCannotUpdatePasswordProtectedNote = 6
}

/// Asks the app to create note.
@available(*, deprecated)
open class INCreateNoteIntent: INIntent, @unchecked Sendable {
    var _title: INSpeakableString?
    open var title: INSpeakableString? { _title }
    var _content: INNoteContent?
    open var content: INNoteContent? { _content }
    var _groupName: INSpeakableString?
    open var groupName: INSpeakableString? { _groupName }

    public override init() {
        super.init()
    }

    public init(title: INSpeakableString?, content: INNoteContent?, groupName: INSpeakableString?) {
        super.init()
        self._title = title
        self._content = content
        self._groupName = groupName
    }
}

/// Handles `INCreateNoteIntent`.
@available(*, deprecated)
public protocol INCreateNoteIntentHandling: NSObjectProtocol {
    func handle(intent: INCreateNoteIntent, completion: @escaping @Sendable (INCreateNoteIntentResponse) -> Void)
    func handle(intent: INCreateNoteIntent) async -> INCreateNoteIntentResponse
    func confirm(intent: INCreateNoteIntent, completion: @escaping @Sendable (INCreateNoteIntentResponse) -> Void)
    func confirm(intent: INCreateNoteIntent) async -> INCreateNoteIntentResponse
    func resolveTitle(
        for intent: INCreateNoteIntent, with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveTitle(for intent: INCreateNoteIntent) async -> INSpeakableStringResolutionResult
    func resolveContent(
        for intent: INCreateNoteIntent, with completion: @escaping @Sendable (INNoteContentResolutionResult) -> Void
    )
    func resolveContent(for intent: INCreateNoteIntent) async -> INNoteContentResolutionResult
    func resolveGroupName(
        for intent: INCreateNoteIntent, with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveGroupName(for intent: INCreateNoteIntent) async -> INSpeakableStringResolutionResult
}

@available(*, deprecated)
extension INCreateNoteIntentHandling {
    public func handle(intent: INCreateNoteIntent) async -> INCreateNoteIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INCreateNoteIntent, completion: @escaping @Sendable (INCreateNoteIntentResponse) -> Void
    ) {
        completion(INCreateNoteIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INCreateNoteIntent) async -> INCreateNoteIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveTitle(
        for intent: INCreateNoteIntent, with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTitle(for intent: INCreateNoteIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveTitle(for: intent, with: $0) }
    }

    public func resolveContent(
        for intent: INCreateNoteIntent, with completion: @escaping @Sendable (INNoteContentResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveContent(for intent: INCreateNoteIntent) async -> INNoteContentResolutionResult {
        await awaitCompletion { resolveContent(for: intent, with: $0) }
    }

    public func resolveGroupName(
        for intent: INCreateNoteIntent, with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveGroupName(for intent: INCreateNoteIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveGroupName(for: intent, with: $0) }
    }
}

/// The reply to `INCreateNoteIntent`, with its result code.
@available(*, deprecated)
open class INCreateNoteIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INCreateNoteIntentResponseCode = .unspecified
    open var code: INCreateNoteIntentResponseCode { _code }
    var _createdNote: INNote?
    open var createdNote: INNote? {
        get { _createdNote }
        set { _createdNote = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INCreateNoteIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INCreateNoteIntentResponse`.
@available(*, deprecated)
public enum INCreateNoteIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Asks the app to create task list.
@available(*, deprecated)
open class INCreateTaskListIntent: INIntent, @unchecked Sendable {
    var _title: INSpeakableString?
    open var title: INSpeakableString? { _title }
    var _taskTitles: [INSpeakableString]?
    open var taskTitles: [INSpeakableString]? { _taskTitles }
    var _groupName: INSpeakableString?
    open var groupName: INSpeakableString? { _groupName }

    public override init() {
        super.init()
    }

    public init(title: INSpeakableString?, taskTitles: [INSpeakableString]?, groupName: INSpeakableString?) {
        super.init()
        self._title = title
        self._taskTitles = taskTitles
        self._groupName = groupName
    }
}

/// Handles `INCreateTaskListIntent`.
@available(*, deprecated)
public protocol INCreateTaskListIntentHandling: NSObjectProtocol {
    func handle(
        intent: INCreateTaskListIntent, completion: @escaping @Sendable (INCreateTaskListIntentResponse) -> Void
    )
    func handle(intent: INCreateTaskListIntent) async -> INCreateTaskListIntentResponse
    func confirm(
        intent: INCreateTaskListIntent, completion: @escaping @Sendable (INCreateTaskListIntentResponse) -> Void
    )
    func confirm(intent: INCreateTaskListIntent) async -> INCreateTaskListIntentResponse
    func resolveTitle(
        for intent: INCreateTaskListIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveTitle(for intent: INCreateTaskListIntent) async -> INSpeakableStringResolutionResult
    func resolveTaskTitles(
        for intent: INCreateTaskListIntent,
        with completion: @escaping @Sendable ([INSpeakableStringResolutionResult]) -> Void
    )
    func resolveTaskTitles(for intent: INCreateTaskListIntent) async -> [INSpeakableStringResolutionResult]
    func resolveGroupName(
        for intent: INCreateTaskListIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveGroupName(for intent: INCreateTaskListIntent) async -> INSpeakableStringResolutionResult
}

@available(*, deprecated)
extension INCreateTaskListIntentHandling {
    public func handle(intent: INCreateTaskListIntent) async -> INCreateTaskListIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INCreateTaskListIntent, completion: @escaping @Sendable (INCreateTaskListIntentResponse) -> Void
    ) {
        completion(INCreateTaskListIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INCreateTaskListIntent) async -> INCreateTaskListIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveTitle(
        for intent: INCreateTaskListIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTitle(for intent: INCreateTaskListIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveTitle(for: intent, with: $0) }
    }

    public func resolveTaskTitles(
        for intent: INCreateTaskListIntent,
        with completion: @escaping @Sendable ([INSpeakableStringResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveTaskTitles(for intent: INCreateTaskListIntent) async -> [INSpeakableStringResolutionResult] {
        await awaitCompletion { resolveTaskTitles(for: intent, with: $0) }
    }

    public func resolveGroupName(
        for intent: INCreateTaskListIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveGroupName(for intent: INCreateTaskListIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveGroupName(for: intent, with: $0) }
    }
}

/// The reply to `INCreateTaskListIntent`, with its result code.
@available(*, deprecated)
open class INCreateTaskListIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INCreateTaskListIntentResponseCode = .unspecified
    open var code: INCreateTaskListIntentResponseCode { _code }
    var _createdTaskList: INTaskList?
    open var createdTaskList: INTaskList? {
        get { _createdTaskList }
        set { _createdTaskList = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INCreateTaskListIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INCreateTaskListIntentResponse`.
@available(*, deprecated)
public enum INCreateTaskListIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// The possible date search type values.
@available(*, deprecated)
public enum INDateSearchType: Int, @unchecked Sendable {
    case unknown = 0
    case byDueDate = 1
    case byModifiedDate = 2
    case byCreatedDate = 3
}

/// What a handler decided about a date search type parameter.
@available(*, deprecated)
open class INDateSearchTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedDateSearchType: INDateSearchType) -> Self {
        make(.success, [resolvedDateSearchType])
    }

    open class func confirmationRequired(with dateSearchTypeToConfirm: INDateSearchType) -> Self {
        make(.confirmationRequired, [dateSearchTypeToConfirm])
    }
}

/// Asks the app to delete tasks.
@available(*, deprecated)
open class INDeleteTasksIntent: INIntent, @unchecked Sendable {
    var _all: Bool?
    public final var all: Bool? { _all }
    var _taskList: INTaskList?
    open var taskList: INTaskList? { _taskList }
    var _tasks: [INTask]?
    open var tasks: [INTask]? { _tasks }

    public override init() {
        super.init()
    }

    public init(taskList: INTaskList? = nil, tasks: [INTask]? = nil, all: Bool? = nil) {
        super.init()
        self._taskList = taskList
        self._tasks = tasks
        self._all = all
    }
}

/// Handles `INDeleteTasksIntent`.
@available(*, deprecated)
public protocol INDeleteTasksIntentHandling: NSObjectProtocol {
    func handle(intent: INDeleteTasksIntent, completion: @escaping @Sendable (INDeleteTasksIntentResponse) -> Void)
    func handle(intent: INDeleteTasksIntent) async -> INDeleteTasksIntentResponse
    func confirm(intent: INDeleteTasksIntent, completion: @escaping @Sendable (INDeleteTasksIntentResponse) -> Void)
    func confirm(intent: INDeleteTasksIntent) async -> INDeleteTasksIntentResponse
    func resolveTaskList(
        for intent: INDeleteTasksIntent,
        with completion: @escaping @Sendable (INDeleteTasksTaskListResolutionResult) -> Void
    )
    func resolveTaskList(for intent: INDeleteTasksIntent) async -> INDeleteTasksTaskListResolutionResult
    func resolveTasks(
        for intent: INDeleteTasksIntent,
        with completion: @escaping @Sendable ([INDeleteTasksTaskResolutionResult]) -> Void
    )
    func resolveTasks(for intent: INDeleteTasksIntent) async -> [INDeleteTasksTaskResolutionResult]
}

@available(*, deprecated)
extension INDeleteTasksIntentHandling {
    public func handle(intent: INDeleteTasksIntent) async -> INDeleteTasksIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INDeleteTasksIntent, completion: @escaping @Sendable (INDeleteTasksIntentResponse) -> Void
    ) {
        completion(INDeleteTasksIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INDeleteTasksIntent) async -> INDeleteTasksIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveTaskList(
        for intent: INDeleteTasksIntent,
        with completion: @escaping @Sendable (INDeleteTasksTaskListResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTaskList(for intent: INDeleteTasksIntent) async -> INDeleteTasksTaskListResolutionResult {
        await awaitCompletion { resolveTaskList(for: intent, with: $0) }
    }

    public func resolveTasks(
        for intent: INDeleteTasksIntent,
        with completion: @escaping @Sendable ([INDeleteTasksTaskResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveTasks(for intent: INDeleteTasksIntent) async -> [INDeleteTasksTaskResolutionResult] {
        await awaitCompletion { resolveTasks(for: intent, with: $0) }
    }
}

/// The reply to `INDeleteTasksIntent`, with its result code.
@available(*, deprecated)
open class INDeleteTasksIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INDeleteTasksIntentResponseCode = .unspecified
    open var code: INDeleteTasksIntentResponseCode { _code }
    var _deletedTasks: [INTask]?
    open var deletedTasks: [INTask]? {
        get { _deletedTasks }
        set { _deletedTasks = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INDeleteTasksIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INDeleteTasksIntentResponse`.
@available(*, deprecated)
public enum INDeleteTasksIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// What a handler decided about a delete tasks task list parameter.
@available(*, deprecated)
open class INDeleteTasksTaskListResolutionResult: INTaskListResolutionResult, @unchecked Sendable {
    public convenience init(taskListResolutionResult: INTaskListResolutionResult) {
        self.init()
        outcome = taskListResolutionResult.outcome
        values = taskListResolutionResult.values
        reason = taskListResolutionResult.reason
    }

    open class func unsupported(forReason reason: INDeleteTasksTaskListUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a delete tasks task list value.
@available(*, deprecated)
public enum INDeleteTasksTaskListUnsupportedReason: Int, @unchecked Sendable {
    case noTaskListFound = 1
}

/// What a handler decided about a delete tasks task parameter.
@available(*, deprecated)
open class INDeleteTasksTaskResolutionResult: INTaskResolutionResult, @unchecked Sendable {
    public convenience init(taskResolutionResult: INTaskResolutionResult) {
        self.init()
        outcome = taskResolutionResult.outcome
        values = taskResolutionResult.values
        reason = taskResolutionResult.reason
    }

    open class func unsupported(forReason reason: INDeleteTasksTaskUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a delete tasks task value.
@available(*, deprecated)
public enum INDeleteTasksTaskUnsupportedReason: Int, @unchecked Sendable {
    case noTasksFound = 1
    case noTasksInApp = 2
}

/// An image note content, as intents carry it.
@available(*, deprecated)
open class INImageNoteContent: INNoteContent, @unchecked Sendable {
    var _image: INImage?
    open var image: INImage? { _image }

    public override init() {
        super.init()
    }

    public init(image: INImage) {
        super.init()
        self._image = image
    }
}

/// The possible location search type values.
@available(*, deprecated)
public enum INLocationSearchType: Int, @unchecked Sendable {
    case unknown = 0
    case byLocationTrigger = 1
}

/// What a handler decided about a location search type parameter.
@available(*, deprecated)
open class INLocationSearchTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedLocationSearchType: INLocationSearchType) -> Self {
        make(.success, [resolvedLocationSearchType])
    }

    open class func confirmationRequired(with locationSearchTypeToConfirm: INLocationSearchType) -> Self {
        make(.confirmationRequired, [locationSearchTypeToConfirm])
    }
}

/// A note, as intents carry it.
@available(*, deprecated)
open class INNote: NSObject, @unchecked Sendable {
    var _title: INSpeakableString!
    open var title: INSpeakableString { _title }
    var _contents: [INNoteContent] = []
    open var contents: [INNoteContent] { _contents }
    var _groupName: INSpeakableString?
    open var groupName: INSpeakableString? { _groupName }
    var _createdDateComponents: DateComponents?
    open var createdDateComponents: DateComponents? { _createdDateComponents }
    var _modifiedDateComponents: DateComponents?
    open var modifiedDateComponents: DateComponents? { _modifiedDateComponents }
    var _identifier: String?
    open var identifier: String? { _identifier }

    public override init() {
        super.init()
    }

    public init(
        title: INSpeakableString, contents: [INNoteContent], groupName: INSpeakableString?,
        createdDateComponents: DateComponents?, modifiedDateComponents: DateComponents?, identifier: String?
    ) {
        super.init()
        self._title = title
        self._contents = contents
        self._groupName = groupName
        self._createdDateComponents = createdDateComponents
        self._modifiedDateComponents = modifiedDateComponents
        self._identifier = identifier
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INNote else { return false }
        return _title == other._title
            && _contents == other._contents
            && _groupName == other._groupName
            && _createdDateComponents == other._createdDateComponents
            && _modifiedDateComponents == other._modifiedDateComponents
            && _identifier == other._identifier
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(_identifier)
        return hasher.finalize()
    }
}

/// A note content, as intents carry it.
@available(*, deprecated)
open class INNoteContent: NSObject, @unchecked Sendable {
    public override init() {
        super.init()
    }
}

/// What a handler decided about a note content parameter.
@available(*, deprecated)
open class INNoteContentResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedNoteContent: INNoteContent) -> Self {
        make(.success, [resolvedNoteContent])
    }

    open class func disambiguation(with noteContentsToDisambiguate: [INNoteContent]) -> Self {
        make(.disambiguation, noteContentsToDisambiguate)
    }

    open class func confirmationRequired(with noteContentToConfirm: INNoteContent?) -> Self {
        make(.confirmationRequired, noteContentToConfirm.map { [$0] } ?? [])
    }
}

/// The possible note content type values.
@available(*, deprecated)
public enum INNoteContentType: Int, @unchecked Sendable {
    case unknown = 0
    case text = 1
    case image = 2
}

/// What a handler decided about a note content type parameter.
@available(*, deprecated)
open class INNoteContentTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedNoteContentType: INNoteContentType) -> Self {
        make(.success, [resolvedNoteContentType])
    }

    open class func confirmationRequired(with noteContentTypeToConfirm: INNoteContentType) -> Self {
        make(.confirmationRequired, [noteContentTypeToConfirm])
    }
}

/// What a handler decided about a note parameter.
@available(*, deprecated)
open class INNoteResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedNote: INNote) -> Self {
        make(.success, [resolvedNote])
    }

    open class func disambiguation(with notesToDisambiguate: [INNote]) -> Self {
        make(.disambiguation, notesToDisambiguate)
    }

    open class func confirmationRequired(with noteToConfirm: INNote?) -> Self {
        make(.confirmationRequired, noteToConfirm.map { [$0] } ?? [])
    }
}

/// A notebook domain handling, as intents carry it.
@available(*, deprecated)
public protocol INNotebookDomainHandling:
    INAddTasksIntentHandling, INAppendToNoteIntentHandling, INCreateNoteIntentHandling, INCreateTaskListIntentHandling,
    INSearchForNotebookItemsIntentHandling, INSetTaskAttributeIntentHandling
{
}

/// The possible notebook item type values.
@available(*, deprecated)
public enum INNotebookItemType: Int, @unchecked Sendable {
    case unknown = 0
    case note = 1
    case taskList = 2
    case task = 3
}

/// What a handler decided about a notebook item type parameter.
@available(*, deprecated)
open class INNotebookItemTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    public static func disambiguation(with notebookItemTypesToDisambiguate: [INNotebookItemType]) -> Self {
        make(.disambiguation, notebookItemTypesToDisambiguate)
    }

    open class func success(with resolvedNotebookItemType: INNotebookItemType) -> Self {
        make(.success, [resolvedNotebookItemType])
    }

    open class func confirmationRequired(with notebookItemTypeToConfirm: INNotebookItemType) -> Self {
        make(.confirmationRequired, [notebookItemTypeToConfirm])
    }
}

/// The possible recurrence frequency values.
public enum INRecurrenceFrequency: Int, @unchecked Sendable {
    case unknown = 0
    case minute = 1
    case hourly = 2
    case daily = 3
    case weekly = 4
    case monthly = 5
    case yearly = 6
}

/// A recurrence rule, as intents carry it.
open class INRecurrenceRule: NSObject, @unchecked Sendable {
    open internal(set) var interval: Int = 0
    open internal(set) var frequency: INRecurrenceFrequency = .unknown
    open internal(set) var weeklyRecurrenceDays: INDayOfWeekOptions = []

    override init() {
        super.init()
    }

    public init(interval: Int, frequency: INRecurrenceFrequency) {
        super.init()
        self.interval = interval
        self.frequency = frequency
    }

    public init(interval: Int, frequency: INRecurrenceFrequency, weeklyRecurrenceDays: INDayOfWeekOptions = []) {
        super.init()
        self.interval = interval
        self.frequency = frequency
        self.weeklyRecurrenceDays = weeklyRecurrenceDays
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INRecurrenceRule else { return false }
        return interval == other.interval
            && frequency == other.frequency
            && weeklyRecurrenceDays == other.weeklyRecurrenceDays
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(interval)
        hasher.combine(frequency)
        hasher.combine(weeklyRecurrenceDays)
        return hasher.finalize()
    }
}

/// Asks the app to search for notebook items.
@available(*, deprecated)
open class INSearchForNotebookItemsIntent: INIntent, @unchecked Sendable {
    var _title: INSpeakableString?
    open var title: INSpeakableString? { _title }
    var _content: String?
    open var content: String? { _content }
    var _itemType: INNotebookItemType = .unknown
    open var itemType: INNotebookItemType { _itemType }
    var _status: INTaskStatus = .unknown
    open var status: INTaskStatus { _status }
    var _location: CLPlacemark?
    open var location: CLPlacemark? { _location }
    var _locationSearchType: INLocationSearchType = .unknown
    open var locationSearchType: INLocationSearchType { _locationSearchType }
    var _dateTime: INDateComponentsRange?
    open var dateTime: INDateComponentsRange? { _dateTime }
    var _dateSearchType: INDateSearchType = .unknown
    open var dateSearchType: INDateSearchType { _dateSearchType }
    var _temporalEventTriggerTypes: INTemporalEventTriggerTypeOptions = []
    open var temporalEventTriggerTypes: INTemporalEventTriggerTypeOptions { _temporalEventTriggerTypes }
    var _taskPriority: INTaskPriority = .unknown
    open var taskPriority: INTaskPriority { _taskPriority }
    var _notebookItemIdentifier: String?
    open var notebookItemIdentifier: String? { _notebookItemIdentifier }

    public override init() {
        super.init()
    }

    public init(
        title: INSpeakableString?, content: String?, itemType: INNotebookItemType, status: INTaskStatus,
        location: CLPlacemark?, locationSearchType: INLocationSearchType, dateTime: INDateComponentsRange?,
        dateSearchType: INDateSearchType, temporalEventTriggerTypes: INTemporalEventTriggerTypeOptions = [],
        taskPriority: INTaskPriority, notebookItemIdentifier: String?
    ) {
        super.init()
        self._title = title
        self._content = content
        self._itemType = itemType
        self._status = status
        self._location = location
        self._locationSearchType = locationSearchType
        self._dateTime = dateTime
        self._dateSearchType = dateSearchType
        self._temporalEventTriggerTypes = temporalEventTriggerTypes
        self._taskPriority = taskPriority
        self._notebookItemIdentifier = notebookItemIdentifier
    }

    public init(
        title: INSpeakableString?, content: String?, itemType: INNotebookItemType, status: INTaskStatus,
        location: CLPlacemark?, locationSearchType: INLocationSearchType, dateTime: INDateComponentsRange?,
        dateSearchType: INDateSearchType
    ) {
        super.init()
        self._title = title
        self._content = content
        self._itemType = itemType
        self._status = status
        self._location = location
        self._locationSearchType = locationSearchType
        self._dateTime = dateTime
        self._dateSearchType = dateSearchType
    }

    public init(
        title: INSpeakableString?, content: String?, itemType: INNotebookItemType, status: INTaskStatus,
        location: CLPlacemark?, locationSearchType: INLocationSearchType, dateTime: INDateComponentsRange?,
        dateSearchType: INDateSearchType, notebookItemIdentifier: String?
    ) {
        super.init()
        self._title = title
        self._content = content
        self._itemType = itemType
        self._status = status
        self._location = location
        self._locationSearchType = locationSearchType
        self._dateTime = dateTime
        self._dateSearchType = dateSearchType
        self._notebookItemIdentifier = notebookItemIdentifier
    }
}

/// Handles `INSearchForNotebookItemsIntent`.
@available(*, deprecated)
public protocol INSearchForNotebookItemsIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSearchForNotebookItemsIntent,
        completion: @escaping @Sendable (INSearchForNotebookItemsIntentResponse) -> Void
    )
    func handle(intent: INSearchForNotebookItemsIntent) async -> INSearchForNotebookItemsIntentResponse
    func confirm(
        intent: INSearchForNotebookItemsIntent,
        completion: @escaping @Sendable (INSearchForNotebookItemsIntentResponse) -> Void
    )
    func confirm(intent: INSearchForNotebookItemsIntent) async -> INSearchForNotebookItemsIntentResponse
    func resolveTitle(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveTitle(for intent: INSearchForNotebookItemsIntent) async -> INSpeakableStringResolutionResult
    func resolveContent(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    )
    func resolveContent(for intent: INSearchForNotebookItemsIntent) async -> INStringResolutionResult
    func resolveItemType(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INNotebookItemTypeResolutionResult) -> Void
    )
    func resolveItemType(for intent: INSearchForNotebookItemsIntent) async -> INNotebookItemTypeResolutionResult
    func resolveStatus(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INTaskStatusResolutionResult) -> Void
    )
    func resolveStatus(for intent: INSearchForNotebookItemsIntent) async -> INTaskStatusResolutionResult
    func resolveLocation(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    )
    func resolveLocation(for intent: INSearchForNotebookItemsIntent) async -> INPlacemarkResolutionResult
    func resolveLocationSearchType(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INLocationSearchTypeResolutionResult) -> Void
    )
    func resolveLocationSearchType(
        for intent: INSearchForNotebookItemsIntent
    ) async -> INLocationSearchTypeResolutionResult
    func resolveDateTime(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveDateTime(for intent: INSearchForNotebookItemsIntent) async -> INDateComponentsRangeResolutionResult
    func resolveDateSearchType(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INDateSearchTypeResolutionResult) -> Void
    )
    func resolveDateSearchType(for intent: INSearchForNotebookItemsIntent) async -> INDateSearchTypeResolutionResult
    func resolveTemporalEventTriggerTypes(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INTemporalEventTriggerTypeOptionsResolutionResult) -> Void
    )
    func resolveTemporalEventTriggerTypes(
        for intent: INSearchForNotebookItemsIntent
    ) async -> INTemporalEventTriggerTypeOptionsResolutionResult
    func resolveTaskPriority(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INTaskPriorityResolutionResult) -> Void
    )
    func resolveTaskPriority(for intent: INSearchForNotebookItemsIntent) async -> INTaskPriorityResolutionResult
}

@available(*, deprecated)
extension INSearchForNotebookItemsIntentHandling {
    public func handle(intent: INSearchForNotebookItemsIntent) async -> INSearchForNotebookItemsIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSearchForNotebookItemsIntent,
        completion: @escaping @Sendable (INSearchForNotebookItemsIntentResponse) -> Void
    ) {
        completion(INSearchForNotebookItemsIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSearchForNotebookItemsIntent) async -> INSearchForNotebookItemsIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveTitle(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTitle(for intent: INSearchForNotebookItemsIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveTitle(for: intent, with: $0) }
    }

    public func resolveContent(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveContent(for intent: INSearchForNotebookItemsIntent) async -> INStringResolutionResult {
        await awaitCompletion { resolveContent(for: intent, with: $0) }
    }

    public func resolveItemType(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INNotebookItemTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveItemType(
        for intent: INSearchForNotebookItemsIntent
    ) async -> INNotebookItemTypeResolutionResult
    {
        await awaitCompletion { resolveItemType(for: intent, with: $0) }
    }

    public func resolveStatus(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INTaskStatusResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveStatus(for intent: INSearchForNotebookItemsIntent) async -> INTaskStatusResolutionResult {
        await awaitCompletion { resolveStatus(for: intent, with: $0) }
    }

    public func resolveLocation(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INPlacemarkResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveLocation(for intent: INSearchForNotebookItemsIntent) async -> INPlacemarkResolutionResult {
        await awaitCompletion { resolveLocation(for: intent, with: $0) }
    }

    public func resolveLocationSearchType(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INLocationSearchTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveLocationSearchType(
        for intent: INSearchForNotebookItemsIntent
    ) async -> INLocationSearchTypeResolutionResult
    {
        await awaitCompletion { resolveLocationSearchType(for: intent, with: $0) }
    }

    public func resolveDateTime(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDateTime(
        for intent: INSearchForNotebookItemsIntent
    ) async -> INDateComponentsRangeResolutionResult
    {
        await awaitCompletion { resolveDateTime(for: intent, with: $0) }
    }

    public func resolveDateSearchType(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INDateSearchTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveDateSearchType(
        for intent: INSearchForNotebookItemsIntent
    ) async -> INDateSearchTypeResolutionResult
    {
        await awaitCompletion { resolveDateSearchType(for: intent, with: $0) }
    }

    public func resolveTemporalEventTriggerTypes(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INTemporalEventTriggerTypeOptionsResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTemporalEventTriggerTypes(
        for intent: INSearchForNotebookItemsIntent
    ) async -> INTemporalEventTriggerTypeOptionsResolutionResult
    {
        await awaitCompletion { resolveTemporalEventTriggerTypes(for: intent, with: $0) }
    }

    public func resolveTaskPriority(
        for intent: INSearchForNotebookItemsIntent,
        with completion: @escaping @Sendable (INTaskPriorityResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTaskPriority(
        for intent: INSearchForNotebookItemsIntent
    ) async -> INTaskPriorityResolutionResult
    {
        await awaitCompletion { resolveTaskPriority(for: intent, with: $0) }
    }
}

/// The reply to `INSearchForNotebookItemsIntent`, with its result code.
@available(*, deprecated)
open class INSearchForNotebookItemsIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSearchForNotebookItemsIntentResponseCode = .unspecified
    open var code: INSearchForNotebookItemsIntentResponseCode { _code }
    var _notes: [INNote]?
    open var notes: [INNote]? {
        get { _notes }
        set { _notes = newValue }
    }
    var _taskLists: [INTaskList]?
    open var taskLists: [INTaskList]? {
        get { _taskLists }
        set { _taskLists = newValue }
    }
    var _tasks: [INTask]?
    open var tasks: [INTask]? {
        get { _tasks }
        set { _tasks = newValue }
    }
    var _sortType: INSortType = .unknown
    open var sortType: INSortType {
        get { _sortType }
        set { _sortType = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INSearchForNotebookItemsIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSearchForNotebookItemsIntentResponse`.
@available(*, deprecated)
public enum INSearchForNotebookItemsIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// Asks the app to set task attribute.
@available(*, deprecated)
open class INSetTaskAttributeIntent: INIntent, @unchecked Sendable {
    var _targetTask: INTask?
    open var targetTask: INTask? { _targetTask }
    var _taskTitle: INSpeakableString?
    open var taskTitle: INSpeakableString? { _taskTitle }
    var _status: INTaskStatus = .unknown
    open var status: INTaskStatus { _status }
    var _priority: INTaskPriority = .unknown
    open var priority: INTaskPriority { _priority }
    var _spatialEventTrigger: INSpatialEventTrigger?
    open var spatialEventTrigger: INSpatialEventTrigger? { _spatialEventTrigger }
    var _temporalEventTrigger: INTemporalEventTrigger?
    open var temporalEventTrigger: INTemporalEventTrigger? { _temporalEventTrigger }

    public override init() {
        super.init()
    }

    public init(
        targetTask: INTask?, taskTitle: INSpeakableString?, status: INTaskStatus, priority: INTaskPriority,
        spatialEventTrigger: INSpatialEventTrigger?, temporalEventTrigger: INTemporalEventTrigger?
    ) {
        super.init()
        self._targetTask = targetTask
        self._taskTitle = taskTitle
        self._status = status
        self._priority = priority
        self._spatialEventTrigger = spatialEventTrigger
        self._temporalEventTrigger = temporalEventTrigger
    }

    public init(
        targetTask: INTask?, status: INTaskStatus, spatialEventTrigger: INSpatialEventTrigger?,
        temporalEventTrigger: INTemporalEventTrigger?
    ) {
        super.init()
        self._targetTask = targetTask
        self._status = status
        self._spatialEventTrigger = spatialEventTrigger
        self._temporalEventTrigger = temporalEventTrigger
    }
}

/// Handles `INSetTaskAttributeIntent`.
@available(*, deprecated)
public protocol INSetTaskAttributeIntentHandling: NSObjectProtocol {
    func handle(
        intent: INSetTaskAttributeIntent, completion: @escaping @Sendable (INSetTaskAttributeIntentResponse) -> Void
    )
    func handle(intent: INSetTaskAttributeIntent) async -> INSetTaskAttributeIntentResponse
    func confirm(
        intent: INSetTaskAttributeIntent, completion: @escaping @Sendable (INSetTaskAttributeIntentResponse) -> Void
    )
    func confirm(intent: INSetTaskAttributeIntent) async -> INSetTaskAttributeIntentResponse
    func resolveTargetTask(
        for intent: INSetTaskAttributeIntent, with completion: @escaping @Sendable (INTaskResolutionResult) -> Void
    )
    func resolveTargetTask(for intent: INSetTaskAttributeIntent) async -> INTaskResolutionResult
    func resolveTaskTitle(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveTaskTitle(for intent: INSetTaskAttributeIntent) async -> INSpeakableStringResolutionResult
    func resolveStatus(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INTaskStatusResolutionResult) -> Void
    )
    func resolveStatus(for intent: INSetTaskAttributeIntent) async -> INTaskStatusResolutionResult
    func resolvePriority(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INTaskPriorityResolutionResult) -> Void
    )
    func resolvePriority(for intent: INSetTaskAttributeIntent) async -> INTaskPriorityResolutionResult
    func resolveSpatialEventTrigger(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INSpatialEventTriggerResolutionResult) -> Void
    )
    func resolveSpatialEventTrigger(for intent: INSetTaskAttributeIntent) async -> INSpatialEventTriggerResolutionResult
    func resolveTemporalEventTrigger(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INTemporalEventTriggerResolutionResult) -> Void
    )
    func resolveTemporalEventTrigger(
        for intent: INSetTaskAttributeIntent
    ) async -> INTemporalEventTriggerResolutionResult
    func resolveTemporalEventTrigger(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INSetTaskAttributeTemporalEventTriggerResolutionResult) -> Void
    )
    func resolveTemporalEventTrigger(
        for intent: INSetTaskAttributeIntent
    ) async -> INSetTaskAttributeTemporalEventTriggerResolutionResult
}

@available(*, deprecated)
extension INSetTaskAttributeIntentHandling {
    public func handle(intent: INSetTaskAttributeIntent) async -> INSetTaskAttributeIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSetTaskAttributeIntent, completion: @escaping @Sendable (INSetTaskAttributeIntentResponse) -> Void
    ) {
        completion(INSetTaskAttributeIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSetTaskAttributeIntent) async -> INSetTaskAttributeIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveTargetTask(
        for intent: INSetTaskAttributeIntent, with completion: @escaping @Sendable (INTaskResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTargetTask(for intent: INSetTaskAttributeIntent) async -> INTaskResolutionResult {
        await awaitCompletion { resolveTargetTask(for: intent, with: $0) }
    }

    public func resolveTaskTitle(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTaskTitle(for intent: INSetTaskAttributeIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveTaskTitle(for: intent, with: $0) }
    }

    public func resolveStatus(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INTaskStatusResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveStatus(for intent: INSetTaskAttributeIntent) async -> INTaskStatusResolutionResult {
        await awaitCompletion { resolveStatus(for: intent, with: $0) }
    }

    public func resolvePriority(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INTaskPriorityResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolvePriority(for intent: INSetTaskAttributeIntent) async -> INTaskPriorityResolutionResult {
        await awaitCompletion { resolvePriority(for: intent, with: $0) }
    }

    public func resolveSpatialEventTrigger(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INSpatialEventTriggerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveSpatialEventTrigger(
        for intent: INSetTaskAttributeIntent
    ) async -> INSpatialEventTriggerResolutionResult
    {
        await awaitCompletion { resolveSpatialEventTrigger(for: intent, with: $0) }
    }

    public func resolveTemporalEventTrigger(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INTemporalEventTriggerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTemporalEventTrigger(
        for intent: INSetTaskAttributeIntent
    ) async -> INTemporalEventTriggerResolutionResult
    {
        await awaitCompletion { resolveTemporalEventTrigger(for: intent, with: $0) }
    }

    public func resolveTemporalEventTrigger(
        for intent: INSetTaskAttributeIntent,
        with completion: @escaping @Sendable (INSetTaskAttributeTemporalEventTriggerResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveTemporalEventTrigger(
        for intent: INSetTaskAttributeIntent
    ) async -> INSetTaskAttributeTemporalEventTriggerResolutionResult
    {
        await awaitCompletion { resolveTemporalEventTrigger(for: intent, with: $0) }
    }
}

/// The reply to `INSetTaskAttributeIntent`, with its result code.
@available(*, deprecated)
open class INSetTaskAttributeIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSetTaskAttributeIntentResponseCode = .unspecified
    open var code: INSetTaskAttributeIntentResponseCode { _code }
    var _modifiedTask: INTask?
    open var modifiedTask: INTask? {
        get { _modifiedTask }
        set { _modifiedTask = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INSetTaskAttributeIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSetTaskAttributeIntentResponse`.
@available(*, deprecated)
public enum INSetTaskAttributeIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// What a handler decided about a set task attribute temporal event trigger parameter.
@available(*, deprecated)
open class INSetTaskAttributeTemporalEventTriggerResolutionResult: INTemporalEventTriggerResolutionResult, @unchecked Sendable {
    public convenience init(temporalEventTriggerResolutionResult: INTemporalEventTriggerResolutionResult) {
        self.init()
        outcome = temporalEventTriggerResolutionResult.outcome
        values = temporalEventTriggerResolutionResult.values
        reason = temporalEventTriggerResolutionResult.reason
    }

    open class func unsupported(forReason reason: INSetTaskAttributeTemporalEventTriggerUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a set task attribute temporal event trigger value.
@available(*, deprecated)
public enum INSetTaskAttributeTemporalEventTriggerUnsupportedReason: Int, @unchecked Sendable {
    case timeInPast = 1
    case invalidRecurrence = 2
}

/// Asks the app to snooze tasks.
@available(*, deprecated)
open class INSnoozeTasksIntent: INIntent, @unchecked Sendable {
    public final internal(set) var all: Bool?
    var _tasks: [INTask]?
    open var tasks: [INTask]? { _tasks }
    var _nextTriggerTime: INDateComponentsRange?
    open var nextTriggerTime: INDateComponentsRange? { _nextTriggerTime }

    public override init() {
        super.init()
    }

    public init(tasks: [INTask]? = nil, nextTriggerTime: INDateComponentsRange? = nil, all: Bool? = nil) {
        super.init()
        self._tasks = tasks
        self._nextTriggerTime = nextTriggerTime
        self.all = all
    }
}

/// Handles `INSnoozeTasksIntent`.
@available(*, deprecated)
public protocol INSnoozeTasksIntentHandling: NSObjectProtocol {
    func handle(intent: INSnoozeTasksIntent, completion: @escaping @Sendable (INSnoozeTasksIntentResponse) -> Void)
    func handle(intent: INSnoozeTasksIntent) async -> INSnoozeTasksIntentResponse
    func confirm(intent: INSnoozeTasksIntent, completion: @escaping @Sendable (INSnoozeTasksIntentResponse) -> Void)
    func confirm(intent: INSnoozeTasksIntent) async -> INSnoozeTasksIntentResponse
    func resolveTasks(
        for intent: INSnoozeTasksIntent,
        with completion: @escaping @Sendable ([INSnoozeTasksTaskResolutionResult]) -> Void
    )
    func resolveTasks(for intent: INSnoozeTasksIntent) async -> [INSnoozeTasksTaskResolutionResult]
    func resolveNextTriggerTime(
        for intent: INSnoozeTasksIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    )
    func resolveNextTriggerTime(for intent: INSnoozeTasksIntent) async -> INDateComponentsRangeResolutionResult
}

@available(*, deprecated)
extension INSnoozeTasksIntentHandling {
    public func handle(intent: INSnoozeTasksIntent) async -> INSnoozeTasksIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INSnoozeTasksIntent, completion: @escaping @Sendable (INSnoozeTasksIntentResponse) -> Void
    ) {
        completion(INSnoozeTasksIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INSnoozeTasksIntent) async -> INSnoozeTasksIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveTasks(
        for intent: INSnoozeTasksIntent,
        with completion: @escaping @Sendable ([INSnoozeTasksTaskResolutionResult]) -> Void
    ) {
        completion([])
    }

    public func resolveTasks(for intent: INSnoozeTasksIntent) async -> [INSnoozeTasksTaskResolutionResult] {
        await awaitCompletion { resolveTasks(for: intent, with: $0) }
    }

    public func resolveNextTriggerTime(
        for intent: INSnoozeTasksIntent,
        with completion: @escaping @Sendable (INDateComponentsRangeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveNextTriggerTime(for intent: INSnoozeTasksIntent) async -> INDateComponentsRangeResolutionResult {
        await awaitCompletion { resolveNextTriggerTime(for: intent, with: $0) }
    }
}

/// The reply to `INSnoozeTasksIntent`, with its result code.
@available(*, deprecated)
open class INSnoozeTasksIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INSnoozeTasksIntentResponseCode = .unspecified
    open var code: INSnoozeTasksIntentResponseCode { _code }
    var _snoozedTasks: [INTask]?
    open var snoozedTasks: [INTask]? {
        get { _snoozedTasks }
        set { _snoozedTasks = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INSnoozeTasksIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INSnoozeTasksIntentResponse`.
@available(*, deprecated)
public enum INSnoozeTasksIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

/// What a handler decided about a snooze tasks task parameter.
@available(*, deprecated)
open class INSnoozeTasksTaskResolutionResult: INTaskResolutionResult, @unchecked Sendable {
    public convenience init(taskResolutionResult: INTaskResolutionResult) {
        self.init()
        outcome = taskResolutionResult.outcome
        values = taskResolutionResult.values
        reason = taskResolutionResult.reason
    }

    open class func unsupported(forReason reason: INSnoozeTasksTaskUnsupportedReason) -> Self {
        make(.unsupported, reason: reason.rawValue)
    }
}

/// Why a handler can't take a snooze tasks task value.
@available(*, deprecated)
public enum INSnoozeTasksTaskUnsupportedReason: Int, @unchecked Sendable {
    case noTasksFound = 1
}

/// The possible sort type values.
@available(*, deprecated)
public enum INSortType: Int, @unchecked Sendable {
    case unknown = 0
    case asIs = 1
    case byDate = 2
}

/// The possible spatial event values.
public enum INSpatialEvent: Int, @unchecked Sendable {
    case unknown = 0
    case arrive = 1
    case depart = 2
}

/// A spatial event trigger, as intents carry it.
open class INSpatialEventTrigger: NSObject, @unchecked Sendable {
    var _placemark: CLPlacemark!
    open var placemark: CLPlacemark { _placemark }
    open internal(set) var event: INSpatialEvent = .unknown

    public override init() {
        super.init()
    }

    public init(placemark: CLPlacemark, event: INSpatialEvent) {
        super.init()
        self._placemark = placemark
        self.event = event
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INSpatialEventTrigger else { return false }
        return _placemark == other._placemark
            && event == other.event
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(event)
        return hasher.finalize()
    }
}

/// What a handler decided about a spatial event trigger parameter.
open class INSpatialEventTriggerResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedSpatialEventTrigger: INSpatialEventTrigger) -> Self {
        make(.success, [resolvedSpatialEventTrigger])
    }

    open class func disambiguation(with spatialEventTriggersToDisambiguate: [INSpatialEventTrigger]) -> Self {
        make(.disambiguation, spatialEventTriggersToDisambiguate)
    }

    open class func confirmationRequired(with spatialEventTriggerToConfirm: INSpatialEventTrigger?) -> Self {
        make(.confirmationRequired, spatialEventTriggerToConfirm.map { [$0] } ?? [])
    }
}

/// A task, as intents carry it.
@available(*, deprecated)
open class INTask: NSObject, @unchecked Sendable {
    var _title: INSpeakableString!
    open var title: INSpeakableString { _title }
    var _status: INTaskStatus = .unknown
    open var status: INTaskStatus { _status }
    var _spatialEventTrigger: INSpatialEventTrigger?
    open var spatialEventTrigger: INSpatialEventTrigger? { _spatialEventTrigger }
    var _temporalEventTrigger: INTemporalEventTrigger?
    open var temporalEventTrigger: INTemporalEventTrigger? { _temporalEventTrigger }
    var _createdDateComponents: DateComponents?
    open var createdDateComponents: DateComponents? { _createdDateComponents }
    var _modifiedDateComponents: DateComponents?
    open var modifiedDateComponents: DateComponents? { _modifiedDateComponents }
    var _identifier: String?
    open var identifier: String? { _identifier }
    var _taskType: INTaskType = .unknown
    open var taskType: INTaskType { _taskType }
    var _priority: INTaskPriority = .unknown
    open var priority: INTaskPriority { _priority }

    public override init() {
        super.init()
    }

    public init(
        title: INSpeakableString, status: INTaskStatus, taskType: INTaskType,
        spatialEventTrigger: INSpatialEventTrigger?, temporalEventTrigger: INTemporalEventTrigger?,
        createdDateComponents: DateComponents?, modifiedDateComponents: DateComponents?, identifier: String?,
        priority: INTaskPriority
    ) {
        super.init()
        self._title = title
        self._status = status
        self._taskType = taskType
        self._spatialEventTrigger = spatialEventTrigger
        self._temporalEventTrigger = temporalEventTrigger
        self._createdDateComponents = createdDateComponents
        self._modifiedDateComponents = modifiedDateComponents
        self._identifier = identifier
        self._priority = priority
    }

    public init(
        title: INSpeakableString, status: INTaskStatus, taskType: INTaskType,
        spatialEventTrigger: INSpatialEventTrigger?, temporalEventTrigger: INTemporalEventTrigger?,
        createdDateComponents: DateComponents?, modifiedDateComponents: DateComponents?, identifier: String?
    ) {
        super.init()
        self._title = title
        self._status = status
        self._taskType = taskType
        self._spatialEventTrigger = spatialEventTrigger
        self._temporalEventTrigger = temporalEventTrigger
        self._createdDateComponents = createdDateComponents
        self._modifiedDateComponents = modifiedDateComponents
        self._identifier = identifier
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INTask else { return false }
        return _title == other._title
            && _status == other._status
            && _spatialEventTrigger == other._spatialEventTrigger
            && _temporalEventTrigger == other._temporalEventTrigger
            && _createdDateComponents == other._createdDateComponents
            && _modifiedDateComponents == other._modifiedDateComponents
            && _identifier == other._identifier
            && _taskType == other._taskType
            && _priority == other._priority
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(_status)
        hasher.combine(_identifier)
        hasher.combine(_taskType)
        hasher.combine(_priority)
        return hasher.finalize()
    }
}

/// A task list, as intents carry it.
@available(*, deprecated)
open class INTaskList: NSObject, @unchecked Sendable {
    var _title: INSpeakableString!
    open var title: INSpeakableString { _title }
    var _tasks: [INTask] = []
    open var tasks: [INTask] { _tasks }
    var _groupName: INSpeakableString?
    open var groupName: INSpeakableString? { _groupName }
    var _createdDateComponents: DateComponents?
    open var createdDateComponents: DateComponents? { _createdDateComponents }
    var _modifiedDateComponents: DateComponents?
    open var modifiedDateComponents: DateComponents? { _modifiedDateComponents }
    var _identifier: String?
    open var identifier: String? { _identifier }

    public override init() {
        super.init()
    }

    public init(
        title: INSpeakableString, tasks: [INTask], groupName: INSpeakableString?,
        createdDateComponents: DateComponents?, modifiedDateComponents: DateComponents?, identifier: String?
    ) {
        super.init()
        self._title = title
        self._tasks = tasks
        self._groupName = groupName
        self._createdDateComponents = createdDateComponents
        self._modifiedDateComponents = modifiedDateComponents
        self._identifier = identifier
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INTaskList else { return false }
        return _title == other._title
            && _tasks == other._tasks
            && _groupName == other._groupName
            && _createdDateComponents == other._createdDateComponents
            && _modifiedDateComponents == other._modifiedDateComponents
            && _identifier == other._identifier
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(_identifier)
        return hasher.finalize()
    }
}

/// What a handler decided about a task list parameter.
@available(*, deprecated)
open class INTaskListResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedTaskList: INTaskList) -> Self {
        make(.success, [resolvedTaskList])
    }

    open class func disambiguation(with taskListsToDisambiguate: [INTaskList]) -> Self {
        make(.disambiguation, taskListsToDisambiguate)
    }

    open class func confirmationRequired(with taskListToConfirm: INTaskList?) -> Self {
        make(.confirmationRequired, taskListToConfirm.map { [$0] } ?? [])
    }
}

/// The possible task priority values.
@available(*, deprecated)
public enum INTaskPriority: Int, @unchecked Sendable {
    case unknown = 0
    case notFlagged = 1
    case flagged = 2
}

/// What a handler decided about a task priority parameter.
@available(*, deprecated)
open class INTaskPriorityResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedTaskPriority: INTaskPriority) -> Self {
        make(.success, [resolvedTaskPriority])
    }

    open class func confirmationRequired(with taskPriorityToConfirm: INTaskPriority) -> Self {
        make(.confirmationRequired, [taskPriorityToConfirm])
    }
}

/// What a handler decided about a task parameter.
@available(*, deprecated)
open class INTaskResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedTask: INTask) -> Self {
        make(.success, [resolvedTask])
    }

    open class func disambiguation(with tasksToDisambiguate: [INTask]) -> Self {
        make(.disambiguation, tasksToDisambiguate)
    }

    open class func confirmationRequired(with taskToConfirm: INTask?) -> Self {
        make(.confirmationRequired, taskToConfirm.map { [$0] } ?? [])
    }
}

/// The possible task status values.
@available(*, deprecated)
public enum INTaskStatus: Int, @unchecked Sendable {
    case unknown = 0
    case notCompleted = 1
    case completed = 2
}

/// What a handler decided about a task status parameter.
@available(*, deprecated)
open class INTaskStatusResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedTaskStatus: INTaskStatus) -> Self {
        make(.success, [resolvedTaskStatus])
    }

    open class func confirmationRequired(with taskStatusToConfirm: INTaskStatus) -> Self {
        make(.confirmationRequired, [taskStatusToConfirm])
    }
}

/// The possible task type values.
@available(*, deprecated)
public enum INTaskType: Int, @unchecked Sendable {
    case unknown = 0
    case notCompletable = 1
    case completable = 2
}

/// A temporal event trigger, as intents carry it.
open class INTemporalEventTrigger: NSObject, @unchecked Sendable {
    var _dateComponentsRange: INDateComponentsRange!
    open var dateComponentsRange: INDateComponentsRange { _dateComponentsRange }

    public override init() {
        super.init()
    }

    public init(dateComponentsRange: INDateComponentsRange) {
        super.init()
        self._dateComponentsRange = dateComponentsRange
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INTemporalEventTrigger else { return false }
        return _dateComponentsRange == other._dateComponentsRange
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine("INTemporalEventTrigger")
        return hasher.finalize()
    }
}

/// What a handler decided about a temporal event trigger parameter.
open class INTemporalEventTriggerResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedTemporalEventTrigger: INTemporalEventTrigger) -> Self {
        make(.success, [resolvedTemporalEventTrigger])
    }

    open class func disambiguation(with temporalEventTriggersToDisambiguate: [INTemporalEventTrigger]) -> Self {
        make(.disambiguation, temporalEventTriggersToDisambiguate)
    }

    open class func confirmationRequired(with temporalEventTriggerToConfirm: INTemporalEventTrigger?) -> Self {
        make(.confirmationRequired, temporalEventTriggerToConfirm.map { [$0] } ?? [])
    }
}

/// A set of temporal event trigger type options.
@available(*, deprecated)
public struct INTemporalEventTriggerTypeOptions: OptionSet, Hashable, @unchecked Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static var notScheduled: INTemporalEventTriggerTypeOptions { INTemporalEventTriggerTypeOptions(rawValue: 1) }
    public static var scheduledNonRecurring: INTemporalEventTriggerTypeOptions { INTemporalEventTriggerTypeOptions(
        rawValue: 2
    ) }
    public static var scheduledRecurring: INTemporalEventTriggerTypeOptions { INTemporalEventTriggerTypeOptions(
        rawValue: 4
    ) }
}

/// What a handler decided about a temporal event trigger type options parameter.
@available(*, deprecated)
open class INTemporalEventTriggerTypeOptionsResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(
        with resolvedTemporalEventTriggerTypeOptions: INTemporalEventTriggerTypeOptions = []
    ) -> Self
    {
        make(.success, [resolvedTemporalEventTriggerTypeOptions])
    }

    open class func confirmationRequired(
        with temporalEventTriggerTypeOptionsToConfirm: INTemporalEventTriggerTypeOptions = []
    ) -> Self
    {
        make(.confirmationRequired, [temporalEventTriggerTypeOptionsToConfirm])
    }
}

/// A text note content, as intents carry it.
@available(*, deprecated)
open class INTextNoteContent: INNoteContent, @unchecked Sendable {
    var _text: String?
    open var text: String? { _text }

    public override init() {
        super.init()
    }

    public init(text: String) {
        super.init()
        self._text = text
    }
}
