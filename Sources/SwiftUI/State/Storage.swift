// @AppStorage and @SceneStorage: values kept in UserDefaults, and values kept for the scene, that update the views
// reading them when they change.
import Foundation

/// How a stored value is read from and written to user defaults.
struct _DefaultsCoding<Value>: @unchecked Sendable {
    let read: (UserDefaults, String) -> Value?
    let write: (UserDefaults, String, Value) -> Void
}

extension _DefaultsCoding {
    static func plain<T>(_ type: T.Type) -> _DefaultsCoding<T> {
        _DefaultsCoding<T>(read: { $0.object(forKey: $1) as? T }, write: { $0.set($2, forKey: $1) })
    }

    static var bool: _DefaultsCoding<Bool> {
        _DefaultsCoding<Bool>(read: { defaults, key in
            switch defaults.object(forKey: key) {
            case let value as Bool: value
            case let value as NSNumber: value.boolValue
            case let value as String: value == "1" || value.lowercased() == "true" || value.lowercased() == "yes"
            default: nil
            }
        }, write: { $0.set($2, forKey: $1) })
    }

    static var int: _DefaultsCoding<Int> {
        _DefaultsCoding<Int>(read: { defaults, key in
            switch defaults.object(forKey: key) {
            case let value as Int: value
            case let value as NSNumber: value.intValue
            case let value as String: Int(value)
            default: nil
            }
        }, write: { $0.set($2, forKey: $1) })
    }

    static var double: _DefaultsCoding<Double> {
        _DefaultsCoding<Double>(read: { defaults, key in
            switch defaults.object(forKey: key) {
            case let value as Double: value
            case let value as NSNumber: value.doubleValue
            case let value as String: Double(value)
            default: nil
            }
        }, write: { $0.set($2, forKey: $1) })
    }

    static var url: _DefaultsCoding<URL> {
        _DefaultsCoding<URL>(read: { defaults, key in
            switch defaults.object(forKey: key) {
            case let value as URL: value
            case let value as String: URL(string: value)
            case let value as Data: (try? NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(value)) as? URL
            default: nil
            }
        }, write: { $0.set($2.absoluteString, forKey: $1) })
    }

    static func raw<R: RawRepresentable>(_ type: R.Type, _ base: _DefaultsCoding<R.RawValue>) -> _DefaultsCoding<R> {
        _DefaultsCoding<R>(read: { base.read($0, $1).flatMap(R.init(rawValue:)) }, write: { base.write($0, $1, $2.rawValue) })
    }

    /// The same coding for an optional value: nil removes the key.
    static func optional<T>(_ base: _DefaultsCoding<T>) -> _DefaultsCoding<T?> {
        _DefaultsCoding<T?>(read: { defaults, key in
            defaults.object(forKey: key) == nil ? nil : .some(base.read(defaults, key))
        }, write: { defaults, key, value in
            if let value { base.write(defaults, key, value) } else { defaults.removeObject(forKey: key) }
        })
    }
}

/// Tells the views reading a key that another one wrote it.
enum _StorageChange {
    static let name = Notification.Name("AndroidKit.SwiftUI.StorageDidChange")
}

/// What an `@AppStorage` property keeps in its node: the store the environment names, and the subscriptions that
/// update the node when the value changes.
final class _AppStorageLink: @unchecked Sendable {
    weak var node: ViewNode?
    var store: UserDefaults?
    var observers: [NSObjectProtocol] = []
    var lastValue: Any?
    var read: (() -> Any)?

    deinit { for observer in observers { NotificationCenter.default.removeObserver(observer) } }
}

/// Shared by the copies of one `AppStorage`: the node's link, once the view is shown.
final class _AppStorageBox: @unchecked Sendable {
    var link: _AppStorageLink?
}

enum _DefaultAppStorageKey: EnvironmentKey {
    static var defaultValue: UserDefaults? { nil }
}

extension EnvironmentValues {
    /// The store `@AppStorage` uses when it names none.
    var defaultAppStorage: UserDefaults? {
        get { self[_DefaultAppStorageKey.self] }
        set { self[_DefaultAppStorageKey.self] = newValue }
    }
}

extension View {
    /// The store `@AppStorage` reads in this view and the views inside when it names none.
    public func defaultAppStorage(_ store: UserDefaults) -> some View {
        environment(\.defaultAppStorage, store)
    }
}

