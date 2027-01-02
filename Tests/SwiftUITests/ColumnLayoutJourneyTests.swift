import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct Supply: Identifiable {
    let id: Int
    let name: String
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct ColumnLayoutJourneyTests {
        @Test func mixedColumnsAlignLabelsAndNumericValues() async {
            let item = Supply(id: 42, name: "Ink")
            let comparator = KeyPathComparator(\Supply.name)
            let order = State(initialValue: [comparator])
            typealias Name = TableColumn<Supply, KeyPathComparator<Supply>, Text, Text>
            typealias Number = TableColumn<Supply, Never, Text, Text>
            typealias Columns = TableColumnBuilder<Supply, KeyPathComparator<Supply>>
            let product = Name(LocalizedStringKey("Product"), sortUsing: comparator) { Text($0.name) }
            let code = Columns.buildExpression(Number(Text("Code")) { Text(String($0.id)) })
            let table = Hosted(Table([item], sortOrder: order.projectedValue) {
                product
                code
            }.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 640, height: 380))
            await table.settle()
            #expect(table.texts.contains("Ink") && table.texts.contains("42"))
            #expect(TableColumnAlignment.leading.horizontal == .leading)
            #expect(TableColumnAlignment.center.horizontal == .center)
            #expect(TableColumnAlignment.numeric.horizontal == .trailing)
            #expect(TableColumnAlignment.numeric(Locale.current.numberingSystem).horizontal == .trailing)
        }

        @Test func gridAndListRenderAllRows() async {
            let grid = Hosted(VStack {
                Grid {
                    GridRow {
                        Text("Name").gridColumnAlignment(.leading)
                        Text("Units").gridCellAnchor(.trailing)
                    }
                    Text("Supplies").gridCellColumns(2).gridCellUnsizedAxes(.horizontal)
                }
                LazyHGrid(rows: [GridItem(.fixed(32))], alignment: .center, spacing: 6, pinnedViews: []) {
                    Text("Ink")
                    Text("Tape")
                }
            })
            await grid.settle()
            for label in ["Name", "Units", "Supplies", "Ink", "Tape"] {
                #expect(grid.texts.contains(label))
            }
            let selection = State<Int?>(initialValue: 1)
            let list = Hosted(List(selection: selection.projectedValue) {
                Text("Paper").tag(1)
            })
            await list.settle()
            #expect(list.texts.contains("Paper"))
            #expect(ListItemTint.preferred(.blue).color == .blue)
            #expect(ListSectionSpacing.custom(12).spacing == 12)
        }
    }
}
