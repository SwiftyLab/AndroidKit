import Foundation
import QuartzCore
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct TintedContent: View {
    var body: some View {
        VStack {
            Button("Plain button") {}
            Text("Accent text").foregroundStyle(Color.accentColor)
            Text("Tint text").foregroundStyle(.tint)
            Text("Primary text")
            Button("Green button") {}.tint(.green)
        }
    }
}

/// Buttons under a foreground style set around them, which colors their labels on iOS whatever their tint.
private struct ForegroundStyledButtons: View {
    var body: some View {
        VStack {
            Button("Automatic") {}
            Button("Tinted") {}.tint(.red)
            Button("Destructive", role: .destructive) {}
            Button("Disabled") {}.disabled(true)
            Button("Bordered") {}.buttonStyle(.bordered)
        }
        .foregroundStyle(.green)
    }
}

/// A drag that updates state on every move (so its view is rendered again during the drag), as a draggable
/// floating button does.
private struct DragHost: View {
    final class Log {
        var changes = 0
        var ends: [CGSize] = []
        var draggingChanges: [Bool] = []
    }
    let log: Log
    @GestureState private var isDragging = false
    @State private var offset = CGSize.zero

    var body: some View {
        Color.gray
            .frame(width: 120, height: 120)
            .offset(offset)
            .gesture(
                DragGesture(minimumDistance: 4)
                    .updating($isDragging) { _, dragging, _ in dragging = true }
                    .onChanged { value in
                        log.changes += 1
                        offset = value.translation
                    }
                    .onEnded { value in log.ends.append(value.translation) }
            )
            .onChange(of: isDragging) { _, value in log.draggingChanges.append(value) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct HostTintAndDragTests {
    private func color(of text: String, in hosted: Hosted<some View>) -> UIColor? {
        guard let label = hosted.label(text) else { return nil }
        let attributed = label.attributedText.flatMap { $0.length > 0 ? $0.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor : nil }
        return (attributed ?? label.textColor)?.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
    }

    private func same(_ a: UIColor?, _ b: UIColor) -> Bool {
        guard let a else { return false }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        _ = a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        _ = b.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return abs(r1 - r2) < 0.01 && abs(g1 - g2) < 0.01 && abs(b1 - b2) < 0.01 && abs(a1 - a2) < 0.01
    }

    // Measured in the iOS simulator: a foreground style set on a container colors the labels of the buttons in it, over
    // a tint set on the button itself, its destructive role, its disabled look and a bordered style's tint.
    @Test func aForegroundStyleAroundAButtonWinsOverItsTint() async {
        let hosted = Hosted(ForegroundStyledButtons())
        for text in ["Automatic", "Tinted", "Destructive", "Disabled", "Bordered"] {
            #expect(same(color(of: text, in: hosted), .systemGreen), "\(text): \(String(describing: color(of: text, in: hosted)))")
        }
    }

    // Measured in the iOS simulator: under a view whose tintColor is systemRed (then label), a hosting controller's
    // plain Button, Color.accentColor and the .tint style all draw in that color, and follow it when it changes.
    @Test func hostedContentTakesTheTintItsHostingViewInherits() async {
        let hosted = Hosted(TintedContent())
        await hosted.settle()
        #expect(same(color(of: "Plain button", in: hosted), .tintColor))
        hosted.window.tintColor = .systemRed
        await hosted.settle()
        #expect(same(color(of: "Plain button", in: hosted), .systemRed))
        #expect(same(color(of: "Accent text", in: hosted), .systemRed))
        #expect(same(color(of: "Tint text", in: hosted), .systemRed))
        #expect(same(color(of: "Primary text", in: hosted), .label))
        #expect(same(color(of: "Green button", in: hosted), .systemGreen))
        hosted.window.tintColor = .label
        await hosted.settle()
        #expect(same(color(of: "Plain button", in: hosted), .label))
        #expect(same(color(of: "Accent text", in: hosted), .label))
    }

    /// Drags from `from` to `to` in ten moves, rendering after each as the screen does every frame.
    private func drag(_ hosted: Hosted<some View>, from: CGPoint, to: CGPoint) async {
        TouchIDs.next += 1
        let id = TouchIDs.next
        var time = CACurrentMediaTime() + 1000
        func send(_ phase: TouchPhase, _ point: CGPoint) {
            let touch = PlatformTouch(id: id, phase: phase, x: Float(point.x), y: Float(point.y), timestamp: time)
            _TouchRouter.shared.handle([touch], windows: [hosted.window], scale: 1) { hosted.window.sendEvent($0) }
        }
        send(.began, from)
        await hosted.settle()
        for step in 1...10 {
            time += 0.016
            let f = CGFloat(step) / 10
            send(.moved, CGPoint(x: from.x + (to.x - from.x) * f, y: from.y + (to.y - from.y) * f))
            await hosted.settle()
        }
        time += 0.016
        send(.ended, to)
        await hosted.settle()
        await hosted.settle()
    }

    // A dragged view that follows the finger (by an offset) is dragged again from where it's drawn, as on iOS.
    @Test func aDragThatRendersItsViewAgainKeepsGoingAndEnds() async throws {
        let log = DragHost.Log()
        let hosted = Hosted(DragHost(log: log))
        await hosted.settle()
        let center = CGPoint(x: 200, y: 400)
        await drag(hosted, from: center, to: CGPoint(x: center.x + 60, y: center.y + 30))
        #expect(log.changes >= 8)
        #expect(log.ends.count == 1)
        if let end = log.ends.first { #expect(abs(end.width - 60) < 0.5 && abs(end.height - 30) < 0.5) }
        #expect(log.draggingChanges == [true, false])
        // A second drag, from a point only the moved view covers, works the same.
        await drag(hosted, from: CGPoint(x: center.x + 100, y: center.y + 80), to: CGPoint(x: center.x + 40, y: center.y + 50))
        #expect(log.ends.count == 2)
        if log.ends.count == 2 { #expect(abs(log.ends[1].width + 60) < 0.5 && abs(log.ends[1].height + 30) < 0.5) }
        #expect(log.draggingChanges == [true, false, true, false])
    }
}
}