/// A value kept in `UserDefaults` under a key. Views reading it update when it changes, here or through the store.
@propertyWrapper
public struct AppStorage<Value>: DynamicProperty {
    let key: String
    let defaultValue: Value
    let explicitStore: UserDefaults?
    let coding: _DefaultsCoding<Value>
    let box = _AppStorageBox()

    init(key: String, defaultValue: Value, store: UserDefaults?, coding: _DefaultsCoding<Value>) {
        self.key = key
        self.defaultValue = defaultValue
        explicitStore = store
        self.coding = coding
    }

    var store: UserDefaults { explicitStore ?? box.link?.store ?? .standard }

    public var wrappedValue: Value {
        get { coding.read(store, key) ?? defaultValue }
        nonmutating set {
            let store = store
            coding.write(store, key, newValue)
            NotificationCenter.default.post(name: _StorageChange.name, object: store, userInfo: ["key": key])
        }
    }

    public var projectedValue: Binding<Value> {
        let storage = self
        return Binding(get: { storage.wrappedValue }, set: { storage.wrappedValue = $0 })
    }

    public mutating func update() {}
}

extension AppStorage: _NodeInstallable {
    func _install(in node: ViewNode, key storageKey: String) {
        if let stored = node.storage[storageKey] as? _AppStorageLink {
            box.link = stored
            stored.store = node.environment.defaultAppStorage
            let storage = self
            stored.read = { storage.wrappedValue }
            stored.lastValue = wrappedValue
            return
        }
        let link = _AppStorageLink()
        link.node = node
        link.store = node.environment.defaultAppStorage
        node.storage[storageKey] = link
        box.link = link
        let storage = self
        link.read = { storage.wrappedValue }
        link.lastValue = wrappedValue
        let key = key
        let changed: @Sendable (Notification) -> Void = { [weak link] note in
            if note.name == _StorageChange.name, note.userInfo?["key"] as? String != key { return }
            // Observers run where the change is posted (with no queue: a main-queue observer posted to on the main
            // thread waits for itself on Linux and Android Foundation); changes posted elsewhere hop to the main actor.
            let update: @MainActor @Sendable () -> Void = {
                guard let link, let value = link.read?() else { return }
                if let last = link.lastValue, SameValue.equal(last, value) { return }
                link.lastValue = value
                link.node?.invalidate()
            }
            if Thread.isMainThread { MainActor.assumeIsolated(update) } else { DispatchQueue.main.async(execute: update) }
        }
        let center = NotificationCenter.default
        link.observers.append(center.addObserver(forName: _StorageChange.name, object: nil, queue: nil, using: changed))
        link.observers.append(center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil, using: changed))
    }
}

extension AppStorage: @unchecked Sendable where Value: Sendable {}

extension AppStorage {
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Bool {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .bool)
    }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Int {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .int)
    }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Double {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .double)
    }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == String {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .plain(String.self))
    }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == URL {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .url)
    }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Date {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .plain(Date.self))
    }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Data {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .plain(Data.self))
    }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == Int {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .raw(Value.self, .int))
    }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == String {
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: .raw(Value.self, .plain(String.self)))
    }

    public init(wrappedValue: Value = ToolbarLabelStyle.automatic, _ key: String, store: UserDefaults? = nil) where Value == ToolbarLabelStyle {
        let coding = _DefaultsCoding<ToolbarLabelStyle>(read: { defaults, key in
            _DefaultsCoding<Int>.int.read(defaults, key).map { ToolbarLabelStyle(raw: $0) }
        }, write: { $0.set($2.raw, forKey: $1) })
        self.init(key: key, defaultValue: wrappedValue, store: store, coding: coding)
    }
}

extension AppStorage where Value: ExpressibleByNilLiteral {
    public init(_ key: String, store: UserDefaults? = nil) where Value == Bool? {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.bool))
    }

    public init(_ key: String, store: UserDefaults? = nil) where Value == Int? {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.int))
    }

    public init(_ key: String, store: UserDefaults? = nil) where Value == Double? {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.double))
    }

    public init(_ key: String, store: UserDefaults? = nil) where Value == String? {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.plain(String.self)))
    }

    public init(_ key: String, store: UserDefaults? = nil) where Value == URL? {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.url))
    }

    public init(_ key: String, store: UserDefaults? = nil) where Value == Date? {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.plain(Date.self)))
    }

    public init(_ key: String, store: UserDefaults? = nil) where Value == Data? {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.plain(Data.self)))
    }

    public init<R>(_ key: String, store: UserDefaults? = nil) where Value == R?, R: RawRepresentable, R.RawValue == Int {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.raw(R.self, .int)))
    }

    public init<R>(_ key: String, store: UserDefaults? = nil) where Value == R?, R: RawRepresentable, R.RawValue == String {
        self.init(key: key, defaultValue: nil, store: store, coding: .optional(.raw(R.self, .plain(String.self))))
    }
}

