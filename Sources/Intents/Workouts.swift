// SiriKit's workouts domain: starting, pausing, resuming, ending and cancelling workouts.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation

/// Asks the app to cancel workout.
open class INCancelWorkoutIntent: INIntent, @unchecked Sendable {
    open internal(set) var workoutName: INSpeakableString?

    public override init() {
        super.init()
    }

    public init(workoutName: INSpeakableString?) {
        super.init()
        self.workoutName = workoutName
    }
}

/// Handles `INCancelWorkoutIntent`.
public protocol INCancelWorkoutIntentHandling: NSObjectProtocol {
    func handle(intent: INCancelWorkoutIntent, completion: @escaping @Sendable (INCancelWorkoutIntentResponse) -> Void)
    func handle(intent: INCancelWorkoutIntent) async -> INCancelWorkoutIntentResponse
    func confirm(intent: INCancelWorkoutIntent, completion: @escaping @Sendable (INCancelWorkoutIntentResponse) -> Void)
    func confirm(intent: INCancelWorkoutIntent) async -> INCancelWorkoutIntentResponse
    func resolveWorkoutName(
        for intent: INCancelWorkoutIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveWorkoutName(for intent: INCancelWorkoutIntent) async -> INSpeakableStringResolutionResult
}

extension INCancelWorkoutIntentHandling {
    public func handle(intent: INCancelWorkoutIntent) async -> INCancelWorkoutIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INCancelWorkoutIntent, completion: @escaping @Sendable (INCancelWorkoutIntentResponse) -> Void
    ) {
        completion(INCancelWorkoutIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INCancelWorkoutIntent) async -> INCancelWorkoutIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveWorkoutName(
        for intent: INCancelWorkoutIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveWorkoutName(for intent: INCancelWorkoutIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveWorkoutName(for: intent, with: $0) }
    }
}

/// The reply to `INCancelWorkoutIntent`, with its result code.
open class INCancelWorkoutIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INCancelWorkoutIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INCancelWorkoutIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INCancelWorkoutIntentResponse`.
public enum INCancelWorkoutIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureNoMatchingWorkout = 5
    case handleInApp = 6
    case success = 7
}

/// Asks the app to end workout.
open class INEndWorkoutIntent: INIntent, @unchecked Sendable {
    open internal(set) var workoutName: INSpeakableString?

    public override init() {
        super.init()
    }

    public init(workoutName: INSpeakableString?) {
        super.init()
        self.workoutName = workoutName
    }
}

/// Handles `INEndWorkoutIntent`.
public protocol INEndWorkoutIntentHandling: NSObjectProtocol {
    func handle(intent: INEndWorkoutIntent, completion: @escaping @Sendable (INEndWorkoutIntentResponse) -> Void)
    func handle(intent: INEndWorkoutIntent) async -> INEndWorkoutIntentResponse
    func confirm(intent: INEndWorkoutIntent, completion: @escaping @Sendable (INEndWorkoutIntentResponse) -> Void)
    func confirm(intent: INEndWorkoutIntent) async -> INEndWorkoutIntentResponse
    func resolveWorkoutName(
        for intent: INEndWorkoutIntent, with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveWorkoutName(for intent: INEndWorkoutIntent) async -> INSpeakableStringResolutionResult
}

extension INEndWorkoutIntentHandling {
    public func handle(intent: INEndWorkoutIntent) async -> INEndWorkoutIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INEndWorkoutIntent, completion: @escaping @Sendable (INEndWorkoutIntentResponse) -> Void
    ) {
        completion(INEndWorkoutIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INEndWorkoutIntent) async -> INEndWorkoutIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveWorkoutName(
        for intent: INEndWorkoutIntent, with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveWorkoutName(for intent: INEndWorkoutIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveWorkoutName(for: intent, with: $0) }
    }
}

/// The reply to `INEndWorkoutIntent`, with its result code.
open class INEndWorkoutIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INEndWorkoutIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INEndWorkoutIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INEndWorkoutIntentResponse`.
public enum INEndWorkoutIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureNoMatchingWorkout = 5
    case handleInApp = 6
    case success = 7
}

/// Asks the app to pause workout.
open class INPauseWorkoutIntent: INIntent, @unchecked Sendable {
    open internal(set) var workoutName: INSpeakableString?

