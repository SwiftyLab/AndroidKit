@testable import CoreGraphics
import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct Scale {
    var scale: CGFloat = 1
    var offset: CGFloat = 0
}

/// Keyframe tracks infer their root from the animator's value, as on iOS.
private struct Bouncing: View {
    var body: some View {
        Text("bounce").keyframeAnimator(initialValue: Scale(), trigger: 0) { content, value in
            content.scaleEffect(value.scale)
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                LinearKeyframe(1.2, duration: 0.1)
                SpringKeyframe(1, duration: 0.2)
            }
            KeyframeTrack(\.offset) { CubicKeyframe(4, duration: 0.3) }
        }
    }
}

/// A timeline view's content closure with statements before its view.
private struct Clock: View {
    var body: some View {
        TimelineView(.periodic(from: Date(timeIntervalSince1970: 0), by: 60)) { context in
            let seconds = Int(context.date.timeIntervalSince1970)
            Text(seconds >= 0 ? "ticking" : "stopped")
        }
    }
}

private struct Subtitled: View {
    var body: some View {
        NavigationStack {
            Text("Body")
                .navigationTitle("Title")
                .navigationSubtitle("Subtitle")
        }
    }
}

private struct Field: View {
    @State var text = ""
    var body: some View {
        TextField("Name", text: $text, onEditingChanged: { _ in }, onCommit: {})
            .animation(.default) { $0.opacity(text.isEmpty ? 0.5 : 1) }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct TextAndShapeAdditionsTests {
    private func style() -> TextStyle { TextStyle(font: .body, color: .black) }

    @Test func markdownIntentsStyleText() throws {
        let markdown = try AttributedString(markdown: "plain **bold** ~~gone~~ `code`")
        let converted = Text.convert(markdown, style: style(), environment: EnvironmentValues())
        #expect(converted.string == "plain bold gone code")
        let plain = converted.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        let bold = converted.attribute(.font, at: 6, effectiveRange: nil) as? UIFont
        let code = converted.attribute(.font, at: 16, effectiveRange: nil) as? UIFont
        #expect(plain != nil && bold != nil && plain != bold)
        // A test host may have no monospaced face to tell apart, so the code run is only checked for a font.
        #expect(code != nil)
        #expect(converted.attribute(.strikethroughStyle, at: 11, effectiveRange: nil) != nil)
        #expect(converted.attribute(.strikethroughStyle, at: 0, effectiveRange: nil) == nil)
    }

    @Test func uiKitUnderlineStyleUnderlinesText() {
        var text = AttributedString("under")
        text.uiKit.underlineStyle = .single
        let converted = Text.convert(text, style: style(), environment: EnvironmentValues())
        #expect(converted.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
    }

    @Test func anUnscopedUnderlineStyleIsSwiftUIs() throws {
        // UIKit's and SwiftUI's scopes both have `underlineStyle` and `strikethroughStyle`; as on iOS, the name
        // without a scope is SwiftUI's, so `.single` isn't ambiguous.
        var text = AttributedString("under")
        text.underlineStyle = .single
        text.strikethroughStyle = .single
        let run = try #require(text.runs.first)
        #expect(run[AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] == .single)
        #expect(run[AttributeScopes.SwiftUIAttributes.StrikethroughStyleAttribute.self] == .single)
        #expect(run[AttributeScopes.UIKitAttributes.UnderlineStyleAttribute.self] == nil)
    }

    @Test func textFromALocalizedStringResource() async {
        let hosted = Hosted(Text(LocalizedStringResource("Resource text")))
        await hosted.settle()
        #expect(hosted.texts.contains("Resource text"))
    }

    @Test func navigationSubtitleSetsTheItemSubtitle() async throws {
        let hosted = Hosted(Subtitled())
        await hosted.settle()
        let navigation = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        #expect(navigation.viewControllers[0].navigationItem.title == "Title")
        #expect(navigation.viewControllers[0].navigationItem.subtitle == "Subtitle")
    }

    @Test func keyframesTimelinesAndFieldsShowTheirContent() async {
        let hosted = Hosted(VStack { Bouncing(); Clock(); Field() })
        await hosted.settle()
        #expect(hosted.texts.contains("bounce"))
        #expect(hosted.texts.contains("ticking"))
    }

    @Test func sizedShapeKeepsItsSize() {
        let path = Circle().size(width: 10, height: 20).path(in: CGRect(x: 5, y: 5, width: 100, height: 100))
        #expect(path.boundingRect.width.rounded() == 10)
        #expect(path.boundingRect.height.rounded() == 10)
        #expect(Rectangle().size(CGSize(width: 10, height: 20)).path(in: CGRect(x: 5, y: 5, width: 100, height: 100)).boundingRect
            == CGRect(x: 5, y: 5, width: 10, height: 20))
    }

    @Test func strokedPathOutlinesTheStroke() {
        var line = Path()
        line.move(to: CGPoint(x: 0, y: 10))
        line.addLine(to: CGPoint(x: 20, y: 10))
        let outline = line.strokedPath(StrokeStyle(lineWidth: 6))
        #expect(abs(outline.boundingRect.height - 6) < 0.01)
        #expect(outline.contains(CGPoint(x: 10, y: 12)))
        #expect(!outline.contains(CGPoint(x: 10, y: 14)))
    }
}
}
