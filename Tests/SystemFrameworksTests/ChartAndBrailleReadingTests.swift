import Foundation
import Testing
import CoreGraphics
import UIKitPlatform
@testable import Accessibility

private final class ImportedAxis: AXDataAxisDescriptor {
    var title: String {
        get { attributedTitle.string }
        set { attributedTitle = NSAttributedString(string: newValue) }
    }
    var attributedTitle = NSAttributedString(string: "Counter")
    func copy(with zone: NSZone? = nil) -> Any { attributedTitle }
}

private struct Heading: Decodable {
    typealias Key = AttributeScopes.AccessibilityAttributes.HeadingLevelAttribute
    var value: Key.Value
    init(from decoder: any Decoder) throws {
        value = try Key.decodeMarkdown(from: decoder)
    }
}

@MainActor @Suite(.serialized, .sharedState) struct ChartAndBrailleReadingTests {
    @Test func copiedChartRetainsImportedAxesAndFreezesPointLabels() throws {
        let label = AXNameFromColor(CGColor(red: 0.4, green: 0.2, blue: 0.2, alpha: 1))
        #expect(label == "brown")
        let first = AXDataPoint(x: 1.0, y: 12, label: "Noon")
        let second = AXDataPoint(x: "Desk", y: 16, label: label)
        let series = AXDataSeriesDescriptor(name: "Sample", isContinuous: false, dataPoints: [first, second])
        let source = ImportedAxis()
        let extra = ImportedAxis()
        extra.title = "Color"
        let chart = AXChartDescriptor(title: "Hours", xAxis: source, additionalAxes: [extra], series: [series])
        let copy = try #require(chart.copy(with: nil) as? AXChartDescriptor)
        series.name = nil
        second.label = "Changed"
        #expect(series.name == "")
        #expect(copy.xAxis.title == "Counter")
        #expect(copy.additionalAxes.map(\.title) == ["Color"])
        let saved = try #require(copy.series.first)
        #expect(saved.name == "Sample")
        #expect(saved.dataPoints.compactMap(\.label) == ["Noon", "brown"])
    }

    @Test func brailleReadsNumbersWithThousandsSeparatorsAndDecimalPoints() throws {
        let english = try #require(AXBrailleTable.defaultTable(for: Locale(identifier: "en-US")))
        let input = "1,234.56"
        let translator = AXBrailleTranslator(brailleTable: english)
        let cells = translator.translatePrintText(input)
        #expect(translator.backTranslateBraille(cells.resultString).resultString == input)
        let computer = try #require(AXBrailleTable.languageAgnosticTables().first)
        #expect(computer.language == Locale.Language(identifier: "und"))
        #expect(AXBrailleTable.defaultTable(for: Locale(identifier: "")) == nil)
        let archive = NSKeyedArchiver(requiringSecureCoding: false)
        archive.encode(cells.resultString, forKey: "result")
        archive.encode(input, forKey: "input")
        archive.encode("unknown", forKey: "locationMap")
        archive.finishEncoding()
        let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
        decoder.requiresSecureCoding = false
        defer { decoder.finishDecoding() }
        let restored = try #require(AXBrailleTranslationResult(coder: decoder))
        #expect(restored.resultString == cells.resultString)
        #expect(restored.inputIndex(forResultIndex: restored.resultString.startIndex) == nil)
    }

    @Test func importedHeadingsRejectInvalidTextAndTargetTheOriginalScreenElement() throws {
        let decoder = JSONDecoder()
        let valid = try decoder.decode(Heading.self, from: Data(#""h2""#.utf8))
        #expect(valid.value.rawValue == 2)
        #expect(throws: DecodingError.self) {
            try decoder.decode(Heading.self, from: Data(#""heading""#.utf8))
        }
        let destination = NSObject()
        let change = AccessibilityNotification.ScreenChanged(destination)
        #expect((change.element?.value as? NSObject) === destination)
    }

    @Test func missingAccessibilityServiceUsesDeviceDefaults() {
        let previous = Platforms.current
        defer { Platforms.current = previous }
        Platforms.current = nil
        #expect(Accessibility.AccessibilitySettings.animatedImagesEnabled)
        #expect(!Accessibility.AccessibilitySettings.isApplicationAccessibilityEnabled)
    }
}
