import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct ReadingControl: View {
    @Environment(\.self) var settings
    var read: (EnvironmentValues) -> Void

    var body: some View {
        let _ = read(settings)
        Text(settings.accessibilityVoiceOverEnabled ? "Read aloud" : "Read")
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ReadingPreferencesJourneyTests {
    @Test func largeTextSizingAndScreenReaderPreferencesReachOnlyTheSelectedControl() {
        var reference = EnvironmentValues()
        var changed = EnvironmentValues()
        let host = Hosted(VStack {
            ReadingControl { reference = $0 }
            ReadingControl { changed = $0 }
                .transformEnvironment(\.self) { values in
                    values.accessibilityEnabled = true
                    values.accessibility.voiceOverEnabled = true
                    values.accessibility.reduceMotion = true
                    values.accessibility.reduceTransparency = true
                    values.accessibility.differentiateWithoutColor = true
                    values.accessibility.invertColors = true
                    values.accessibility.switchControlEnabled = true
                    values.colorSchemeContrast = .increased
                    values.sizeCategory = .accessibilityExtraLarge
                    values.legibilityWeight = .bold
                    values.displayScale = 2
                    values.defaultMinListRowHeight = 68
                    values.isFocused = true
                    values.redactionReasons = RedactionReasons(rawValue: RedactionReasons.privacy.rawValue)
                }
        })
        #expect(host.texts == ["Read", "Read aloud"])
        #expect(!reference.accessibilityVoiceOverEnabled && !reference.accessibilityReduceMotion)
        #expect(changed.accessibilityEnabled && changed.accessibilityVoiceOverEnabled)
        #expect(changed.accessibilityReduceMotion && changed.accessibilityReduceTransparency)
        #expect(changed.accessibilityDifferentiateWithoutColor && changed.accessibilityInvertColors)
        #expect(changed.accessibilitySwitchControlEnabled && changed.colorSchemeContrast == .increased)
        #expect(changed.legibilityWeight == .bold && changed.defaultMinListRowHeight == 68)
        #expect(changed.isFocused && !changed.isSearching)
        #expect(changed.sizeCategory.isAccessibilityCategory && changed.dynamicTypeSize.isAccessibilitySize)
        #expect(changed.dynamicTypeSize == .accessibility3 && changed.pixelLength == 0.5)
        #expect(changed.redactionReasons.contains(.privacy))
        var environment = EnvironmentValues()
        for category in ContentSizeCategory.allCases {
            environment.sizeCategory = category
            #expect(environment.sizeCategory == category)
            #expect(environment.dynamicTypeSize.isAccessibilitySize == category.isAccessibilityCategory)
            #expect(UIContentSizeCategory(category) == UIContentSizeCategory(environment.dynamicTypeSize))
        }
    }

    @Test func assistiveTechnologySelectionDistinguishesScreenReaderAndSwitchAccess() {
        var enabled = AccessibilityTechnologies()
        let installed = enabled.insert(.voiceOver)
        #expect(installed.inserted && enabled.contains(.voiceOver))
        let both = enabled.union(.switchControl)
        #expect(both.intersection(.voiceOver) == .voiceOver)
        #expect(both.symmetricDifference(.voiceOver) == .switchControl)
        let previous = enabled.update(with: .voiceOver)
        #expect(previous == .voiceOver)
        enabled.formUnion(.switchControl)
        #expect(enabled == both)
        enabled.formIntersection(.switchControl)
        enabled.formSymmetricDifference(.voiceOver)
        let removed = enabled.remove(.switchControl)
        #expect(removed == .switchControl && enabled == .voiceOver)
        let touch = AccessibilityDirectTouchOptions(rawValue: 3)
        #expect(touch == [.silentOnTouch, .requiresActivation])
    }

    @Test func localURLAndDismissalHandlersRunWithoutSystemNavigation() throws {
        let document = try #require(URL(string: "notes://local/42"))
        var opened: [URL] = []
        var successes: [Bool] = []
        var dismissals = 0
        var values = EnvironmentValues()
        values.openURL = OpenURLAction { url in
            opened.append(url)
            return .handled
        }
        values.isPresented = true
        values.dismiss = DismissAction(action: { dismissals += 1 })
        values.openURL(document, prefersInApp: true)
        values.openURL(document) { successes.append($0) }
        #expect(successes == [true] && opened == [document, document])
        #expect(OpenURLAction.Result.systemAction(document).url == document)
        #expect(OpenURLAction.Result.systemAction(document, prefersInApp: true).prefersInApp)
        var mode = values.presentationMode.wrappedValue
        #expect(values.isPresented && mode.isPresented)
        mode.dismiss()
        #expect(dismissals == 1)
    }

    @Test func subscriptionDeliversEditsToEquatableContent() async {
        var edits: [String] = []
        let updates = PassthroughSubject<String, Never>()
        let title = Text("Title").equatable()
        #expect(title == EquatableView(content: Text("Title")))
        #expect(title != EquatableView(content: Text("Summary")))
        let pair = TupleContent<Text, Text>((Text("First"), Text("Last")))
        let other = TupleContent(Text("Page"), Text("Index"))
        let host = Hosted(VStack {
            SubscriptionView(content: title, publisher: updates) { edits.append($0) }
            pair
            other
        })
        await host.settle()
        updates.send("Insert")
        updates.send("Delete")
        await host.settle()
        #expect(host.texts == ["Title", "First", "Last", "Page", "Index"])
        #expect(edits == ["Insert", "Delete"])
    }

    @Test func selectionAndClipboardModifiersDoNotMutateTheDocumentWhenItAppears() throws {
        let name = "Document"
        let key: LocalizedStringKey = "Document"
        let cursor = TextSelection(insertionPoint: name.startIndex)
        var ranges = RangeSet<String.Index>()
        ranges.insert(contentsOf: name.startIndex..<name.index(after: name.startIndex))
        ranges.insert(contentsOf: name.index(before: name.endIndex)..<name.endIndex)
        let selection = TextSelection(ranges: ranges)
        #expect(!selection.isInsertion && selection.affinity == .automatic && cursor.isInsertion)
        let placements = TextInputFormattingControlPlacement.Set(rawValue: 3)
        #expect(placements == .all)
        var changed = false
        let heading = Text(name).typesettingLanguage(Locale.Language(identifier: "en"))
            .typeSelectEquivalent(name).typeSelectEquivalent(Text(name))
            .typeSelectEquivalent(key).typeSelectEquivalent(LocalizedStringResource("Document"))
            .interactionActivityTrackingTag("heading").help(name)
            .textInputBorderShape(.capsule).textInputFormattingControlVisibility(.visible, for: placements)
            .writingToolsAffordanceVisibility(.hidden)
        let document = heading.copyable([name]).cuttable(for: String.self) { changed = true; return [name] }
            .pasteDestination(for: String.self, action: { _ in changed = true })
            .contextMenu(forSelectionType: String.self) { _ in Text("Rename") }
            .swipeActionsContainer().sliderThumbVisibility(.visible)
        let host = Hosted(ScrollView {
            document
            Image(systemName: "book").symbolColorRenderingMode(.gradient).symbolEffectsRemoved().hueRotation(.degrees(30))
        }.scrollGestureAxisLock(.directional).scrollInputBehavior(.enabled, for: ScrollInputKind(raw: 0))
            .tabViewSidebarHeader { Text("Header") }.tabViewSidebarFooter { Text("Footer") }
            .tabViewSidebarBottomBar { Text("Bar") }.backgroundExtensionEffect().backgroundExtensionEffect(isEnabled: false)
            .containerShape(Rectangle()))
        #expect(host.texts == [name] && !changed)
        let element = try #require(host.all(_AccessibilityView.self).first)
        #expect(element.accessibilityHint == name)
        #expect(HorizontalDirection.Set(.leading).union(.trailing) == .all)
        #expect(VerticalDirection.Set(.up).union(.down) == .all)
    }
}
}