    public override init() {
        super.init()
    }

    public init(workoutName: INSpeakableString?) {
        super.init()
        self.workoutName = workoutName
    }
}

/// Handles `INPauseWorkoutIntent`.
public protocol INPauseWorkoutIntentHandling: NSObjectProtocol {
    func handle(intent: INPauseWorkoutIntent, completion: @escaping @Sendable (INPauseWorkoutIntentResponse) -> Void)
    func handle(intent: INPauseWorkoutIntent) async -> INPauseWorkoutIntentResponse
    func confirm(intent: INPauseWorkoutIntent, completion: @escaping @Sendable (INPauseWorkoutIntentResponse) -> Void)
    func confirm(intent: INPauseWorkoutIntent) async -> INPauseWorkoutIntentResponse
    func resolveWorkoutName(
        for intent: INPauseWorkoutIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveWorkoutName(for intent: INPauseWorkoutIntent) async -> INSpeakableStringResolutionResult
}

extension INPauseWorkoutIntentHandling {
    public func handle(intent: INPauseWorkoutIntent) async -> INPauseWorkoutIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INPauseWorkoutIntent, completion: @escaping @Sendable (INPauseWorkoutIntentResponse) -> Void
    ) {
        completion(INPauseWorkoutIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INPauseWorkoutIntent) async -> INPauseWorkoutIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveWorkoutName(
        for intent: INPauseWorkoutIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveWorkoutName(for intent: INPauseWorkoutIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveWorkoutName(for: intent, with: $0) }
    }
}

/// The reply to `INPauseWorkoutIntent`, with its result code.
open class INPauseWorkoutIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INPauseWorkoutIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INPauseWorkoutIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INPauseWorkoutIntentResponse`.
public enum INPauseWorkoutIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureNoMatchingWorkout = 5
    case handleInApp = 6
    case success = 7
}

/// Asks the app to resume workout.
open class INResumeWorkoutIntent: INIntent, @unchecked Sendable {
    open internal(set) var workoutName: INSpeakableString?

    public override init() {
        super.init()
    }

    public init(workoutName: INSpeakableString?) {
        super.init()
        self.workoutName = workoutName
    }
}

/// Handles `INResumeWorkoutIntent`.
public protocol INResumeWorkoutIntentHandling: NSObjectProtocol {
    func handle(intent: INResumeWorkoutIntent, completion: @escaping @Sendable (INResumeWorkoutIntentResponse) -> Void)
    func handle(intent: INResumeWorkoutIntent) async -> INResumeWorkoutIntentResponse
    func confirm(intent: INResumeWorkoutIntent, completion: @escaping @Sendable (INResumeWorkoutIntentResponse) -> Void)
    func confirm(intent: INResumeWorkoutIntent) async -> INResumeWorkoutIntentResponse
    func resolveWorkoutName(
        for intent: INResumeWorkoutIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveWorkoutName(for intent: INResumeWorkoutIntent) async -> INSpeakableStringResolutionResult
}

extension INResumeWorkoutIntentHandling {
    public func handle(intent: INResumeWorkoutIntent) async -> INResumeWorkoutIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INResumeWorkoutIntent, completion: @escaping @Sendable (INResumeWorkoutIntentResponse) -> Void
    ) {
        completion(INResumeWorkoutIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INResumeWorkoutIntent) async -> INResumeWorkoutIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveWorkoutName(
        for intent: INResumeWorkoutIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveWorkoutName(for intent: INResumeWorkoutIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveWorkoutName(for: intent, with: $0) }
    }
}

/// The reply to `INResumeWorkoutIntent`, with its result code.
open class INResumeWorkoutIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INResumeWorkoutIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INResumeWorkoutIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INResumeWorkoutIntentResponse`.
public enum INResumeWorkoutIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureNoMatchingWorkout = 5
    case handleInApp = 6
    case success = 7
}

/// Asks the app to start workout.
open class INStartWorkoutIntent: INIntent, @unchecked Sendable {
    public final internal(set) var goalValue: Double?
    public final internal(set) var isOpenEnded: Bool?
    open internal(set) var workoutName: INSpeakableString?
    open internal(set) var workoutGoalUnitType: INWorkoutGoalUnitType = .unknown
    open internal(set) var workoutLocationType: INWorkoutLocationType = .unknown

