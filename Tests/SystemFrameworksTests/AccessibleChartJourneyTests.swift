import Foundation
import Testing
@testable import Accessibility
@testable import UIKit

@Suite(.serialized, .sharedState) @MainActor struct AccessibleChartJourneyTests {
    final class Caption: AXCustomContentProvider {
        var accessibilityCustomContent: [AXCustomContent]!
    }

    @Test func chartCaptionsMatchRenamedAxesAndPoints() throws {
        let time = AXNumericDataAxisDescriptor(title: "", range: 0...60, gridlinePositions: [0, 30, 60]) { "\(Int($0)) min" }
        let distance = AXNumericDataAxisDescriptor(title: "", range: 0...10, gridlinePositions: []) { "\(Int($0)) km" }
        let mode = AXCategoricalDataAxisDescriptor(title: "", categoryOrder: ["Walk", "Cycle"])
        time.title = "Time"
        distance.title = "Distance"
        mode.title = "Transport"
        let point = AXDataPoint(x: 30.0, y: 6, additionalValues: [.category("Cycle")])
        point.label = "Half hour"
        let copied = try #require(point.xValue.copy(with: nil) as? AXDataPointValue)
        #expect(copied == point.xValue && copied.hash == point.xValue.hash)
        let series = AXDataSeriesDescriptor(name: "Day", isContinuous: false, dataPoints: [point])
        series.name = "Monday"
        let chart = AXChartDescriptor(attributedTitle: NSAttributedString(string: "Commute"), xAxis: time,
                                      yAxis: distance, additionalAxes: [mode], series: [series])
        #expect(chart.title == "Commute")
        #expect((chart.xAxis as? AXNumericDataAxisDescriptor)?.title == "Time")
        #expect(chart.yAxis?.title == "Distance")
        #expect((chart.additionalAxes.first as? AXCategoricalDataAxisDescriptor)?.title == "Transport")
        #expect(chart.series.first?.name == "Monday")
        #expect(chart.series.first?.dataPoints.first?.attributedLabel?.string == "Half hour")
        let content = AXCustomContent(attributedLabel: distance.attributedTitle,
                                      attributedValue: NSAttributedString(string: distance.valueDescriptionProvider(6)))
        let caption = Caption()
        caption.accessibilityCustomContent = [content]
        caption.accessibilityCustomContentBlock = { [] }
        #expect(caption.accessibilityCustomContentBlock == nil)
        #expect(caption.accessibilityCustomContent.first?.attributedLabel.string == "Distance")
        #expect(content.attributedValue.string == "6 km")
        #expect(Set([content, AXCustomContent(label: "Distance", value: "6 km")]).count == 1)
    }

    @Test func mathReadingSurvivesBrailleTranslationAndArchiving() throws {
        let base = AXMathExpressionText(content: "C")
        let pre = AXMathExpressionSubSuperscript(baseExpression: [], subscriptExpressions: [],
                                                superscriptExpressions: [AXMathExpressionNumber(content: "14")])
        let post = AXMathExpressionSubSuperscript(baseExpression: [], subscriptExpressions: [AXMathExpressionNumber(content: "2")],
                                                 superscriptExpressions: [])
        let formula = AXMathExpressionMultiscript(baseExpression: base, prescriptExpressions: [pre], postscriptExpressions: [post])
        #expect(formula.baseExpression === base && base.content == "C")
        #expect(formula.prescriptExpressions.first === pre && formula.postscriptExpressions.first === post)
        let table = try #require(AXBrailleTable.defaultTable(for: Locale(identifier: "en_US")))
        let copy = try #require(table.copy(with: nil) as? AXBrailleTable)
        #expect(copy.locales.contains(Locale(identifier: "en_US")))
        #expect(copy.localizedName == table.localizedName && !copy.localizedName.isEmpty)
        #expect(copy.providerIdentifier == table.providerIdentifier && !copy.localizedProviderName.isEmpty)
        let translator = AXBrailleTranslator(brailleTable: try #require(AXBrailleTable(identifier: "en-us-comp8")))
        let printed = "C2"
        let translation = translator.translatePrintText(printed)
        let saved = try NSKeyedArchiver.archivedData(withRootObject: translation.copy(with: nil), requiringSecureCoding: false)
        let decoded = try #require(try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(saved) as? AXBrailleTranslationResult)
        #expect(translator.backTranslateBraille(decoded.resultString).resultString == printed)
        let text = decoded.resultString
        #expect(decoded.inputIndex(forResultIndex: text.startIndex) == printed.startIndex)
        #expect(decoded.inputIndex(forResultIndex: text.endIndex) == nil)
    }

    private typealias Attributes = AttributeScopes.AccessibilityAttributes

    private struct CaptionAttributes: Decodable {
        let heading: Attributes.HeadingLevelAttribute.Value
        let context: Attributes.TextualContextAttribute.Value
        init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            heading = try Attributes.HeadingLevelAttribute.decodeMarkdown(from: container.superDecoder())
            context = try Attributes.TextualContextAttribute.decodeMarkdown(from: container.superDecoder())
        }
    }

