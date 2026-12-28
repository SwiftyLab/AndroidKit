@testable import AppIntents
import CoreLocation
import Foundation
import Testing

private struct UnitSuffix: Resolver {
    let index: Int
    func resolve(from input: String, context: IntentParameterContext<Int>) async throws -> Int? {
        guard input == "unit-\(index)" else { return nil }
        return index
    }
}

@Suite struct ResolverCatalogJourneyTests {
    @Test func directAndTextInputsShareTheSameLimits() async throws {
        let price = IntentParameter<Double>(title: "Price", inclusiveRange: (1.5, 12.5), resolvers: {
            DoubleFromStringResolver()
            DoubleResolver()
        })
        let text = try #require(price._resolvers.first as? DoubleFromStringResolver)
        let number = try #require(price._resolvers.last as? DoubleResolver)
        let context = price._context
        let parsed = try await text.resolve(from: " 1.50\n", context: context)
        let maximum = try await number.resolve(from: 12.5, context: context)
        let invalid = try await text.resolve(from: "none", context: context)
        #expect(parsed == 1.5 && maximum == 12.5 && invalid == nil)
        await #expect(throws: AppIntentError.self) { try await text.resolve(from: "1.49", context: context) }
        await #expect(throws: AppIntentError.self) { try await number.resolve(from: 12.51, context: context) }
        #expect(price.valueState == .unset)
        price.wrappedValue = try #require(parsed)
        #expect(price.valueState == .set(1.5))
    }

    @Test func resolvedTextCanBecomeAFormattedLabelAndASearchTerm() async throws {
        let string = IntentParameter<String>(title: "Item")._context
        let rich = IntentParameter<AttributedString>(title: "Label")._context
        let query = IntentParameter<StringSearchCriteria>(title: "Query")._context
        let count = try await StringFromIntResolver<Int, String>().resolve(from: 4, context: string)
        let whole = try await StringFromDoubleResolver().resolve(from: 4.0, context: string)
        let price = try await StringFromDoubleResolver().resolve(from: 7.25, context: string)
        #expect(count == "4" && whole == count && price == "7.25")
        let description = "\(try #require(count)) at \(try #require(price))"
        let styled = try await AttributedStringFromStringResolver().resolve(from: description, context: rich)
        let search = try await StringSearchCriteriaFromStringResolverSpecificification().resolve(from: description, context: query)
        #expect(styled == AttributedString("4 at 7.25"))
        #expect(search?.term == "4 at 7.25")
    }

    @Test func resolverDefaultsDoNotInventAnImplicitConversion() {
        func verify<Value: _IntentValue>(_ type: Value.Type) {
            #expect(Array(Value.defaultResolverSpecification).isEmpty)
        }
        verify(String.self)
        verify(Int.self)
        verify(Double.self)
        verify(Bool.self)
        verify(Date.self)
        verify(DateComponents.self)
        verify(URL.self)
        verify(AttributedString.self)
        verify(Duration.self)
        verify(Calendar.RecurrenceRule.self)
        verify(IntentFile.self)
        verify(IntentPerson.self)
        verify(IntentPaymentMethod.self)
        verify(IntentCurrencyAmount.self)
        verify(StringSearchCriteria.self)
        verify(CLPlacemark.self)
        verify(EntityIdentifier.self)
        verify(EntityCollection<BookEntity>.self)
        verify(EntityCollectionSearchCriteria<BookEntity>.self)
        verify(BookEntity.self)
        verify(GenreEnum.self)
        verify(String?.self)
        verify([Int].self)
        verify(Set<String>.self)
    }

    @Test func everyBuilderArityKeepsResolverPrecedence() async throws {
        typealias B = ResolverSpecificationBuilder<Int>
        let r = (1...15).map(UnitSuffix.init(index:))
        let context = IntentParameter<Int>(title: "Unit")._context
        func check(_ specification: some ResolverSpecification, count: Int) async throws {
            let resolved = specification.compactMap { $0 as? UnitSuffix }
            #expect(resolved == Array(r.prefix(count)))
            var matches: [Int] = []
            for resolver in resolved {
                if let value = try await resolver.resolve(from: "unit-\(count)", context: context) { matches.append(value) }
            }
            #expect(matches == (count > 0 ? [count] : []))
        }
        try await check(B.buildBlock(), count: 0)
        try await check(B.buildBlock(r[0]), count: 1)
        try await check(B.buildBlock(r[0], r[1]), count: 2)
        try await check(B.buildBlock(r[0], r[1], r[2]), count: 3)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3]), count: 4)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4]), count: 5)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5]), count: 6)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6]), count: 7)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7]), count: 8)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8]), count: 9)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]), count: 10)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10]), count: 11)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11]), count: 12)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12]), count: 13)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12], r[13]), count: 14)
        try await check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12], r[13], r[14]), count: 15)
    }
}
