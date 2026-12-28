import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct PhaseShift: ViewModifier {
    let x: CGFloat
    func body(content: Content) -> some View { content.offset(x: x) }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct TransitionPhaseJourneyTests {
    private let size = CGSize(width: 80, height: 40)

    private func verify(_ transition: AnyTransition, phase: TransitionPhase, x: CGFloat = 0, y: CGFloat = 0,
                        hidden: Bool = false) throws {
        let hosted = Hosted(transition._apply(to: Color.red, phase: phase), size: size)
        let frame = try #require(hosted.shapeFrames().first)
        #expect(frame == CGRect(origin: CGPoint(x: x, y: y), size: size))
        let view = try #require(hosted.all(_ShapeHostView.self).first)
        var opacity: CGFloat = 1
        var ancestor: UIView? = view
        while let next = ancestor {
            opacity *= next.alpha
            ancestor = next.superview
        }
        #expect(opacity == (hidden ? 0 : 1))
    }

    @Test func moveAndPushShiftByOneWholeViewOnEveryEdge() throws {
        let cases: [(Edge, CGFloat, CGFloat)] = [
            (.leading, -80, 0), (.trailing, 80, 0), (.top, 0, -40), (.bottom, 0, 40)
        ]
        for (edge, dx, dy) in cases {
            let push = AnyTransition(PushTransition.push(from: edge))
            let move = AnyTransition(MoveTransition.move(edge: edge))
            try verify(push, phase: .willAppear, x: dx, y: dy, hidden: true)
            try verify(push, phase: .identity)
            try verify(push, phase: .didDisappear, x: -dx, y: -dy, hidden: true)
            try verify(move, phase: .didDisappear, x: dx, y: dy, hidden: true)
            try verify(move, phase: .identity)
            try verify(.move(edge: edge), phase: .willAppear, x: dx, y: dy, hidden: true)
            try verify(.push(from: edge), phase: .didDisappear, x: -dx, y: -dy, hidden: true)
        }
        for slide in [AnyTransition(SlideTransition.slide), .slide] {
            try verify(slide, phase: .willAppear, x: -80, hidden: true)
            try verify(slide, phase: .identity)
            try verify(slide, phase: .didDisappear, x: 80, hidden: true)
        }
    }

    @Test func asymmetricTransitionsApplyOnlyTheSelectedBranch() throws {
        let entrance = OffsetTransition.offset(x: -15, y: 5)
        let exit = OffsetTransition.offset(CGSize(width: 10, height: -8))
        let asymmetric = AsymmetricTransition(insertion: entrance, removal: exit)
        #expect(type(of: asymmetric).properties.hasMotion)
        let erased = AnyTransition.asymmetric(insertion: .offset(x: -15, y: 5),
                                              removal: .offset(CGSize(width: 10, height: -8)))
        for transition in [erased, AnyTransition(asymmetric)] {
            try verify(transition, phase: .willAppear, x: -15, y: 5)
            try verify(transition, phase: .identity)
            try verify(transition, phase: .didDisappear, x: 10, y: -8)
        }
        let custom = AnyTransition.modifier(active: PhaseShift(x: 8), identity: PhaseShift(x: 0))
        try verify(custom, phase: .identity)
        try verify(custom, phase: .didDisappear, x: 8)
    }

    @Test func combiningFadeAndDisplacementKeepsBothEffects() throws {
        let combined = IdentityTransition.identity.combined(with: OpacityTransition.opacity)
        #expect(!type(of: combined).properties.hasMotion)
        let animated = combined.combined(with: OffsetTransition.offset(x: 9)).animation(.linear)
        #expect(type(of: animated).properties.hasMotion)
        let erased = AnyTransition.opacity.combined(with: .offset(x: 9)).animation(.linear)
        for transition in [erased, AnyTransition(animated)] {
            try verify(transition, phase: .identity)
            try verify(transition, phase: .willAppear, x: 9, hidden: true)
            try verify(transition, phase: .didDisappear, x: 9, hidden: true)
        }
        try verify(.identity, phase: .willAppear)
    }

    @Test func blurAndScaleTransitionsRestoreTheUnmodifiedIdentityView() throws {
        let transitions: [AnyTransition] = [
            AnyTransition(BlurReplaceTransition.blurReplace),
            AnyTransition(BlurReplaceTransition.blurReplace(.upUp)),
            AnyTransition(ScaleTransition.scale),
            AnyTransition(ScaleTransition.scale(0.6, anchor: .topLeading)),
            .scale, .scale(scale: 0.7, anchor: .trailing)
        ]
        for transition in transitions {
            try verify(transition, phase: .identity)
        }
        for transition in transitions.prefix(2) {
            for phase in [TransitionPhase.willAppear, .didDisappear] {
                let hosted = Hosted(transition._apply(to: Color.green, phase: phase), size: size)
                #expect(hosted.all(UIView.self).contains { $0.alpha == 0 })
                #expect(hosted.all(_ShapeHostView.self).count == 1)
            }
        }
    }
}
}
