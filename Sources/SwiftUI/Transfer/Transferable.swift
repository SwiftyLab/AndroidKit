// Transferable: how a value turns into data of a content type for drag and drop, sharing and file export, and
// back. A representation resolves to a list of entries, one per content type, each able to export, import or both.
// Concrete representations (data, file, codable, proxy) conform to `_TransferEntryProviding`.
import Foundation
import UniformTypeIdentifiers

/// A value that can be moved between places as data of some content type.
public protocol Transferable: Sendable {
    associatedtype Representation: TransferRepresentation
    @TransferRepresentationBuilder<Self> static var transferRepresentation: Representation { get }
}

/// One way of turning an item into data of a content type, or back.
public protocol TransferRepresentation<Item>: Sendable {
    associatedtype Item: Transferable
    associatedtype Body: TransferRepresentation
    @TransferRepresentationBuilder<Item> var body: Body { get }
}

extension Never: Transferable, TransferRepresentation {
    public typealias Item = Never
    public static var transferRepresentation: Never { fatalError("Never has no transfer representation") }
}

extension TransferRepresentation where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}

/// Who can see a representation.
public struct TransferRepresentationVisibility: Sendable, Equatable {
    let raw: Int
    /// Any app.
    public static let all = TransferRepresentationVisibility(raw: 0)
    /// Apps of the same developer. Android has no such grouping, so this is the same as `ownProcess`.
    public static let team = TransferRepresentationVisibility(raw: 1)
    /// Only this app.
    public static let ownProcess = TransferRepresentationVisibility(raw: 2)
}

/// A file a representation hands over.
public struct SentTransferredFile: Sendable {
    public let file: URL
    public let allowAccessingOriginalFile: Bool

    public init(_ file: URL, allowAccessingOriginalFile: Bool = false) {
        self.file = file
        self.allowAccessingOriginalFile = allowAccessingOriginalFile
    }
}

/// A file a representation receives.
public struct ReceivedTransferredFile: Sendable {
    public let file: URL
    public let isOriginalFile: Bool

    init(file: URL, isOriginalFile: Bool) {
        self.file = file
        self.isOriginalFile = isOriginalFile
    }
}

// MARK: - Entries

/// One content type of a resolved representation.
struct _TransferEntry<Item>: @unchecked Sendable {
    var contentType: UTType
    var visibility: TransferRepresentationVisibility = .all
    var export: (@Sendable (Item) async throws -> Data)?
    var importData: (@Sendable (Data) async throws -> Item)?
    var fileName: (@Sendable (Item) -> String?)?
    var condition: (@Sendable (Item) -> Bool)?
    /// For a file representation: the file it hands over, which keeps its name.
    var exportFile: (@Sendable (Item) async throws -> URL)?
    /// For a file representation: makes the item from a file (and whether it's the original).
    var importFile: (@Sendable (URL, Bool) async throws -> Item)?
}

/// A representation that knows its entries itself, instead of through its `body`.
protocol _TransferEntryProviding {
    /// The entries, as `[_TransferEntry<Item>]`.
    func _transferEntries() -> [Any]
}

enum _TransferEntries {
    static func of<R: TransferRepresentation>(_ representation: R) -> [_TransferEntry<R.Item>] {
        if let provider = representation as? any _TransferEntryProviding {
            return provider._transferEntries().compactMap { $0 as? _TransferEntry<R.Item> }
        }
        if R.Body.self == Never.self { return [] }
        return of(representation.body).compactMap { $0 as Any as? _TransferEntry<R.Item> }
    }

    static func of<T: Transferable>(_ type: T.Type) -> [_TransferEntry<T>] { of(T.transferRepresentation).compactMap { $0 as Any as? _TransferEntry<T> } }
}

/// Errors from exporting or importing a transferable value.
enum _TransferError: Error, LocalizedError {
    case noRepresentation(UTType?)

    var errorDescription: String? {
        switch self {
        case .noRepresentation(let type): "No transfer representation for \(type?.identifier ?? "any type")"
        }
    }
}

extension Transferable {
    /// The content types the value exports, best first.
    public static func exportedContentTypes(visibility: TransferRepresentationVisibility = .all) -> [UTType] {
        _TransferEntries.of(Self.self).filter { $0.export != nil && (visibility == .all || $0.visibility == visibility) }.map(\.contentType)
    }

