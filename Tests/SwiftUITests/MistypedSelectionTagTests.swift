import CoreGraphics
import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct UngradedStyle: ShapeStyle, _ResolvableStyle {
    let count: Int

    func resolveStyle(in environment: EnvironmentValues) -> ResolvedStyle {
        let inks: [UIColor] = [.red, .green, .blue]
        return .gradient(colors: Array(inks.prefix(count)), locations: nil, start: .topLeading,
                         end: .bottomTrailing, kind: .linear)
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct MistypedSelectionTagTests {
        @Test func symbolAndPickerCollectionsBothSkipMistypedTags() throws {
            struct Draft { let name: String }
            let hidden = Text("Draft").modifier(_LayoutValueModifier(
                key: ObjectIdentifier(_TagKey.self), value: Draft(name: "unpublished")))
            let canvas = Canvas { _, _ in } symbols: {
                hidden
                Text("Current").tag(11)
            }
            @MainActor func read<Symbols: View>(_ canvas: Canvas<Symbols>) -> [AnyHashable: any View] {
                Canvas<Symbols>.taggedSymbols(canvas.symbols)
            }
            let symbols = read(canvas)
            #expect(symbols.count == 1)
            #expect(symbols[11] != nil)

            var selected = 11
            let binding = Binding(get: { selected }, set: { selected = $0 })
            let host = Hosted(Picker("Version", selection: binding) {
                hidden
                Text("Current").tag(11)
                Text("Earlier").tag(9)
            }.pickerStyle(.segmented))
            let picker = try #require(host.all(UISegmentedControl.self).first)
            try #require(picker.numberOfSegments == 2)
            #expect(picker.titleForSegment(at: 0) == "Current")
            #expect(picker.selectedSegmentIndex == 0)
            picker.selectedSegmentIndex = 1
            picker.sendActions(for: .valueChanged)
            #expect(selected == 9)
        }

        @Test func staleIdentifierTypesCannotMutateMultiSelection() async throws {
            struct Book: Identifiable { let id: Int; let title: String }
            var values: Set<Int> = [12]
            let selected = Binding(get: { values }, set: { values = $0 })
            let books = [Book(id: 12, title: "Sky"), Book(id: 18, title: "Clouds")]
            let table = Table(books, selection: selected) {
                TableColumn("Name", value: \.title)
            }
            let choice = try #require(table.selection)
            #expect(!choice.isSelected("12"))
            choice.toggle("12")
            #expect(values == [12])
            #expect(choice.isSelected(12))
            choice.toggle(18)
            choice.toggle(12)
            #expect(values == [18])
            let host = Hosted(table.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 800, height: 600))
            await host.settle()
            #expect(host.texts.contains("Sky"))
            #expect(host.texts.contains("Clouds"))
        }

        @Test func unspecifiedGradientPositionsUseEqualSpacingIncludingSingleColors() throws {
            let previous = Platforms.current
            Platforms.current = HeadlessPlatform()
            defer { Platforms.current = previous }
            let bitmap = try #require(CGContext(data: nil, width: 20, height: 8, bitsPerComponent: 8,
                                                bytesPerRow: 80, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0))
            let bounds = CGRect(x: 0, y: 0, width: 20, height: 8)
            let context = GraphicsContext(cgContext: bitmap, environment: EnvironmentValues(), bounds: bounds)
            for positions: [CGFloat] in [[0], [0, 1], [0, 0.5, 1]] {
                let shading = context.resolve(.style(UngradedStyle(count: positions.count)))
                guard case let .linear(gradient, start, end, _) = shading.kind else {
                    Issue.record("Expected a linear gradient")
                    return
                }
                #expect(gradient.stops.map(\.location) == positions)
                #expect(start == .zero)
                #expect(end == CGPoint(x: 20, y: 8))
            }
        }
    }
}