    @Test func captionSpeechAttributesRoundTripAcrossRepresentations() throws {
        let decoder = JSONDecoder()
        for json in [#"[2,"narrative"]"#, #"["h2","narrative"]"#] {
            let attributes = try decoder.decode(CaptionAttributes.self, from: Data(json.utf8))
            let level = try Attributes.HeadingLevelAttribute.objectiveCValue(for: attributes.heading)
            let context = try Attributes.TextualContextAttribute.objectiveCValue(for: attributes.context)
            #expect(try Attributes.HeadingLevelAttribute.value(for: level) == .h2)
            #expect(try Attributes.TextualContextAttribute.value(for: context) == .narrative)
        }
        #expect(throws: DecodingError.self) {
            try decoder.decode(CaptionAttributes.self, from: Data(#"["h7","narrative"]"#.utf8))
        }
        let pitch = try Attributes.AdjustedPitchAttribute.objectiveCValue(for: 1.25)
        let priority = try Attributes.AnnouncementPriorityAttribute.objectiveCValue(for: .high)
        #expect(try Attributes.AdjustedPitchAttribute.value(for: pitch) == 1.25)
        #expect(try Attributes.AnnouncementPriorityAttribute.value(for: priority) == .high)
        let keys = [Attributes.TextCustomAttribute.name, Attributes.IncludesPunctuationAttribute.name,
                    Attributes.AdjustedPitchAttribute.name, Attributes.QueueAnnouncementAttribute.name,
                    Attributes.IPANotationAttribute.name, Attributes.SpeechSSMLAttribute.name]
        #expect(Set(keys).count == 6)
        #expect(keys.contains(NSAttributedString.Key.AXSpeechAttributeSSML.rawValue))
    }

    @Test func notificationTargetsAndTypedSettings() async throws {
        typealias Message = AccessibilitySettings.ApplicationAccessibilityEnabledDidChangeMessage
        let original = AccessibilityNotification.poster
        defer { AccessibilityNotification.poster = original }
        var posted: [(UIAccessibility.Notification, Any?)] = []
        AccessibilityNotification.poster = { posted.append(($0, $1)) }
        let focus = UIAccessibilityElement()
        AccessibilityNotification.LayoutChanged(focus).post()
        AccessibilityNotification.Announcement(AttributedString("Commute")).post()
        AccessibilityNotification.PageScrolled("Week 2").post()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { done.resume() }
        }
        try #require(posted.count == 3)
        #expect(posted.map(\.0) == [.layoutChanged, .announcement, .pageScrolled])
        #expect(posted[0].1 as? UIAccessibilityElement === focus)
        #expect(posted[1].1 as? String == "Commute" && posted[2].1 as? String == "Week 2")
        let event = Message.makeNotification(Message())
        #expect(event.name == AccessibilitySettings.applicationAccessibilityEnabledDidChangeNotification)
        let center = NotificationCenter()
        var changes = 0
        let token = center.addObserver(of: AccessibilitySettings.self, for: .applicationAccessibilityEnabledDidChange) {
            (_: Message) in changes += 1
        }
        center.post(Message())
        center.removeObserver(token)
        center.post(Message())
        #expect(changes == 1)
        #expect(Message.makeMessage(event) != nil)
        #expect(Message.makeMessage(Notification(name: .AXAnimatedImagesEnabledDidChange)) == nil)
        #expect(Message.makeMessage(Notification(name: .AXPrefersHorizontalTextLayoutDidChange)) == nil)
        #expect(Message.makeMessage(Notification(name: AccessibilitySettings.prefersHorizontalTextLayoutDidChangeNotification)) == nil)
        #expect(!AccessibilitySettings.prefersActionSliderAlternative)
        #expect(!AccessibilitySettings.isReduceHighlightingEffectsEnabled)
        #expect(!AccessibilitySettings.prefersNonBlinkingTextInsertionIndicator)
    }

    @Test func requestCopyAndCodingPreserveTechnology() throws {
        let request = AccessibilityRequest(technology: .switchControl)
        let copy = try #require(request.copy(with: nil) as? AccessibilityRequest)
        #expect(copy !== request && copy.technology == request.technology)
        #expect(AccessibilityRequest.supportsSecureCoding)
        let data = try NSKeyedArchiver.archivedData(withRootObject: copy, requiringSecureCoding: true)
        let restored = try #require(try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data) as? AccessibilityRequest)
        #expect(restored.technology == .switchControl)
    }
}
