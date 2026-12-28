// lint-allow: description: an entity identifier's description is the string its activity identifier parses.
// The parts of AppIntents an app runs in its own process: resolvers, dependencies, donations, entity
// identifiers and collections, parameter options, URL representations, value types and property queries.

@testable import AppIntents
import Foundation
import Testing

// MARK: Fixtures

final class CounterStore: @unchecked Sendable {
    private let lock = NSLock()
    private var storedCount = 0
    var count: Int { lock.withLock { storedCount } }
    func add(_ amount: Int) { lock.withLock { storedCount += amount } }
}

struct AddToCounterIntent: AppIntent {
    static let title: LocalizedStringResource = "Add to Counter"

    @Parameter(title: "Amount", default: 1, inclusiveRange: (1, 10))
    var amount: Int

    @Dependency(key: "coverage-counter")
    var store: CounterStore

    init() {}
    init(amount: Int) { self.amount = amount }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        store.add(amount)
        return .result(value: store.count)
    }
}

struct PlainIntent: AppIntent {
    static let title: LocalizedStringResource = "Plain"
    func perform() async throws -> some IntentResult { .result() }
}

struct RackEntity: URLRepresentableEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Shelf")
    static let defaultQuery = RackQuery()
    static var urlRepresentation: URLRepresentation { "https://example.org/shelves/\(.id)" }

    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

struct RackQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [RackEntity] {
        identifiers.filter { $0.hasPrefix("s") }.map(RackEntity.init(id:))
    }
}

struct OpenShelfIntent: URLRepresentableIntent {
    static let title: LocalizedStringResource = "Open Shelf"
    static var urlRepresentation: URLRepresentation { "https://example.org/open?shelf=\(\.$name)" }

    @Parameter(title: "Name")
    var name: String
}

enum SizeEnum: String, URLRepresentableEnum {
    case small, large
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Size")
    static let caseDisplayRepresentations: [SizeEnum: DisplayRepresentation] = [.small: "Small", .large: "Large"]
    static var urlRepresentation: URLRepresentation { "https://example.org/sizes/\(.rawValue)" }
}

// MARK: Tests

@Suite struct ResolverTests {
    @Test func numbersFromText() async throws {
        let context = IntentParameter<Int>(title: "Count")._context
        #expect(try await IntFromStringResolver().resolve(from: "42", context: context) == 42)
        #expect(try await IntFromStringResolver(radix: 16).resolve(from: "ff", context: context) == 255)
        #expect(try await IntFromStringResolver().resolve(from: "many", context: context) == nil)
        #expect(try await IntFromDoubleResolver(roundingRule: .up).resolve(from: 2.1, context: context) == 3)
    }

    @Test func otherConversions() async throws {
        let urls = IntentParameter<URL>(title: "Link")._context
        #expect(try await URLFromStringResolver().resolve(from: "https://example.org", context: urls)?.host == "example.org")
        let flags = IntentParameter<Bool>(title: "Flag")._context
        #expect(try await BoolFromStringResolver().resolve(from: "yes", context: flags) == true)
        #expect(try await BoolFromStringResolver().resolve(from: "false", context: flags) == false)
        let doubles = IntentParameter<Double>(title: "Ratio")._context
        #expect(try await DoubleFromIntResolver().resolve(from: 3, context: doubles) == 3)
    }

    @Test func rangeIsChecked() async throws {
        let parameter = IntentParameter<Int>(title: "Amount", default: 1, inclusiveRange: (1, 10))
        let context = parameter._context
        #expect(try await IntResolver().resolve(from: 5, context: context) == 5)
        await #expect(throws: AppIntentError.self) { _ = try await IntResolver().resolve(from: 11, context: context) }
    }
}

@Suite(.serialized) struct RunningTests {
    @Test func callAsFunctionLoadsDependenciesAndDonates() async throws {
        let store = CounterStore()
        AppDependencyManager.shared.add(key: "coverage-counter", dependency: store)
        #expect(try await AddToCounterIntent(amount: 3)() == 3)
        #expect(try await AddToCounterIntent(amount: 2)(donate: false) == 5)
        let deleted = try await IntentDonationManager.shared.deleteDonations(matching: .intentType(AddToCounterIntent.self))
        #expect(deleted.count == 1)
    }

