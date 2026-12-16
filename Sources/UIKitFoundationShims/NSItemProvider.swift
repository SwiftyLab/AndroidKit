// NSItemProvider, which swift-corelibs-foundation lacks: Foundation's API for handing data between parts of an
// app (the pasteboard, sharing, drag and drop, paste controls) by uniform type identifier.
import Foundation
import UniformTypeIdentifiers

/// Writes an object's data for item providers (`String`s go through `NSString`).
public protocol NSItemProviderWriting: AnyObject {
    static var writableTypeIdentifiersForItemProvider: [String] { get }
    /// The instance's types; defaults to the class's.
    var writableTypeIdentifiersForItemProvider: [String] { get }
    static func itemProviderVisibilityForRepresentation(withTypeIdentifier typeIdentifier: String) -> NSItemProviderRepresentationVisibility
    func itemProviderVisibilityForRepresentation(withTypeIdentifier typeIdentifier: String) -> NSItemProviderRepresentationVisibility
    @discardableResult
    func loadData(withTypeIdentifier typeIdentifier: String, forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?
}

extension NSItemProviderWriting {
    public var writableTypeIdentifiersForItemProvider: [String] { Self.writableTypeIdentifiersForItemProvider }
    public static func itemProviderVisibilityForRepresentation(withTypeIdentifier typeIdentifier: String) -> NSItemProviderRepresentationVisibility { .all }
    public func itemProviderVisibilityForRepresentation(withTypeIdentifier typeIdentifier: String) -> NSItemProviderRepresentationVisibility {
        Self.itemProviderVisibilityForRepresentation(withTypeIdentifier: typeIdentifier)
    }
}

/// Makes an object from item provider data.
public protocol NSItemProviderReading: AnyObject {
    static var readableTypeIdentifiersForItemProvider: [String] { get }
    static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self
}

public enum NSItemProviderRepresentationVisibility: Int, Sendable {
    case all = 0
    case team = 1
    case group = 2
    case ownProcess = 3
}

public struct NSItemProviderFileOptions: OptionSet, Sendable {
    public var rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let openInPlace = NSItemProviderFileOptions(rawValue: 1)
}

public let NSItemProviderErrorDomain = "NSItemProviderErrorDomain"
public let NSItemProviderPreferredImageSizeKey = "NSItemProviderPreferredImageSizeKey"

/// Data of several representations (types), loaded on demand. Load completion handlers run on a background
/// queue, as on iOS.
open class NSItemProvider: NSObject, NSCopying, @unchecked Sendable {
    public enum ErrorCode: Int, Sendable {
        case unknownError = -1
        case itemUnavailableError = -1000
        case unexpectedValueClassError = -1100
        case unavailableCoercionError = -1200
    }

    public typealias CompletionHandler = @Sendable (Any?, (any Error)?) -> Void
    public typealias LoadHandler = @Sendable (NSItemProvider.CompletionHandler?, AnyClass?, [AnyHashable: Any]?) -> Void

    enum Loader {
        case data(@Sendable (@escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?)
        case file(NSItemProviderFileOptions, @Sendable (@escaping @Sendable (URL?, Bool, (any Error)?) -> Void) -> Progress?)
        case object(any NSItemProviderWriting)
        /// A value registered with `init(item:typeIdentifier:)` / `registerItem`: given as it is.
        case item(@Sendable (@escaping @Sendable (Any?, (any Error)?) -> Void) -> Void)
    }

    struct Representation {
        var type: String
        var visibility: NSItemProviderRepresentationVisibility
        var loader: Loader
    }

    private let lock = NSLock()
    private var representations: [Representation] = []
    private var objects: [(type: Any.Type, load: () -> Any?)] = []
    /// Classes whose instances a load handler makes on demand, handed back as they are to a reader of the class.
    private var lazyObjects: [(type: Any.Type, load: @Sendable (@escaping @Sendable ((any NSItemProviderWriting)?, (any Error)?) -> Void) -> Progress?)] = []

