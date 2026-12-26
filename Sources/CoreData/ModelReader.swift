import Foundation

/// Reads the models Xcode's data model editor saves: an `.xcdatamodeld` folder holds one `.xcdatamodel` folder
/// per version, and each holds a `contents` XML file listing entities, attributes, relationships, configurations
/// and fetch request templates. Xcode compiles them to `.momd` for iOS; here the source is read directly.
enum _CDModelReader {
    struct Parsed {
        var entities: [NSEntityDescription] = []
        var configurations: [String: [NSEntityDescription]] = [:]
        var fetchRequests: [String: NSFetchRequest<NSFetchRequestResult>] = [:]
    }

    /// The models in `bundle`'s top folder.
    static func modelURLs(in bundle: Bundle) -> [URL] {
        guard let folder = bundle.resourceURL,
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.sorted().filter { ["xcdatamodeld", "xcdatamodel"].contains(($0 as NSString).pathExtension) }
            .map { folder.appendingPathComponent($0) }
    }

    /// The model named `name` in `bundle`, as `NSPersistentContainer(name:)` looks it up.
    static func modelURL(named name: String, in bundle: Bundle) -> URL? {
        for ext in ["xcdatamodeld", "xcdatamodel", "momd", "mom"] {
            if let url = bundle.url(forResource: name, withExtension: ext) { return url }
        }
        return nil
    }

    static func read(_ url: URL) -> Parsed? {
        guard let contents = contentsFile(url), let data = FileManager.default.contents(atPath: contents.path),
              let text = String(data: data, encoding: .utf8), let root = _CDXMLElement.parse(text), root.name == "model" else {
            return nil
        }
        return build(root)
    }

