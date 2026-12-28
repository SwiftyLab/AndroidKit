import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct Part: Identifiable {
    let id: Int
    let name: String
    var alias: String?
    var children: [Part]?
}

private typealias Field = TableColumn<Part, Never, Text, Text>
private typealias SortField = TableColumn<Part, KeyPathComparator<Part>, Text, Text>

extension SwiftUISharedStateTests {
@MainActor @Suite struct InventoryTableJourneyTests {
    private let part = Part(id: 4, name: "Kit", children: [Part(id: 8, name: "Bolt")])
    private let size = CGSize(width: 640, height: 440)

    private func verify(_ table: some View, header: String = "Name", value: String = "Kit") {
        let host = Hosted(table.environment(\.horizontalSizeClass, .regular), size: size)
        #expect(host.texts.contains(header))
        #expect(host.texts.contains(value))
    }

    @Test func sectionHeadersAndExpansionControlRows() {
        let expanded = State(initialValue: true)
        let visible = expanded.projectedValue
        let row = TableRow(part)
        typealias Heading = Section<TableHeaderRowContent<Part, Text>, TableRow<Part>, EmptyTableRowContent<Part>>
        let fixed = [
            Heading { row } header: { Text("A") },
            Heading(LocalizedStringResource("B")) { row },
            Heading(String("C")) { row }
        ]
        let dynamic = [
            Heading(isExpanded: visible) { row } header: { Text("D") },
            Heading(LocalizedStringKey("E"), isExpanded: visible) { row },
            Heading(LocalizedStringResource("F"), isExpanded: visible) { row },
            Heading(String("G"), isExpanded: visible) { row }
        ]
        let plain = Section<EmptyTableRowContent<Part>, TableRow<Part>, EmptyTableRowContent<Part>> { row }
        #expect(_tableRowNodes(of: plain).count == 1)
        for section in fixed + dynamic {
            #expect(_tableRowNodes(of: section).count == 2)
        }
        expanded.wrappedValue = false
        for section in dynamic {
            #expect(_tableRowNodes(of: section).count == 1)
        }
        let host = Hosted(Table(of: Part.self) {
            Group { Field(Text("Name"), value: \.name) }
        } rows: {
            Group { dynamic[0] }
        }.environment(\.horizontalSizeClass, .regular), size: size)
        #expect(host.texts.contains("D"))
        #expect(!host.texts.contains("Kit"))
    }

    @Test func generatedRowsKeepIdentityAndHierarchy() throws {
        let parts = [part] + (part.children ?? [])
        let byKey = ForEach(parts, id: \.id) { TableRow($0) }
        let inferred = ForEach<[Part], Int, TableRow<Part>>(parts)
        let indexed = ForEach(0..<parts.count) { TableRow(parts[$0]) }
        for nodes in [_tableRowNodes(of: byKey), _tableRowNodes(of: inferred), _tableRowNodes(of: indexed)] {
            let ids = nodes.compactMap { node -> Int? in
                guard case .row(_, let id, _) = node else { return nil }
                return id.base as? Int
            }
            #expect(ids == [4, 8])
        }
        typealias Row = TableRow<Part>
        typealias Tree = OutlineGroup<[Part], Int, Row, Row, Row>
        for tree in [
            Tree(part, children: \.children),
            Tree([part], children: \.children) { Row($0) },
            Tree(part, children: \.children) { Row($0) },
            Tree([part], id: \.id, children: \.children) { Row($0) },
            Tree(part, id: \.id, children: \.children) { Row($0) }
        ] {
            let root = try #require(_tableRowNodes(of: tree).first)
            guard case .disclosure(let parent, let children, _) = root,
                  case .row(_, let parentID, _) = parent.first,
                  case .row(_, let childID, _) = children.first else {
                Issue.record("Expected a disclosure row with a child")
                continue
            }
            #expect(parentID == AnyHashable(4))
            #expect(childID == AnyHashable(8))
        }
    }

