@testable import AppIntents
import Foundation
import Testing

private struct DispatchOrder: PredictableIntent {
    static let title: LocalizedStringResource = "Dispatch order"

    @Parameter(title: "Parcel") var parcel: String
    @Parameter(title: "Quantity") var quantity: Int

    typealias Prediction = IntentPrediction<Self, KeyPath<Self, IntentParameter<String>>>
    static var predictionConfiguration: Prediction {
        Prediction(parameters: \.$parcel) { (parcel: String) in DisplayRepresentation(title: "Dispatch \(parcel)") }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: "Dispatch \(parcel) x \(quantity)")
    }
}

@Suite struct PredictableDispatchJourneyTests {
    @Test func predictionKeyPathsReadTheSameValuesAsThePerformedIntent() async throws {
        let order = DispatchOrder()
        order.parcel = "Box"
        order.quantity = 3
        let prediction = DispatchOrder.predictionConfiguration
        let name = order[keyPath: prediction.parameters].wrappedValue
        let label = try #require(prediction.display as? (String) -> DisplayRepresentation)
        #expect(String(localized: label(name).title) == "Dispatch Box")
        typealias Keys = (KeyPath<DispatchOrder, IntentParameter<String>>, KeyPath<DispatchOrder, IntentParameter<Int>>)
        let pair = IntentPrediction<DispatchOrder, Keys>(parameters: (\.$parcel, \.$quantity)) { (item: String, count: Int) in
            DisplayRepresentation(title: "Dispatch \(item) x \(count)")
        }
        let show = try #require(pair.display as? (String, Int) -> DisplayRepresentation)
        let value = try await order(donate: false)
        let display = show(order[keyPath: pair.parameters.0].wrappedValue, order[keyPath: pair.parameters.1].wrappedValue)
        #expect(value == "Dispatch Box x 3" && String(localized: display.title) == value)
    }

    @Test func predictionBuilderPreservesTheOrderingOfEverySupportedGroupSize() throws {
        typealias B = IntentPredictionsBuilder<DispatchOrder>
        typealias Suggestion = IntentPrediction<DispatchOrder, ()>
        let r = (1...15).map { index in
            Suggestion { DisplayRepresentation(title: "Route \(index)") }
        }
        func check<T>(_ group: TupleIntentPrediction<DispatchOrder, T>, count: Int) throws {
            let labels = try Mirror(reflecting: group.predictions).children.map { child in
                let suggestion = try #require(child.value as? Suggestion)
                let display = try #require(suggestion.display as? () -> DisplayRepresentation)
                return String(localized: display().title)
            }
            #expect(labels == (1...count).map { "Route \($0)" })
        }
        try check(B.buildBlock(r[0], r[1]), count: 2)
        try check(B.buildBlock(r[0], r[1], r[2]), count: 3)
        try check(B.buildBlock(r[0], r[1], r[2], r[3]), count: 4)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4]), count: 5)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5]), count: 6)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6]), count: 7)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7]), count: 8)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8]), count: 9)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]), count: 10)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10]), count: 11)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11]), count: 12)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12]), count: 13)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12], r[13]), count: 14)
        try check(B.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12], r[13], r[14]), count: 15)
    }
}
