// lint-allow: description: math expressions describe themselves in the notation iOS reads aloud.
// The Accessibility framework beyond notifications: chart descriptors, math expressions, braille translation, color
// names, the accessibility attributes of `AttributedString`, and the settings read from the platform.

import CoreGraphics
import Foundation
import Testing
import UIKitPlatform
@testable import Accessibility
@testable import UIKit

private final class SettingsService: AccessibilityService {
    var settings = UIKitPlatform.AccessibilitySettings()
    var exposes = false
    func currentSettings() -> UIKitPlatform.AccessibilitySettings { settings }
    func announce(_ text: String) {}
    var exposesElements: Bool { exposes }
    var treeClient: (any AccessibilityTreeClient)? {
        get { nil }
        set {}
    }
    func update(_ tree: AccessibilityTree) {}
    func send(_ event: AccessibilityEvent) {}
}

private final class ChartView: NSObject, AXChart {
    var accessibilityChartDescriptor: AXChartDescriptor?
}

@Suite struct AccessibilityChartTests {
    @Test func descriptorsHoldTheChart() throws {
        let x = AXCategoricalDataAxisDescriptor(title: "Month", categoryOrder: ["Jan", "Feb"])
        let y = AXNumericDataAxisDescriptor(title: "Rain", range: 0...100, gridlinePositions: [0, 50, 100]) { "\(Int($0)) mm" }
        let points = [AXDataPoint(x: "Jan", y: 40, label: "wet"), AXDataPoint(x: "Feb", y: 10)]
        let series = AXDataSeriesDescriptor(name: "2026", isContinuous: false, dataPoints: points)
        let chart = AXChartDescriptor(title: "Rainfall", summary: "Wetter in January", xAxis: x, yAxis: y, series: [series])
        let view = ChartView()
        view.accessibilityChartDescriptor = chart

        #expect(view.accessibilityChartDescriptor?.title == "Rainfall")
        #expect(chart.attributedTitle?.string == "Rainfall")
        #expect(chart.contentDirection == .leftToRight)
        #expect((chart.xAxis as? AXCategoricalDataAxisDescriptor)?.categoryOrder == ["Jan", "Feb"])
        #expect(chart.yAxis?.valueDescriptionProvider(42) == "42 mm")
        #expect(chart.yAxis?.range == 0...100 && chart.yAxis?.scaleType == .linear)
        #expect(chart.series.first?.dataPoints.first?.label == "wet")
        #expect(points[0].xValue == AXDataPoint(x: "Jan").xValue)
        #expect(points[0].yValue != points[1].yValue)

        let copy = try #require(chart.copy() as? AXChartDescriptor)
        chart.title = "Changed"
        #expect(copy.title == "Rainfall")
        #expect(copy.series.first !== chart.series.first)
        #expect(AXChartDescriptor.ContentDirection(rawValue: 4) == .radialClockwise)
        #expect(AXNumericDataAxisDescriptor.ScaleType(rawValue: 2) == .ln)
    }

    @Test func mathExpressionsReadLinearly() {
        let x = AXMathExpressionIdentifier(content: "x")
        let two = AXMathExpressionNumber(content: "2")
        let sum = AXMathExpressionRow(expressions: [x, AXMathExpressionOperator(content: "+"), AXMathExpressionNumber(content: "1")])
        let fraction = AXMathExpressionFraction(numeratorExpression: sum, denimonatorExpression: two)
        #expect(fraction.description == "(x + 1) / 2")
        #expect(fraction.denimonatorExpression === two)
        let square = AXMathExpressionSubSuperscript(baseExpression: [x], subscriptExpressions: [], superscriptExpressions: [two])
        #expect(square.description == "x^2")
        let root = AXMathExpressionRoot(radicandExpressions: [square], rootIndexExpression: two)
        #expect(root.description == "√(x^2)")
        let cubeRoot = AXMathExpressionRoot(radicandExpressions: [x], rootIndexExpression: AXMathExpressionNumber(content: "3"))
        #expect(cubeRoot.description == "root 3 of (x)")
        let fenced = AXMathExpressionFenced(expressions: [x, two], open: "(", close: ")")
        #expect(fenced.description == "(x, 2)" && fenced.openString == "(")
        let table = AXMathExpressionTable(expressions: [
            AXMathExpressionTableRow(expressions: [AXMathExpressionTableCell(expressions: [x]), AXMathExpressionTableCell(expressions: [two])]),
        ])
        #expect(table.description == "[x, 2]")
        let sumOver = AXMathExpressionUnderOver(baseExpression: AXMathExpressionOperator(content: "∑"),
                                                underExpression: AXMathExpressionNumber(content: "1"),
                                                overExpression: AXMathExpressionIdentifier(content: "n"))
        #expect(sumOver.description == "∑ from 1 to n")
    }
}

