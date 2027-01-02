import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PaletteArchiveEdgeTests {
        @Test func archivedOpacityAndSelectionRepopulateTheGridAndSpectrum() throws {
            useTestFonts()
            let writer = NSKeyedArchiver(requiringSecureCoding: true)
            writer.encode(2, forKey: "column")
            writer.encode(4, forKey: "row")
            writer.encode(0.5 as Double, forKey: "opacity")
            writer.finishEncoding()
            let coder = try NSKeyedUnarchiver(forReadingFrom: writer.encodedData)
            defer { coder.finishDecoding() }
            let column = coder.decodeInteger(forKey: "column")
            let row = coder.decodeInteger(forKey: "row")
            let color = _ColorGridView.color(column: column, row: row)
            let selection = color.withAlphaComponent(CGFloat(coder.decodeDouble(forKey: "opacity")))
            let panel = try #require(_ColorPickerView(coder: coder))
            panel.show(selection)
            #expect(panel.opacity.value == 0.5 && panel.opacityValue.text == "50%")
            #expect(panel.swatch.accessibilityValue?.contains("opacity 50%") == true)
            let well = UIColorWell()
            well.selectedColor = panel.swatch.backgroundColor
            #expect(well._defaultActionIsSingleTap && well.selectedColor != nil)

            let grid = try #require(_ColorGridView(coder: coder))
            grid.frame = CGRect(x: 0, y: 0, width: 240, height: 180)
            let renderer = UIGraphicsImageRenderer(size: grid.bounds.size)
            let plain = renderer.image { _ in grid.draw(grid.bounds) }
            grid.selected = panel.grid.selected
            let marked = renderer.image { _ in grid.draw(grid.bounds) }
            #expect(plain.cgImage?.bitmap.pixels != marked.cgImage?.bitmap.pixels)
            let spectrum = try #require(_ColorSpectrumView(coder: coder))
            spectrum.frame = grid.frame
            spectrum.marker = panel.spectrum.marker
            spectrum.layoutIfNeeded()
            let expected = CGFloat(column) / CGFloat(_ColorGridView.columns)
            #expect(abs(spectrum.marker.h - expected) < 0.001)
        }

        @Test func aScaleOverrideSurvivesSymbolDrawingAndAnElevatedSurfaceChangesTheContrast() throws {
            let traits = UITraitCollection { traits in
                traits.userInterfaceStyle = .dark
                traits.userInterfaceLevel = .elevated
                traits.displayScale = 2
            }
            let base = UIImage.Configuration(locale: Locale(identifier: "en_GB"))
            let rendered = base.applying(UIImage.Configuration(traitCollection: traits))
            #expect(rendered.locale == base.locale && base.traitCollection == nil)
            let config = UIImage.SymbolConfiguration(pointSize: 20).withTraitCollection(rendered.traitCollection)
            let stroke = try #require(_Symbols.drawing(named: "plus"))
            let output = try #require(_Symbols.render(stroke, configuration: config))
            let symbol = try #require(UIImage(systemName: "plus", withConfiguration: config))
            #expect(output.1 == 2 && output.0.width == symbol.cgImage?.width)
            #expect(output.0.bitmap.pixels == symbol.cgImage?.bitmap.pixels)
            let surface = UIColor._system((255, 255, 255, 1), (0, 0, 0, 1), elevated: (64, 64, 64, 1))
            let elevated = surface._resolved(for: traits)
            let dark = surface._resolved(for: UITraitCollection(userInterfaceStyle: .dark))
            #expect(dark == .black && elevated != dark)
            #expect(elevated._contrasting == .white)

            var colors = _PerState<UIColor>()
            #expect(colors.isEmpty)
            colors[exactly: .normal] = dark
            colors[exactly: .selected] = elevated
            #expect(colors.value(for: [.selected, .highlighted]) == elevated)
            colors[exactly: .selected] = nil
            #expect(colors.value(for: [.selected, .highlighted]) == dark)
        }
    }
}
