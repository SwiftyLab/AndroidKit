import Foundation
import Testing
@testable import QuartzCore
@testable import SwiftUI
@testable import UIKit

/// A bar that grows when its button is tapped, with or without an animation.
private struct GrowingBar: View {
    enum Style { case none, explicit, implicit }
    let style: Style
    @State private var wide = false
    @State private var badge = false

    var body: some View {
        VStack {
            Button("Grow") {
                switch style {
                case .explicit: withAnimation(.linear(duration: 1)) { wide = true; badge = true }
                case .none, .implicit: wide = true; badge = true
                }
            }
            Color.red.frame(width: wide ? 300 : 100, height: 40)
                .animation(style == .implicit ? .easeInOut(duration: 1) : nil, value: wide)
            if badge { Text("New") }
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ImplicitAnimationJourneyTests {
    private func bar(_ hosted: Hosted<GrowingBar>) throws -> UIView {
        try #require(hosted.all(_ShapeHostView.self).first { $0.bounds.height == 40 })
    }

    /// The animation taking the bar's width from where it was to its new size: how far it starts from the new
    /// width, how long it runs and its curve.
    private func widthAnimation(_ view: UIView) -> (from: CGFloat, duration: CFTimeInterval, curve: CAMediaTimingFunction?)? {
        for key in view.layer.animationKeys() ?? [] where key.hasPrefix("bounds") {
            guard let anim = view.layer.animation(forKey: key) as? CABasicAnimation, anim.isAdditive,
                  let from = anim.fromValue as? CGRect else { continue }
            return (from.size.width, anim.duration, anim.timingFunction)
        }
        return nil
    }

    /// Whether `curve` has the control points of the named curve.
    private func isCurve(_ curve: CAMediaTimingFunction?, _ name: CAMediaTimingFunctionName) -> Bool {
        guard let curve else { return false }
        func points(_ f: CAMediaTimingFunction) -> [Float] {
            (0..<4).flatMap { i -> [Float] in var v: [Float] = [0, 0]; f.getControlPoint(at: i, values: &v); return v }
        }
        return points(curve) == points(CAMediaTimingFunction(name: name))
    }

    @Test func withAnimationMovesViewsAlongTheCurveAndFadesNewOnesIn() async throws {
        let hosted = Hosted(GrowingBar(style: .explicit))
        await hosted.settle()
        let view = try bar(hosted)
        await hosted.tap(text: "Grow")
        await hosted.settle()
        // The final size at once, reached on screen over the animation, from the old width.
        #expect(view.bounds.width == 300)
        let width = try #require(widthAnimation(view))
        #expect(width.from == -200 && width.duration == 1)
        #expect(isCurve(width.curve, .linear))
        let badge = try #require(hosted.label("New"))
        let faded = sequence(first: badge as UIView, next: \.superview).contains { view in
            view.layer.animationKeys()?.contains { (view.layer.animation(forKey: $0) as? CABasicAnimation)?.keyPath == "opacity" } ?? false
        }
        #expect(faded)
        await hosted.finishTransitions(1.5)
        #expect(view.layer.animationKeys() == nil && view.bounds.width == 300)
    }

    @Test func animationForAValueAnimatesOnlyWhenTheValueChanges() async throws {
        let hosted = Hosted(GrowingBar(style: .implicit))
        await hosted.settle()
        let view = try bar(hosted)
        #expect(view.layer.animationKeys() == nil)
        await hosted.tap(text: "Grow")
        await hosted.settle()
        #expect(view.bounds.width == 300)
        let width = try #require(widthAnimation(view))
        #expect(width.from == -200 && width.duration == 1)
        #expect(isCurve(width.curve, .easeInEaseOut))
        await hosted.finishTransitions(1.5)
        #expect(view.layer.animationKeys() == nil)
    }

    @Test func changesWithoutAnAnimationApplyAtOnce() async throws {
        let hosted = Hosted(GrowingBar(style: .none))
        await hosted.settle()
        let view = try bar(hosted)
        await hosted.tap(text: "Grow")
        await hosted.settle()
        #expect(view.layer.animationKeys() == nil)
        #expect(view.bounds.width == 300)
    }
}
}
