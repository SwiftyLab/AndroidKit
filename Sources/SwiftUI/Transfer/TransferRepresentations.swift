// The concrete transfer representations apps build `transferRepresentation` from: data, files, Codable values and
// proxies. Each resolves to one entry per content type (a proxy, to its proxy's entries).
import Foundation
import UniformTypeIdentifiers
import Combine

/// A value as data of a content type.
public struct DataRepresentation<Item: Transferable>: TransferRepresentation, _TransferEntryProviding {
    public typealias Body = Never
    let entry: _TransferEntry<Item>

    public init(contentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data,
                importing: @escaping @Sendable (Data) async throws -> Item) {
        entry = _TransferEntry(contentType: contentType, export: exporting, importData: importing)
    }

    public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data) {
        entry = _TransferEntry(contentType: exportedContentType, export: exporting)
    }

    public init(importedContentType: UTType, importing: @escaping @Sendable (Data) async throws -> Item) {
        entry = _TransferEntry(contentType: importedContentType, importData: importing)
    }

    func _transferEntries() -> [Any] { [entry] }
}

/// A value as a file of a content type: exported files keep their names, and imported ones are read from a copy.
public struct FileRepresentation<Item: Transferable>: TransferRepresentation, _TransferEntryProviding {
    public typealias Body = Never
    let entry: _TransferEntry<Item>

    public init(contentType: UTType, shouldAttemptToOpenInPlace: Bool = false,
                exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile,
                importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) {
        entry = Self.entry(contentType, exporting: exporting, importing: importing)
    }

    public init(exportedContentType: UTType, shouldAllowToOpenInPlace: Bool = false,
                exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile) {
        entry = Self.entry(exportedContentType, exporting: exporting, importing: nil)
    }

    public init(importedContentType: UTType, shouldAttemptToOpenInPlace: Bool = false,
                importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) {
        entry = Self.entry(importedContentType, exporting: nil, importing: importing)
    }

    private static func entry(_ type: UTType, exporting: (@Sendable (Item) async throws -> SentTransferredFile)?,
                              importing: (@Sendable (ReceivedTransferredFile) async throws -> Item)?) -> _TransferEntry<Item> {
        var entry = _TransferEntry<Item>(contentType: type)
        if let exporting {
            entry.exportFile = { item in try await exporting(item).file }
            entry.export = { item in try Data(contentsOf: try await exporting(item).file) }
        }
        if let importing {
            entry.importFile = { file, isOriginal in try await importing(ReceivedTransferredFile(file: file, isOriginalFile: isOriginal)) }
            entry.importData = { data in
                // Data handed over without a file: written to one for the importer.
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let file = directory.appendingPathComponent("Imported" + (type.preferredFilenameExtension.map { "." + $0 } ?? ""))
                try data.write(to: file)
                return try await importing(ReceivedTransferredFile(file: file, isOriginalFile: false))
            }
        }
        return entry
    }

    func _transferEntries() -> [Any] { [entry] }
}

/// A `Codable` value as encoded data of a content type, JSON by default.
public struct CodableRepresentation<Item, Encoder, Decoder>: TransferRepresentation, _TransferEntryProviding
where Item: Transferable, Item: Codable, Encoder: TopLevelEncoder, Encoder: Sendable, Decoder: TopLevelDecoder, Decoder: Sendable,
      Encoder.Output == Data, Decoder.Input == Data {
    public typealias Body = Never
    let entry: _TransferEntry<Item>

    public init(for itemType: Item.Type = Item.self, contentType: UTType) where Encoder == JSONEncoder, Decoder == JSONDecoder {
        self.init(for: itemType, contentType: contentType, encoder: JSONEncoder(), decoder: JSONDecoder())
    }

    public init(for itemType: Item.Type = Item.self, contentType: UTType, encoder: Encoder, decoder: Decoder) {
        nonisolated(unsafe) let encoder = encoder, decoder = decoder
        entry = _TransferEntry(contentType: contentType, export: { try encoder.encode($0) },
                               importData: { try decoder.decode(Item.self, from: $0) })
    }

    func _transferEntries() -> [Any] { [entry] }
}

/// A value transferred as another transferable value: the proxy's content types, through the conversions.
public struct ProxyRepresentation<Item, ProxyRepresentation>: TransferRepresentation, _TransferEntryProviding
where Item: Transferable, ProxyRepresentation: Transferable {
    public typealias Body = Never
    let exporting: (@Sendable (Item) async throws -> ProxyRepresentation)?
    let importing: (@Sendable (ProxyRepresentation) async throws -> Item)?
    /// The proxy made without waiting, for the file name it suggests.
    let immediate: (@Sendable (Item) -> ProxyRepresentation?)?

    public init(exporting: @escaping @Sendable (Item) async throws -> ProxyRepresentation) {
        self.exporting = exporting
        importing = nil
        immediate = nil
    }

    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation) {
        self.exporting = { try exporting($0) }
        importing = nil
        immediate = { try? exporting($0) }
    }

    public init(exporting: @escaping @Sendable (Item) async throws -> ProxyRepresentation,
                importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) {
        self.exporting = exporting
        self.importing = importing
        immediate = nil
    }

    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation,
                importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) {
        self.exporting = { try exporting($0) }
        self.importing = importing
        immediate = { try? exporting($0) }
    }

    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation,
                importing: @escaping @Sendable (ProxyRepresentation) throws -> Item) {
        self.exporting = { try exporting($0) }
        self.importing = { try importing($0) }
        immediate = { try? exporting($0) }
    }

    public init(importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) {
        exporting = nil
        self.importing = importing
        immediate = nil
    }

    public init(importing: @escaping @Sendable (ProxyRepresentation) throws -> Item) {
        exporting = nil
        self.importing = { try importing($0) }
        immediate = nil
    }

    func _transferEntries() -> [Any] {
        let exporting = exporting, importing = importing, immediate = immediate
        return _TransferEntries.of(ProxyRepresentation.self).compactMap { proxy -> _TransferEntry<Item>? in
            var entry = _TransferEntry<Item>(contentType: proxy.contentType, visibility: proxy.visibility)
            if let exporting, let export = proxy.export {
                let condition = proxy.condition
                entry.export = { item in try await export(exporting(item)) }
                if let exportFile = proxy.exportFile { entry.exportFile = { item in try await exportFile(exporting(item)) } }
                if let immediate {
                    if let name = proxy.fileName { entry.fileName = { item in immediate(item).flatMap(name) } }
                    if let condition { entry.condition = { item in immediate(item).map(condition) ?? true } }
                }
            }
            if let importing, let importData = proxy.importData {
                entry.importData = { data in try await importing(importData(data)) }
                if let importFile = proxy.importFile { entry.importFile = { file, original in try await importing(importFile(file, original)) } }
            }
            return entry.export == nil && entry.importData == nil ? nil : entry
        }
    }
}