@Suite struct AccessibilityBrailleTests {
    @Test func tablesAreFoundByIdentifierAndLocale() throws {
        let table = try #require(AXBrailleTable(identifier: "en-ueb-g1"))
        #expect(!table.isEightDot && table.language.languageCode?.identifier == "en")
        #expect(AXBrailleTable(identifier: "xx-none") == nil)
        #expect(AXBrailleTable.defaultTable(for: Locale(identifier: "en_GB")) == table)
        #expect(AXBrailleTable.defaultTable(for: Locale(identifier: "fr_FR")) == nil)
        #expect(AXBrailleTable.tables(for: Locale(identifier: "en_US")).contains(table))
        #expect(AXBrailleTable.languageAgnosticTables().map(\.identifier) == ["en-us-comp8"])
        #expect(AXBrailleTable.supportedLocales().contains(Locale(identifier: "en_US")))
    }

    @Test func uncontractedEnglishRoundTrips() throws {
        let translator = AXBrailleTranslator(brailleTable: try #require(AXBrailleTable(identifier: "en-ueb-g1")))
        let result = translator.translatePrintText("Hi, NASA 42b.")
        // ⠠⠓⠊⠂ (capital h, i, comma), blank, ⠠⠠⠝⠁⠎⠁ (capitals word), blank, ⠼⠙⠃ (42), ⠰⠃ (grade 1 b), ⠲ (period).
        #expect(result.resultString == "⠠⠓⠊⠂⠀⠠⠠⠝⠁⠎⠁⠀⠼⠙⠃⠰⠃⠲")
        let back = translator.backTranslateBraille(result.resultString)
        #expect(back.resultString == "Hi, NASA 42b.")

        // Each braille cell maps back to the print character it came from.
        let braille = result.resultString
        let digitCell = braille.index(braille.startIndex, offsetBy: 14)  // ⠃, the 2 of 42
        let input = "Hi, NASA 42b."
        #expect(result.inputIndex(forResultIndex: digitCell) == input.index(input.startIndex, offsetBy: 10))
        #expect(result.inputIndex(forResultIndex: braille.endIndex) == nil)
    }

    @Test func computerBrailleIsOneCellPerCharacter() throws {
        let translator = AXBrailleTranslator(brailleTable: try #require(AXBrailleTable(identifier: "en-us-comp8")))
        let result = translator.translatePrintText("Ab1@")
        #expect(result.resultString.count == 4)
        #expect(result.resultString.first == "⡁")  // A: dots 1 and 7
        #expect(Array(result.resultString)[1] == "⠃")  // b: dots 1 2
        #expect(translator.backTranslateBraille(result.resultString).resultString == "Ab1@")
    }

    @Test func tablesAndResultsArchive() throws {
        let table = try #require(AXBrailleTable(identifier: "en-ueb-g1"))
        let data = try NSKeyedArchiver.archivedData(withRootObject: table, requiringSecureCoding: false)
        let decoded = try #require(try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data) as? AXBrailleTable)
        #expect(decoded == table)
    }
}

@Suite struct AccessibilityValuesTests {
    @Test func colorsHaveNames() {
        #expect(AXNameFromColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)) == "red")
        #expect(AXNameFromColor(CGColor(red: 0, green: 0, blue: 0.4, alpha: 1)) == "dark blue")
        #expect(AXNameFromColor(CGColor(red: 0.6, green: 1, blue: 0.6, alpha: 1)) == "light green")
        #expect(AXNameFromColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)) == "white")
        #expect(AXNameFromColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)) == "gray")
        #expect(AXNameFromColor(CGColor(red: 1, green: 0.85, blue: 0, alpha: 1)) == "yellow")
    }

    @Test func attributedStringsCarryAccessibilityAttributes() throws {
        var text = AttributedString("A1B2")
        text.accessibilitySpeechSpellsOutCharacters = true
        text.accessibilityHeadingLevel = .h2
        text.accessibilityTextualContext = .sourceCode
        text.accessibilitySpeechAnnouncementPriority = .high
        #expect(text.runs.first?.accessibilitySpeechSpellsOutCharacters == true)
        #expect(text.accessibilityHeadingLevel == .h2)
        #expect(AttributeScopes.AccessibilityAttributes.HeadingLevelAttribute.name == "UIAccessibilitySpeechAttributeHeadingLevel")
        #expect(try AttributeScopes.AccessibilityAttributes.TextualContextAttribute.value(for: "messaging") == .messaging)
        #expect(try AttributeScopes.AccessibilityAttributes.HeadingLevelAttribute.objectiveCValue(for: .h3) == NSNumber(value: 3))
        #expect(NSAttributedString.Key.AXSpeechAttributeSSML.rawValue == "AXSpeechAttributeSSML")

        // The attributes go to and from an AttributeContainer like any other.
        var container = AttributeContainer()
        container.accessibilityTextualContext = .spreadsheet
        text.mergeAttributes(container)
        #expect(text.accessibilityTextualContext == .spreadsheet)
        #expect(text.accessibilitySpeechAnnouncementPriority == .high)
    }

    @Test func technologiesAndRequests() {
        #expect(AccessibilityTechnology.voiceOver != .switchControl)
        #expect(AccessibilityTechnology(rawValue: AccessibilityTechnology.zoom.rawValue) == .zoom)
        #expect(AccessibilityRequest.current == nil)
    }

    @Test func announcementsTakeNSAttributedStrings() {
        #expect(AccessibilityNotification.Announcement(NSAttributedString(string: "Hi")).text == "Hi")
        #expect(AccessibilityNotification.PageScrolled(NSAttributedString(string: "Page 1")).text == "Page 1")
    }
}

@Suite(.serialized, .sharedState) @MainActor struct AccessibilitySettingsTests {
    @Test func settingsComeFromThePlatform() {
        let saved = Platforms.current
        defer { Platforms.current = saved }
        let platform = HeadlessPlatform(), service = SettingsService()
        platform.accessibility = service
        Platforms.current = platform

        #expect(AccessibilitySettings.animatedImagesEnabled)
        #expect(AXAnimatedImagesEnabled())
        service.settings = UIKitPlatform.AccessibilitySettings(isReduceMotionEnabled: true)
        #expect(!AccessibilitySettings.animatedImagesEnabled)
        #expect(!AccessibilitySettings.isApplicationAccessibilityEnabled)
        service.exposes = true
        #expect(AccessibilitySettings.isApplicationAccessibilityEnabled)
        #expect(!AccessibilitySettings.prefersHorizontalTextLayout && !AXPrefersHorizontalTextLayout())
        #expect(!AccessibilitySettings.isAssistiveAccessEnabled && !AccessibilitySettings.showBordersEnabled)
        _ = AccessibilitySettings()
    }

    @Test func reduceMotionChangesAreReposted() async {
        let name = AccessibilitySettings.animatedImagesEnabledDidChangeNotification
        nonisolated(unsafe) var received = 0
        let token = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in received += 1 }
        defer { NotificationCenter.default.removeObserver(token) }
        NotificationCenter.default.post(name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        #expect(received == 1)
    }

    @Test func settingsPagesOpenThroughTheSystem() async throws {
        let saved = SystemPlatforms.override
        defer { SystemPlatforms.override = saved }
        let system = HeadlessSystem()
        SystemPlatforms.override = system

        #expect(AccessibilitySettings.canOpenSettings(for: .captionStyles))
        #expect(!AccessibilitySettings.canOpenSettings(for: .personalVoiceAllowAppsToRequestToUse))
        try await AccessibilitySettings.openSettings(for: .captionStyles)
        try await AccessibilitySettings.openSettings(for: .dwellControl)
        #expect(system.openedSystemSettings == ["android.settings.CAPTIONING_SETTINGS", "android.settings.ACCESSIBILITY_SETTINGS"])
        await #expect(throws: (any Error).self) { try await AccessibilitySettings.openSettings(for: .allowAppsToAddAudioToCalls) }
        system.openableSystemSettings = []
        #expect(!AccessibilitySettings.canOpenSettings(for: .assistiveTouch))
        await #expect(throws: (any Error).self) { try await AccessibilitySettings.openSettings(for: .assistiveTouch) }
    }
}
