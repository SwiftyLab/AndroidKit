import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct RowPriority: ContainerValueKey {
    static let defaultValue = 0
}

private struct SectionIndex: View {
    @ViewBuilder var pages: some View {
        Text("Intro")
        Section {
            Text("First").tag(11)._containerValue(RowPriority.self, 5)
            Text("Second").tag(12)
            Text("Third").tag(13)
        } header: {
            Text("Section")
        } footer: {
            Text("End")
        }
        .tag("main")
        ._containerValue(RowPriority.self, 4)
        Text("After")
    }

    var body: some View {
        VStack {
            ForEach(sections: pages) { section in
                section.header
                section.content
                section.footer
                section.actions
            }
        }
    }
}

private struct ExpandableSections: View {
    @State private var showing = true
    var body: some View {
        VStack {
            DisclosureGroup(LocalizedStringResource("Advanced"), isExpanded: $showing) { Text("Options") }
            DisclosureGroup("More") { Text("Extras") }
        }.disclosureGroupStyle(.automatic)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct SectionContainerJourneyTests {
    @Test func sectionGroupingPreservesHeadersFootersAndLooseRows() throws {
        let index = SectionIndex()
        let host = Hosted(index)
        #expect(host.texts == ["Intro", "Section", "First", "Second", "Third", "End", "After"])
        let collection = ForEach(sections: index.pages) { $0.content }.data
        try #require(collection.endIndex - collection.startIndex == 3)
        #expect(collection[0].header.isEmpty && collection[2].footer.isEmpty)
        #expect(Set(collection.map(\.id)).count == 3)
        let section = collection[1]
        #expect(section.containerValues.hasTag("main"))
        #expect(section.containerValues.tag(for: String.self) == "main")
        #expect(section.containerValues[RowPriority.self] == 4)
        let group = Hosted(Group(sections: index.pages) { sections in
            VStack {
                sections[sections.startIndex + 1].header
                sections[sections.endIndex - 1].content
                sections[sections.startIndex + 1].footer
            }
        })
        #expect(group.texts == ["Section", "After", "End"])
    }

    @Test func nestedSlicesKeepTheOriginalIndicesAndTags() throws {
        let sections = ForEach(sections: SectionIndex().pages) { $0.content }.data
        try #require(sections.count == 3)
        let rows = sections[1].content
        try #require(rows.count == 3)
        let middle = rows.index(after: rows.startIndex)
        let last = rows.index(before: rows.endIndex)
        let suffix = rows[middle..<rows.endIndex]
        #expect(suffix.startIndex == middle && suffix.endIndex == rows.endIndex)
        #expect(suffix.index(after: middle) == last && suffix.index(before: suffix.endIndex) == last)
        #expect(suffix[last].id == rows[last].id)
        #expect(suffix[last].containerValues.tag(for: Int.self) == 13)
        #expect(rows[0].containerValues[RowPriority.self] == 5)
        var custom = suffix[middle].containerValues
        #expect(custom[RowPriority.self] == 0)
        custom[RowPriority.self] = 99
        #expect(custom[RowPriority.self] == 99 && rows[middle].containerValues[RowPriority.self] == 0)
        let host = Hosted(VStack { suffix[middle..<last] })
        #expect(host.texts == ["Second"])
    }

    @Test func stylesRebuildGroupBoxesAndLabelValuePairsWithoutLosingContent() {
        let line = LabeledContentStyleConfiguration(label: .init(view: Text("Region")), content: .init(view: Text("North")))
        let card = GroupBoxStyleConfiguration(label: .init(view: Text("Address")), content: .init(view: LabeledContent(line)))
        let host = Hosted(VStack {
            GroupBox(card)
            GroupBox(label: Text("Details")) {
                LabeledContent { Text("Blue") } label: { Text("Color") }
            }
            GroupBox {
                LabeledContent(LocalizedStringKey("Floor")) { Text("Two") }
            }
            GroupBox(LocalizedStringResource("Shipping")) {
                LabeledContent(LocalizedStringResource("Method")) { Text("Express") }
            }
        })
        #expect(host.texts == ["Address", "Region", "North", "Details", "Color", "Blue", "Floor", "Two", "Shipping", "Method", "Express"])
    }

    @Test func groupedActionsAndPaletteStillInvokeTheirButtons() async {
        var taps = 0
        let configuration = ControlGroupStyleConfiguration(
            content: .init(view: Button("Save") { taps += 1 }), label: .init(view: Text("Group")))
        let labeled = LabeledControlGroupContent(content: Text("Notes"), label: Text("Toolbar"))
        let host = Hosted(VStack {
            ControlGroup(configuration)
            ControlGroup { Button("Add") { taps += 2 } }.controlGroupStyle(.automatic)
            ControlGroup { Button("Remove") { taps += 4 } }.controlGroupStyle(.palette)
            labeled
        })
        #expect(host.texts.contains("Notes") && !host.texts.contains("Toolbar"))
        await host.tap(text: "Save")
        await host.tap(text: "Add")
        await host.tap(text: "Remove")
        #expect(taps == 7)
    }

    @Test func disclosureStateSurvivesIndependentChangesAndFormStyling() async {
        let host = Hosted(ExpandableSections())
        #expect(host.texts.contains("Options") && !host.texts.contains("Extras"))
        await host.tap(text: "More")
        #expect(host.texts.contains("Options") && host.texts.contains("Extras"))
        await host.tap(text: "Advanced")
        #expect(!host.texts.contains("Options") && host.texts.contains("Extras"))
        let form = Form(FormStyleConfiguration(content: .init(view: Text("Form row"))))
        let column = Hosted(form.formStyle(.columns))
        #expect(column.texts.contains("Form row"))
        let grouped = Hosted(form.formStyle(.automatic))
        await grouped.settle()
        #expect(grouped.texts.contains("Form row"))
    }

    @Test func editorStylePlaceholdersLeaveThePlatformEditorResponsibleForText() {
        let configuration = TextEditorStyleConfiguration()
        let plain = PlainTextEditorStyle.plain
        let automatic = AutomaticTextEditorStyle.automatic
        let host = Hosted(VStack {
            automatic.makeBody(configuration: configuration)
            plain.makeBody(configuration: configuration)
            TextEditor(text: .constant("Draft")).textEditorStyle(.plain).frame(height: 60)
            TextEditor(text: .constant("Review")).textEditorStyle(.automatic).frame(height: 60)
        })
        #expect(host.all(UITextView.self).map(\.text) == ["Draft", "Review"])
    }
}
}