    @Test func missingDependencyReportsItself() {
        let manager = AppDependencyManager()
        manager.add(dependency: 7)
        let number = AppDependency<Int>(manager: manager)
        #expect(number.wrappedValue == 7)
        let fallback = AppDependency<String>(manager: manager, default: "none")
        #expect(fallback.wrappedValue == "none")
    }

    @Test func donationsCanBeDeleted() async throws {
        let first = try await IntentDonationManager.shared.donate(intent: PlainIntent())
        let second = try await IntentDonationManager.shared.donate(intent: PlainIntent())
        #expect(first != second)
        let deleted = try await IntentDonationManager.shared.deleteDonations(matching: .donationIdentifier(first))
        #expect(deleted == [first])
        let rest = try await IntentDonationManager.shared.deleteDonations(matching: .intentType(PlainIntent.self))
        #expect(rest == [second])
    }

    @Test func parameterDefaultsAndOptions() {
        let intent = AddToCounterIntent()
        #expect(intent.amount == 1)
        #expect(intent.$amount._context.inclusiveRange?.lowerBound == 1)
        #expect(intent.$amount._context.inclusiveRange?.upperBound == 10)
    }
}

@Suite struct EntityValueTests {
    @Test func identifiersRoundTrip() throws {
        let identifier = EntityIdentifier(for: RackEntity.self, identifier: "s1")
        #expect(identifier.identifier == "s1")
        let parsed = try #require(EntityIdentifier(activityIdentifier: identifier.description))
        #expect(parsed == identifier)
        #expect(EntityIdentifier(activityIdentifier: "no-separator") == nil)
    }

    @Test func collectionsResolveThroughTheQuery() async throws {
        var shelves = EntityCollection<RackEntity>(identifiers: ["s1"])
        shelves.append("x2")
        shelves.append(RackEntity(id: "s3"))
        #expect(shelves.contains("x2"))
        shelves.remove("x2")
        let resolved = try await shelves.resolvedEntities()
        #expect(resolved.map(\.id) == ["s1", "s3"])
    }

    @Test func urlRepresentations() async throws {
        let entityURL = await RackEntity(id: "top shelf").urlRepresentation
        #expect(entityURL?.absoluteString == "https://example.org/shelves/top%20shelf")
        let enumURL = SizeEnum.large.urlRepresentation
        #expect(enumURL?.absoluteString == "https://example.org/sizes/large")
        let open = try await OpenURLIntent(urlRepresentable: RackEntity(id: "s9"))
        #expect(open.url.absoluteString == "https://example.org/shelves/s9")
    }

    @Test func peopleAndMoney() {
        let person = IntentPerson(
            identifier: .applicationDefined("p1"), name: .displayName("Ada Lovelace"),
            handle: IntentPerson.Handle(emailAddress: "ada@example.org")
        )
        #expect(person.identifier == .applicationDefined("p1"))
        #expect(person.handle != nil)
        #expect(!person.isMe)
        let amount = IntentCurrencyAmount(amount: 12.5, currencyCode: "EUR")
        #expect(amount.currencyCode == "EUR")
    }

    @Test func errorsMatchTheirReasons() {
        let error = AppIntentError.Unrecoverable.entityNotFound
        #expect(error == AppIntentError.Unrecoverable.entityNotFound)
        #expect(!error.localizedDescription.isEmpty)
    }
}

@Suite struct PropertyQueryTests {
    @Test func comparatorsMapTheirValues() {
        let equal = EqualToComparator<EntityProperty<String>, String, String> { $0.uppercased() }
        #expect(equal.kind == "equalTo")
        let between = IsBetweenComparator<EntityProperty<Int>, Int, Int, ClosedRange<Int>> { $0...$1 }
        #expect(between.kind == "isBetween")
    }
}
