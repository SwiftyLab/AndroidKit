// lint-allow: description: KeyPress.Phases' debugDescription is the form iOS prints.
// Graphics, animation, transition, gesture, event and scrolling values.
import Compositor
@testable import CoreGraphics
import Foundation
@testable import QuartzCore
import Testing
@testable import SwiftUI
@testable import UIKit

private func close(_ a: Double, _ b: Double, _ tolerance: Double = 0.01) -> Bool { abs(a - b) <= tolerance }
private func close(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.01) -> Bool { abs(a - b) <= tolerance }

private struct Squares {
    var size: Double = 0
    var angle: Double = 0
}

private struct RedStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { .red }
}

/// A bitmap context whose user space is y-down from the top-left, as a view's drawing context is.
private func canvasContext(width: Int = 10, height: Int = 10) -> CGContext {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0)!
    context.concatenate(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: CGFloat(height)))
    return context
}

private func pixel(_ context: CGContext, _ x: Int, _ y: Int) -> [UInt8] {
    let i = (y * context.width + x) * 4
    return Array(context.bitmap.pixels[i..<i + 4])
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct GraphicsTests {
    // MARK: Curves, springs and animations

    @Test func unitCurvesMapProgress() {
        #expect(close(UnitCurve.linear.value(at: 0.5), 0.5))
        #expect(UnitCurve.easeIn.value(at: 0.5) < 0.5)
        #expect(UnitCurve.easeOut.value(at: 0.5) > 0.5)
        #expect(close(UnitCurve.easeInOut.value(at: 0.5), 0.5))
        let x = UnitCurve.easeIn.value(at: 0.3)
        #expect(close(UnitCurve.easeIn.inverse.value(at: x), 0.3))
        #expect(close(UnitCurve.circularEaseIn.value(at: 1), 1))
    }

    @Test func springsSettleOnTheirTarget() {
        #expect(Spring.snappy.bounce > Spring.smooth.bounce)
        var value = 0.0, velocity = 0.0
        for _ in 0..<600 { Spring.smooth.update(value: &value, velocity: &velocity, target: 10, deltaTime: 1.0 / 60) }
        #expect(close(value, 10, 0.05))
    }

    @Test func animationsInterpolateOverTheirDuration() {
        var context = AnimationContext<Double>()
        let half = Animation.linear(duration: 2).animate(value: 10.0, time: 1, context: &context)
        #expect(half.map { close($0, 5) } == true)
        let done = Animation.linear(duration: 2).animate(value: 10.0, time: 3, context: &context)
        #expect(done == nil)
        #expect(close(Animation.linear(duration: 1).delay(0.5).duration, 1.5))
        #expect(close(Animation.linear(duration: 1).speed(2).duration, 0.5))
        #expect(Animation.easeIn == Animation.easeIn)
        #expect(Animation.easeIn != Animation.easeOut)
    }

    @Test func animatableValuesDoArithmetic() {
        var values = AnimatableValues(1.0, CGFloat(2))
        values.scale(by: 2)
        let (first, second): (Double, CGFloat) = values.value
        #expect(first == 2)
        #expect(second == 4)
        let sum = values + AnimatableValues(1.0, CGFloat(1))
        let (third, fourth): (Double, CGFloat) = sum.value
        #expect(third == 3)
        #expect(fourth == 5)
    }

    // MARK: Filters

    @Test func aShadowOnAScreenSizedLayerFinishesQuickly() {
        // About a phone screen's width at 3x, a quarter as tall: compositing used to copy the buffer per pixel.
        let width = 1080, height = 600
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 200..<400 { for x in 400..<680 { let i = (y * width + x) * 4; pixels[i] = 255; pixels[i + 3] = 255 } }
        var buffer = _PixelBuffer(width: width, height: height, pixels: pixels)
        let start = Date()
        buffer.shadow(color: CGColor(gray: 0, alpha: 1), radius: 4, dx: 10, dy: 10, options: [])
        #expect(Date().timeIntervalSince(start) < 20)
        // The content stays on top; the shadow shows beside it, where the content isn't.
        let inside = (300 * width + 500) * 4, beside = (405 * width + 600) * 4
        #expect(buffer.pixels[inside] == 255 && buffer.pixels[inside + 3] == 255)
        #expect(buffer.pixels[beside] == 0 && buffer.pixels[beside + 3] > 0)
    }

    @Test func aGradientStrokeDrawsTheStrokeNotTheBox() async throws {
        let hosted = Hosted(Circle()
            .stroke(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round))
            .frame(width: 90, height: 90))
        await hosted.settle()
        let host = try #require(hosted.all(_ShapeHostView.self).first { $0.gradientLayer != nil })
        let gradient = try #require(host.gradientLayer)
        // The gradient reaches the stroke's outer half, past the frame, and keeps its ends at the frame's edges.
        #expect(gradient.frame.minX <= -5 && gradient.frame.maxX >= 95)
        #expect(gradient.startPoint.x > 0 && gradient.endPoint.x < 1, "\(gradient.startPoint) \(gradient.endPoint) \(gradient.frame)")
        gradient.contentsScale = 1
        let bitmap = try #require(gradient._renderNode(at: CACurrentMediaTime())?.contents?.texture.bitmap)
        let inset = -gradient.frame.minX
        func alpha(_ x: CGFloat, _ y: CGFloat) -> UInt8 {
            let px = Int((x + inset) * CGFloat(bitmap.width) / gradient.bounds.width)
            let py = Int((y + inset) * CGFloat(bitmap.height) / gradient.bounds.height)
            return bitmap.pixels[(py * bitmap.width + px) * 4 + 3]
        }
        #expect(alpha(45, 45) == 0)
        #expect(alpha(45, 1) > 200)
        #expect(alpha(45, -3) > 0)
    }

    // MARK: Clipping

    /// The radii of the clipping nodes in a rendered tree, rounded.
    private func clipRadii(_ node: RenderNode) -> [Int] {
        (node.masksToBounds ? [Int(node.cornerRadius.rounded())] : []) + node.children.flatMap(clipRadii)
    }

    @Test func clipShapesThatAreRoundedRectanglesClipWithTheirRadius() {
        // The compositor clips to a mask's frame and corner radius, so a circle has to become one.
        let hosted = Hosted(VStack(spacing: 0) {
            Color.red.frame(width: 64, height: 64).clipShape(Circle())
            Color.green.frame(width: 80, height: 40).clipShape(Circle())
            Color.blue.frame(width: 60, height: 20).clipShape(Capsule())
            Color.gray.frame(width: 50, height: 50).clipShape(.rect(cornerRadius: 6))
        })
        let radii = hosted.view.layer._renderNode(at: CACurrentMediaTime()).map(clipRadii) ?? []
        #expect(radii.contains(32))
        #expect(radii.contains(20))
        #expect(radii.contains(10))
        #expect(radii.contains(6))
    }

    @Test func roundedRectsOfTheBuiltInShapes() throws {
        let frame = CGRect(x: 0, y: 0, width: 80, height: 40)
        let circle = try #require(_roundedRect(of: Circle(), in: frame))
        #expect(circle.rect == CGRect(x: 20, y: 0, width: 40, height: 40) && circle.radius == 20)
        #expect(_roundedRect(of: AnyShape(Capsule()), in: frame)?.radius == 20)
        #expect(_roundedRect(of: RoundedRectangle(cornerRadius: 8).inset(by: 2), in: frame)?.radius == 6)
        #expect(_roundedRect(of: Rectangle(), in: frame)?.radius == 0)
        #expect(_roundedRect(of: Ellipse(), in: frame) == nil)
        #expect(_roundedRect(of: RoundedRectangle(cornerSize: CGSize(width: 4, height: 8)), in: frame) == nil)
    }

    // MARK: Geometry and colors

    @Test func projectionTransformsInvertAndConcatenate() {
        let scale = ProjectionTransform(CGAffineTransform(scaleX: 2, y: 4))
        #expect(scale.isAffine)
        let inverse = scale.inverted()
        #expect(close(inverse.m11, 0.5) && close(inverse.m22, 0.25))
        #expect(scale.concatenating(inverse).isIdentity)
        #expect(CGPoint(x: 1, y: 1).applying(scale) == CGPoint(x: 2, y: 4))
    }

    @Test func colorsResolveAndComeBack() {
        let resolved = Color(.sRGB, red: 0.5, green: 0.25, blue: 1, opacity: 0.8).resolve(in: EnvironmentValues())
        #expect(close(Double(resolved.red), 0.5) && close(Double(resolved.green), 0.25) && close(Double(resolved.blue), 1))
        #expect(close(Double(resolved.opacity), 0.8))
        let again = Color(resolved).resolve(in: EnvironmentValues())
        #expect(close(Double(again.red), 0.5))
    }

    @Test func customShapeStylesResolve() {
        guard case .color(let color) = RedStyle()._resolve(in: EnvironmentValues()) else {
            Issue.record("a custom style should resolve to its color")
            return
        }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(r > 0.9 && g < 0.4 && b < 0.4)
    }

    @Test func fontsResolveTheirSizeAndTraits() {
        let resolved = Font.system(size: 20).bold().resolve(in: Font.Context(dynamicTypeSize: .large, legibilityWeight: nil))
        #expect(resolved.pointSize == 20)
        #expect(resolved.isBold)
        #expect(Font.body.pointSize(30).resolve(in: Font.Context(dynamicTypeSize: .large, legibilityWeight: nil)).pointSize == 30)
    }

    // MARK: Paths and shapes

    @Test func trimmedPathsKeepTheirPart() {
        let line = Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 100, y: 0))
        }
        let middle = line.trimmedPath(from: 0.25, to: 0.75).boundingRect
        #expect(close(middle.minX, 25, 0.5) && close(middle.maxX, 75, 0.5))
    }

    @Test func shapeCompositionsTransformTheirPaths() {
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(close(Rectangle().offset(x: 10).path(in: rect).boundingRect.minX, 10))
        let scaled = Rectangle().scale(0.5).path(in: rect).boundingRect
        #expect(close(scaled.width, 5) && close(scaled.midX, 5))
        let rotated = Rectangle().rotation(.degrees(90)).path(in: CGRect(x: 0, y: 0, width: 20, height: 10)).boundingRect
        #expect(close(rotated.width, 10, 0.1) && close(rotated.height, 20, 0.1))
        #expect(Circle().stroke(lineWidth: 2).path(in: rect).boundingRect.width > 10)
    }

    // MARK: Transitions and keyframes

    @Test func transitionPhasesHaveValues() {
        #expect(TransitionPhase.willAppear.value == -1)
        #expect(TransitionPhase.identity.isIdentity)
        #expect(TransitionPhase.didDisappear.value == 1)
        #expect(!OpacityTransition.properties.hasMotion)
        #expect(MoveTransition.properties.hasMotion)
    }

    @Test func keyframeTimelinesSampleTheirTracks() {
        let timeline = KeyframeTimeline(initialValue: Squares()) {
            KeyframeTrack(\.size) {
                LinearKeyframe(10, duration: 1)
                MoveKeyframe(20)
                LinearKeyframe(30, duration: 1)
            }
            KeyframeTrack(\.angle) {
                CubicKeyframe(90, duration: 4)
            }
        }
        #expect(timeline.duration == 4)
        #expect(close(timeline.value(time: 0.5).size, 5))
        #expect(close(timeline.value(time: 1.5).size, 25))
        #expect(close(timeline.value(progress: 1).size, 30))
        #expect(close(timeline.value(progress: 1).angle, 90))
        #expect(close(timeline.value(time: 0).angle, 0))
    }

    @Test func singleTrackKeyframesAnimateTheWholeValue() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            SpringKeyframe(1.0, duration: 2, spring: .smooth)
        }
        #expect(close(timeline.value(time: 2), 1, 0.05))
    }

    @Test func aTrackOfTheWholeValueIsNotAmbiguous() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            KeyframeTrack {
                CubicKeyframe(1, duration: 1)
                LinearKeyframe(1, duration: 1)
                CubicKeyframe(0, duration: 1)
            }
        }
        #expect(timeline.duration == 3)
        #expect(close(timeline.value(time: 1.5), 1))
        #expect(close(timeline.value(progress: 1), 0))
    }

    // MARK: Timelines

    @Test func timelineSchedulesListTheirDates() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        var periodic = PeriodicTimelineSchedule(from: start, by: 10).entries(from: start.addingTimeInterval(25), mode: .normal)
            .makeIterator()
        #expect(periodic.next() == start.addingTimeInterval(20))
        #expect(periodic.next() == start.addingTimeInterval(30))
        var paused = AnimationTimelineSchedule(paused: true).entries(from: start, mode: .normal).makeIterator()
        #expect(paused.next() == start)
        #expect(paused.next() == nil)
        let dates = [start, start.addingTimeInterval(5)]
        #expect(Array(ExplicitTimelineSchedule(dates).entries(from: start, mode: .lowFrequency)) == dates)
    }

    // MARK: Graphics context

    @Test func graphicsContextsFillWithTheirState() {
        let cg = canvasContext()
        var context = GraphicsContext(cgContext: cg, environment: EnvironmentValues())
        context.fill(Path(CGRect(x: 0, y: 0, width: 5, height: 10)), with: .color(.red))
        let red = pixel(cg, 2, 5)
        #expect(red[0] > 200 && red[1] < 100 && red[3] == 255)
        #expect(pixel(cg, 7, 5)[3] == 0)
        context.opacity = 0.5
        context.translateBy(x: 5, y: 0)
        context.fill(Path(CGRect(x: 0, y: 0, width: 5, height: 10)), with: .color(.blue))
        let blended = pixel(cg, 7, 5)
        #expect(blended[3] > 100 && blended[3] < 160)
        #expect(context.clipBoundingRect.minX == -5)
    }

    @Test func graphicsContextClipsAndFilters() {
        let cg = canvasContext()
        var context = GraphicsContext(cgContext: cg, environment: EnvironmentValues())
        context.clip(to: Path(CGRect(x: 0, y: 0, width: 5, height: 10)), options: .inverse)
        context.addFilter(.colorInvert())
        context.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.white))
        #expect(pixel(cg, 2, 5)[3] == 0)
        let inverted = pixel(cg, 7, 5)
        #expect(inverted[0] < 10 && inverted[3] == 255)
    }

    @Test func graphicsContextLayersComposite() {
        let cg = canvasContext()
        let context = GraphicsContext(cgContext: cg, environment: EnvironmentValues())
        var copy = context
        copy.opacity = 0.5
        copy.drawLayer { layer in
            layer.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.green))
            layer.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.green))
        }
        // The group is composited once at half opacity, not twice.
        let p = pixel(cg, 5, 5)
        #expect(p[3] > 110 && p[3] < 145)
    }

    @Test func colorMatricesStartAsIdentity() {
        let matrix = ColorMatrix()
        #expect(matrix.r1 == 1 && matrix.g2 == 1 && matrix.b3 == 1 && matrix.a4 == 1 && matrix.r5 == 0)
        #expect(GraphicsContext.BlendMode.multiply != GraphicsContext.BlendMode.screen)
    }

    // MARK: Gestures and events

    @Test func composedGesturesMakeEachRecognizer() {
        let both = TapGesture().simultaneously(with: LongPressGesture())
        #expect(_recognizers(for: both) { _, _ in }.count == 2)
        let either = TapGesture(count: 2).exclusively(before: TapGesture())
        #expect(_recognizers(for: either) { _, _ in }.count == 2)
        #expect(RotateGesture().makeRecognizer() is UIRotationGestureRecognizer)
        #expect(SpatialEventGesture().makeRecognizer() != nil)
    }

    @Test func spatialEventCollectionsFindEventsByID() {
        let event = SpatialEventCollection.Event(id: .init(value: 3), timestamp: 1, kind: .touch, location: CGPoint(x: 4, y: 5),
                                                 phase: .active, modifierKeys: [], inputDevicePose: nil)
        let events = SpatialEventCollection([event])
        #expect(events.count == 1)
        #expect(events[event.id]?.location == CGPoint(x: 4, y: 5))
        #expect(events.first?.kind == .touch)
    }

    @Test func keyPressPhasesDescribeThemselves() {
        #expect(KeyPress.Phases.all.debugDescription == "[down, repeat, up]")
        #expect(SensoryFeedback.press(.button) != SensoryFeedback.press(.slider))
        #expect(SensoryFeedback.impact(flexibility: .soft) == SensoryFeedback.impact(flexibility: .soft))
        #expect(EventModifiers.all.contains(.capsLock))
    }

    // MARK: Scrolling

    private func targetContext(_ proposed: CGPoint, velocity: CGVector = .zero, current: CGPoint? = nil,
                               rects: [CGRect] = []) -> ScrollTargetBehaviorContext {
        var environment = EnvironmentValues()
        environment[_ScrollCurrentOffsetKey.self] = current
        return ScrollTargetBehaviorContext(
            originalTarget: ScrollTarget(rect: CGRect(origin: proposed, size: CGSize(width: 100, height: 100)), anchor: nil),
            velocity: velocity, contentSize: CGSize(width: 100, height: 1000), containerSize: CGSize(width: 100, height: 100),
            axes: .vertical, environment: environment, alignmentRects: rects)
    }

    @Test func pagingRestsOnPages() {
        var target = ScrollTarget(rect: CGRect(x: 0, y: 130, width: 100, height: 100), anchor: nil)
        PagingScrollTargetBehavior().updateTarget(&target, context: targetContext(target.rect.origin))
        #expect(target.rect.minY == 100)
        var flicked = ScrollTarget(rect: CGRect(x: 0, y: 450, width: 100, height: 100), anchor: nil)
        PagingScrollTargetBehavior().updateTarget(&flicked, context: targetContext(flicked.rect.origin, velocity: CGVector(dx: 0, dy: 900),
                                                                                    current: CGPoint(x: 0, y: 120)))
        #expect(flicked.rect.minY == 200)
    }

    @Test func viewAlignmentRestsOnAView() {
        let rects = (0..<10).map { CGRect(x: 0, y: CGFloat($0) * 80, width: 100, height: 80) }
        var target = ScrollTarget(rect: CGRect(x: 0, y: 170, width: 100, height: 100), anchor: nil)
        ViewAlignedScrollTargetBehavior(limitBehavior: .never).updateTarget(&target, context: targetContext(target.rect.origin, rects: rects))
        #expect(target.rect.minY == 160)
        let any = AnyScrollTargetBehavior(.paging)
        #expect(any.properties(context: ScrollTargetBehaviorPropertiesContext(axes: .vertical, environment: EnvironmentValues())).limitsScrolls)
    }

    @Test func scrollPositionsRememberWhereTheyAre() {
        var position = ScrollPosition(idType: Int.self)
        position.scrollTo(id: 5)
        #expect(position.viewID(type: Int.self) == 5)
        position.scrollTo(y: 40)
        #expect(position.y == 40 && position.x == nil && position.point == nil)
        position.scrollTo(edge: .bottom)
        #expect(position.edge == .bottom)
        #expect(ScrollPosition(x: 1, y: 2).point == CGPoint(x: 1, y: 2))
    }
}
}