    /// The `contents` file of a model: the current version's for an `.xcdatamodeld`.
    private static func contentsFile(_ url: URL) -> URL? {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { return nil }
        if !isFolder.boolValue { return url.lastPathComponent == "contents" ? url : nil }
        switch url.pathExtension {
        case "xcdatamodel": return url.appendingPathComponent("contents")
        case "xcdatamodeld":
            let versions = ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [])
                .filter { ($0 as NSString).pathExtension == "xcdatamodel" }
                .sorted { $0.compare($1, options: .numeric) == .orderedAscending }
            var current = versions.last
            // `.xccurrentversion` names the current version; it's hidden, so a packed bundle may lack it.
            for marker in [".xccurrentversion", "xccurrentversion"] {
                let path = url.appendingPathComponent(marker).path
                if let data = FileManager.default.contents(atPath: path),
                   let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                   let name = plist["_XCCurrentVersionName"] as? String, versions.contains(name) {
                    current = name
                }
            }
            return current.map { url.appendingPathComponent($0).appendingPathComponent("contents") }
        default: return nil
        }
    }

    private static func yes(_ value: String?) -> Bool { value == "YES" }

    static func attributeType(_ name: String?) -> NSAttributeType {
        switch name {
        case "Integer 16": return .integer16AttributeType
        case "Integer 32": return .integer32AttributeType
        case "Integer 64": return .integer64AttributeType
        case "Decimal": return .decimalAttributeType
        case "Double": return .doubleAttributeType
        case "Float": return .floatAttributeType
        case "String": return .stringAttributeType
        case "Boolean": return .booleanAttributeType
        case "Date": return .dateAttributeType
        case "Binary": return .binaryDataAttributeType
        case "UUID": return .UUIDAttributeType
        case "URI": return .URIAttributeType
        case "Transformable": return .transformableAttributeType
        case "ObjectID": return .objectIDAttributeType
        case "Composite": return .compositeAttributeType
        default: return .undefinedAttributeType
        }
    }

    private static func defaultValue(_ string: String?, _ element: _CDXMLElement, _ type: NSAttributeType) -> Any? {
        if type == .dateAttributeType, let interval = element["defaultDateTimeInterval"].flatMap(Double.init) {
            return Date(timeIntervalSinceReferenceDate: interval)
        }
        guard let string else { return nil }
        switch type {
        case .integer16AttributeType: return Int16(string) ?? Double(string).flatMap { Int16(exactly: $0) }
        case .integer32AttributeType: return Int32(string) ?? Double(string).flatMap { Int32(exactly: $0) }
        case .integer64AttributeType: return Int64(string) ?? Double(string).flatMap { Int64(exactly: $0) }
        case .doubleAttributeType: return Double(string)
        case .floatAttributeType: return Float(string)
        case .decimalAttributeType: return Decimal(string: string)
        case .booleanAttributeType: return string == "YES" || string == "1" || string.lowercased() == "true"
        case .stringAttributeType: return string
        case .UUIDAttributeType: return UUID(uuidString: string)
        case .URIAttributeType: return URL(string: string)
        default: return nil
        }
    }

    private static func userInfo(_ element: _CDXMLElement) -> [AnyHashable: Any]? {
        guard let info = element.children.first(where: { $0.name == "userInfo" }) else { return nil }
        var result: [AnyHashable: Any] = [:]
        for entry in info.children where entry.name == "entry" {
            if let key = entry["key"] { result[key] = entry["value"] ?? "" }
        }
        return result
    }

    private static func build(_ root: _CDXMLElement) -> Parsed {
        var parsed = Parsed()
        var parents: [(NSEntityDescription, String)] = []
        for element in root.children where element.name == "entity" {
            let entity = NSEntityDescription()
            entity.name = element["name"]
            var className = element["representedClassName"] ?? "NSManagedObject"
            if className.hasPrefix(".") { className.removeFirst() }
            entity.managedObjectClassName = className
            entity.isAbstract = yes(element["isAbstract"])
            entity.renamingIdentifier = element["elementID"]
            entity.versionHashModifier = element["versionHashModifier"]
            entity.userInfo = userInfo(element)
            var properties: [NSPropertyDescription] = []
            for child in element.children {
                switch child.name {
                case "attribute":
                    let attribute = NSAttributeDescription()
                    attribute.attributeType = attributeType(child["attributeType"])
                    attribute.defaultValue = defaultValue(child["defaultValueString"], child, attribute.attributeType)
                    attribute.valueTransformerName = child["valueTransformerName"]
                    if let custom = child["customClassName"] { attribute.attributeValueClassName = custom }
                    attribute.allowsExternalBinaryDataStorage = yes(child["allowsExternalBinaryDataStorage"])
                    attribute.preservesValueInHistoryOnDeletion = yes(child["preserveAfterDeletion"])
                    attribute.allowsCloudEncryption = yes(child["allowsCloudEncryption"])
                    properties.append(attribute)
                case "relationship":
                    let relationship = NSRelationshipDescription()
                    relationship._destinationName = child["destinationEntity"]
                    relationship._inverseName = child["inverseName"]
                    let toMany = yes(child["toMany"])
                    relationship.maxCount = child["maxCount"].flatMap(Int.init) ?? (toMany ? 0 : 1)
                    if toMany, relationship.maxCount == 1 { relationship.maxCount = 0 }
                    relationship.minCount = child["minCount"].flatMap(Int.init) ?? 0
                    relationship.isOrdered = yes(child["ordered"])
                    switch child["deletionRule"] {
                    case "Cascade": relationship.deleteRule = .cascadeDeleteRule
                    case "Deny": relationship.deleteRule = .denyDeleteRule
                    case "No Action": relationship.deleteRule = .noActionDeleteRule
                    default: relationship.deleteRule = .nullifyDeleteRule
                    }
                    properties.append(relationship)
                case "fetchedProperty":
                    let fetched = NSFetchedPropertyDescription()
                    if let request = child.children.first(where: { $0.name == "fetchRequest" }) {
                        fetched.fetchRequest = fetchRequest(request)
                    }
                    properties.append(fetched)
                case "uniquenessConstraints":
                    entity.uniquenessConstraints = child.children.filter { $0.name == "uniquenessConstraint" }.map { constraint in
                        constraint.children.compactMap { $0["value"] } as [Any]
                    }
                    continue
                default: continue
                }
                let property = properties[properties.count - 1]
                property.name = child["name"] ?? ""
                property.isOptional = yes(child["optional"])
                property.isTransient = yes(child["transient"])
                property.renamingIdentifier = child["elementID"]
                property.versionHashModifier = child["versionHashModifier"]
                property.userInfo = userInfo(child)
            }
            entity.properties = properties
            let indexes: [NSFetchIndexDescription] = element.children.filter { $0.name == "fetchIndex" }.map { index in
                let elements = index.children.filter { $0.name == "fetchIndexElement" }.compactMap { item -> NSFetchIndexElementDescription? in
                    guard let property = properties.first(where: { $0.name == item["property"] }) else { return nil }
                    let element = NSFetchIndexElementDescription(property: property, collationType: item["type"] == "RTree" ? .rTree : .binary)
                    element.isAscending = item["order"] != "descending"
                    return element
                }
                return NSFetchIndexDescription(name: index["name"] ?? "", elements: elements)
            }
            entity.indexes = indexes
            if let parent = element["parentEntity"] { parents.append((entity, parent)) }
            parsed.entities.append(entity)
        }
        let byName = Dictionary(parsed.entities.compactMap { e in e.name.map { ($0, e) } }, uniquingKeysWith: { a, _ in a })
        for parent in Set(parents.map(\.1)) {
            byName[parent]?.subentities = parents.filter { $0.1 == parent }.map(\.0)
        }
        for element in root.children where element.name == "configuration" {
            guard let name = element["name"] else { continue }
            parsed.configurations[name] = element.children.compactMap { $0["name"].flatMap { byName[$0] } }
        }
        for element in root.children where element.name == "fetchRequest" {
            if let name = element["name"] { parsed.fetchRequests[name] = fetchRequest(element) }
        }
        return parsed
    }

    private static func fetchRequest(_ element: _CDXMLElement) -> NSFetchRequest<NSFetchRequestResult> {
        let request = NSFetchRequest<NSFetchRequestResult>()
        request._entityName = element["entity"]
        if let format = element["predicateString"], !format.isEmpty {
            request.predicate = NSPredicate(format: format, argumentArray: nil)
        }
        request.fetchLimit = element["fetchLimit"].flatMap(Int.init) ?? 0
        request.fetchBatchSize = element["fetchBatchSize"].flatMap(Int.init) ?? 0
        if element["resultType"] == "2" { request.resultType = .dictionaryResultType }
        return request
    }

    /// Points relationships at their destination and inverse by the names the data model gives.
    static func resolveRelationships(_ entities: [NSEntityDescription]) {
        let all = entities.flatMap(\._selfAndSubentities)
        let byName = Dictionary(all.compactMap { e in e.name.map { ($0, e) } }, uniquingKeysWith: { a, _ in a })
        for entity in all {
            for case let relationship as NSRelationshipDescription in entity.properties {
                if relationship._destination == nil, let name = relationship._destinationName {
                    relationship._destination = byName[name]
                }
                if relationship._inverse == nil, let name = relationship._inverseName {
                    relationship._inverse = relationship._destination?.relationshipsByName[name]
                }
            }
        }
    }
}