    public override init() {
        super.init()
    }

    public init(
        workoutName: INSpeakableString? = nil, goalValue: Double? = nil,
        workoutGoalUnitType: INWorkoutGoalUnitType = .unknown, workoutLocationType: INWorkoutLocationType = .unknown,
        isOpenEnded: Bool? = nil
    ) {
        super.init()
        self.workoutName = workoutName
        self.goalValue = goalValue
        self.workoutGoalUnitType = workoutGoalUnitType
        self.workoutLocationType = workoutLocationType
        self.isOpenEnded = isOpenEnded
    }
}

/// Handles `INStartWorkoutIntent`.
public protocol INStartWorkoutIntentHandling: NSObjectProtocol {
    func handle(intent: INStartWorkoutIntent, completion: @escaping @Sendable (INStartWorkoutIntentResponse) -> Void)
    func handle(intent: INStartWorkoutIntent) async -> INStartWorkoutIntentResponse
    func confirm(intent: INStartWorkoutIntent, completion: @escaping @Sendable (INStartWorkoutIntentResponse) -> Void)
    func confirm(intent: INStartWorkoutIntent) async -> INStartWorkoutIntentResponse
    func resolveWorkoutName(
        for intent: INStartWorkoutIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    )
    func resolveWorkoutName(for intent: INStartWorkoutIntent) async -> INSpeakableStringResolutionResult
    func resolveGoalValue(
        for intent: INStartWorkoutIntent, with completion: @escaping @Sendable (INDoubleResolutionResult) -> Void
    )
    func resolveGoalValue(for intent: INStartWorkoutIntent) async -> INDoubleResolutionResult
    func resolveWorkoutGoalUnitType(
        for intent: INStartWorkoutIntent,
        with completion: @escaping @Sendable (INWorkoutGoalUnitTypeResolutionResult) -> Void
    )
    func resolveWorkoutGoalUnitType(for intent: INStartWorkoutIntent) async -> INWorkoutGoalUnitTypeResolutionResult
    func resolveWorkoutLocationType(
        for intent: INStartWorkoutIntent,
        with completion: @escaping @Sendable (INWorkoutLocationTypeResolutionResult) -> Void
    )
    func resolveWorkoutLocationType(for intent: INStartWorkoutIntent) async -> INWorkoutLocationTypeResolutionResult
    func resolveIsOpenEnded(
        for intent: INStartWorkoutIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    )
    func resolveIsOpenEnded(for intent: INStartWorkoutIntent) async -> INBooleanResolutionResult
}