    /// The content types this value exports, leaving out those whose condition it fails.
    public func exportedContentTypes(_ visibility: TransferRepresentationVisibility = .all) -> [UTType] {
        _TransferEntries.of(Self.self)
            .filter { $0.export != nil && (visibility == .all || $0.visibility == visibility) && ($0.condition?(self) ?? true) }
            .map(\.contentType)
    }

    /// The content types a value can be made from.
    public static func importedContentTypes() -> [UTType] { _TransferEntries.of(Self.self).filter { $0.importData != nil }.map(\.contentType) }
    public func importedContentTypes() -> [UTType] { Self.importedContentTypes() }

    /// The file name a representation suggests for this value.
    public var suggestedFilename: String? {
        _TransferEntries.of(Self.self).lazy.compactMap { $0.fileName?(self) }.first
    }

    /// The value's data in `contentType`, or in its first exported type when nil.
    public func exported(as contentType: UTType?) async throws -> Data {
        guard let export = exportEntry(for: contentType)?.export else { throw _TransferError.noRepresentation(contentType) }
        return try await export(self)
    }

    /// The entry that exports `contentType` (or the first that exports anything, for nil).
    func exportEntry(for contentType: UTType?) -> _TransferEntry<Self>? {
        let entries = _TransferEntries.of(Self.self).filter { $0.export != nil && ($0.condition?(self) ?? true) }
        return contentType.map { type in entries.first { $0.contentType == type } ?? entries.first { $0.contentType.conforms(to: type) } }
            ?? entries.first
    }

    /// Writes the value to a file in `destinationDirectory` and returns its URL.
    public func export(to destinationDirectory: URL, contentType: UTType?) async throws -> URL {
        if let exportFile = exportEntry(for: contentType)?.exportFile {
            // A file representation's file, under its own name unless one is suggested.
            let source = try await exportFile(self)
            let destination = destinationDirectory.appendingPathComponent(suggestedFilename ?? source.lastPathComponent)
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            try FileManager.default.copyItem(at: source, to: destination)
            return destination
        }
        let data = try await exported(as: contentType)
        let type = contentType ?? exportedContentTypes().first
        var name = suggestedFilename ?? UUID().uuidString
        if (name as NSString).pathExtension.isEmpty, let ext = type?.preferredFilenameExtension { name += "." + ext }
        let url = destinationDirectory.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    /// Writes the value to a temporary file, runs `fileHandler` with it, and removes it.
    public func withExportedFile<Result>(contentType: UTType?, fileHandler: (URL) async throws -> Result) async throws -> Result {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        return try await fileHandler(export(to: directory, contentType: contentType))
    }

    /// Makes a value from data of `contentType`, or of its first imported type when nil.
    public init(importing data: Data, contentType: UTType?) async throws {
        let entries = _TransferEntries.of(Self.self).filter { $0.importData != nil }
        let entry = contentType.map { type in entries.first { $0.contentType == type } ?? entries.first { type.conforms(to: $0.contentType) } }
            ?? entries.first
        guard let importData = entry?.importData else { throw _TransferError.noRepresentation(contentType) }
        self = try await importData(data)
    }

    /// Makes a value from the contents of a file.
    public init(importing file: URL, contentType: UTType?) async throws {
        let type = contentType ?? UTType(filenameExtension: file.pathExtension)
        let entries = _TransferEntries.of(Self.self).filter { $0.importFile != nil }
        if let importFile = (type.flatMap { type in entries.first { $0.contentType == type } ?? entries.first { type.conforms(to: $0.contentType) } }
                             ?? (type == nil ? entries.first : nil))?.importFile {
            self = try await importFile(file, false)
            return
        }
        let data = try Data(contentsOf: file)
        try await self.init(importing: data, contentType: type)
    }
}

// MARK: - Modifiers

/// A representation that exports only when a condition holds.
public struct _ConditionalTransferRepresentation<Base: TransferRepresentation>: TransferRepresentation, _TransferEntryProviding {
    public typealias Item = Base.Item
    public typealias Body = Never
    let base: Base
    let condition: @Sendable (Base.Item) -> Bool

