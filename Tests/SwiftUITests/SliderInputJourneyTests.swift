import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct SliderInputJourneyTests {
    @Test func rangeLabelAndEditingOverloadsShareTheSameUIKitValueFlow() throws {
        let stored = State(initialValue: 2.0)
        let value = stored.projectedValue
        let bounds = 0.0...10.0
        var events: [Bool] = []
        let editing: (Bool) -> Void = { events.append($0) }
        let name = { Text("Volume") }
        let low = { Text("Quiet") }
        let high = { Text("Loud") }
        let sliders = [
            AnyView(Slider(value: value, in: bounds, onEditingChanged: editing)),
            AnyView(Slider(value: value, in: bounds, step: 2, onEditingChanged: editing)),
            AnyView(Slider(value: value, in: bounds, label: name, onEditingChanged: editing)),
            AnyView(Slider(value: value, in: bounds, step: 2, label: name, onEditingChanged: editing)),
            AnyView(Slider(value: value, in: bounds, onEditingChanged: editing, label: name)),
            AnyView(Slider(value: value, in: bounds, step: 2, onEditingChanged: editing, label: name)),
            AnyView(Slider(value: value, in: bounds, label: name,
                           minimumValueLabel: low, maximumValueLabel: high, onEditingChanged: editing)),
            AnyView(Slider(value: value, in: bounds, step: 2, label: name,
                           minimumValueLabel: low, maximumValueLabel: high, onEditingChanged: editing)),
            AnyView(Slider(value: value, in: bounds, onEditingChanged: editing,
                           minimumValueLabel: low(), maximumValueLabel: high(), label: name)),
            AnyView(Slider(value: value, in: bounds, step: 2, onEditingChanged: editing,
                           minimumValueLabel: low(), maximumValueLabel: high(), label: name))
        ]
        for (index, configured) in sliders.enumerated() {
            events.removeAll()
            stored.wrappedValue = 2
            let hosted = Hosted(configured)
            let slider = try #require(hosted.all(UISlider.self).first)
            #expect(slider.minimumValue == 0 && slider.maximumValue == 10 && slider.value == 2)
            if index >= 6 { #expect(hosted.texts.contains("Quiet") && hosted.texts.contains("Loud")) }
            slider.sendActions(for: .touchDown)
            slider.value = 5.25
            slider.sendActions(for: .valueChanged)
            slider.sendActions(for: .touchUpInside)
            #expect(stored.wrappedValue == (index.isMultiple(of: 2) ? 5.25 : 6))
            #expect(events == [true, false])
        }
    }

    @Test func generatedMarksRespectStepAndTheEnabledPartOfTheTrack() throws {
        let stored = State(initialValue: 4.0)
        let low = SliderTick(2.0) { Text("Low") }
        let high = SliderTick(String("High"), 8.0)
        let marks = SliderTickContentForEach<Range<Int>, Int, SliderTick<Double>>(1..<5) { index in
            return SliderTick(Double(index * 2))
        }
        #expect(marks.body.map(\.value) == [2, 4, 6, 8])
        let slider = Slider(value: stored.projectedValue, in: 0...10, step: 2,
                            neutralValue: 4, enabledBounds: 2...8, label: { Text("Level") },
                            currentValueLabel: { Text("Current") },
                            minimumValueLabel: { Text("Min") }, maximumValueLabel: { Text("Max") },
                            tick: { value in
                                if value == low.value { return low }
                                if value == high.value { return high }
                                return marks.body.first { $0.value == value }
                            })
        #expect(slider.ticks == [2, 4, 6, 8])
        let hosted = Hosted(slider)
        #expect(hosted.texts.contains("Current"))
        let ui = try #require(hosted.all(UISlider.self).first)
        for (raw, expected) in [(Float(0), 2.0), (5.4, 6.0), (10, 8.0)] {
            ui.value = raw
            ui.sendActions(for: .valueChanged)
            #expect(stored.wrappedValue == expected)
        }
    }

    @Test func stepperLimitsAndGaugeFractionsAgreeOnBounds() {
        let value = State(initialValue: 4)
        let plain = Stepper(value: value.projectedValue, step: 2, onEditingChanged: { _ in }) { Text("Steps") }
        let bounded = Stepper(value: value.projectedValue, in: 0...5, step: 2, onEditingChanged: { _ in }) { Text("Limit") }
        plain.onIncrement?()
        #expect(value.wrappedValue == 6)
        plain.onDecrement?()
        bounded.onIncrement?()
        #expect(value.wrappedValue == 5)
        bounded.onDecrement?()
        #expect(value.wrappedValue == 3)
        let sample = Double(value.wrappedValue)
        let label = { Text("Steps") }, current = { Text("Three") }
        let bare = Gauge(value: sample, in: 1...5, label: label, currentValueLabel: current)
        let marked = Gauge(value: sample, in: 1...5, label: label, currentValueLabel: current,
                           markedValueLabels: { Text("Half") })
        let complete = Gauge(value: sample, in: 1...5, label: label, currentValueLabel: current,
                             minimumValueLabel: { Text("One") }, maximumValueLabel: { Text("Five") },
                             markedValueLabels: { Text("Half") })
        #expect([bare.fraction, marked.fraction, complete.fraction] == [0.5, 0.5, 0.5])
        #expect(marked.markedValueLabels?.plainString(in: EnvironmentValues()) == "Half")
        let hosted = Hosted(complete)
        #expect(Set(hosted.texts) == ["Steps", "Three", "One", "Five"])
    }
}
}