extension INStartWorkoutIntentHandling {
    public func handle(intent: INStartWorkoutIntent) async -> INStartWorkoutIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INStartWorkoutIntent, completion: @escaping @Sendable (INStartWorkoutIntentResponse) -> Void
    ) {
        completion(INStartWorkoutIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INStartWorkoutIntent) async -> INStartWorkoutIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveWorkoutName(
        for intent: INStartWorkoutIntent,
        with completion: @escaping @Sendable (INSpeakableStringResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveWorkoutName(for intent: INStartWorkoutIntent) async -> INSpeakableStringResolutionResult {
        await awaitCompletion { resolveWorkoutName(for: intent, with: $0) }
    }

    public func resolveGoalValue(
        for intent: INStartWorkoutIntent, with completion: @escaping @Sendable (INDoubleResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveGoalValue(for intent: INStartWorkoutIntent) async -> INDoubleResolutionResult {
        await awaitCompletion { resolveGoalValue(for: intent, with: $0) }
    }

    public func resolveWorkoutGoalUnitType(
        for intent: INStartWorkoutIntent,
        with completion: @escaping @Sendable (INWorkoutGoalUnitTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveWorkoutGoalUnitType(
        for intent: INStartWorkoutIntent
    ) async -> INWorkoutGoalUnitTypeResolutionResult
    {
        await awaitCompletion { resolveWorkoutGoalUnitType(for: intent, with: $0) }
    }

    public func resolveWorkoutLocationType(
        for intent: INStartWorkoutIntent,
        with completion: @escaping @Sendable (INWorkoutLocationTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveWorkoutLocationType(
        for intent: INStartWorkoutIntent
    ) async -> INWorkoutLocationTypeResolutionResult
    {
        await awaitCompletion { resolveWorkoutLocationType(for: intent, with: $0) }
    }

    public func resolveIsOpenEnded(
        for intent: INStartWorkoutIntent, with completion: @escaping @Sendable (INBooleanResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveIsOpenEnded(for intent: INStartWorkoutIntent) async -> INBooleanResolutionResult {
        await awaitCompletion { resolveIsOpenEnded(for: intent, with: $0) }
    }
}

/// The reply to `INStartWorkoutIntent`, with its result code.
open class INStartWorkoutIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INStartWorkoutIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INStartWorkoutIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INStartWorkoutIntentResponse`.
public enum INStartWorkoutIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case failure = 3
    case failureRequiringAppLaunch = 4
    case failureOngoingWorkout = 5
    case failureNoMatchingWorkout = 6
    case handleInApp = 7
    case success = 8
}

/// The possible workout goal unit type values.
public enum INWorkoutGoalUnitType: Int, @unchecked Sendable {
    case unknown = 0
    case inch = 1
    case meter = 2
    case foot = 3
    case mile = 4
    case yard = 5
    case second = 6
    case minute = 7
    case hour = 8
    case joule = 9
    case kiloCalorie = 10
}

/// What a handler decided about a workout goal unit type parameter.
open class INWorkoutGoalUnitTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedWorkoutGoalUnitType: INWorkoutGoalUnitType) -> Self {
        make(.success, [resolvedWorkoutGoalUnitType])
    }

    open class func confirmationRequired(with workoutGoalUnitTypeToConfirm: INWorkoutGoalUnitType) -> Self {
        make(.confirmationRequired, [workoutGoalUnitTypeToConfirm])
    }
}

/// The possible workout location type values.
public enum INWorkoutLocationType: Int, @unchecked Sendable {
    case unknown = 0
    case outdoor = 1
    case indoor = 2
}

/// What a handler decided about a workout location type parameter.
open class INWorkoutLocationTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedWorkoutLocationType: INWorkoutLocationType) -> Self {
        make(.success, [resolvedWorkoutLocationType])
    }

    open class func confirmationRequired(with workoutLocationTypeToConfirm: INWorkoutLocationType) -> Self {
        make(.confirmationRequired, [workoutLocationTypeToConfirm])
    }
}

/// A workout name identifier, as intents carry it.
public struct INWorkoutNameIdentifier: RawRepresentable, Hashable, @unchecked Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let run = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Run")
    public static let sit = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Sit")
    public static let steps = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Steps")
    public static let stand = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Stand")
    public static let move = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Move")
    public static let walk = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Walk")
    public static let yoga = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Yoga")
    public static let dance = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Dance")
    public static let crosstraining = INWorkoutNameIdentifier(
        rawValue: "com.apple.intents.WorkoutNameIdentifier.Crosstraining"
    )
    public static let elliptical = INWorkoutNameIdentifier(
        rawValue: "com.apple.intents.WorkoutNameIdentifier.Elliptical"
    )
    public static let rower = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Rower")
    public static let cycle = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Cycle")
    public static let stairs = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Stairs")
    public static let other = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Other")
    public static let indoorrun = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Indoorrun")
    public static let indoorcycle = INWorkoutNameIdentifier(
        rawValue: "com.apple.intents.WorkoutNameIdentifier.Indoorcycle"
    )
    public static let indoorwalk = INWorkoutNameIdentifier(
        rawValue: "com.apple.intents.WorkoutNameIdentifier.Indoorwalk"
    )
    public static let exercise = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Exercise")
    public static let hike = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Hike")
    public static let highIntensityIntervalTraining = INWorkoutNameIdentifier(
        rawValue: "com.apple.intents.WorkoutNameIdentifier.HighIntensityIntervalTraining"
    )
    public static let swim = INWorkoutNameIdentifier(rawValue: "com.apple.intents.WorkoutNameIdentifier.Swim")
}

/// A workouts domain handling, as intents carry it.
@available(*, deprecated)
public protocol INWorkoutsDomainHandling:
    INCancelWorkoutIntentHandling, INEndWorkoutIntentHandling, INPauseWorkoutIntentHandling,
    INResumeWorkoutIntentHandling, INStartWorkoutIntentHandling
{
}
