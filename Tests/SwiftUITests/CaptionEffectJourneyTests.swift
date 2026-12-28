import Foundation
import Symbols
import Testing
@testable import SwiftUI
@testable import UIKit

private struct ArchiveIdentifier: ReferenceConvertible {
    typealias ReferenceType = NSString
    let value: String
    var description: String { value }
    var debugDescription: String { value }

    func _bridgeToObjectiveC() -> NSString { value as NSString }
    static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout ArchiveIdentifier?) {
        result = ArchiveIdentifier(value: source as String)
    }
    static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout ArchiveIdentifier?) -> Bool {
        result = ArchiveIdentifier(value: source as String)
        return true
    }
    static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> ArchiveIdentifier {
        ArchiveIdentifier(value: source.map { $0 as String } ?? "")
    }
}

private final class ArchiveFormatter: Formatter, @unchecked Sendable {
    override func string(for obj: Any?) -> String? {
        guard let identifier = obj as? ArchiveIdentifier else { return nil }
        return identifier.value.uppercased()
    }
}

private struct ArchiveBadge: View {
    @Namespace private var namespace
    @ScaledMetric(relativeTo: .body) var width: CGFloat = 40
    @ScaledMetric var height: CGFloat = 20
    @FocusState private var renaming: Bool

    var body: some View {
        let positionAndSize = MatchedGeometryProperties(rawValue: 3)
        VStack {
            Image(systemName: "star").resizable().frame(width: width, height: height)
                .matchedGeometryEffect(id: "status", in: namespace, properties: positionAndSize)
                .symbolEffect(.pulse, isActive: renaming)
                .symbolEffect(.bounce, value: renaming)
            RenameButton().renameAction($renaming)
            Text(renaming ? "Editing name" : "Read only")
        }
    }
}

private struct CoverColor: ShapeStyle, View {
    typealias Body = _ShapeView<Rectangle, CoverColor>
    func resolve(in environment: EnvironmentValues) -> Color { .orange }
}

private struct CoverShift: GeometryEffect {
    typealias Body = Never
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: size.width * animatableData, y: 0))
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct CaptionEffectJourneyTests {
    @Test func interpolatedCaptionUsesThePinnedTimerAndSpokenColor() {
        let start = Date(timeIntervalSinceReferenceDate: 125)
        let interval = start...start.addingTimeInterval(120)
        let pause = start.addingTimeInterval(45)
        let id = ArchiveIdentifier(value: "issue-12")
        let title: LocalizedStringKey = "Archive \(id, formatter: ArchiveFormatter())"
        let remaining: LocalizedStringKey = "Time \(timerInterval: interval, pauseTime: pause, countsDown: true, showsHours: false)"
        let spoken: LocalizedStringKey = "Cover \(accessibilityName: Color.red)"
        let hosted = Hosted(VStack {
            Text(title)
            Text(remaining)
            Text(spoken)
        })
        #expect(hosted.texts == ["Archive ISSUE-12", "Time 1:15", "Cover red"])
    }

    @Test func scopedTextAttributesSurviveConversionToUILabel() throws {
        var title = AttributedString("Chapters")
        title.swiftUI.foregroundColor = Color.red
        title.swiftUI.font = Font.system(size: 23)
        let hosted = Hosted(Text(title))
        let label = try #require(hosted.labels().first)
        let rendered = try #require(label.attributedText)
        let color = try #require(rendered.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)
        let font = try #require(rendered.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        #expect(color.cgColor.components == Color.red.cgColor?.components)
        #expect(font.pointSize == 23)
        #expect(rendered.string == "Chapters")
    }

    @Test func renameActionUpdatesTheFocusedLabelWithoutChangingBadgeSize() async throws {
        let hosted = Hosted(ScrollView {
            ArchiveBadge().environment(\.dynamicTypeSize, .large)
        }.scrollContentBackground(hidden: true))
        await hosted.settle()
        let badge = try #require(hosted.all(UIImageView.self).first { $0.bounds.width == 40 })
        #expect(badge.bounds.height == 20)
        #expect(hosted.texts.contains("Read only"))
        await hosted.tap(text: "Rename")
        await hosted.settle()
        #expect(hosted.texts.contains("Editing name"))
        #expect(badge.bounds.size == CGSize(width: 40, height: 20))
    }

    @Test func customShapeStyleDrawsAFrameMovedOnlyAfterLayout() throws {
        let shift = CoverShift(animatableData: 0.25).ignoredByLayout()
        let hosted = Hosted(CoverColor().frame(width: 80, height: 40).modifier(shift))
        let layer = try #require(hosted.all(_ShapeHostView.self).first)
        #expect(layer.bounds.size == CGSize(width: 80, height: 40))
        let transform = try #require(hosted.all(_SwiftUIContainerView.self).first { $0.transform.tx != 0 })
        #expect(transform.transform.tx == 20)
        #expect(transform.bounds.size == layer.bounds.size)
    }
}
}
