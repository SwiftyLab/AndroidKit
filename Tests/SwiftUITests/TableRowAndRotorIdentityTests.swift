import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct FolderEntry: Identifiable {
    let id: Int
    let name: String
    var alternateID: Int { 100 + id }
    var children: [FolderEntry]?
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct TableRowAndRotorIdentityTests {
    private let records = [FolderEntry(id: 5, name: "Projects"), FolderEntry(id: 2, name: "Samples")]

    @Test func tableRowAndAccessibilityRotorIdentifiersTrackTheSameReordering() {
        let reordered = Array(records.reversed())
        let rows = ForEach(reordered) { TableRow($0) }
        let explicit = ForEach(reordered, id: \.alternateID) { TableRow($0) }
        let inferred = ForEach<[FolderEntry], Int, TableRow<FolderEntry>>(reordered)
        let indexed = ForEach(0..<reordered.count) { TableRow(reordered[$0]) }
        let byID = ForEach(reordered) { AccessibilityRotorEntry(Text($0.name), id: $0.id) }
        let keyed = ForEach(reordered, id: \.alternateID) {
            AccessibilityRotorEntry(Text($0.name), id: $0.alternateID)
        }
        let byIndex = ForEach(0..<reordered.count) { index in
            AccessibilityRotorEntry(Text(reordered[index].name), id: index)
        }
        #expect(rows.data.map(rows.idOf) == [2, 5])
        #expect(byID.data.map(byID.idOf) == rows.data.map(rows.idOf))
        #expect(inferred.data.map(inferred.idOf) == byID.data.map(byID.idOf))
        #expect(explicit.data.map(explicit.idOf) == [102, 105])
        #expect(keyed.data.map(keyed.idOf) == explicit.data.map(explicit.idOf))
        #expect(indexed.data.map(indexed.idOf) == [0, 1])
        #expect(byIndex.data.map(byIndex.idOf) == indexed.data.map(indexed.idOf))
        #expect(byID._rotorEntryCount == _tableRowNodes(of: rows).count)
        let view = Hosted(VStack {
            ForEach(reordered) { Text($0.name) }
        }.accessibilityRotor("Folders") { byID })
        #expect(view.texts == ["Samples", "Projects"])
    }

    @Test func disablingSelectionReachesEveryLevelRegardlessOfTheOutlineKey() throws {
        let parent = FolderEntry(id: 9, name: "Root", children: records)
        typealias Row = TableRow<FolderEntry>
        typealias Tree = OutlineGroup<[FolderEntry], Int, Row, Row, Row>
        let outlines = [
            Tree([parent], children: \.children),
            Tree(parent, children: \.children),
            Tree([parent], children: \.children) { Row($0) },
            Tree(parent, children: \.children) { Row($0) },
            Tree([parent], id: \.alternateID, children: \.children) { Row($0) },
            Tree(parent, id: \.alternateID, children: \.children) { Row($0) }
        ]
        for (index, tree) in outlines.enumerated() {
            let root = try #require(tree.roots.first)
            let children = try #require(tree.childrenOf(root))
            let identifiers = ([root] + children).map(tree.idOf)
            #expect(identifiers == (index < 4 ? [9, 5, 2] : [109, 105, 102]))
            let node = try #require(_tableRowNodes(of: tree.selectionDisabled()).first)
            guard case let .disclosure(parents, descendants, _) = node else {
                Issue.record("Expected a folder disclosure")
                continue
            }
            let disabled = (parents + descendants).compactMap { row -> AnyHashable? in
                guard case let .row(_, id, traits) = row, traits.selectionDisabled else { return nil }
                return id
            }
            #expect(disabled == [AnyHashable(9), AnyHashable(5), AnyHashable(2)])
        }
    }

    @Test func editingModifiersRetainMoveAndDeleteActionsAndOriginalRowData() throws {
        var result = records
        let rows = ForEach(records) { Text($0.name) }
            .onMove { result.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { result.remove(atOffsets: $0) }
        #expect(rows.data.count == 2)
        let actions = try #require(rows as? any _EditableRowsProtocol)
        let move = try #require(actions.anyOnMove)
        let remove = try #require(actions.anyOnDelete)
        move(IndexSet(integer: 0), 2)
        #expect(result.map(\.id) == [2, 5])
        remove(IndexSet(integer: 0))
        #expect(result.map(\.id) == [5] && rows.data.count == 2)
        let host = Hosted(List { rows })
        #expect(host.texts.contains("Projects") && host.texts.contains("Samples"))
    }

    @Test func defaultRotorPreparationKeepsNamespaceIdentifierAndRangeStable() {
        let label = "Chapter"
        let key = LocalizedStringKey("Chapter")
        let resource = LocalizedStringResource("Chapter")
        let range = label.startIndex..<label.endIndex
        let namespace = Namespace().wrappedValue
        let marked: [AccessibilityRotorEntry<Int>] = [
            .init(Text(label), id: 1, in: namespace, textRange: range),
            .init(key, id: 2, in: namespace, textRange: range),
            .init(resource, id: 3, in: namespace, textRange: range),
            .init(label, 4, in: namespace, textRange: range),
            .init(Text(label), id: 5, textRange: range),
            .init(key, id: 6, textRange: range),
            .init(resource, id: 7, textRange: range),
            .init(label, id: 8, textRange: range)
        ]
        for (index, entry) in marked.enumerated() {
            entry.prepare()
            #expect(entry.id == index + 1 && entry.textRange == range)
            #expect(entry.namespace == (index < 4 ? namespace : nil))
            #expect(entry.label?.plainString(in: EnvironmentValues()) == label)
        }
        let ranges: [AccessibilityRotorEntry<Never>] = [
            .init(Text(label), textRange: range),
            .init(key, textRange: range),
            .init(resource, textRange: range),
            .init(label, textRange: range)
        ]
        for entry in ranges {
            entry.prepare()
            #expect(entry.textRange == range && entry.namespace == nil)
            #expect(entry.label?.plainString(in: EnvironmentValues()) == label)
        }
    }
}
}
