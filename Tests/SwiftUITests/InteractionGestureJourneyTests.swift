import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct InteractionGestureJourneyTests {
    @Test func canvasDispatchesOnlyAcceptedInputs() async {
        var events: [String] = []
        var taps: [CGPoint] = []
        let select = TapGesture(count: 1, inputKinds: .directTouch).map { _ in "selected" }
        let host = Hosted(VStack {
            Text("Select").padding().highPriorityGesture(select.onEnded { events.append($0) }, including: .all)
            Text("Anchor").padding().onTapGesture(coordinateSpace: CoordinateSpace.local) { taps.append($0) }
            Text("Move").padding().onTapGesture(coordinateSpace: LocalCoordinateSpace.local,
                                                inputKinds: .directTouch) { taps.append($0) }
            Text("Unavailable").padding().onTapGesture(inputKinds: []) { _ in events.append("unexpected") }
        })
        for name in ["Select", "Anchor", "Move", "Unavailable"] {
            await host.tap(text: name)
        }
        #expect(events == ["selected"])
        #expect(taps.count == 2)
        #expect(taps.allSatisfy { $0.x > 0 && $0.y > 0 })
    }

    @Test func hoveringAndHoldingInstallSeparateRecognizers() {
        let host = Hosted(VStack {
            Text("Preview")
                .onLongPressGesture(minimumDuration: 0.4, maximumDistance: 12, pressing: { _ in }, perform: {})
                .onHover { _ in }
            Text("Details")
                .onLongPressGesture(minimumDuration: 0.2, maximumDistance: 6, inputKinds: .directTouch, perform: {})
                .onContinuousHover(coordinateSpace: CoordinateSpace.local) { _ in }
        })
        let inputs = host.all(UIView.self).flatMap { $0.gestureRecognizers ?? [] }
        #expect(inputs.filter { $0 is UIHoverGestureRecognizer }.count == 2)
        let presses = inputs.compactMap { $0 as? UILongPressGestureRecognizer }
        #expect(presses.map(\.minimumPressDuration).sorted() == [0.2, 0.4])
        #expect(presses.map(\.allowableMovement).sorted() == [6, 12])
    }

    @Test func pressingBeforeTransformRetainsGestureThresholds() {
        let press = LongPressGesture(minimumDuration: 0.3, maximumDistance: 7, inputKinds: .directTouch)
        let zoom = MagnifyGesture(minimumScaleDelta: 0.1, inputKinds: .all)
        let spin = RotateGesture(minimumAngleDelta: .degrees(8), inputKinds: .all)
        let transform = press.sequenced(before: zoom.simultaneously(with: spin))
        let host = Hosted(Text("Transform").gesture(transform))
        let inputs = host.all(UIView.self).flatMap { $0.gestureRecognizers ?? [] }
        #expect(inputs.contains { $0 is UIPinchGestureRecognizer })
        #expect(inputs.contains { $0 is UIRotationGestureRecognizer })
        #expect(inputs.contains { $0 is UILongPressGestureRecognizer })
        #expect(transform.first.maximumDistance == 7)
        #expect(transform.second.first.minimumScaleDelta == 0.1)
        #expect(transform.second.second.minimumAngleDelta == .degrees(8))
        var magnify = MagnificationGesture()
        magnify.minimumScaleDelta = zoom.minimumScaleDelta
        let rotate = RotationGesture(minimumAngleDelta: spin.minimumAngleDelta)
        #expect(magnify.minimumScaleDelta == 0.1 && rotate.minimumAngleDelta == .degrees(8))
    }

    @Test func gesturePhasesRetainBothComponentsAndResetOnCompletion() {
        typealias Pair = SimultaneousGesture<LongPressGesture, LongPressGesture>.Value
        let left = Pair(first: true, second: false)
        let right = Pair(first: false, second: true)
        #expect(Set([left, left, right]).count == 2)
        typealias Step = SequenceGesture<LongPressGesture, LongPressGesture>.Value
        #expect(Step.first(true) == .first(true))
        #expect(Step.second(true, false) != .second(true, nil))
        #expect(Step.first(true) != .second(true, nil))
        typealias Choice = ExclusiveGesture<LongPressGesture, LongPressGesture>.Value
        #expect(Choice.first(true) == .first(true))
        #expect(Choice.second(false) != .second(true))
        #expect(Choice.first(true) != .second(true))
        var ended: [Int] = []
        let states = [
            GestureState(initialValue: 0),
            GestureState(wrappedValue: 0, resetTransaction: Transaction()),
            GestureState(initialValue: 0, resetTransaction: Transaction()),
            GestureState(wrappedValue: 0, reset: { value, _ in ended.append(value) }),
            GestureState(initialValue: 0, reset: { value, _ in ended.append(value) })
        ]
        for (index, state) in states.enumerated() {
            state.projectedValue.set(index + 1)
            #expect(state.wrappedValue == index + 1)
            state.reset()
            #expect(state.wrappedValue == 0)
        }
        let active = GestureState<Int?>(reset: { value, _ in ended.append(value ?? -1) })
        let pending = GestureState<Int?>(resetTransaction: Transaction())
        for state in [active, pending] {
            state.set(6)
            state.reset()
            #expect(state.wrappedValue == nil)
        }
        #expect(ended == [4, 5, 6])
    }
}
}