    @Test func columnTitlesAndComparatorsRenderValues() {
        let title = Text("Name")
        let resource = LocalizedStringResource("Name")
        let name = String("Name")
        for field in [Field(title, value: \.name), Field(resource, value: \.name), Field(name, value: \.name)] {
            verify(Table([part]) { field })
        }
        let order = State(initialValue: [KeyPathComparator(\Part.name)]).projectedValue
        let number = ComparableComparator<Int>()
        let fields = [
            SortField(title, value: \.name),
            SortField(resource, value: \.name),
            SortField(name, value: \.name),
            SortField(LocalizedStringKey("Name"), value: \.id, comparator: number) { Text($0.name) },
            SortField(title, value: \.id, comparator: number) { Text($0.name) },
            SortField(resource, value: \.id, comparator: number) { Text($0.name) },
            SortField(name, value: \.id, comparator: number) { Text($0.name) },
            SortField(name, value: \.name, comparator: .lexical) { Text($0.name) },
            SortField(name, value: \.alias, comparator: .lexical) { Text($0.alias ?? $0.name) }
        ]
        for field in fields {
            verify(Table([part], sortOrder: order) { field })
        }
    }

    @Test func selectionAndSortingWorkWithArrayAndTreeRows() async {
        let one = State<Int?>(initialValue: nil).projectedValue
        let many = State(initialValue: Set<Int>()).projectedValue
        let order = State(initialValue: [KeyPathComparator(\Part.name)]).projectedValue
        let fixed = Field("Name", value: \.name)
        let sorted = SortField("Name", value: \.name)
        let parts = [part]
        let single = Table(parts, selection: one) { fixed }
        let multi = Table(parts, selection: many) { fixed }
        for table in [single, multi] {
            let host = Hosted(table.environment(\.horizontalSizeClass, .regular), size: size)
            await host.tap(text: "Kit")
        }
        #expect(one.wrappedValue == part.id)
        #expect(many.wrappedValue == [part.id])
        verify(Table(parts, children: \.children, selection: one) { fixed })
        verify(Table(parts, children: \.children, selection: many) { fixed })
        verify(Table(parts, children: \.children, sortOrder: order) { sorted })
        verify(Table(parts, children: \.children, selection: one, sortOrder: order) { sorted })
        verify(Table(parts, children: \.children, selection: many, sortOrder: order) { sorted })
    }

    @Test func explicitRowsSupportInferredAndExplicitRowTypes() {
        let one = Binding<Int?>.constant(nil)
        let many = Binding<Set<Int>>.constant([])
        let order = Binding.constant([KeyPathComparator(\Part.name)])
        let sorted = SortField("Name", value: \.name)
        let row = TableRow(part)
        verify(Table(sortOrder: order) { sorted } rows: { row })
        verify(Table(of: Part.self, sortOrder: order) { sorted } rows: { row })
        verify(Table(selection: one, sortOrder: order) { sorted } rows: { row })
        verify(Table(selection: many, sortOrder: order) { sorted } rows: { row })
        verify(Table(of: Part.self, selection: one, sortOrder: order) { sorted } rows: { row })
        verify(Table(of: Part.self, selection: many, sortOrder: order) { sorted } rows: { row })
    }

    @Test func customizationFallbackPreservesDeclaredColumnsWithoutAccessingStorage() {
        // The fallback must never attempt to read or persist the unsupported customization.
        let settings = Binding<TableColumnCustomization<Part>>(
            get: { preconditionFailure("Unexpected customization read") },
            set: { _ in Issue.record("Unexpected customization write") }
        )
        let parts = [part]
        let row = TableRow(part)
        let one = Binding<Int?>.constant(nil)
        let many = Binding<Set<Int>>.constant([])
        let order = Binding.constant([KeyPathComparator(\Part.name)])
        let fixed = Field("Name", value: \.name)
        let sorted = SortField("Name", value: \.name)
        verify(Table(parts, columnCustomization: settings) { fixed })
        verify(Table(parts, selection: one, columnCustomization: settings) { fixed })
        verify(Table(parts, selection: many, columnCustomization: settings) { fixed })
        verify(Table(parts, sortOrder: order, columnCustomization: settings) { sorted })
        verify(Table(parts, selection: one, sortOrder: order, columnCustomization: settings) { sorted })
        verify(Table(parts, selection: many, sortOrder: order, columnCustomization: settings) { sorted })
        verify(Table(of: Part.self, columnCustomization: settings) { fixed } rows: { row })
        verify(Table(of: Part.self, selection: one, columnCustomization: settings) { fixed } rows: { row })
        verify(Table(of: Part.self, selection: many, columnCustomization: settings) { fixed } rows: { row })
        verify(Table(sortOrder: order, columnCustomization: settings) { sorted } rows: { row })
        verify(Table(selection: one, sortOrder: order, columnCustomization: settings) { sorted } rows: { row })
        verify(Table(selection: many, sortOrder: order, columnCustomization: settings) { sorted } rows: { row })
    }
}
}