    /// Storage for the platform frameworks' extensions (UIKit's `preferredPresentationSize`, and so on).
    public var _extensionValues: [String: Any] = [:]

    open var suggestedName: String?

    public override init() { super.init() }

    public convenience init(object: any NSItemProviderWriting) {
        self.init()
        registerObject(object, visibility: .all)
    }

    /// A value of `typeIdentifier`: Data, a String, a URL or an object.
    public convenience init(item: Any?, typeIdentifier: String?) {
        self.init()
        guard let item, let typeIdentifier else { return }
        nonisolated(unsafe) let value = item
        registerItem(forTypeIdentifier: typeIdentifier) { completion, _, _ in completion?(value, nil) }
    }

    /// The file's contents, as the type its extension names.
    public convenience init?(contentsOf fileURL: URL!) {
        guard let fileURL, fileURL.isFileURL, FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        self.init()
        let type = UTType(filenameExtension: fileURL.pathExtension)?.identifier ?? UTType.data.identifier
        suggestedName = fileURL.deletingPathExtension().lastPathComponent
        registerFileRepresentation(forTypeIdentifier: type, fileOptions: [], visibility: .all) { completion in
            completion(fileURL, false, nil)
            return nil
        }
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSItemProvider()
        lock.lock(); defer { lock.unlock() }
        copy.representations = representations
        copy.objects = objects
        copy.lazyObjects = lazyObjects
        copy.suggestedName = suggestedName
        copy._extensionValues = _extensionValues
        return copy
    }

    // MARK: Registering

    private func append(_ r: Representation) {
        lock.lock(); defer { lock.unlock() }
        // As on iOS, the first registration of a type wins.
        guard !representations.contains(where: { $0.type.lowercased() == r.type.lowercased() }) else { return }
        representations.append(r)
    }

