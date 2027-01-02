import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
    @MainActor @Suite struct StepperActionFlowTests {
        private func tap(_ index: Int, in host: Hosted<SwiftUI.Stepper<Text>>, enabled: Bool = true) async throws {
            let buttons = host.all(_ButtonControl.self)
            try #require(buttons.count == 2)
            let button = buttons[index]
            #expect(button.isEnabled == enabled)
            let frame = button.convert(button.bounds, to: host.window)
            try #require(!frame.isEmpty)
            await host.tap(CGPoint(x: frame.midX, y: frame.midY))
        }

        @Test func editingStartsBeforeTheBindingChangesAndEndsAfterEachClampedStep() async throws {
            var quantity = 1
            var events: [String] = []
            let value = Binding(get: { quantity }, set: { newValue in
                events.append("write \(newValue)")
                quantity = newValue
            })
            func lineItem() -> SwiftUI.Stepper<Text> {
                Stepper(value: value, in: 0...2, step: 3, label: { Text("Units \(quantity)") }) { editing in
                    events.append(editing ? "begin \(quantity)" : "end \(quantity)")
                }
            }
            let host = Hosted(lineItem())
            try await tap(1, in: host)
            #expect(events == ["begin 1", "write 2", "end 2"])
            host.controller.rootView = lineItem()
            await host.settle()
            #expect(host.texts.contains("Units 2"))
            try await tap(1, in: host, enabled: false)
            #expect(events.count == 3)
            try await tap(0, in: host)
            #expect(events == ["begin 1", "write 2", "end 2", "begin 2", "write 0", "end 0"])
            host.controller.rootView = lineItem()
            await host.settle()
            #expect(host.texts.contains("Units 0"))
            try await tap(0, in: host, enabled: false)
            #expect(events.count == 6 && quantity == 0)
        }

        @Test func editingIsPairedOnlyAroundAvailableCustomActions() async throws {
            var events: [String] = []
            let view = Stepper("Boxes", onIncrement: { events.append("add") }, onDecrement: nil,
                               onEditingChanged: { events.append($0 ? "begin" : "end") })
            let host = Hosted(view)
            try await tap(0, in: host, enabled: false)
            #expect(events.isEmpty)
            try await tap(1, in: host)
            try await tap(1, in: host)
            #expect(events == ["begin", "add", "end", "begin", "add", "end"])
        }

        @Test func labelBuildersRetainStrideWhenEditingHandlersAreOmitted() async throws {
            var amount = 2.0
            let binding = Binding(get: { amount }, set: { amount = $0 })
            let label = { Text("Weight") }
            let increase = { amount += 0.5 }
            let decrease = { amount -= 0.5 }
            let range = 1.0...2.25
            let format = FloatingPointFormatStyle<Double>(locale: Locale(identifier: "en_US"))
            let regular: [SwiftUI.Stepper<Text>] = [
                .init(label: label, onIncrement: increase, onDecrement: decrease),
                .init(onIncrement: increase, onDecrement: decrease, label: label),
                .init(value: binding, step: 0.5, onEditingChanged: { _ in }, label: label),
                .init(value: binding, step: 0.5) { Text("Weight") },
                .init(value: binding, step: 0.5, format: format, label: label)
            ]
            let bounded: [SwiftUI.Stepper<Text>] = [
                .init(value: binding, in: range, step: 0.5, onEditingChanged: { _ in }, label: label),
                .init(value: binding, in: range, step: 0.5) { Text("Weight") },
                .init(value: binding, in: range, step: 0.5, format: format, label: label)
            ]
            for (controls, highest) in [(regular, 2.5), (bounded, 2.25)] {
                for control in controls {
                    amount = 2
                    let host = Hosted(control)
                    #expect(host.texts.contains("Weight"))
                    try await tap(1, in: host)
                    #expect(amount == highest)
                    try await tap(0, in: host)
                    #expect(amount == highest - 0.5)
                }
            }
        }
    }
}