// MARK: SceneStorage

/// The values `@SceneStorage` keeps for the app's one scene, for as long as the process runs.
@MainActor enum _SceneStorageStore {
    static let defaults = UserDefaults(suiteName: "AndroidKit.SwiftUI.SceneStorage") ?? .standard
    static var started = false

    /// The store, emptied the first time it's used in a process: as on iOS, a new launch starts afresh.
    static var store: UserDefaults {
        if !started {
            started = true
            for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("scene.") { defaults.removeObject(forKey: key) }
        }
        return defaults
    }
}

/// A value kept for the scene the view is in, under a key, which views of the scene share. AndroidKit keeps it
/// for as long as the process runs, across the activity being recreated.
@propertyWrapper
public struct SceneStorage<Value>: DynamicProperty {
    let storage: AppStorage<Value>

    init(key: String, defaultValue: Value, coding: _DefaultsCoding<Value>) {
        storage = AppStorage(key: "scene." + key, defaultValue: defaultValue,
                             store: MainActor.assumeIsolated { _SceneStorageStore.store }, coding: coding)
    }

    public var wrappedValue: Value {
        get { storage.wrappedValue }
        nonmutating set { storage.wrappedValue = newValue }
    }

    public var projectedValue: Binding<Value> { storage.projectedValue }

    public mutating func update() {}
}

extension SceneStorage: _NodeInstallable {
    func _install(in node: ViewNode, key: String) { storage._install(in: node, key: key) }
}

extension SceneStorage: @unchecked Sendable where Value: Sendable {}

extension SceneStorage {
    public init(wrappedValue: Value, _ key: String) where Value == Bool { self.init(key: key, defaultValue: wrappedValue, coding: .bool) }
    public init(wrappedValue: Value, _ key: String) where Value == Int { self.init(key: key, defaultValue: wrappedValue, coding: .int) }
    public init(wrappedValue: Value, _ key: String) where Value == Double { self.init(key: key, defaultValue: wrappedValue, coding: .double) }
    public init(wrappedValue: Value, _ key: String) where Value == String {
        self.init(key: key, defaultValue: wrappedValue, coding: .plain(String.self))
    }
    public init(wrappedValue: Value, _ key: String) where Value == URL { self.init(key: key, defaultValue: wrappedValue, coding: .url) }
    public init(wrappedValue: Value, _ key: String) where Value == Date {
        self.init(key: key, defaultValue: wrappedValue, coding: .plain(Date.self))
    }
    public init(wrappedValue: Value, _ key: String) where Value == Data {
        self.init(key: key, defaultValue: wrappedValue, coding: .plain(Data.self))
    }
    public init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == Int {
        self.init(key: key, defaultValue: wrappedValue, coding: .raw(Value.self, .int))
    }
    public init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == String {
        self.init(key: key, defaultValue: wrappedValue, coding: .raw(Value.self, .plain(String.self)))
    }
}

extension SceneStorage where Value: ExpressibleByNilLiteral {
    public init(_ key: String) where Value == Bool? { self.init(key: key, defaultValue: nil, coding: .optional(.bool)) }
    public init(_ key: String) where Value == Int? { self.init(key: key, defaultValue: nil, coding: .optional(.int)) }
    public init(_ key: String) where Value == Double? { self.init(key: key, defaultValue: nil, coding: .optional(.double)) }
    public init(_ key: String) where Value == String? { self.init(key: key, defaultValue: nil, coding: .optional(.plain(String.self))) }
    public init(_ key: String) where Value == URL? { self.init(key: key, defaultValue: nil, coding: .optional(.url)) }
    public init(_ key: String) where Value == Date? { self.init(key: key, defaultValue: nil, coding: .optional(.plain(Date.self))) }
    public init(_ key: String) where Value == Data? { self.init(key: key, defaultValue: nil, coding: .optional(.plain(Data.self))) }
    public init<R>(_ key: String) where Value == R?, R: RawRepresentable, R.RawValue == Int {
        self.init(key: key, defaultValue: nil, coding: .optional(.raw(R.self, .int)))
    }
    public init<R>(_ key: String) where Value == R?, R: RawRepresentable, R.RawValue == String {
        self.init(key: key, defaultValue: nil, coding: .optional(.raw(R.self, .plain(String.self))))
    }
}
