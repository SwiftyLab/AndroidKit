import Foundation
import Testing
import UIKitPlatform
@testable import CoreGraphics
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
    @MainActor @Suite struct PhaseAnimatorAndScrollTransitionTests {
        @Test func triggeredPhaseAnimatorVisitsEachPhaseAndReturnsToItsStartingPoint() async {
            var requested: [String] = []
            func status(_ trigger: Int) -> some View {
                PhaseAnimator(["Ready", "Loading", "Saved"], trigger: trigger) { phase in
                    Text(phase)
                } animation: { phase in
                    requested.append(phase)
                    return nil
                }
            }
            let host = Hosted(status(0))
            await host.settle()
            #expect(host.texts == ["Ready"] && requested.isEmpty)
            host.controller.rootView = status(1)
            await host.settle(until: { requested.count >= 3 && host.texts == ["Ready"] })
            #expect(requested == ["Loading", "Saved", "Ready"])
            #expect(host.texts == ["Ready"])
        }

        @Test func repeatedAnimationAndScrollTransitionInterpolateOnACommonScale() throws {
            let animation = Animation.linear(duration: 2)
            let repeated = animation.repeatForever(autoreverses: true)
            #expect(repeated.duration == 2)
            var context = AnimationContext<Double>()
            let velocity = try #require(_AnimationBox(animation).velocity(value: 40, time: 1, context: context))
            #expect(abs(velocity - 20) < 0.01)
            let first = repeated.animate(value: 1.0, time: 0.5, context: &context)
            let reverse = repeated.animate(value: 1.0, time: 3.5, context: &context)
            let progress = try #require(first)
            #expect(abs(progress - 0.25) < 0.001)
            #expect(abs((reverse ?? 0) - progress) < 0.001)
            let steps = ScrollTransitionNode.interpolate(
                [.offset(.zero), .opacity(1)],
                [.offset(CGSize(width: 120, height: -80)), .opacity(0)], progress)
            try #require(steps.count == 2)
            guard case .offset(let movement) = steps[0], case .opacity(let amount) = steps[1] else {
                Issue.record("Expected the translation and opacity to be preserved")
                return
            }
            #expect(abs(movement.width - 30) < 0.1 && abs(movement.height + 20) < 0.1)
            #expect(abs(amount - 0.75) < 0.01)
        }

        @Test func canvasUsesEvenGradientStopsAndSystemFontMetricsForUnstyledText() throws {
            Platforms.current = HeadlessPlatform()
            let transparent = GraphicsContext.color(at: 0.4, colors: [], locations: [])
            #expect(transparent.cgColor.alpha == 0)
            let halfway = GraphicsContext.color(at: 0.5, colors: [.black, .white], locations: [])
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            halfway.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            #expect(red == 0.5 && green == red && blue == red && alpha == 1)
            let shading = GraphicsContext.Shading.palette([])
            guard case .color(let fallback) = shading.kind else {
                Issue.record("Expected a foreground color")
                return
            }
            #expect(fallback.alpha == UIColor.label.cgColor.alpha)
            #expect(GraphicsContext.BlendMode(rawValue: -1).cgBlendMode == .normal)
            let text = GraphicsContext.ResolvedText(attributed: NSAttributedString(string: "Menu"), shading: shading)
            let frame = CGSize(width: 180, height: 100)
            let font = UIFont.preferredFont(forTextStyle: .body)
            #expect(text.firstBaseline(in: frame) == font.ascender)
            #expect(text.lastBaseline(in: frame) == text.measure(in: frame).height + font.descender)
            let path = Rectangle().stroke(Color.blue, style: StrokeStyle(lineWidth: 3, dash: [4, 7]))
            let host = Hosted(path.frame(width: 96, height: 32))
            let shape = try #require(host.all(_ShapeHostView.self).first)
            #expect(shape.bounds.size == CGSize(width: 96, height: 32))
        }

        @Test func defaultInsetsOverrideOnlyExplicitlyResetEdges() throws {
            let view = Text("Address")
                .listRowInsets(.all, 1)
                .listRowInsets([.top, .bottom, .trailing], nil)
            let host = Hosted(AnyView(view))
            let graph = try #require((host.view as? _UIHostingView<AnyView>)?.host)
            let key = ObjectIdentifier(_ListRowEdgeInsets.self)
            let changes = try #require(graph.root?.layoutValue(key) as? _ListRowEdgeInsets)
            let defaults = EdgeInsets(top: 8, leading: 16, bottom: 6, trailing: 14)
            let result = changes.applied(to: EdgeInsets(), defaults: defaults)
            #expect(result == EdgeInsets(top: 8, leading: 1, bottom: 6, trailing: 14))
            let form = Hosted(Form {
                Section { view } header: { Text("Delivery") } footer: { Text("Required") }
            })
            #expect(form.texts.contains("Address"))
        }
    }
}
