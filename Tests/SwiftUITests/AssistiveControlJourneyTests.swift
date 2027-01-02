import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct HoverPreview: CustomHoverEffect {
    typealias Body = HoverPreview
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct AssistiveControlJourneyTests {
    @Test func groupedAndNamedActionsDriveTheSameAccessibleStepper() throws {
        var quantity = 1
        let name = "Copies"
        let hint = "Change quantity"
        let category = AccessibilityActionCategory(LocalizedStringKey("Edit"))
        #expect(category == AccessibilityActionCategory(String("Edit")))
        let host = Hosted(Text("One")
            .accessibilityLabel(name)
            .accessibilityHint(hint)
            .accessibilityValue(String(quantity))
            .accessibilityAction(.init(named: Text("Reset"))) { quantity = 1 }
            .accessibilityAction(action: { quantity = 5 }) { Text("Five") }
            .accessibilityActions(category: category) { Button("Ten") { quantity = 10 } }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: quantity += 1
                case .decrement: quantity -= 1
                }
            })
        let element = try #require(host.all(_AccessibilityView.self).first)
        #expect(element.accessibilityLabel == name && element.accessibilityHint == hint)
        #expect(element.accessibilityValue == "1" && element.accessibilityTraits.contains(.adjustable))
        element.accessibilityIncrementBlock?()
        #expect(quantity == 2)
        element.accessibilityDecrementBlock?()
        #expect(quantity == 1)
        let actions = try #require(element.accessibilityCustomActions)
        #expect(actions.map(\.name) == ["Reset", "Five", "Ten"])
        for (title, expected) in [("Five", 5), ("Ten", 10), ("Reset", 1)] {
            let chosen = try #require(actions.first { $0.name == title })
            #expect(chosen.actionHandler?(chosen) == true)
            #expect(quantity == expected)
        }
    }

    @Test func traitChangesAndCustomContentUpdateTheSpokenDescription() throws {
        var traits = AccessibilityTraits.isButton.union(.isSelected)
        let added = traits.insert(.isLink)
        #expect(added.inserted && traits.intersection(.isSelected) == .isSelected)
        let old = traits.update(with: .isLink)
        #expect(old == .isLink)
        let removed = traits.remove(.isSelected)
        #expect(removed == .isSelected)
        traits.formSymmetricDifference(.isImage)
        let key: LocalizedStringKey = "Format"
        let custom = AccessibilityCustomContentKey(key, id: "format")
        let host = Hosted(Text("File")
            .accessibilityAddTraits(traits)
            .accessibility(removeTraits: .isImage)
            .accessibilityRemoveTraits(.isLink)
            .accessibilityHeading(.h2)
            .accessibilityValue(LocalizedStringKey("Report"))
            .accessibilityCustomContent(custom, Text("PDF")))
        let element = try #require(host.all(_AccessibilityView.self).first)
        #expect(element.accessibilityTraits.contains(.header) && element.accessibilityTraits.contains(.button))
        #expect(!element.accessibilityTraits.contains(.link) && !element.accessibilityTraits.contains(.image))
        #expect(element.accessibilityHint == "Format: PDF")
        #expect(element.accessibilityValue == "Report")
    }

    @Test func focusBindingsAndSpeechOptionsPreserveTheSingleVisibleLabel() throws {
        let focused = AccessibilityFocusState<Bool>()
        let selection = AccessibilityFocusState<Int?>()
        let namespace = Namespace().wrappedValue
        let focus = focused.projectedValue
        focused.wrappedValue = true
        #expect(focus.wrappedValue)
        focus.projectedValue.wrappedValue = false
        #expect(!focused.wrappedValue)
        selection.projectedValue.wrappedValue = 17
        #expect(selection.wrappedValue == 17)
        let name = "Gate A"
        let key: LocalizedStringKey = "Gate A"
        let row = Text(name).accessibilityLabel(name)
            .accessibilityFocused(focus).accessibilityFocused(selection.projectedValue, equals: 17)
            .accessibilityDefaultFocus(focus, false).accessibilityLinkedGroup(id: 17, in: namespace)
            .accessibilityLabeledPair(role: .label, id: 17, in: namespace)
            .accessibilityRespondsToUserInteraction().accessibilityRespondsToUserInteraction(true, isEnabled: true)
            .accessibilityTextContentType(.plain).accessibilityDirectTouch()
        let speech = row.speechAlwaysIncludesPunctuation().speechSpellsOutCharacters()
            .speechAdjustedPitch(0.2).speechAnnouncementsQueued().accessibilityIgnoresInvertColors()
            .accessibilityChildren { Text("Child") }.accessibilityRepresentation { Text("Alternate") }
            .accessibilityScrollAction { _ in }.accessibilityShowsLargeContentViewer()
            .accessibilityShowsLargeContentViewer { Text("Large") }
        let host = Hosted(speech.accessibility(inputLabels: [Text(name)]).accessibility(sortPriority: 1)
            .accessibility(selectionIdentifier: 17).accessibility(activationPoint: CGPoint(x: 2, y: 2))
            .accessibility(activationPoint: UnitPoint.center).accessibilitySortPriority(1)
            .accessibilityInputLabels([Text(name)]).accessibilityInputLabels([key]).accessibilityInputLabels([name]))
        #expect(host.texts == [name])
        let element = try #require(host.all(_AccessibilityView.self).first)
        #expect(element.accessibilityLabel == name && element.isAccessibilityElement)
        #expect(selection.wrappedValue == 17)
    }

    @Test func dragAndHoverHintsKeepButtonsUsableOnTouchScreens() async {
        var taps = 0
        let key: LocalizedStringKey = "Move"
        let resource = LocalizedStringResource("Move")
        let name = "Move"
        let title = Text(name)
        let row = Button(name) { taps += 1 }
        let rows = [
            AnyView(row.accessibilityDragPoint(.leading, description: key).accessibilityDropPoint(.trailing, description: key)
                .accessibilityDragPoint(.top, description: key, isEnabled: true)
                .accessibilityDropPoint(.bottom, description: key, isEnabled: true).hoverEffect(.highlight)),
            AnyView(row.accessibilityDragPoint(.leading, description: resource).accessibilityDropPoint(.trailing, description: resource)
                .accessibilityDragPoint(.top, description: resource, isEnabled: false)
                .accessibilityDropPoint(.bottom, description: resource, isEnabled: false).hoverEffect(.lift, isEnabled: true)),
            AnyView(row.accessibilityDragPoint(.leading, description: title).accessibilityDropPoint(.trailing, description: title)
                .accessibilityDragPoint(.top, description: title, isEnabled: true)
                .accessibilityDropPoint(.bottom, description: title, isEnabled: true)
                .defaultHoverEffect(.automatic).hoverEffectDisabled()),
            AnyView(row.accessibilityDragPoint(.leading, description: name).accessibilityDropPoint(.trailing, description: name)
                .accessibilityDragPoint(.top, description: name, isEnabled: true)
                .accessibilityDropPoint(.bottom, description: name, isEnabled: true)
                .defaultHoverEffect(HoverPreview()).hoverEffect(HoverPreview(), isEnabled: true))
        ]
        for (index, button) in rows.enumerated() {
            let host = Hosted(button.splitArrangementFixedLayoutSize().splitArrangementLayoutRatio(0.4)
                .splitArrangementLayoutRatio(minHorizontal: 0.3, idealVertical: 0.4)
                .splitArrangementLayoutSize(minWidth: 40, idealHeight: 44)
                .overlayArrangementEdge(.leading).overlayArrangementEdge(.top)
                .containerCornerOffset(.all, sizeToFit: true))
            await host.tap(text: name)
            #expect(taps == index + 1)
        }
        #expect(EnvironmentValues().rename == nil)
    }
}
}
