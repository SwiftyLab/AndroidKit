// The app's search index: the items every CSSearchableIndex shares, the client state of each index name, and how
// often the user picked each item. It's kept as a binary property list in Application Support/CoreSpotlight, read
// at first use and written after each change.

import Foundation

final class SpotlightStore: @unchecked Sendable {
    static let shared = SpotlightStore()

    /// A request to the index.
    enum Change {
        case index([CSSearchableItem])
        case delete([String])
        case deleteDomains([String])
        case deleteAll
    }

    /// An indexed item, with the protection class of the index that indexed it.
    struct Record {
        var item: CSSearchableItem
        var protectionClass: String?
        /// When it was first indexed, for the order of results of equal rank.
        var order: Int
    }

    private let lock = NSLock()
    private var loaded = false
    private var records: [String: Record] = [:]
    private var clientStates: [String: Data] = [:]
    private var engagements: [String: Int] = [:]
    private var nextOrder = 0
    /// Where the index is kept; nil keeps it in memory only.
    var fileURL: URL? = {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return base.appendingPathComponent("CoreSpotlight", isDirectory: true)
            .appendingPathComponent("index.plist")
    }()

    // MARK: Changes

    func apply(_ changes: [Change], protectionClass: FileProtectionType?, clientState: (String, Data)? = nil) {
        lock.withLock {
            loadIfNeeded()
            for change in changes {
                switch change {
                case .index(let items):
                    for item in items { index(item, protectionClass: protectionClass?.rawValue) }
                case .delete(let identifiers):
                    for identifier in identifiers { records[identifier] = nil }
                case .deleteDomains(let domains):
                    records = records.filter { !Self.domain($0.value.item.domainIdentifier, isIn: domains) }
                case .deleteAll:
                    records.removeAll()
                }
            }
            engagements = engagements.filter { records[$0.key] != nil }
            if let (name, state) = clientState { clientStates[name] = state }
            save()
        }
    }

    private func index(_ item: CSSearchableItem, protectionClass: String?) {
        let identifier = item.uniqueIdentifier
        guard let existing = records[identifier] else {
            records[identifier] = Record(item: item, protectionClass: protectionClass, order: nextOrder)
            nextOrder += 1
            return
        }
        if item.isUpdate {
            // Only the attributes the update sets replace the indexed item's.
            let merged = existing.item
            merged.attributeSet.attributes.merge(item.attributeSet.attributes) { $1 }
            merged.attributeSet.customValues.merge(item.attributeSet.customValues) { $1 }
            if let domain = item.domainIdentifier { merged.domainIdentifier = domain }
            if let expiration = item._expirationDate { merged._expirationDate = expiration }
            records[identifier]?.item = merged
        } else {
            records[identifier]?.item = item
        }
        records[identifier]?.protectionClass = protectionClass
    }

    /// Whether `domain` is one of `domains` or inside one (`a.b` is inside `a`).
    static func domain(_ domain: String?, isIn domains: [String]) -> Bool {
        guard let domain else { return false }
        return domains.contains { domain == $0 || domain.hasPrefix($0 + ".") }
    }

    func clientState(_ name: String) -> Data? {
        lock.withLock {
            loadIfNeeded()
            return clientStates[name]
        }
    }

    /// Records that the user picked an item, which ranks it higher in later user queries.
    func engage(_ identifier: String) {
        lock.withLock {
            loadIfNeeded()
            engagements[identifier, default: 0] += 1
            save()
        }
    }

    /// The items that haven't expired, in the protection classes given (all when empty), in indexing order, with
    /// how often each was picked.
    func snapshot(protectionClasses: [FileProtectionType] = []) -> [(record: Record, engagement: Int)] {
        lock.withLock {
            loadIfNeeded()
            let now = Date()
            let expired = records.filter { ($0.value.item._expirationDate ?? .distantFuture) <= now }
            if !expired.isEmpty {
                for key in expired.keys { records[key] = nil }
                save()
            }
            let classes = Set(protectionClasses.map(\.rawValue))
            return records.values
                .filter { classes.isEmpty || classes.contains($0.protectionClass ?? "") }
                .sorted { $0.order < $1.order }
                .map { ($0, engagements[$0.item.uniqueIdentifier] ?? 0) }
        }
    }

