// Dependencies an app hands its intents and queries: added to an `AppDependencyManager`, usually at launch, and
// read with `@Dependency` (`AppDependency`). Pure Swift, so it works the same on Android.

/// Keeps the app's dependencies by type, and by an optional key among those of one type.
public final class AppDependencyManager: @unchecked Sendable {
    /// The manager `@Dependency` reads by default.
    public static let shared = AppDependencyManager()

    private enum Provider {
        case value(@Sendable () -> Any)
        case throwing(@Sendable () throws -> Any)
        case async(@Sendable () async throws -> Any)
    }

    private struct Key: Hashable {
        let type: ObjectIdentifier
        let key: AnyHashable?
    }

    private let lock = NSLock()
    private var providers: [Key: Provider] = [:]
    private var cache: [Key: Any] = [:]

    public init() {}

    /// Adds a dependency, made the first time it's read.
    public func add<Dependency: Sendable>(
        key: AnyHashable? = nil, dependency dependencyProvider: @autoclosure @escaping @Sendable () -> Dependency
    ) {
        store(.value { dependencyProvider() }, for: Dependency.self, key: key)
    }

    /// Adds a dependency made by a closure that can throw.
    public func add<Dependency: Sendable>(
        key: AnyHashable? = nil,
        dependency dependencyProvider: @autoclosure @escaping () -> @Sendable () throws -> Dependency
    ) {
        let make = dependencyProvider()
        store(.throwing { try make() }, for: Dependency.self, key: key)
    }

    /// Adds a dependency made by an asynchronous closure.
    public func add<Dependency: Sendable>(
        key: AnyHashable? = nil, dependency dependencyProvider: @escaping @Sendable () async throws -> Dependency
    ) {
        store(.async { try await dependencyProvider() }, for: Dependency.self, key: key)
    }

    private func store<Dependency>(_ provider: Provider, for type: Dependency.Type, key: AnyHashable?) {
        let id = Key(type: ObjectIdentifier(type), key: key)
        lock.withLock {
            providers[id] = provider
            cache[id] = nil
        }
    }

    /// The dependency of `type` with `key`, made and kept the first time. Throws when none was added, or when
    /// an asynchronous one hasn't been loaded yet.
    func resolve<Value>(_ type: Value.Type, key: AnyHashable?) throws -> Value {
        let id = Key(type: ObjectIdentifier(type), key: key)
        let errorKey = key ?? AnyHashable(String(reflecting: type))
        let (cached, provider) = lock.withLock { (cache[id], providers[id]) }
        if let cached {
            guard let value = cached as? Value else {
                throw Error<Value>.incorrectDependencyType(errorKey, type, Swift.type(of: cached))
            }
            return value
        }
        let made: Any
        switch provider {
        case .value(let make)?: made = make()
        case .throwing(let make)?:
            do { made = try make() } catch { throw Error<Value>.failedToLoadDependency(errorKey, type) }
        case .async?, nil: throw Error<Value>.failedToRetrieveDependency(errorKey, type)
        }
        lock.withLock { cache[id] = made }
        guard let value = made as? Value else {
            throw Error<Value>.incorrectDependencyType(errorKey, type, Swift.type(of: made))
        }
        return value
    }

    /// Makes an asynchronous dependency ahead of reading it.
    func load<Value>(_ type: Value.Type, key: AnyHashable?) async throws {
        let id = Key(type: ObjectIdentifier(type), key: key)
        guard case .async(let make)? = lock.withLock({ cache[id] == nil ? providers[id] : nil }) else { return }
        let made = try await make()
        lock.withLock { cache[id] = made }
    }

    /// Why a dependency couldn't be read.
    public enum Error<Value>: Swift.Error, LocalizedError, @unchecked Sendable {
        case failedToRetrieveDependency(AnyHashable, Value.Type)
        case failedToLoadDependency(AnyHashable, Value.Type)
        case incorrectDependencyType(AnyHashable, Value.Type, any Any.Type)

        public var errorDescription: String? {
            switch self {
            case .failedToRetrieveDependency(let key, let type):
                return "No dependency of type \(type) was added for \(key)"
            case .failedToLoadDependency(let key, let type):
                return "The dependency of type \(type) for \(key) failed to load"
            case .incorrectDependencyType(let key, let type, let found):
                return "The dependency for \(key) is a \(found), not a \(type)"
            }
        }
    }
}

/// A dependency of an intent or query, written `@Dependency var store: Store`, read from a dependency manager.
@propertyWrapper
public final class AppDependency<Value: Sendable>: @unchecked Sendable {
    private let key: AnyHashable?
    private let manager: AppDependencyManager
    private let fallback: (() -> Value)?
    private var asyncFallback: (() async throws -> Value)?
    private let lock = NSLock()
    private var assigned: Value?

    public convenience init(key: AnyHashable? = nil, manager: AppDependencyManager = .shared) {
        self.init(key: key, manager: manager, fallback: nil)
    }

    public convenience init(
        key: AnyHashable? = nil, manager: AppDependencyManager = .shared,
        default defaultValueProvider: @autoclosure @escaping () -> Value
    ) {
        self.init(key: key, manager: manager, fallback: defaultValueProvider)
    }

    /// A dependency with an asynchronous default, made when the intent holding it is run with
    /// `callAsFunction`, which loads its dependencies first.
    public convenience init(
        key: AnyHashable? = nil, manager: AppDependencyManager = .shared,
        default defaultValueProvider: @escaping () async throws -> Value
    ) {
        self.init(key: key, manager: manager, fallback: nil)
        asyncFallback = defaultValueProvider
    }

    private init(key: AnyHashable?, manager: AppDependencyManager, fallback: (() -> Value)?) {
        self.key = key
        self.manager = manager
        self.fallback = fallback
    }

    /// The dependency. Reading one that was never added, with no default, is a programming error, as on iOS.
    public var wrappedValue: Value {
        get {
            if let assigned = lock.withLock({ assigned }) { return assigned }
            do {
                return try manager.resolve(Value.self, key: key)
            } catch {
                if let fallback { return fallback() }
                fatalError(error.localizedDescription)
            }
        }
        set { lock.withLock { assigned = newValue } }
    }

    public var projectedValue: AppDependency<Value> { self }

    /// Loads a dependency added with an asynchronous provider, or the asynchronous default, so that
    /// `wrappedValue` can read it.
    func load() async throws {
        try await manager.load(Value.self, key: key)
        guard let asyncFallback, (try? manager.resolve(Value.self, key: key)) == nil else { return }
        let value = try await asyncFallback()
        lock.withLock { assigned = value }
    }
}

/// A dependency that can be loaded without knowing its type.
protocol _LoadableDependency {
    func load() async throws
}

extension AppDependency: _LoadableDependency {}

/// Loads the asynchronous dependencies among `value`'s stored properties.
func _loadDependencies(of value: Any) async throws {
    for child in Mirror(reflecting: value).children {
        if let dependency = child.value as? any _LoadableDependency { try await dependency.load() }
    }
}

extension AppIntent {
    public typealias Dependency = AppDependency
}

extension DynamicOptionsProvider {
    public typealias Dependency = AppDependency
}

extension IntentValueQuery {
    public typealias Dependency = AppDependency
}