    func _transferEntries() -> [Any] {
        _TransferEntries.of(base).map { entry in
            var entry = entry
            let previous = entry.condition
            let condition = condition
            entry.condition = { item in (previous?(item) ?? true) && condition(item) }
            return entry
        }
    }
}

/// A representation with its entries changed.
struct _ModifiedTransferRepresentation<Base: TransferRepresentation>: TransferRepresentation, _TransferEntryProviding {
    typealias Item = Base.Item
    typealias Body = Never
    let base: Base
    let change: @Sendable (inout _TransferEntry<Base.Item>) -> Void

    func _transferEntries() -> [Any] {
        _TransferEntries.of(base).map { entry in
            var entry = entry
            change(&entry)
            return entry
        }
    }
}

extension TransferRepresentation {
    /// Exports only items for which `condition` is true.
    public func exportingCondition(_ condition: @escaping @Sendable (Item) -> Bool) -> _ConditionalTransferRepresentation<Self> {
        _ConditionalTransferRepresentation(base: self, condition: condition)
    }

    /// The file name receivers use for exported items.
    public func suggestedFileName(_ fileName: String) -> some TransferRepresentation<Item> {
        _ModifiedTransferRepresentation(base: self) { $0.fileName = { _ in fileName } }
    }

    public func suggestedFileName(_ fileName: @escaping @Sendable (Item) -> String?) -> some TransferRepresentation<Item> {
        _ModifiedTransferRepresentation(base: self) { $0.fileName = fileName }
    }

    /// Who can see the representation.
    public func visibility(_ visibility: TransferRepresentationVisibility) -> some TransferRepresentation<Item> {
        _ModifiedTransferRepresentation(base: self) { $0.visibility = visibility }
    }
}

// MARK: - Builder

/// Several representations, tried in order.
public struct TupleTransferRepresentation<Item: Transferable, Value: Sendable>: TransferRepresentation, _TransferEntryProviding {
    public typealias Body = Never
    let entries: @Sendable () -> [Any]

    init(entries: @escaping @Sendable () -> [Any]) { self.entries = entries }

    func _transferEntries() -> [Any] { entries() }
}

@resultBuilder
public struct TransferRepresentationBuilder<Item: Transferable> {
    public static func buildExpression<R: TransferRepresentation>(_ content: R) -> R where R.Item == Item { content }

    public static func buildBlock<Content: TransferRepresentation>(_ content: Content) -> Content where Content.Item == Item { content }

    public static func buildBlock<C1, C2>(_ content1: C1, _ content2: C2) -> TupleTransferRepresentation<Item, (C1, C2)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C1.Item == Item, C2.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }

