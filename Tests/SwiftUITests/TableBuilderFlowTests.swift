import Foundation
import Testing
@testable import SwiftUI

private struct Lane: Identifiable {
    let id: Int
    var name: String { "Lane \(id)" }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct TableBuilderFlowTests {
    /// The row and column builders have distinct overloads for two through ten arguments. Each
    /// resulting table should label the same rows and columns in the same order as its inputs.
    @Test func squareTablesKeepTheEntireGrid() async {
        typealias R = TableRowBuilder<Lane>
        typealias C = TableColumnBuilder<Lane, Never>
        let r = (0..<10).map { TableRow(Lane(id: $0)) }
        let c = (0..<10).map { column in
            TableColumn<Lane, Never, Text, Text>("Slot \(column)") { lane in
                Text("R\(lane.id)C\(column)")
            }.width(80)
        }
        await verify(R.buildBlock(r[0], r[1]),
                     C.buildBlock(c[0], c[1]), count: 2)
        await verify(R.buildBlock(r[0], r[1], r[2]),
                     C.buildBlock(c[0], c[1], c[2]), count: 3)
        await verify(R.buildBlock(r[0], r[1], r[2], r[3]),
                     C.buildBlock(c[0], c[1], c[2], c[3]), count: 4)
        await verify(R.buildBlock(r[0], r[1], r[2], r[3], r[4]),
                     C.buildBlock(c[0], c[1], c[2], c[3], c[4]), count: 5)
        await verify(R.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5]),
                     C.buildBlock(c[0], c[1], c[2], c[3], c[4], c[5]), count: 6)
        await verify(R.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6]),
                     C.buildBlock(c[0], c[1], c[2], c[3], c[4], c[5], c[6]), count: 7)
        await verify(R.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7]),
                     C.buildBlock(c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7]), count: 8)
        await verify(R.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8]),
                     C.buildBlock(c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8]), count: 9)
        await verify(R.buildBlock(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]),
                     C.buildBlock(c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9]), count: 10)
    }

    private func verify(_ rows: some TableRowContent<Lane>, _ columns: some TableColumnContent<Lane, Never>, count: Int) async {
        let hosted = Hosted(Table(of: Lane.self) {
            columns
        } rows: {
            rows
        }.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 1100, height: 850))
        await hosted.settle()
        let labels = hosted.texts
        #expect(labels.filter { $0.hasPrefix("Slot ") } == (0..<count).map { "Slot \($0)" })
        for row in 0..<count {
            let cells = labels.filter { $0.hasPrefix("R\(row)C") }
            #expect(cells == (0..<count).map { "R\(row)C\($0)" })
        }
    }

    @Test(arguments: [true, false])
    func visibilityFiltersColumnsBeforeCollapsingTheTable(compact: Bool) async {
        let hosted = Hosted(Table([Lane(id: 7)]) {
            TableColumn<Lane, Never, Text, Text>("Hidden") { _ in Text("Private") }.defaultVisibility(.hidden)
            TableColumn<Lane, Never, Text, Text>("Visible", value: \.name)
                .width(min: 10, ideal: 40, max: 100)
                .width()
                .customizationID("lane")
                .disabledCustomizationBehavior([.resize, .visibility])
            TableColumn<Lane, Never, Text, Text>("Last") { _ in Text("Available") }
        }
        .tableColumnHeaders(compact ? .visible : .hidden)
        .environment(\.horizontalSizeClass, compact ? .compact : .regular))
        await hosted.settle()
        let labels = hosted.texts
        #expect(!labels.contains("Hidden") && !labels.contains("Private"))
        #expect(labels.contains("Visible") == compact)
        #expect(labels.contains("Lane 7"))
        #expect(labels.contains("Available") == !compact)
        #expect(!labels.contains("Last"))
    }
}
}
