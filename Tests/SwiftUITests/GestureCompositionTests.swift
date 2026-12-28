import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private final class ModifiedTouchEvent: UIEvent {
    override var modifierFlags: UIKeyModifierFlags { [.control, .alternate, .alphaShift, .command, .shift] }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct GestureCompositionTests {
    @Test func simultaneousTransformsEndOnlyAfterBothRecognizersFinish() throws {
        typealias Pair = SimultaneousGesture<MagnifyGesture, RotateGesture>
        var changed: [Pair.Value] = []
        var ended: [Pair.Value] = []
        let gesture = Pair(MagnifyGesture(minimumScaleDelta: 0.05), RotateGesture(minimumAngleDelta: .degrees(5)))
            .onChanged { changed.append($0) }
            .onEnded { ended.append($0) }
        let host = Hosted(Text("Transform").frame(width: 180, height: 140).gesture(gesture))
        let inputs = host.all(UIView.self).flatMap { $0.gestureRecognizers ?? [] }
        let pinch = try #require(inputs.compactMap { $0 as? UIPinchGestureRecognizer }.first)
        let rotate = try #require(inputs.compactMap { $0 as? UIRotationGestureRecognizer }.first)
        pinch.state = .began
        rotate.state = .began
        #expect(changed.isEmpty)
        pinch.scale = 1.75
        pinch.state = .changed
        rotate.rotation = .pi / 2
        rotate.state = .changed
        #expect(changed.count == 2 && changed.first?.second == nil)
        #expect(changed.last?.first?.magnification == 1.75)
        pinch.state = .ended
        #expect(ended.isEmpty)
        rotate.state = .ended
        try #require(ended.count == 1)
        let final = try #require(ended.first?.second)
        #expect(abs(final.rotation.degrees - 90) < 0.001)
        var different = final
        #expect(different == final)
        different.startLocation.x += 10
        #expect(different != final)
        #expect(ended[0].first?.magnification == 1.75)
    }

    @Test func olderGestureValuesAndErasedGesturesReportTheSameTransform() throws {
        var sizes: [CGFloat] = []
        var angles: [Angle] = []
        let magnification: any Gesture = MagnificationGesture().onEnded { sizes.append($0) }
        let rotation: any Gesture = RotationGesture().onEnded { angles.append($0) }
        let pinch = try #require(_recognizers(forAny: magnification) { _, _ in }.first as? UIPinchGestureRecognizer)
        let rotate = try #require(_recognizers(forAny: rotation) { _, _ in }.first as? UIRotationGestureRecognizer)
        pinch.scale = 2.5
        pinch.state = .began
        pinch.state = .ended
        rotate.rotation = .pi
        rotate.state = .began
        rotate.state = .ended
        #expect(sizes == [2.5] && angles.count == 1)
        let angle = try #require(angles.first)
        #expect(abs(angle.degrees - 180) < 0.001)
        let tap = try #require(TapGesture(count: 2).makeRecognizer() as? UITapGestureRecognizer)
        tap.state = .ended
        #expect(tap.numberOfTapsRequired == 2 && tap.state == .ended)
    }

    @Test func pressThenDragRequiresTheFirstGestureToSucceed() throws {
        typealias Sequence = SequenceGesture<LongPressGesture, DragGesture>
        var completed: [Sequence.Value] = []
        let gesture = Sequence(LongPressGesture(), DragGesture(minimumDistance: 1))
            .onEnded { completed.append($0) }
        let recognizers = _recognizers(for: gesture) { _, _ in }
        let press = try #require(recognizers.first as? UILongPressGestureRecognizer)
        let drag = try #require(recognizers.last as? UIPanGestureRecognizer)
        drag.state = .began
        drag.state = .changed
        #expect(completed.isEmpty)
        press.state = .began
        drag.setTranslation(CGPoint(x: 15, y: 12), in: nil)
        drag.state = .changed
        drag.state = .ended
        try #require(completed.count == 1)
        guard case let .second(pressed, value?) = completed[0] else {
            Issue.record("The drag did not follow a successful long press")
            return
        }
        #expect(pressed && value.translation == CGSize(width: 15, height: 12))
        var moved = value
        #expect(moved == value)
        moved.predictedEndTranslation.width += 1
        #expect(moved != value)
    }

    @Test func exclusiveTapWaitsForFailureOfTheHigherPriorityGesture() throws {
        typealias Choice = ExclusiveGesture<TapGesture, TapGesture>
        var winners: [Int] = []
        let gesture = Choice(TapGesture(count: 2), TapGesture()).onEnded { value in
            switch value {
            case .first: winners.append(2)
            case .second: winners.append(1)
            }
        }
        let first = _recognizers(for: gesture) { _, _ in }
        try #require(first.count == 2)
        first[0].state = .ended
        #expect(winners == [2])
        let next = _recognizers(for: gesture) { _, _ in }
        try #require(next.count == 2)
        next[0].state = .failed
        next[1].state = .ended
        #expect(winners == [2, 1])
    }

    @Test func longPressVariantsRunTheirActionsOnlyOncePerPress() throws {
        var actions: [String] = []
        let hosted = Hosted(VStack {
            Text("Mark").onLongPressGesture(minimumDuration: 0.4, perform: { actions.append("mark") }, onPressingChanged: nil)
            Text("Pin").onLongPressGesture(minimumDuration: 0.8, inputKinds: .directTouch, perform: { actions.append("pin") })
        })
        let presses = hosted.all(UIView.self).flatMap { $0.gestureRecognizers ?? [] }
            .compactMap { $0 as? UILongPressGestureRecognizer }.sorted { $0.minimumPressDuration < $1.minimumPressDuration }
        try #require(presses.count == 2)
        for press in presses {
            press.state = .began
            press.state = .changed
            press.state = .ended
        }
        #expect(actions == ["mark", "pin"])
    }

    @Test func spatialTouchIdentitySurvivesMovementAndPartialCancellation() throws {
        var changes: [SpatialEventCollection] = []
        var completions: [SpatialEventCollection] = []
        let gesture = SpatialEventGesture(coordinateSpace: .global)
            .onChanged { changes.append($0) }
            .onEnded { completions.append($0) }
        let host = Hosted(Text("Canvas").gesture(gesture))
        let inputs = host.all(UIView.self).flatMap { $0.gestureRecognizers ?? [] }
        let recognizer = try #require(inputs.compactMap { $0 as? _SpatialEventRecognizer }.first)
        let stylus = UITouch()
        stylus.type = .pencil
        stylus._location = CGPoint(x: 30, y: 60)
        let pointer = UITouch()
        pointer.type = .indirectPointer
        let event = ModifiedTouchEvent()
        recognizer.touchesBegan([stylus], with: event)
        let initial = try #require(changes.first?.first)
        #expect(initial.kind == .pencil && initial.inputDevicePose != nil)
        #expect(initial.modifierKeys == [.control, .option, .capsLock, .command, .shift])
        recognizer.touchesBegan([pointer], with: event)
        stylus._location.x += 5
        recognizer.touchesMoved([stylus], with: event)
        let moved = try #require(changes.last)
        #expect(moved.count == 2 && moved[initial.id]?.location == CGPoint(x: 35, y: 60))
        recognizer.touchesCancelled([stylus], with: event)
        #expect(changes.last?[initial.id]?.phase == .cancelled && completions.isEmpty)
        recognizer.touchesEnded([pointer], with: event)
        let last = try #require(completions.first)
        #expect(last.count == 1 && last.first?.kind == .pointer && last.first?.phase == .ended)
        recognizer.reset()
        #expect(recognizer.cancelsTouchesInView == false)
    }

    @Test func keyMappingUsesUnmodifiedCharacterAndPreservesTheInputText() {
        let key = UIKey()
        let empty = KeyPress(key, phase: .up)
        #expect(empty.key.character == " " && empty.characters.isEmpty)
        key.characters = "A"
        key.charactersIgnoringModifiers = "a"
        key.modifierFlags = [.control, .shift, .command, .alternate, .alphaShift, .numericPad]
        let press = KeyPress(key, phase: .down)
        #expect(press.key.character == "a" && press.characters == "A")
        #expect(press.modifiers == [.control, .shift, .command, .option, .capsLock, .numericPad])
    }
}
}
