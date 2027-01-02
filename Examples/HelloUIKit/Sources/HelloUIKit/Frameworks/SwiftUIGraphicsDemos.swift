import SwiftUI
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var swiftUIGraphics: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Canvas", subtitle: "Gradients, clips, filters, layers and text in a GraphicsContext") {
                UIHostingController(rootView: SwiftUIGraphicsCanvasDemo())
            },
            FrameworkDemo(title: "Filters", subtitle: "Blur, brightness, contrast, saturation, hue and the other color filters") {
                UIHostingController(rootView: SwiftUIGraphicsFiltersDemo())
            },
            FrameworkDemo(title: "Shapes", subtitle: "Offset, rotated and scaled shapes, trims and gradient strokes") {
                UIHostingController(rootView: SwiftUIGraphicsShapesDemo())
            },
            FrameworkDemo(title: "Keyframes and phases", subtitle: "KeyframeAnimator, PhaseAnimator and a spring plot") {
                UIHostingController(rootView: SwiftUIGraphicsAnimationDemo())
            },
            FrameworkDemo(title: "Gestures", subtitle: "Drag with gesture state, pinch and rotate together, double tap") {
                UIHostingController(rootView: SwiftUIGraphicsGesturesDemo())
            },
            FrameworkDemo(title: "Scroll targets", subtitle: "Paging and view-aligned scrolling, transition phases") {
                UIHostingController(rootView: SwiftUIGraphicsScrollingDemo())
            },
        ]
    }
}

// MARK: - Canvas

struct SwiftUIGraphicsCanvasDemo: View {
    @State private var inverted = false

    var body: some View {
        VStack(spacing: 16) {
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size)
                let gradient = Gradient(colors: [.blue, .purple, .pink, .orange, .blue])
                context.fill(Path(roundedRect: rect, cornerRadius: 16),
                             with: .conicGradient(gradient, center: CGPoint(x: rect.midX, y: rect.midY)))

                var shadowed = context
                shadowed.addFilter(.shadow(color: .black.opacity(0.5), radius: 6, x: 0, y: 4))
                shadowed.fill(Path(ellipseIn: CGRect(x: 24, y: 24, width: 90, height: 90)), with: .color(.white))

                var clipped = context
                clipped.clip(to: Path(ellipseIn: CGRect(x: size.width - 130, y: 20, width: 110, height: 110)))
                for i in 0..<8 {
                    let x = size.width - 130 + CGFloat(i) * 14
                    clipped.fill(Path(CGRect(x: x, y: 20, width: 7, height: 110)), with: .color(.yellow))
                }

                var text = context
                if inverted { text.addFilter(.colorInvert()) }
                text.drawLayer { layer in
                    layer.draw(Text("GraphicsContext").font(.title2).bold().foregroundColor(.white),
                               at: CGPoint(x: rect.midX, y: rect.maxY - 40))
                }
                context.stroke(Path { path in
                    path.move(to: CGPoint(x: 20, y: rect.maxY - 80))
                    path.addCurve(to: CGPoint(x: rect.maxX - 20, y: rect.maxY - 80),
                                  control1: CGPoint(x: rect.midX - 40, y: rect.maxY - 140),
                                  control2: CGPoint(x: rect.midX + 40, y: rect.maxY - 20))
                }, with: .linearGradient(Gradient(colors: [.green, .mint]), startPoint: .zero,
                                         endPoint: CGPoint(x: rect.maxX, y: 0)),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
            .frame(height: 300)
            Toggle("Invert the text layer", isOn: $inverted)
        }
        .padding()
    }
}

// MARK: - Shapes

struct SwiftUIGraphicsShapesDemo: View {
    @State private var trim = 0.7

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ZStack {
                    Rectangle().fill(Color.blue.opacity(0.3)).frame(width: 120, height: 80)
                    Rectangle().rotation(.degrees(20)).fill(Color.blue.opacity(0.5)).frame(width: 120, height: 80)
                    Rectangle().scale(0.6).fill(Color.blue).frame(width: 120, height: 80)
                    Circle().offset(x: 50, y: -30).fill(Color.orange).frame(width: 30, height: 30)
                }
                .frame(height: 140)

                HStack(spacing: 20) {
                    Circle()
                        .trim(from: 0, to: trim)
                        .stroke(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .frame(width: 90, height: 90)
                    UnevenRoundedRectangle(topLeadingRadius: 30, bottomTrailingRadius: 30)
                        .strokeBorder(Color.green, lineWidth: 6)
                        .frame(width: 90, height: 90)
                    Capsule().stroke(style: StrokeStyle(lineWidth: 3, dash: [8, 4])).frame(width: 60, height: 90)
                }
                Slider(value: $trim, in: 0...1)
                Text("Trim: \(Int(trim * 100))%").font(.caption)
            }
            .padding()
        }
    }
}

// MARK: - Keyframes and phases

private struct BallValues {
    var height: Double = 0
    var squash: Double = 1
}

