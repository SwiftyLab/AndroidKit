import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct AccessibleInteractionJourneyTests {
    @Test func customActionsAndConditionalDescriptionsReachTheSameElement() throws {
        let key: LocalizedStringKey = "Entry"
        let resource = LocalizedStringResource("Entry")
        let title = "Entry"
        let text = Text("Entry")
        var calls = 0
        let row = Text("Details")
        let variants = [
            AnyView(row.accessibilityLabel(key, isEnabled: true)
                .accessibilityHint(key, isEnabled: true)
                .accessibilityValue(key, isEnabled: true)
                .accessibilityAction(named: key) { calls += 1 }),
            AnyView(row.accessibilityLabel(resource, isEnabled: true)
                .accessibilityHint(resource, isEnabled: true)
                .accessibilityValue(resource, isEnabled: true)
                .accessibilityAction(named: resource) { calls += 1 }),
            AnyView(row.accessibilityLabel(title, isEnabled: true)
                .accessibilityHint(title, isEnabled: true)
                .accessibilityValue(title, isEnabled: true)
                .accessibilityAction(named: title) { calls += 1 }),
            AnyView(row.accessibilityLabel(text, isEnabled: true)
                .accessibilityHint(text, isEnabled: true)
                .accessibilityValue(text, isEnabled: true)
                .accessibilityAction(named: text) { calls += 1 })
        ]
        for (index, variant) in variants.enumerated() {
            let hosted = Hosted(variant)
            let element = try #require(hosted.all(_AccessibilityView.self).first)
            #expect(element.accessibilityLabel == title)
            #expect(element.accessibilityHint == title)
            #expect(element.accessibilityValue == title)
            let action = try #require(element.accessibilityCustomActions?.first)
            #expect(action.name == title)
            _ = action.actionHandler?(action)
            #expect(calls == index + 1)
        }
    }

    @Test func disabledOverridesPreserveTheVisibleRowsHintAndValue() throws {
        let key: LocalizedStringKey = "Read more"
        let resource = LocalizedStringResource("Read more")
        let row = Text("Details")
        let variants = [
            AnyView(row.help(key)),
            AnyView(row.help(resource)),
            AnyView(row.help(Text("Read more"))),
            AnyView(row.accessibility(hint: Text("Read more")))
        ]
        for variant in variants {
            let hosted = Hosted(variant
                .accessibility(label: Text("Summary"))
                .accessibility(value: Text("Ready"))
                .accessibility(identifier: "item")
                .accessibilityIdentifier("override", isEnabled: false)
                .accessibilityHidden(true, isEnabled: false)
                .accessibilityHint(resource, isEnabled: false)
                .accessibilityValue(key, isEnabled: false))
            let element = try #require(hosted.all(_AccessibilityView.self).first)
            #expect(element.accessibilityIdentifier == "item")
            #expect(!element.accessibilityElementsHidden)
            #expect(element.accessibilityLabel == "Summary")
            #expect(element.accessibilityHint == "Read more")
            #expect(element.accessibilityValue == "Ready")
        }
    }

    @Test func customContentOverloadsSpellOutSecondaryInformation() throws {
        let key: LocalizedStringKey = "Seats"
        let content = AccessibilityCustomContentKey(Text("Seats"), id: "seats")
        let amount: LocalizedStringKey = "Two"
        let value = "Two"
        let label = "Seats"
        let row = Text("Details")
        let variants = [
            AnyView(row.accessibilityCustomContent(content, amount)),
            AnyView(row.accessibilityCustomContent(content, value)),
            AnyView(row.accessibilityCustomContent(key, Text(value))),
            AnyView(row.accessibilityCustomContent(key, amount)),
            AnyView(row.accessibilityCustomContent(key, value)),
            AnyView(row.accessibilityCustomContent(label, value))
        ]
        for variant in variants {
            let hosted = Hosted(variant)
            let element = try #require(hosted.all(_AccessibilityView.self).first)
            #expect(element.accessibilityHint == "Seats: Two")
            #expect(element.isAccessibilityElement)
        }
    }

    @Test func enabledRecognizersReceiveTapsAndDisabledOnesDoNot() async {
        var taps = 0
        let gesture = TapGesture().onEnded { _ in taps += 1 }
        let row = Text("Select").frame(width: 200, height: 60)
        for enabled in [true, false] {
            let variants = [
                AnyView(row.gesture(gesture, isEnabled: enabled)),
                AnyView(row.gesture(gesture, name: "select", isEnabled: enabled)),
                AnyView(row.highPriorityGesture(gesture, isEnabled: enabled)),
                AnyView(row.highPriorityGesture(gesture, name: "select", isEnabled: enabled)),
                AnyView(row.simultaneousGesture(gesture, isEnabled: enabled)),
                AnyView(row.simultaneousGesture(gesture, name: "select", isEnabled: enabled))
            ]
            for variant in variants {
                let hosted = Hosted(variant)
                let previous = taps
                await hosted.tap(text: "Select")
                #expect(taps == previous + (enabled ? 1 : 0))
            }
        }
    }

    @Test func phaseAnimatorDisplaysTheInitialPhaseAndOmitsEmptySequences() {
        let hosted = Hosted(VStack {
            Text("Count").phaseAnimator([1, 2]) { content, phase in
                HStack { content; Text(verbatim: String(phase)) }
            }
            Text("Total").phaseAnimator([4, 5], trigger: true) { content, phase in
                HStack { content; Text(verbatim: String(phase)) }
            }
            Text("Empty").phaseAnimator([Int]()) { content, _ in content }
        })
        #expect(hosted.texts == ["Count", "1", "Total", "4"])
    }
}
}
