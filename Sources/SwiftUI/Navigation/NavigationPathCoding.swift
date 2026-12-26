// NavigationPath's codable form: each element's type name and its JSON, so a path of Codable values can be saved
// and restored.
import Foundation

extension NavigationPath {
    /// The path in a form that can be encoded, or nil if an element isn't `Codable`.
    public var codable: NavigationPath.CodableRepresentation? {
        var items: [CodableRepresentation.Item] = []
        for element in elements {
            guard let value = element.base as? any (Codable & Hashable) else { return nil }
            items.append(CodableRepresentation.Item(value))
        }
        return CodableRepresentation(items: items)
    }

    /// A path with a decoded representation's elements.
    public init(_ codable: NavigationPath.CodableRepresentation) {
        self.init()
        elements = codable.items.map(\.value)
    }

    /// A path's elements as type names and JSON. It encodes as a flat list of strings, a type name then that
    /// value's JSON, last element first; decoding finds each type by its name, which must be a type in the app.
    public struct CodableRepresentation: Codable, Equatable {
        struct Item: Equatable {
            let typeName: String
            let value: AnyHashable
            let json: () throws -> String

            init<V: Codable & Hashable>(_ value: V) {
                typeName = _mangledTypeName(V.self) ?? _typeName(V.self)
                self.value = AnyHashable(value)
                json = { String(decoding: try JSONEncoder().encode(value), as: UTF8.self) }
            }

            static func == (a: Item, b: Item) -> Bool { a.value == b.value }
        }

        let items: [Item]

        init(items: [Item]) { self.items = items }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            for item in items.reversed() {
                try container.encode(item.typeName)
                try container.encode(item.json())
            }
        }

        public init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            var items: [Item] = []
            while !container.isAtEnd {
                let name = try container.decode(String.self)
                let json = try container.decode(String.self)
                guard let type = _typeByName(name) as? any (Codable & Hashable).Type else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "No Codable, Hashable type named \(name)")
                }
                items.append(try Self.decode(type, from: json))
            }
            self.items = items.reversed()
        }

        private static func decode<V: Codable & Hashable>(_ type: V.Type, from json: String) throws -> Item {
            Item(try JSONDecoder().decode(V.self, from: Data(json.utf8)))
        }
    }
}