    public static func buildBlock<C1, C2, C3>(_ content1: C1, _ content2: C2, _ content3: C3) -> TupleTransferRepresentation<Item, (C1, C2, C3)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C1.Item == Item, C2.Item == Item, C3.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any } + _TransferEntries.of(content3).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }

    public static func buildBlock<C1, C2, C3, C4>(_ content1: C1, _ content2: C2, _ content3: C3, _ content4: C4) -> TupleTransferRepresentation<Item, (C1, C2, C3, C4)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation, C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any } + _TransferEntries.of(content3).map { $0 as Any } + _TransferEntries.of(content4).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }

    public static func buildBlock<C1, C2, C3, C4, C5>(_ content1: C1, _ content2: C2, _ content3: C3, _ content4: C4, _ content5: C5) -> TupleTransferRepresentation<Item, (C1, C2, C3, C4, C5)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation, C5: TransferRepresentation, C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item, C5.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any } + _TransferEntries.of(content3).map { $0 as Any } + _TransferEntries.of(content4).map { $0 as Any } + _TransferEntries.of(content5).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }

    public static func buildBlock<C1, C2, C3, C4, C5, C6>(_ content1: C1, _ content2: C2, _ content3: C3, _ content4: C4, _ content5: C5, _ content6: C6) -> TupleTransferRepresentation<Item, (C1, C2, C3, C4, C5, C6)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation, C5: TransferRepresentation, C6: TransferRepresentation, C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item, C5.Item == Item, C6.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any } + _TransferEntries.of(content3).map { $0 as Any } + _TransferEntries.of(content4).map { $0 as Any } + _TransferEntries.of(content5).map { $0 as Any } + _TransferEntries.of(content6).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }

    public static func buildBlock<C1, C2, C3, C4, C5, C6, C7>(_ content1: C1, _ content2: C2, _ content3: C3, _ content4: C4, _ content5: C5, _ content6: C6, _ content7: C7) -> TupleTransferRepresentation<Item, (C1, C2, C3, C4, C5, C6, C7)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation, C5: TransferRepresentation, C6: TransferRepresentation, C7: TransferRepresentation, C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item, C5.Item == Item, C6.Item == Item, C7.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any } + _TransferEntries.of(content3).map { $0 as Any } + _TransferEntries.of(content4).map { $0 as Any } + _TransferEntries.of(content5).map { $0 as Any } + _TransferEntries.of(content6).map { $0 as Any } + _TransferEntries.of(content7).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }

    public static func buildBlock<C1, C2, C3, C4, C5, C6, C7, C8>(_ content1: C1, _ content2: C2, _ content3: C3, _ content4: C4, _ content5: C5, _ content6: C6, _ content7: C7, _ content8: C8) -> TupleTransferRepresentation<Item, (C1, C2, C3, C4, C5, C6, C7, C8)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation, C5: TransferRepresentation, C6: TransferRepresentation, C7: TransferRepresentation, C8: TransferRepresentation, C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item, C5.Item == Item, C6.Item == Item, C7.Item == Item, C8.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any } + _TransferEntries.of(content3).map { $0 as Any } + _TransferEntries.of(content4).map { $0 as Any } + _TransferEntries.of(content5).map { $0 as Any } + _TransferEntries.of(content6).map { $0 as Any } + _TransferEntries.of(content7).map { $0 as Any } + _TransferEntries.of(content8).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }

    public static func buildBlock<C1, C2, C3, C4, C5, C6, C7, C8, C9>(_ content1: C1, _ content2: C2, _ content3: C3, _ content4: C4, _ content5: C5, _ content6: C6, _ content7: C7, _ content8: C8, _ content9: C9) -> TupleTransferRepresentation<Item, (C1, C2, C3, C4, C5, C6, C7, C8, C9)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation, C5: TransferRepresentation, C6: TransferRepresentation, C7: TransferRepresentation, C8: TransferRepresentation, C9: TransferRepresentation, C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item, C5.Item == Item, C6.Item == Item, C7.Item == Item, C8.Item == Item, C9.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any } + _TransferEntries.of(content3).map { $0 as Any } + _TransferEntries.of(content4).map { $0 as Any } + _TransferEntries.of(content5).map { $0 as Any } + _TransferEntries.of(content6).map { $0 as Any } + _TransferEntries.of(content7).map { $0 as Any } + _TransferEntries.of(content8).map { $0 as Any } + _TransferEntries.of(content9).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }

    public static func buildBlock<C1, C2, C3, C4, C5, C6, C7, C8, C9, C10>(_ content1: C1, _ content2: C2, _ content3: C3, _ content4: C4, _ content5: C5, _ content6: C6, _ content7: C7, _ content8: C8, _ content9: C9, _ content10: C10) -> TupleTransferRepresentation<Item, (C1, C2, C3, C4, C5, C6, C7, C8, C9, C10)>
    where C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation, C5: TransferRepresentation, C6: TransferRepresentation, C7: TransferRepresentation, C8: TransferRepresentation, C9: TransferRepresentation, C10: TransferRepresentation, C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item, C5.Item == Item, C6.Item == Item, C7.Item == Item, C8.Item == Item, C9.Item == Item, C10.Item == Item {
        let entries: [Any] = _TransferEntries.of(content1).map { $0 as Any } + _TransferEntries.of(content2).map { $0 as Any } + _TransferEntries.of(content3).map { $0 as Any } + _TransferEntries.of(content4).map { $0 as Any } + _TransferEntries.of(content5).map { $0 as Any } + _TransferEntries.of(content6).map { $0 as Any } + _TransferEntries.of(content7).map { $0 as Any } + _TransferEntries.of(content8).map { $0 as Any } + _TransferEntries.of(content9).map { $0 as Any } + _TransferEntries.of(content10).map { $0 as Any }
        nonisolated(unsafe) let result = entries
        return TupleTransferRepresentation { result }
    }
}