struct SwiftUIGraphicsAnimationDemo: View {
    var body: some View {
        VStack(spacing: 28) {
            KeyframeAnimator(initialValue: BallValues()) { value in
                Circle()
                    .fill(Color.orange)
                    .frame(width: 50, height: 50)
                    .scaleEffect(x: 2 - value.squash, y: value.squash, anchor: .bottom)
                    .offset(y: -value.height)
                    .frame(height: 170, alignment: .bottom)
            } keyframes: { _ in
                KeyframeTrack(\.height) {
                    CubicKeyframe(120, duration: 0.5)
                    CubicKeyframe(0, duration: 0.5)
                    LinearKeyframe(0, duration: 0.2)
                }
                KeyframeTrack(\.squash) {
                    LinearKeyframe(1, duration: 0.95)
                    SpringKeyframe(0.7, duration: 0.1)
                    SpringKeyframe(1, duration: 0.15)
                }
            }

            PhaseAnimator([Color.red, .yellow, .green, .blue]) { color in
                RoundedRectangle(cornerRadius: 12)
                    .fill(color)
                    .frame(width: 160, height: 44)
                    .overlay(Text("PhaseAnimator").foregroundColor(.white).bold())
            } animation: { _ in .easeInOut(duration: 0.8) }

            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2)
                Canvas { graphics, size in
                    var curve = Path()
                    for step in 0...100 {
                        let time = Double(step) / 100 * 2
                        let y = Spring.bouncy.value(target: 1.0, time: time)
                        let point = CGPoint(x: CGFloat(time / 2) * size.width, y: size.height * (1 - CGFloat(y) * 0.8))
                        if step == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
                    }
                    graphics.stroke(curve, with: .color(.purple), lineWidth: 2)
                    let y = Spring.bouncy.value(target: 1.0, time: t)
                    let dot = CGPoint(x: CGFloat(t / 2) * size.width, y: size.height * (1 - CGFloat(y) * 0.8))
                    graphics.fill(Path(ellipseIn: CGRect(x: dot.x - 6, y: dot.y - 6, width: 12, height: 12)),
                                  with: .color(.pink))
                }
            }
            .frame(height: 120)
            Text("Spring.bouncy over two seconds").font(.caption)
        }
        .padding()
    }
}

// MARK: - Gestures

struct SwiftUIGraphicsGesturesDemo: View {
    @GestureState private var dragOffset: CGSize = .zero
    @State private var position: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var angle: Angle = .zero
    @State private var taps = "Tap or double-tap the square"

    var body: some View {
        VStack(spacing: 30) {
            Circle()
                .fill(Color.blue)
                .frame(width: 70, height: 70)
                .offset(x: position.width + dragOffset.width, y: position.height + dragOffset.height)
                .gesture(
                    DragGesture()
                        .updating($dragOffset) { value, state, _ in state = value.translation }
                        .onEnded { value in
                            position.width += value.translation.width
                            position.height += value.translation.height
                        }
                )
            Text("Drag the circle").font(.caption)

            RoundedRectangle(cornerRadius: 16)
                .fill(Color.green)
                .frame(width: 140, height: 140)
                .scaleEffect(scale)
                .rotationEffect(angle)
                .gesture(
                    MagnifyGesture()
                        .onChanged { scale = $0.magnification }
                        .simultaneously(with: RotateGesture().onChanged { angle = $0.rotation })
                )
                .gesture(
                    TapGesture(count: 2).onEnded { taps = "Double tap" }
                        .exclusively(before: TapGesture().onEnded { taps = "Single tap" })
                )
            Text(taps)
            Button("Reset") {
                scale = 1
                angle = .zero
                position = .zero
            }
        }
        .padding()
    }
}

// MARK: - Scroll targets

struct SwiftUIGraphicsScrollingDemo: View {
    private let colors: [Color] = [.red, .orange, .yellow, .green, .mint, .teal, .blue, .indigo, .purple]
    private let phases: [TransitionPhase] = [.willAppear, .identity, .didDisappear]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Paging").font(.headline)
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(0..<colors.count, id: \.self) { index in
                            colors[index]
                                .overlay(Text("Page \(index + 1)").font(.title).foregroundColor(.white))
                                .frame(width: 320, height: 140)
                        }
                    }
                }
                .scrollTargetBehavior(.paging)
                .frame(width: 320)

                Text("View aligned").font(.headline)
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(0..<colors.count, id: \.self) { index in
                            RoundedRectangle(cornerRadius: 12)
                                .fill(colors[index])
                                .frame(width: 110, height: 90)
                                .overlay(Text("\(index + 1)").foregroundColor(.white).bold())
                        }
                    }
                    .padding(.horizontal)
                }
                .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))

                Text("A scale-and-fade transition at each phase").font(.headline)
                HStack(spacing: 16) {
                    ForEach(0..<phases.count, id: \.self) { index in
                        VStack {
                            ScaleTransition(0.4).combined(with: OpacityTransition())
                                .apply(content: Circle().fill(Color.purple).frame(width: 50, height: 50), phase: phases[index])
                                .frame(width: 60, height: 60)
                            Text(["will appear", "identity", "did disappear"][index]).font(.caption)
                        }
                    }
                }
            }
            .padding()
        }
    }
}