/// An element of a small XML document: enough for data models (elements and attributes; text is skipped).
struct _CDXMLElement {
    var name: String
    var attributes: [String: String] = [:]
    var children: [_CDXMLElement] = []

    subscript(key: String) -> String? { attributes[key] }

    /// The root element of `text`, or nil when it isn't well formed.
    static func parse(_ text: String) -> _CDXMLElement? {
        let chars = Array(text.unicodeScalars)
        var i = 0
        var stack: [_CDXMLElement] = []
        var root: _CDXMLElement?

        func skip(until marker: String) {
            let m = Array(marker.unicodeScalars)
            while i < chars.count {
                if chars[i] == m[0], i + m.count <= chars.count, Array(chars[i..<(i + m.count)]) == m { i += m.count; return }
                i += 1
            }
        }
        func readName() -> String {
            var name = ""
            while i < chars.count, !CharacterSet.whitespacesAndNewlines.contains(chars[i]), !"/>=".unicodeScalars.contains(chars[i]) {
                name.unicodeScalars.append(chars[i]); i += 1
            }
            return name
        }
        func skipSpace() {
            while i < chars.count, CharacterSet.whitespacesAndNewlines.contains(chars[i]) { i += 1 }
        }

        while i < chars.count {
            guard chars[i] == "<" else { i += 1; continue }
            i += 1
            guard i < chars.count else { return nil }
            if chars[i] == "?" { skip(until: "?>"); continue }
            if chars[i] == "!" {
                if i + 2 < chars.count, chars[i + 1] == "-", chars[i + 2] == "-" { skip(until: "-->") } else { skip(until: ">") }
                continue
            }
            if chars[i] == "/" {
                i += 1
                _ = readName()
                skip(until: ">")
                guard let done = stack.popLast() else { return nil }
                if stack.isEmpty { root = done } else { stack[stack.count - 1].children.append(done) }
                continue
            }
            var element = _CDXMLElement(name: readName())
            var selfClosing = false
            while i < chars.count {
                skipSpace()
                guard i < chars.count else { return nil }
                if chars[i] == "/" { selfClosing = true; i += 1; continue }
                if chars[i] == ">" { i += 1; break }
                let key = readName()
                skipSpace()
                guard i < chars.count, chars[i] == "=" else { return nil }
                i += 1
                skipSpace()
                guard i < chars.count, chars[i] == "\"" || chars[i] == "'" else { return nil }
                let quote = chars[i]
                i += 1
                var value = ""
                while i < chars.count, chars[i] != quote { value.unicodeScalars.append(chars[i]); i += 1 }
                i += 1
                element.attributes[key] = decode(value)
            }
            if selfClosing {
                if stack.isEmpty { root = element } else { stack[stack.count - 1].children.append(element) }
            } else {
                stack.append(element)
            }
        }
        return stack.isEmpty ? root : nil
    }

    private static func decode(_ value: String) -> String {
        guard value.contains("&") else { return value }
        var result = ""
        var rest = Substring(value)
        while let amp = rest.firstIndex(of: "&") {
            result += rest[..<amp]
            guard let semi = rest[amp...].firstIndex(of: ";") else { result += rest[amp...]; return result }
            let entity = rest[rest.index(after: amp)..<semi]
            switch entity {
            case "amp": result += "&"
            case "lt": result += "<"
            case "gt": result += ">"
            case "quot": result += "\""
            case "apos": result += "'"
            default:
                let code = entity.hasPrefix("#x") ? UInt32(entity.dropFirst(2), radix: 16)
                    : entity.hasPrefix("#") ? UInt32(entity.dropFirst()) : nil
                if let code, let scalar = Unicode.Scalar(code) { result.unicodeScalars.append(scalar) } else { result += "&\(entity);" }
            }
            rest = rest[rest.index(after: semi)...]
        }
        return result + rest
    }
}
