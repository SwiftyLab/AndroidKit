import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct Total: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

@MainActor final class Reports {
    var values: [CGFloat] = []
    var total = 0
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct LayoutMoreTests {
    @Test func lazyVGridSplitsFlexibleColumns() {
        let hosted = Hosted(LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(0..<5) { i in Text("C\(i)").frame(maxWidth: .infinity).frame(height: 40) }
        }.frame(width: 316), size: CGSize(width: 316, height: 400))
        let first = hosted.frame(of: "C0")!, second = hosted.frame(of: "C1")!, fourth = hosted.frame(of: "C3")!
        #expect(abs(second.midX - first.midX - 108) < 1)
        #expect(abs(fourth.midY - first.midY - 50) < 1)
        #expect(abs(fourth.midX - first.midX) < 1)
    }

    @Test func gridAlignsColumnsAcrossRows() {
        let hosted = Hosted(Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 0) {
            GridRow {
                Color.red.frame(width: 30, height: 10)
                Text("A")
            }
            GridRow {
                Color.blue.frame(width: 80, height: 10)
                Text("B")
            }
        })
        let a = hosted.frame(of: "A")!, b = hosted.frame(of: "B")!
        #expect(abs(a.minX - b.minX) < 0.5)
        let shapes = hosted.shapeFrames().sorted { $0.minY < $1.minY }
        #expect(abs(a.minX - shapes[0].minX - 90) < 0.5)
    }

    @Test func viewThatFitsPicksTheFirstThatFits() {
        let wide = Hosted(ViewThatFits {
            Text("A long title that needs space")
            Text("Short")
        }.frame(width: 60), size: CGSize(width: 300, height: 100))
        #expect(wide.frame(of: "Short") != nil)
        #expect(wide.frame(of: "A long title that needs space") == nil)
        let roomy = Hosted(ViewThatFits {
            Text("A long title that needs space")
            Text("Short")
        }, size: CGSize(width: 400, height: 100))
        #expect(roomy.frame(of: "A long title that needs space") != nil)
        #expect(roomy.frame(of: "Short") == nil)
    }

    @Test func onGeometryChangeReportsTheSize() async {
        let reports = Reports()
        let hosted = Hosted(Color.red.frame(width: 120, height: 30)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { reports.values.append($0) })
        await hosted.settle()
        #expect(reports.values == [120])
    }

    @Test func preferencesReduceUpToTheReader() async {
        let reports = Reports()
        let hosted = Hosted(VStack {
            Text("a").preference(key: Total.self, value: 2)
            Text("b").preference(key: Total.self, value: 5)
        }.onPreferenceChange(Total.self) { reports.total = $0 })
        await hosted.settle()
        #expect(reports.total == 7)
    }

    @Test func listStacksRowsWithSectionHeaders() {
        let hosted = Hosted(List {
            Section("Fruit") {
                Text("Apple")
                Text("Pear")
            }
            Section("Veg") {
                Text("Leek")
            }
        }, size: CGSize(width: 320, height: 600))
        let header = hosted.frame(of: "Fruit")!, apple = hosted.frame(of: "Apple")!, pear = hosted.frame(of: "Pear")!
        let veg = hosted.frame(of: "Veg")!, leek = hosted.frame(of: "Leek")!
        #expect(header.maxY <= apple.minY)
        #expect(apple.maxY < pear.minY)
        #expect(pear.maxY < veg.minY)
        #expect(veg.maxY <= leek.minY)
        // Rows are inset in a grouped list.
        #expect(apple.minX >= 32)
    }

    @Test func hostingConfigurationSizesWithMargins() {
        Platforms.current = HeadlessPlatform()
        let configuration = UIHostingConfiguration { Color.red.frame(width: 50, height: 20) }.margins(.all, 10)
        let view = configuration.makeContentView()
        let size = view.sizeThatFits(CGSize(width: 200, height: CGFloat.greatestFiniteMagnitude))
        #expect(size.height == 40)
        #expect(size.width == 200)
    }

    @Test func ignoresSafeAreaGrowsIntoTheInsets() async {
        let hosted = Hosted(VStack(spacing: 0) {
            Color.red.ignoresSafeArea()
        })
        hosted.controller.additionalSafeAreaInsets = UIEdgeInsets(top: 40, left: 0, bottom: 20, right: 0)
        await hosted.settle()
        let frame = hosted.shapeFrames().first!
        #expect(frame.rounded == CGRect(x: 0, y: 0, width: 400, height: 800))
    }
}
}