    open func registerDataRepresentation(forTypeIdentifier typeIdentifier: String, visibility: NSItemProviderRepresentationVisibility,
                                         loadHandler: @escaping @Sendable (@escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?) {
        append(Representation(type: typeIdentifier, visibility: visibility, loader: .data(loadHandler)))
    }

    open func registerFileRepresentation(forTypeIdentifier typeIdentifier: String, fileOptions: NSItemProviderFileOptions = [],
                                         visibility: NSItemProviderRepresentationVisibility,
                                         loadHandler: @escaping @Sendable (@escaping @Sendable (URL?, Bool, (any Error)?) -> Void) -> Progress?) {
        append(Representation(type: typeIdentifier, visibility: visibility, loader: .file(fileOptions, loadHandler)))
    }

    /// The object's types, each loaded through its `loadData(withTypeIdentifier:…)`.
    open func registerObject(_ object: any NSItemProviderWriting, visibility: NSItemProviderRepresentationVisibility) {
        for type in object.writableTypeIdentifiersForItemProvider {
            append(Representation(type: type, visibility: visibility, loader: .object(object)))
        }
        lock.lock()
        objects.append((type(of: object), { object }))
        lock.unlock()
    }

    open func registerObject(ofClass aClass: any NSItemProviderWriting.Type, visibility: NSItemProviderRepresentationVisibility,
                             loadHandler: @escaping @Sendable (@escaping @Sendable ((any NSItemProviderWriting)?, (any Error)?) -> Void) -> Progress?) {
        lock.lock()
        lazyObjects.append((aClass, loadHandler))
        lock.unlock()
        for type in aClass.writableTypeIdentifiersForItemProvider {
            registerDataRepresentation(forTypeIdentifier: type, visibility: visibility) { completion in
                loadHandler { object, error in
                    guard let object else { completion(nil, error); return }
                    _ = object.loadData(withTypeIdentifier: type, forItemProviderCompletionHandler: completion)
                }
            }
        }
    }

    open func registerItem(forTypeIdentifier typeIdentifier: String, loadHandler: @escaping NSItemProvider.LoadHandler) {
        append(Representation(type: typeIdentifier, visibility: .all, loader: .item({ completion in
            loadHandler({ value, error in completion(value, error) }, nil, nil)
        })))
    }

    // MARK: Types

    open var registeredTypeIdentifiers: [String] {
        lock.lock(); defer { lock.unlock() }
        return representations.map(\.type)
    }

    open func registeredTypeIdentifiers(fileOptions: NSItemProviderFileOptions = []) -> [String] {
        lock.lock(); defer { lock.unlock() }
        return representations.filter { r in
            guard fileOptions.contains(.openInPlace) else { return true }
            if case .file(let options, _) = r.loader { return options.contains(.openInPlace) }
            return false
        }.map(\.type)
    }

    open var registeredContentTypes: [UTType] { registeredTypeIdentifiers.compactMap { UTType($0) ?? UTType(exportedAs: $0) } }

    open func registeredContentTypes(conformingTo contentType: UTType) -> [UTType] {
        registeredContentTypes.filter { $0.conforms(to: contentType) }
    }

    open func hasItemConformingToTypeIdentifier(_ typeIdentifier: String) -> Bool {
        representation(conformingTo: typeIdentifier) != nil
    }

    open func hasRepresentationConforming(toTypeIdentifier typeIdentifier: String, fileOptions: NSItemProviderFileOptions = []) -> Bool {
        guard let r = representation(conformingTo: typeIdentifier) else { return false }
        if fileOptions.contains(.openInPlace), case .file(let options, _) = r.loader { return options.contains(.openInPlace) }
        return !fileOptions.contains(.openInPlace)
    }

    static func conforms(_ type: String, to other: String) -> Bool {
        if type.lowercased() == other.lowercased() { return true }
        guard let a = UTType(type), let b = UTType(other) else { return false }
        return a.conforms(to: b)
    }

    private func representation(conformingTo type: String) -> Representation? {
        lock.lock(); defer { lock.unlock() }
        return representations.first { $0.type.lowercased() == type.lowercased() }
            ?? representations.first { Self.conforms($0.type, to: type) }
    }

    // MARK: Loading

    private static let queue = DispatchQueue(label: "NSItemProvider.load", attributes: .concurrent)

    static func error(_ code: ErrorCode, _ message: String) -> NSError {
        NSError(domain: NSItemProviderErrorDomain, code: code.rawValue, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private static func finished(_ progress: Progress) {
        progress.completedUnitCount = progress.totalUnitCount
    }

    /// The representation's data: a data loader's, a file's contents, an object's, or an item's (Data, String, URL).
    @discardableResult
    open func loadDataRepresentation(forTypeIdentifier typeIdentifier: String, completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        guard let r = representation(conformingTo: typeIdentifier) else {
            Self.queue.async { completionHandler(nil, Self.error(.itemUnavailableError, "No item of type \(typeIdentifier)")) }
            return progress
        }
        let done: @Sendable (Data?, (any Error)?) -> Void = { data, error in
            Self.finished(progress)
            completionHandler(data, error)
        }
        Self.queue.async {
            switch r.loader {
            case .data(let load): _ = load(done)
            case .object(let object): _ = object.loadData(withTypeIdentifier: r.type, forItemProviderCompletionHandler: done)
            case .file(_, let load):
                _ = load { url, _, error in
                    guard let url else { done(nil, error ?? Self.error(.itemUnavailableError, "No file")); return }
                    do { done(try Data(contentsOf: url), nil) } catch { done(nil, error) }
                }
            case .item(let load):
                load { value, error in
                    switch value {
                    case let data as Data: done(data, nil)
                    case let string as String: done(Data(string.utf8), nil)
                    case let string as NSString: done(Data(string.description.utf8), nil)
                    case let url as URL:
                        if url.isFileURL, let data = try? Data(contentsOf: url) { done(data, nil) } else { done(Data(url.absoluteString.utf8), nil) }
                    case let writing as any NSItemProviderWriting:
                        _ = writing.loadData(withTypeIdentifier: r.type, forItemProviderCompletionHandler: done)
                    case nil: done(nil, error ?? Self.error(.itemUnavailableError, "No item"))
                    default: done(nil, Self.error(.unexpectedValueClassError, "\(type(of: value!)) isn't data"))
                    }
                }
            }
        }
        return progress
    }

    /// A copy of the representation in a temporary file, deleted after `completionHandler` returns.
    @discardableResult
    open func loadFileRepresentation(forTypeIdentifier typeIdentifier: String, completionHandler: @escaping @Sendable (URL?, (any Error)?) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        let ext = UTType(typeIdentifier)?.preferredFilenameExtension
        let name = (suggestedName ?? UUID().uuidString) + (ext.map { "." + $0 } ?? "")
        if let r = representation(conformingTo: typeIdentifier), case .file(_, let load) = r.loader {
            Self.queue.async {
                _ = load { url, _, error in
                    Self.finished(progress)
                    guard let url else { completionHandler(nil, error); return }
                    // A copy, so the receiver can't change or keep the original.
                    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    let copy = dir.appendingPathComponent(url.lastPathComponent)
                    do {
                        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        try FileManager.default.copyItem(at: url, to: copy)
                        completionHandler(copy, nil)
                    } catch {
                        completionHandler(nil, error)
                    }
                    try? FileManager.default.removeItem(at: dir)
                }
            }
            return progress
        }
        return loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, error in
            guard let data else { completionHandler(nil, error); return }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let url = dir.appendingPathComponent(name)
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try data.write(to: url)
                completionHandler(url, nil)
            } catch {
                completionHandler(nil, error)
            }
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// The registered file itself when it may be opened in place, else a copy (`inPlace` false).
    @discardableResult
    open func loadInPlaceFileRepresentation(forTypeIdentifier typeIdentifier: String, completionHandler: @escaping @Sendable (URL?, Bool, (any Error)?) -> Void) -> Progress {
        if let r = representation(conformingTo: typeIdentifier), case .file(let options, let load) = r.loader, options.contains(.openInPlace) {
            let progress = Progress(totalUnitCount: 1)
            Self.queue.async {
                _ = load { url, inPlace, error in
                    Self.finished(progress)
                    completionHandler(url, inPlace, error)
                }
            }
            return progress
        }
        return loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, error in completionHandler(url, false, error) }
    }

    @discardableResult
    open func loadDataRepresentation(for contentType: UTType, completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress {
        loadDataRepresentation(forTypeIdentifier: contentType.identifier, completionHandler: completionHandler)
    }

    @discardableResult
    open func loadFileRepresentation(for contentType: UTType, openInPlace: Bool = false, completionHandler: @escaping @Sendable (URL?, Bool, (any Error)?) -> Void) -> Progress {
        if openInPlace { return loadInPlaceFileRepresentation(forTypeIdentifier: contentType.identifier, completionHandler: completionHandler) }
        return loadFileRepresentation(forTypeIdentifier: contentType.identifier) { url, error in completionHandler(url, false, error) }
    }

    open func registerDataRepresentation(for contentType: UTType, visibility: NSItemProviderRepresentationVisibility = .all,
                                         loadHandler: @escaping @Sendable (@escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?) {
        registerDataRepresentation(forTypeIdentifier: contentType.identifier, visibility: visibility, loadHandler: loadHandler)
    }

    open func registerFileRepresentation(for contentType: UTType, visibility: NSItemProviderRepresentationVisibility = .all, openInPlace: Bool = false,
                                         loadHandler: @escaping @Sendable (@escaping @Sendable (URL?, Bool, (any Error)?) -> Void) -> Progress?) {
        registerFileRepresentation(forTypeIdentifier: contentType.identifier, fileOptions: openInPlace ? .openInPlace : [],
                                   visibility: visibility, loadHandler: loadHandler)
    }

    /// The item as it was registered (`registerItem`, `init(item:typeIdentifier:)`), else its data.
    open func loadItem(forTypeIdentifier typeIdentifier: String, options: [AnyHashable: Any]? = nil, completionHandler: NSItemProvider.CompletionHandler? = nil) {
        guard let completionHandler else { return }
        if let r = representation(conformingTo: typeIdentifier) {
            switch r.loader {
            case .item(let load): Self.queue.async { load(completionHandler) }; return
            case .file(_, let load): Self.queue.async { _ = load { url, _, error in completionHandler(url, error) } }; return
            default: break
            }
        }
        loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, error in completionHandler(data, error) }
    }

    // MARK: Objects

    open func canLoadObject(ofClass aClass: any NSItemProviderReading.Type) -> Bool {
        if objectRegistered(aClass) { return true }
        return aClass.readableTypeIdentifiersForItemProvider.contains { hasItemConformingToTypeIdentifier($0) }
    }

    private func objectRegistered(_ aClass: Any.Type) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return objects.contains { $0.type == aClass } || lazyObjects.contains { $0.type == aClass }
    }

    /// The registered object itself when it's of the class, else one made from the first readable type's data.
    @discardableResult
    open func loadObject(ofClass aClass: any NSItemProviderReading.Type, completionHandler: @escaping @Sendable ((any NSItemProviderReading)?, (any Error)?) -> Void) -> Progress {
        lock.lock()
        let registered = objects.first { $0.type == aClass }?.load()
        let lazy = lazyObjects.first { $0.type == aClass }?.load
        lock.unlock()
        if let object = registered as? any NSItemProviderReading {
            nonisolated(unsafe) let o = object
            Self.queue.async { completionHandler(o, nil) }
            let progress = Progress(totalUnitCount: 1)
            Self.finished(progress)
            return progress
        }
        if let lazy {
            let progress = Progress(totalUnitCount: 1)
            Self.queue.async {
                _ = lazy { object, error in
                    Self.finished(progress)
                    completionHandler(object as? any NSItemProviderReading, error)
                }
            }
            return progress
        }
        guard let type = aClass.readableTypeIdentifiersForItemProvider.first(where: { hasItemConformingToTypeIdentifier($0) }) else {
            Self.queue.async { completionHandler(nil, Self.error(.unavailableCoercionError, "Can't load \(aClass) from \(self.registeredTypeIdentifiers)")) }
            return Progress(totalUnitCount: 1)
        }
        let actual = representation(conformingTo: type)?.type ?? type
        return loadDataRepresentation(forTypeIdentifier: type) { data, error in
            guard let data else { completionHandler(nil, error); return }
            do {
                // The type the reader knows (the one it asked for), even if the provider has a more specific one.
                let readable = aClass.readableTypeIdentifiersForItemProvider.contains(actual) ? actual : type
                completionHandler(try aClass.object(withItemProviderData: data, typeIdentifier: readable), nil)
            } catch {
                completionHandler(nil, error)
            }
        }
    }

    // MARK: Swift value types

    /// Text (`String`), as Foundation's overlay loads it through `NSString`.
    public func canLoadObject(ofClass aClass: String.Type) -> Bool { canLoadObject(ofClass: NSString.self) }

    @discardableResult
    public func loadObject(ofClass aClass: String.Type, completionHandler: @escaping @Sendable (String?, (any Error)?) -> Void) -> Progress {
        loadObject(ofClass: NSString.self) { object, error in completionHandler((object as? NSString)?.description, error) }
    }

    /// A URL: a `public.url` representation's text, or a file representation's location.
    public func canLoadObject(ofClass aClass: URL.Type) -> Bool {
        hasItemConformingToTypeIdentifier(UTType.url.identifier)
    }

    @discardableResult
    public func loadObject(ofClass aClass: URL.Type, completionHandler: @escaping @Sendable (URL?, (any Error)?) -> Void) -> Progress {
        if let r = representation(conformingTo: UTType.url.identifier), case .item(let load) = r.loader {
            let progress = Progress(totalUnitCount: 1)
            Self.queue.async {
                load { value, error in
                    Self.finished(progress)
                    switch value {
                    case let url as URL: completionHandler(url, nil)
                    case let s as String: completionHandler(URL(string: s), nil)
                    default: completionHandler(nil, error ?? Self.error(.unexpectedValueClassError, "Not a URL"))
                    }
                }
            }
            return progress
        }
        return loadDataRepresentation(forTypeIdentifier: UTType.url.identifier) { data, error in
            guard let data, let text = String(data: data, encoding: .utf8) else { completionHandler(nil, error); return }
            completionHandler(URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), nil)
        }
    }

    /// Registers text (as `public.utf8-plain-text`).
    public func registerObject(_ string: String, visibility: NSItemProviderRepresentationVisibility = .all) {
        registerObject(NSString(string: string), visibility: visibility)
    }

    /// Registers a URL (`public.url`, plus `public.file-url` for a file URL, whose file is also a representation).
    public func registerObject(_ url: URL, visibility: NSItemProviderRepresentationVisibility = .all) {
        nonisolated(unsafe) let value = url
        if url.isFileURL {
            append(Representation(type: UTType.fileURL.identifier, visibility: visibility, loader: .item({ $0(value, nil) })))
        }
        append(Representation(type: UTType.url.identifier, visibility: visibility, loader: .item({ $0(value, nil) })))
    }

    /// What a type's representation gives right away: the registered object or item, or the data or file a
    /// loader hands back before it returns (nil if it answers later). For keeping contents when they're set,
    /// as UIKit's pasteboard does.
    public func _immediateValue(forTypeIdentifier typeIdentifier: String) -> Any? {
        guard let r = representation(conformingTo: typeIdentifier) else { return nil }
        final class Box: @unchecked Sendable { var value: Any? }
        let box = Box()
        switch r.loader {
        case .object(let object): return object
        case .item(let load): load { value, _ in box.value = value }
        case .data(let load): _ = load { data, _ in box.value = data }
        case .file(_, let load): _ = load { url, _, _ in box.value = url.flatMap { try? Data(contentsOf: $0) } }
        }
        return box.value
    }

    open override var description: String {
        "<NSItemProvider types: \(registeredTypeIdentifiers)>"
    }
}

// MARK: - Foundation classes

extension NSString: NSItemProviderReading, NSItemProviderWriting {
    public static var readableTypeIdentifiersForItemProvider: [String] {
        [UTType.utf8PlainText.identifier, UTType.plainText.identifier, UTType.text.identifier, UTType.url.identifier]
    }

    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.utf8PlainText.identifier] }

    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) else {
            throw NSItemProvider.error(.unexpectedValueClassError, "The data isn't text")
        }
        return self.init(string: text)
    }

    @discardableResult
    public func loadData(withTypeIdentifier typeIdentifier: String, forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
        completionHandler(Data(description.utf8), nil)
        return nil
    }
}

extension NSURL: NSItemProviderReading, NSItemProviderWriting {
    public static var readableTypeIdentifiersForItemProvider: [String] { [UTType.url.identifier, UTType.fileURL.identifier] }

    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self {
        guard let text = String(data: data, encoding: .utf8), let url = NSURL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) as? Self else {
            throw NSItemProvider.error(.unexpectedValueClassError, "The data isn't a URL")
        }
        return url
    }

    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.url.identifier] }

    @discardableResult
    public func loadData(withTypeIdentifier typeIdentifier: String, forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
        completionHandler(Data((absoluteString ?? "").utf8), nil)
        return nil
    }
}
