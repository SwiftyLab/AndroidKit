import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct StockItem: Identifiable {
    let id: Int
    let product: String
    let count: Int
}

private typealias StockField = TableColumn<StockItem, Never, Text, Text>
private typealias SortedField = TableColumn<StockItem, KeyPathComparator<StockItem>, Text, Text>

extension SwiftUISharedStateTests {
@MainActor @Suite struct DynamicTableJourneyTests {
    private let items = [
        StockItem(id: 1, product: "Ink", count: 20),
        StockItem(id: 2, product: "Paper", count: 60),
        StockItem(id: 3, product: "Tape", count: 10)
    ]

    @Test(arguments: [true, false])
    func optionalInventoryRowsKeepTheirSelectionAndActions(expanded: Bool) async {
        let selected = State<Int?>(initialValue: nil)
        let rows = TableForEachContent(data: [items[0]])
            .dropDestination(for: String.self) { _, _ in }
            .onInsert(of: []) { _, _ in }
        #expect(rows.data.map(\.id) == [1])
        let extra = TableRow(items[1]).itemProvider { nil }
            .contextMenu { Button("Copy") {} } preview: { Text("Preview") }
        let spare = TableRow(items[2]).dropDestination(for: String.self) { _ in }
        let host = Hosted(Table(of: StockItem.self, selection: selected.projectedValue) {
            StockField(Text("Product")) { Text($0.product) }
            StockField(LocalizedStringResource("Count")) { Text(String($0.count)) }
        } rows: {
            if expanded { rows }
            if expanded { extra } else { spare }
        }.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 680, height: 500))
        await host.settle()
        let cells = host.texts.filter { !["Product", "Count"].contains($0) }
        #expect(cells == (expanded ? ["Ink", "20", "Paper", "60"] : ["Tape", "10"]))
        #expect(!host.texts.contains("Preview"))
        await host.tap(text: expanded ? "Paper" : "Tape")
        #expect(selected.wrappedValue == (expanded ? 2 : 3))
    }

    @Test func dayAndItemCollectionsBuildIndividualColumns() {
        let days = TableColumnForEach<[String], String, StockItem, Never, StockField>(
            ["Mon", "Tue"], id: \.self
        ) { day in
            StockField(day) { Text("\(day) \($0.product)") }
        }
        let itemsByID = TableColumnForEach<[StockItem], Int, StockItem, Never, StockField>(items) { item in
            StockField(item.product) { row in Text(item.id == row.id ? "Yes" : "No") }
        }
        let host = Hosted(Table([items[1]]) {
            days
            itemsByID
        }.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 960, height: 500))
        #expect(host.texts == ["Mon", "Tue", "Ink", "Paper", "Tape", "Mon Paper", "Tue Paper", "No", "Yes", "No"])
    }

    @Test(arguments: [true, false])
    func sortableAndFixedColumnsCanCoexist(showDetails: Bool) async {
        let order = State(initialValue: [KeyPathComparator(\StockItem.product)])
        let count = KeyPathComparator(\StockItem.count)
        let product = KeyPathComparator(\StockItem.product)
        let available = SortedField(Text("Product"), sortUsing: product) { Text($0.product) }
        let numeric = SortedField(LocalizedStringResource("Count"), sortUsing: count) { Text(String($0.count)) }
        let alternative = SortedField(String("By name"), sortUsing: product) { Text("Named \($0.product)") }
        let id = StockField(Text("Code")) { Text("ID \($0.id)") }
        let fixed = StockField(Text("Status")) { _ in Text("Available") }
        typealias Columns = TableColumnBuilder<StockItem, KeyPathComparator<StockItem>>
        let header = Columns.buildLimitedAvailability(available)
        let status = Columns.buildLimitedAvailability(fixed)
        let detail: _ConditionalContent<StockField, StockField> = showDetails
            ? Columns.buildEither(first: id) : Columns.buildEither(second: fixed)
        let extra = Columns.buildIf(showDetails ? status : nil)
        let host = Hosted(Table([items[1]], sortOrder: order.projectedValue) {
            header
            if showDetails { numeric } else { alternative }
            if showDetails { alternative }
            detail
            extra
        }.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 1000, height: 550))
        await host.settle()
        #expect(host.texts.contains("Named Paper"))
        #expect(host.texts.contains("ID 2") == showDetails)
        #expect(host.texts.contains("60") == showDetails)
        #expect(host.texts.contains("Available"))
        if showDetails {
            await host.tap(text: "Count")
            #expect(order.wrappedValue.first == count)
        }
    }
}
}
