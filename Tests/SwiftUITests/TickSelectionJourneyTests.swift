import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

// The identified tick builder requires an Identifiable binary floating-point element.
// This conformance is limited to the test target. Keep distinct IEEE encodings distinct.
extension Float16: @retroactive Identifiable {
    public var id: UInt16 { bitPattern }
}

private struct ShelfCode: ReferenceConvertible {
    typealias ReferenceType = NSString
    let raw: String
    var description: String { raw }
    var debugDescription: String { raw }

    func _bridgeToObjectiveC() -> NSString { raw as NSString }
    static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout ShelfCode?) {
        result = ShelfCode(raw: source as String)
    }
    static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout ShelfCode?) -> Bool {
        result = ShelfCode(raw: source as String)
        return true
    }
    static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> ShelfCode {
        ShelfCode(raw: source.map { $0 as String } ?? "")
    }
}

private final class ShelfCodeFormatter: Formatter, @unchecked Sendable {
    override func string(for obj: Any?) -> String? {
        guard let code = obj as? ShelfCode else { return nil }
        return "Shelf " + code.raw.uppercased()
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct TickSelectionJourneyTests {
    @Test func tickLabelsAndTheThumbUseTheSameSetOfSelectableValues() throws {
        let positions: [Float16] = [1, 4, 8]
        let current = State<Float16>(initialValue: 4)
        let marks = SliderTickContentForEach(positions) { position in
            SliderTick(position) { Text("Index \(Int(position))") }
        }
        #expect(marks.body.map(\.value) == positions)
        #expect(Set(positions.map(\.id)).count == positions.count)
        let slider = Slider(value: current.projectedValue, in: Float16(0)...Float16(10),
                            label: { Text("Capacity") }, currentValueLabel: { Text("Size") },
                            minimumValueLabel: { Text("Small") }, maximumValueLabel: { Text("Large") },
                            ticks: { marks })
        let hosted = Hosted(slider)
        let control = try #require(hosted.all(UISlider.self).first)
        #expect(control.value == 4)
        for (raw, nearest) in [(Float(0.3), Float16(1)), (5, 4), (9, 8)] {
            control.value = raw
            control.sendActions(for: .valueChanged)
            #expect(current.wrappedValue == nearest)
        }
    }

    @Test func referenceConvertibleLabelUsesTheSuppliedFormatter() {
        let codes = ["b1", "z9"].map { ShelfCode(raw: $0) }
        let formatter = ShelfCodeFormatter()
        let hosted = Hosted(VStack {
            ForEach(codes, id: \.self) { code in Text(code, formatter: formatter) }
        })
        #expect(hosted.texts == ["Shelf B1", "Shelf Z9"])
    }
}
}
