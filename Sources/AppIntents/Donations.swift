// Donations, kept in the process: what the user did, which the app can list and delete. Nothing on Android
// learns from them, as Siri does on iOS. And the parameter dependencies of options providers, read from the
// intent the app is running.

/// The record of an intent the user ran.
struct _IntentDonation: @unchecked Sendable {
    let identifier: IntentDonationIdentifier
    let intent: any AppIntent
    let result: (any IntentResult)?
    let date: Date

    /// The entities among the intent's parameter values.
    var entityIdentifiers: [EntityIdentifier] {
        Mirror(reflecting: intent).children.compactMap { child -> [EntityIdentifier]? in
            guard let parameter = child.value as? any _WrappedValueReadable, let value = parameter._anyWrappedValue
            else { return nil }
            if let entity = value as? any AppEntity { return [EntityIdentifier(_any: entity)] }
            if let entities = value as? [any AppEntity] { return entities.map { EntityIdentifier(_any: $0) } }
            return nil
        }.flatMap { $0 }
    }
}

extension EntityIdentifier {
    init(_any entity: some AppEntity) {
        self.init(for: entity)
    }
}

/// Which donations to delete.
public struct IntentDonationMatchingPredicate: Sendable {
    let matches: @Sendable (_IntentDonation) -> Bool

    public static func donationIdentifier(_ identifier: IntentDonationIdentifier) -> IntentDonationMatchingPredicate {
        IntentDonationMatchingPredicate { $0.identifier == identifier }
    }

    public static func donationIdentifiers(_ identifiers: [IntentDonationIdentifier]) -> IntentDonationMatchingPredicate {
        IntentDonationMatchingPredicate { identifiers.contains($0.identifier) }
    }

    public static func entityIdentifier(_ identifier: EntityIdentifier) -> IntentDonationMatchingPredicate {
        IntentDonationMatchingPredicate { $0.entityIdentifiers.contains(identifier) }
    }

    public static func entityIdentifiers(_ identifiers: [EntityIdentifier]) -> IntentDonationMatchingPredicate {
        IntentDonationMatchingPredicate { donation in donation.entityIdentifiers.contains { identifiers.contains($0) } }
    }

    public static func intentType(_ intentType: any AppIntent.Type, entityIdentifier: EntityIdentifier? = nil)
        -> IntentDonationMatchingPredicate
    {
        let type = ObjectIdentifier(intentType)
        return IntentDonationMatchingPredicate { donation in
            ObjectIdentifier(Swift.type(of: donation.intent)) == type
                && (entityIdentifier.map { donation.entityIdentifiers.contains($0) } ?? true)
        }
    }
}

/// Records the intents the user ran. On Android the donations stay in the process: the app can delete them,
/// and nothing suggests them.
public struct IntentDonationManager: Sendable {
    public static let shared = IntentDonationManager()

    private final class Store: @unchecked Sendable {
        let lock = NSLock()
        var donations: [_IntentDonation] = []
    }

    private let store = Store()

    @discardableResult
    public func donate(intent: some AppIntent) -> IntentDonationIdentifier {
        record(intent: intent, result: nil)
    }

    @discardableResult
    public func donate(intent: some AppIntent, result: some IntentResult) -> IntentDonationIdentifier {
        record(intent: intent, result: result)
    }

    @discardableResult
    public func donate(intent: some AppIntent) async throws -> IntentDonationIdentifier {
        record(intent: intent, result: nil)
    }

    @discardableResult
    public func donate(intent: some AppIntent, result: some IntentResult) async throws -> IntentDonationIdentifier {
        record(intent: intent, result: result)
    }

    /// Deletes the donations `predicate` matches and returns their identifiers.
    @discardableResult
    public func deleteDonations(matching predicate: IntentDonationMatchingPredicate) async throws
        -> [IntentDonationIdentifier]
    {
        store.lock.withLock {
            let deleted = store.donations.filter(predicate.matches)
            store.donations.removeAll(where: predicate.matches)
            return deleted.map(\.identifier)
        }
    }

    private func record(intent: any AppIntent, result: (any IntentResult)?) -> IntentDonationIdentifier {
        let donation = _IntentDonation(identifier: IntentDonationIdentifier(), intent: intent, result: result, date: Date())
        store.lock.withLock { store.donations.append(donation) }
        return donation.identifier
    }

    /// The donations, oldest first.
    var _donations: [_IntentDonation] { store.lock.withLock { store.donations } }
}

// MARK: Parameter dependencies

/// The intent the app is running with `callAsFunction`, for the parameter dependencies of its options providers.
enum _CurrentIntent {
    @TaskLocal static var value: (any AppIntent)?
}

/// An intent's parameter values, read by name: `intent.category` is the `category` parameter's value.
@dynamicMemberLookup
public final class IntentProjection<Intent: AppIntent>: @unchecked Sendable {
    let intent: Intent

    init(_ intent: Intent) {
        self.intent = intent
    }

    public subscript<Value: _IntentValue>(dynamicMember keyPath: KeyPath<Intent, Value>) -> Value.UnwrappedType {
        let value = intent[keyPath: keyPath]
        if let unwrapped = value as? Value.UnwrappedType { return unwrapped }
        fatalError("The parameter read through IntentProjection has no value")
    }
}

/// The intent whose parameters an options provider depends on, written
/// `@IntentParameterDependency<PlayIntent>(\.$playlist) var intent`. Holds the intent the app is running with
/// `callAsFunction` when it's of type `Intent`, otherwise nil.
@propertyWrapper
public final class IntentParameterDependency<Intent: AppIntent>: Hashable, Sendable, CustomDebugStringConvertible {
    nonisolated(unsafe) let keyPaths: [AnyKeyPath]

    init(keyPaths: [AnyKeyPath]) {
        self.keyPaths = keyPaths
    }

    public var wrappedValue: IntentProjection<Intent>? {
        (_CurrentIntent.value as? Intent).map(IntentProjection.init)
    }

    public static func == (lhs: IntentParameterDependency, rhs: IntentParameterDependency) -> Bool {
        lhs.keyPaths == rhs.keyPaths
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(keyPaths)
    }

    public var debugDescription: String { "IntentParameterDependency<\(Intent.self)>(\(keyPaths.count) parameters)" }
}
