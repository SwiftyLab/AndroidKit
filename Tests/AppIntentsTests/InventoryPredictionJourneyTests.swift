@testable import AppIntents
import Foundation
import Testing

private struct ShelfInventory: AppIntent {
    static let title: LocalizedStringResource = "Count books"
    @Parameter(title: "Fiction") var fiction: Int
    @Parameter(title: "Poetry") var poetry: Int
    @Parameter(title: "Science") var science: Int
    @Parameter(title: "History") var history: Int
    @Parameter(title: "Music") var music: Int
    @Parameter(title: "Art") var art: Int
    @Parameter(title: "Travel") var travel: Int
    @Parameter(title: "Biography") var biography: Int
    @Parameter(title: "Mystery") var mystery: Int
    @Parameter(title: "Fantasy") var fantasy: Int
    @Parameter(title: "Nature") var nature: Int
    @Parameter(title: "Computing") var computing: Int
    @Parameter(title: "Sports") var sports: Int
    @Parameter(title: "Essays") var essays: Int
    @Parameter(title: "Drama") var drama: Int
    func perform() async throws -> some IntentResult { .result() }
}

@Suite struct InventoryPredictionJourneyTests {
    private typealias Field = KeyPath<ShelfInventory, IntentParameter<Int>>
    private typealias Dependency = IntentParameterDependency<ShelfInventory>

    @Test func predictionsAndDependenciesUseTheSameFieldsInOrder() throws {
        let intent = ShelfInventory()
        let fields: [Field] = [
            \.$fiction, \.$poetry, \.$science, \.$history, \.$music,
            \.$art, \.$travel, \.$biography, \.$mystery, \.$fantasy,
            \.$nature, \.$computing, \.$sports, \.$essays, \.$drama,
        ]
        for (index, field) in fields.enumerated() { intent[keyPath: field].wrappedValue = index + 1 }
        let f = fields
        func check<T>(_ prediction: IntentPrediction<ShelfInventory, T>, _ dependency: Dependency, _ count: Int) throws {
            let keys = try Mirror(reflecting: prediction.parameters).children.map { try #require($0.value as? Field) }
            #expect(keys == Array(fields.prefix(count)))
            #expect(dependency.keyPaths == keys.map { $0 as AnyKeyPath })
            #expect(keys.map { intent[keyPath: $0].wrappedValue } == Array(1...count))
        }
        #expect(Dependency(f[0]).keyPaths == [fields[0]])
        typealias Keys3 = (Field, Field, Field)
        let p3 = IntentPrediction<ShelfInventory, Keys3>(parameters: (f[0], f[1], f[2])) {
            (v0: Int, v1: Int, v2: Int) in
            let total = [v0, v1, v2].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p3, Dependency(f[0], f[1], f[2]), 3)
        let show3 = try #require(p3.display as? (Int, Int, Int) -> DisplayRepresentation)
        #expect(String(localized: show3(1, 2, 3).title) == "Books: 6")
        typealias Keys4 = (Field, Field, Field, Field)
        let p4 = IntentPrediction<ShelfInventory, Keys4>(parameters: (f[0], f[1], f[2], f[3])) {
            (v0: Int, v1: Int, v2: Int, v3: Int) in
            let total = [v0, v1, v2, v3].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p4, Dependency(f[0], f[1], f[2], f[3]), 4)
        typealias Keys5 = (Field, Field, Field, Field, Field)
        let p5 = IntentPrediction<ShelfInventory, Keys5>(parameters: (f[0], f[1], f[2], f[3], f[4])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int) in
            let total = [v0, v1, v2, v3, v4].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p5, Dependency(f[0], f[1], f[2], f[3], f[4]), 5)
        typealias Keys6 = (Field, Field, Field, Field, Field, Field)
        let p6 = IntentPrediction<ShelfInventory, Keys6>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int) in
            let total = [v0, v1, v2, v3, v4, v5].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p6, Dependency(f[0], f[1], f[2], f[3], f[4], f[5]), 6)
        typealias Keys7 = (Field, Field, Field, Field, Field, Field, Field)
        let p7 = IntentPrediction<ShelfInventory, Keys7>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p7, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6]), 7)
        typealias Keys8 = (Field, Field, Field, Field, Field, Field, Field, Field)
        let p8 = IntentPrediction<ShelfInventory, Keys8>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int, v7: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6, v7].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p8, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7]), 8)
        typealias Keys9 = (Field, Field, Field, Field, Field, Field, Field, Field, Field)
        let p9 = IntentPrediction<ShelfInventory, Keys9>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int, v7: Int, v8: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6, v7, v8].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p9, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8]), 9)
        typealias Keys10 = (Field, Field, Field, Field, Field, Field, Field, Field, Field, Field)
        let p10 = IntentPrediction<ShelfInventory, Keys10>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int, v7: Int, v8: Int, v9: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6, v7, v8, v9].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p10, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9]), 10)
        typealias Keys11 = (Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field)
        let p11 = IntentPrediction<ShelfInventory, Keys11>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int, v7: Int, v8: Int, v9: Int, v10: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6, v7, v8, v9, v10].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p11, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10]), 11)
        typealias Keys12 = (Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field)
        let p12 = IntentPrediction<ShelfInventory, Keys12>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int, v7: Int, v8: Int, v9: Int, v10: Int, v11: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p12, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11]), 12)
        typealias Keys13 = (Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field)
        let p13 = IntentPrediction<ShelfInventory, Keys13>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int, v7: Int, v8: Int, v9: Int, v10: Int, v11: Int, v12: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p13, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12]), 13)
        typealias Keys14 = (Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field)
        let p14 = IntentPrediction<ShelfInventory, Keys14>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12], f[13])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int, v7: Int, v8: Int, v9: Int, v10: Int, v11: Int, v12: Int, v13: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p14, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12], f[13]), 14)
        typealias Keys15 = (Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field, Field)
        let p15 = IntentPrediction<ShelfInventory, Keys15>(parameters: (f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12], f[13], f[14])) {
            (v0: Int, v1: Int, v2: Int, v3: Int, v4: Int, v5: Int, v6: Int, v7: Int, v8: Int, v9: Int, v10: Int, v11: Int, v12: Int, v13: Int, v14: Int) in
            let total = [v0, v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13, v14].reduce(0, +)
            return DisplayRepresentation(title: "Books: \(total)")
        }
        try check(p15, Dependency(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12], f[13], f[14]), 15)
        let show15 = try #require(p15.display as? (Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int) -> DisplayRepresentation)
        #expect(String(localized: show15(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15).title) == "Books: 120")
    }
}