    // MARK: File

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return }
        for entry in plist["items"] as? [[String: Any]] ?? [] {
            guard let item = Self.item(from: entry) else { continue }
            let order = (entry["order"] as? NSNumber)?.intValue ?? nextOrder
            records[item.uniqueIdentifier] = Record(
                item: item, protectionClass: entry["protectionClass"] as? String, order: order
            )
            nextOrder = Swift.max(nextOrder, order + 1)
        }
        clientStates = plist["clientStates"] as? [String: Data] ?? [:]
        for (key, value) in plist["engagements"] as? [String: Any] ?? [:] {
            engagements[key] = (value as? NSNumber)?.intValue
        }
    }

    private func save() {
        guard let fileURL else { return }
        var items: [[String: Any]] = []
        for record in records.values.sorted(by: { $0.order < $1.order }) {
            var entry = Self.propertyList(of: record.item)
            entry["order"] = NSNumber(value: record.order)
            if let protection = record.protectionClass { entry["protectionClass"] = protection }
            items.append(entry)
        }
        let plist: [String: Any] = [
            "items": items, "clientStates": clientStates,
            "engagements": engagements.mapValues { NSNumber(value: $0) },
        ]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: Property lists

    static func propertyList(of item: CSSearchableItem) -> [String: Any] {
        var entry: [String: Any] = [
            "id": item.uniqueIdentifier,
            "attributes": propertyList(of: item.attributeSet),
        ]
        if let domain = item.domainIdentifier { entry["domain"] = domain }
        if let expiration = item._expirationDate { entry["expiration"] = expiration }
        if item.isUpdate { entry["isUpdate"] = true }
        return entry
    }

    static func item(from entry: [String: Any]) -> CSSearchableItem? {
        guard let identifier = entry["id"] as? String else { return nil }
        let attributes = CSSearchableItemAttributeSet()
        attributes.attributes = [:]
        if let plist = entry["attributes"] { restore(attributes, from: plist) }
        let item = CSSearchableItem(
            uniqueIdentifier: identifier, domainIdentifier: entry["domain"] as? String, attributeSet: attributes
        )
        item._expirationDate = entry["expiration"] as? Date
        item.isUpdate = entry["isUpdate"] as? Bool ?? false
        return item
    }

    static func propertyList(of attributes: CSSearchableItemAttributeSet) -> [String: Any] {
        var custom: [String: Any] = [:]
        for (key, value) in attributes.customValues {
            if let plist = encode(value) { custom[key] = plist }
        }
        return ["values": attributes.attributes.compactMapValues(encode), "custom": custom]
    }

    static func restore(_ attributes: CSSearchableItemAttributeSet, from plist: Any) {
        guard let plist = plist as? [String: Any] else { return }
        for (key, value) in plist["values"] as? [String: Any] ?? [:] {
            attributes.attributes[key] = decode(value)
        }
        for (key, value) in plist["custom"] as? [String: Any] ?? [:] {
            if let decoded = decode(value) as? any NSSecureCoding { attributes.customValues[key] = decoded }
            else if let decoded = decode(value) { attributes.customValues[key] = bridge(decoded) }
        }
    }

    /// A Swift value as the Foundation object custom attributes hold.
    private static func bridge(_ value: Any) -> any NSSecureCoding {
        switch value {
        case let string as String: return NSString(string: string)
        case let date as Date: return NSDate(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate)
        case let data as Data: return NSData(data: data)
        case let url as URL: return NSURL(string: url.absoluteString) ?? NSString(string: url.absoluteString)
        case let array as [Any]: return NSArray(array: array.map(bridge))
        default: return NSString(string: String(describing: value))
        }
    }

    /// A value as a property list: plain values as they are, URLs, content types and people as tagged dictionaries.
    private static func encode(_ value: Any) -> Any? {
        switch value {
        case let url as URL: return ["$url": url.absoluteString]
        case let url as NSURL: return ["$url": url.absoluteString]
        case let type as UTType: return ["$type": type.identifier]
        case let person as CSPerson:
            var plist: [String: Any] = ["handles": person.handles, "handleIdentifier": person.handleIdentifier]
            if let name = person.displayName { plist["displayName"] = name }
            if let contact = person.contactIdentifier { plist["contactIdentifier"] = contact }
            return ["$person": plist]
        case let string as String: return string
        case let number as NSNumber: return number
        case let date as Date: return date
        case let data as Data: return data
        case let array as [Any]: return array.compactMap(encode)
        case let dictionary as [String: Any]: return ["$dictionary": dictionary.compactMapValues(encode)]
        default: return nil
        }
    }

    private static func decode(_ value: Any) -> Any? {
        if let dictionary = value as? [String: Any] {
            if let url = dictionary["$url"] as? String { return URL(string: url) }
            if let type = dictionary["$type"] as? String { return UTType(type) }
            if let person = dictionary["$person"] as? [String: Any] {
                let decoded = CSPerson(
                    displayName: person["displayName"] as? String, handles: person["handles"] as? [String] ?? [],
                    handleIdentifier: person["handleIdentifier"] as? String ?? ""
                )
                decoded.contactIdentifier = person["contactIdentifier"] as? String
                return decoded
            }
            if let inner = dictionary["$dictionary"] as? [String: Any] { return inner.compactMapValues(decode) }
            return nil
        }
        // Numbers may come back as Swift values; attributes hold NSNumbers.
        if value is NSNumber || value is Int || value is Double || value is Bool {
            if let number = value as? NSNumber { return number }
            if let int = value as? Int { return NSNumber(value: int) }
            if let double = value as? Double { return NSNumber(value: double) }
            if let bool = value as? Bool { return NSNumber(value: bool) }
        }
        if let array = value as? [Any] {
            let decoded = array.compactMap(decode)
            if let strings = decoded as? [String] { return strings }
            if let dates = decoded as? [Date] { return dates }
            if let people = decoded as? [CSPerson] { return people }
            return decoded
        }
        return value
    }
}
