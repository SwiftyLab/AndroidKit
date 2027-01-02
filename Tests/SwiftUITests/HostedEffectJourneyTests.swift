import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct CaptionProbe: View {
    @Environment(\.self) var values
    let caption: String
    let record: (EnvironmentValues) -> Void
    var body: some View {
        let _ = record(values)
        Text(verbatim: caption)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct HostedEffectJourneyTests {
    @Test func typographyAndTextLimitsApplyOnlyToTheIntendedCaption() {
        var captions: [String: EnvironmentValues] = [:]
        func probe(_ title: String) -> CaptionProbe {
            CaptionProbe(caption: title) { captions[title] = $0 }
        }
        let font = probe("count").bold().italic().fontDesign(.monospaced).fontWidth(.condensed)
            .monospacedDigit().monospaced().textScale(.secondary)
        let size = probe("title").dynamicTypeSize(.medium ... .xLarge).dynamicTypeSize(.accessibility3)
            .preferredColorScheme(.dark).controlSize(.small)
        let style = probe("style").foregroundStyle(Color.red, Color.yellow).accentColor(.green)
            .backgroundStyle(Color.blue).redacted(reason: .privacy).privacySensitive()
        let details = probe("details").foregroundStyle(Color.red, Color.green, Color.blue)
            .unredacted().redacted(reason: .placeholder).textCase(.uppercase)
        let host = Hosted(VStack {
            font
            size
            style
            details
            probe("range").lineLimit(2...5).truncationMode(.middle).minimumScaleFactor(0.7)
            probe("maximum").lineLimit(...3)
            probe("minimum").lineLimit(2...).lineLimit(7)
            probe("reserved").lineLimit(2, reservesSpace: true)
        })
        #expect(host.texts.contains("DETAILS"))
        #expect(captions["count"]?.font != nil && captions["range"]?.font == nil)
        #expect(captions["title"]?.dynamicTypeSize == .xLarge)
        #expect(captions["title"]?.colorScheme == .dark && captions["title"]?.controlSize == .small)
        #expect(captions["style"]?.tint != nil && captions["style"]?.backgroundStyle != nil)
        #expect(captions["style"]?.foregroundStyle != nil && captions["details"]?.foregroundStyle != nil)
        #expect(captions["style"]?.redactionReasons == .privacy)
        #expect(captions["details"]?.redactionReasons.isEmpty == true)
        #expect(captions["range"]?.lineLimit == 5 && captions["range"]?.truncationMode == .middle)
        #expect(captions["range"]?.minimumScaleFactor == 0.7)
        #expect(captions["maximum"]?.lineLimit == 3 && captions["minimum"]?.lineLimit == nil)
        #expect(captions["reserved"]?.lineLimit == 2)
    }

    @Test func fallbacksPreserveTextAndActionHitTargets() async {
        var tapped = 0
        let caption = Text("Preview").frame(width: 130, height: 44)
            .kerning(2).tracking(1).baselineOffset(1).underline().strikethrough(false)
            .allowsTightening(true).textSelection(.enabled).symbolRenderingMode(.hierarchical)
            .symbolVariant(.square.fill.circle)
        let button = Button("Apply") { tapped += 1 }
            .brightness(0.1).contrast(1.2).grayscale(0.1).saturation(0.8).colorMultiply(.blue)
            .compositingGroup().drawingGroup().luminanceToAlpha().colorInvert().blendMode(.multiply)
        let host = Hosted(VStack { caption; button })
        #expect(EnabledTextSelectability.allowsSelection)
        #expect(host.texts.contains("Preview"))
        await host.tap(text: "Apply")
        #expect(tapped == 1)
    }

    @Test func shapeBackgroundsAndMasksLeaveTheOriginalLayoutBoundsIntact() {
        let namespace = Namespace().wrappedValue
        let frame = Text("Frame").frame(width: 120, height: 60)
        let first = frame.background(ignoresSafeAreaEdges: .horizontal)
            .overlay(Color.clear, in: .ellipse).border(Color.green, width: 2)
            .mask(alignment: .trailing) { Rectangle().frame(width: 40, height: 30) }
        let second = frame.background(in: .rect(cornerSize: CGSize(width: 6, height: 6)))
            .overlay(Color.clear, ignoresSafeAreaEdges: .all).mask(Rectangle())
        let third = frame.background(Color.green, in: .rect(cornerRadii: .init(topLeading: 8)))
            .glassEffect(.identity, in: .rect(bottomTrailingRadius: 12)).glassEffectID("title", in: namespace)
        let fourth = frame.glassEffect(.clear, in: .capsule)
            .glassEffectUnion(id: "title", namespace: namespace).scenePadding(.minimum, edges: .horizontal)
        let host = Hosted(GlassEffectContainer(spacing: 4) {
            VStack {
                first
                second
                third
                fourth
                frame.background(in: .containerRelative).overlay(Color.clear, in: .rect)
            }
        })
        let sizes = host.frames(of: "Frame").map(\.size)
        #expect(sizes.count == 5 && sizes.allSatisfy { $0 == sizes.first })
        let masks = host.all(_SwiftUIContainerView.self).compactMap(\.mask)
        #expect(masks.count == 2)
        #expect(masks.allSatisfy { $0.bounds.size == CGSize(width: 120, height: 60) })
    }

    @Test func transformedContentControlsHitTestingWithoutChangingTheLayerSize() {
        let kinds = ContentShapeKinds(rawValue: ContentShapeKinds.interaction.rawValue | ContentShapeKinds.accessibility.rawValue)
        let host = Hosted(Text("Panel").frame(width: 120, height: 60)
            .rotation3DEffect(.degrees(60), axis: (0, 1, 0))
            .contentShape(kinds, Rectangle()).allowsHitTesting(false).zIndex(7))
        let layers = host.all(_SwiftUIContainerView.self)
        #expect(layers.contains { $0.catchesTouches })
        #expect(layers.contains { !$0.isUserInteractionEnabled })
        #expect(layers.contains { $0.layer.zPosition == 7 })
        #expect(layers.contains { abs($0.transform.a - 0.5) < 0.001 && $0.bounds.width == 120 })
    }

    @Test func scrollEffectsTrackTheLeadingAndTrailingEdges() async throws {
        typealias Threshold = ScrollTransitionConfiguration.Threshold
        let center = Threshold.hidden.interpolated(towards: .visible, amount: 0.5).inset(by: 2)
        #expect(center.fraction == Threshold.centered.fraction)
        #expect(Threshold.visible(1.5).fraction == 1 && Threshold.hidden(1.5).fraction == 0)
        let entry = ScrollTransitionConfiguration.animated(.linear).threshold(center).animation(.default)
        let exit = ScrollTransitionConfiguration.identity
        let host = Hosted(ScrollView {
            VStack(spacing: 0) {
                Text("Top").frame(height: 100).visualEffect { effect, _ in
                    effect.scaleEffect(CGSize(width: 2, height: 1)).scaleEffect(0.5)
                        .scaleEffect(x: 1, y: 2).rotationEffect(.degrees(0))
                        .offset(CGSize(width: 8, height: 0))
                        .blur(radius: 2).brightness(0.1).saturation(0.8).contrast(1)
                        .grayscale(0.2).hueRotation(.degrees(30)).colorMultiply(.blue)
                }
                ForEach(0..<5, id: \.self) { index in
                    Text("Row \(index)").frame(height: 100)
                        .scrollTransition(topLeading: entry, bottomTrailing: exit, axis: .vertical) { effect, phase in
                            effect.offset(x: CGFloat(phase.value) * 12)
                        }
                }
            }
        }, size: CGSize(width: 250, height: 200))
        await host.settle()
        let scroll = try #require(host.all(UIScrollView.self).first)
        let wrappers = host.all(_SwiftUIContainerView.self)
        #expect(wrappers.contains { $0.transform.tx == 8 })
        #expect(wrappers.contains { $0.transform.tx == 12 })
        scroll.contentOffset = CGPoint(x: 0, y: 380)
        await host.settle()
        #expect(wrappers.contains { $0.transform.tx == -12 })
    }
}
}
