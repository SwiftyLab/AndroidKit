import Testing
import UIKitPlatform
@testable import CoreGraphics
@testable import SwiftUI

/// The color filters and blur, drawn through the software compositor and compared with what iOS 27's SwiftUI draws
/// for the same views (`ImageRenderer` at scale 1 on the simulator).
extension SwiftUISharedStateTests {
@MainActor @Suite struct ColorFilterRenderingTests {
    private static let swatch = Color(.sRGB, red: 0.2, green: 0.5, blue: 0.8, opacity: 1)
    private static let halfSwatch = Color(.sRGB, red: 0.2, green: 0.5, blue: 0.8, opacity: 0.5)

    private func render(_ view: some View, width: CGFloat, height: CGFloat) throws -> (width: Int, pixels: [UInt8]) {
        Platforms.current = HeadlessPlatform()
        let image = try #require(ImageRenderer(content: view.frame(width: width, height: height)).cgImage)
        return (image.width, image.bitmap.pixels)
    }

    /// The middle pixel of an 8-point view, premultiplied RGBA.
    private func center(_ view: some View) throws -> [Int] {
        let (width, pixels) = try render(view, width: 8, height: 8)
        let i = 4 * (4 * width + 4)
        return pixels[i..<(i + 4)].map(Int.init)
    }

    /// The pixels of the middle row, one channel.
    private func row(_ view: some View, size: CGFloat, channel: Int) throws -> [Int] {
        let (width, pixels) = try render(view, width: size, height: size)
        let y = Int(size) / 2
        return (0..<width).map { Int(pixels[4 * (y * width + $0) + channel]) }
    }

    private func expectClose(_ got: [Int], _ want: [Int], within tolerance: Int, _ comment: Comment,
                             sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(got.count == want.count, comment, sourceLocation: sourceLocation)
        let off = zip(got, want).map { abs($0 - $1) }.max() ?? 0
        #expect(off <= tolerance, "\(comment): \(got), iOS \(want)", sourceLocation: sourceLocation)
    }

    @Test func colorFiltersGiveIOSValuesOnOpaqueColors() throws {
        let s = Rectangle().fill(Self.swatch)
        let cases: [(String, AnyView, [Int])] = [
            ("none", AnyView(s), [51, 128, 204, 255]),
            ("brightness 0.2", AnyView(s.brightness(0.2)), [102, 179, 255, 255]),
            ("brightness -0.2", AnyView(s.brightness(-0.2)), [0, 77, 153, 255]),
            ("contrast 0.5", AnyView(s.contrast(0.5)), [89, 128, 166, 255]),
            ("contrast 2", AnyView(s.contrast(2)), [0, 128, 255, 255]),
            ("contrast -1", AnyView(s.contrast(-1)), [204, 128, 51, 255]),
            ("saturation 0", AnyView(s.saturation(0)), [117, 117, 117, 255]),
            ("saturation 0.5", AnyView(s.saturation(0.5)), [84, 122, 160, 255]),
            ("saturation 2", AnyView(s.saturation(2)), [0, 138, 255, 255]),
            ("grayscale 1", AnyView(s.grayscale(1)), [117, 117, 117, 255]),
            ("grayscale 2", AnyView(s.grayscale(2)), [183, 106, 30, 255]),
            ("hue 90°", AnyView(s.hueRotation(.degrees(90))), [204, 84, 183, 255]),
            ("hue 180°", AnyView(s.hueRotation(.degrees(180))), [183, 106, 30, 255]),
            ("invert", AnyView(s.colorInvert()), [204, 128, 51, 255]),
            ("multiply", AnyView(s.colorMultiply(Color(.sRGB, red: 0.5, green: 1, blue: 0.25, opacity: 1))), [25, 128, 51, 255]),
            ("multiply by translucent", AnyView(s.colorMultiply(Color(.sRGB, red: 0.5, green: 1, blue: 0.25, opacity: 0.5))), [13, 64, 25, 128]),
            ("luminance to alpha", AnyView(s.luminanceToAlpha()), [0, 0, 0, 117]),
            ("brightness then contrast", AnyView(s.brightness(0.3).contrast(2)), [128, 255, 255, 255]),
        ]
        for (name, view, ios) in cases { expectClose(try center(view), ios, within: 2, Comment(rawValue: name)) }
    }

    /// The matrices work on straight colors: a translucent color keeps its alpha, and its color moves as an opaque
    /// one's does. Luminance to alpha ignores the alpha it had.
    @Test func colorFiltersWorkOnStraightColorsOfTranslucentViews() throws {
        let s = Rectangle().fill(Self.halfSwatch)
        let cases: [(String, AnyView, [Int])] = [
            ("none", AnyView(s), [25, 64, 102, 128]),
            ("brightness 0.2", AnyView(s.brightness(0.2)), [51, 89, 128, 128]),
            ("contrast 0", AnyView(s.contrast(0)), [64, 64, 64, 128]),
            ("saturation 0", AnyView(s.saturation(0)), [58, 58, 58, 128]),
            ("hue 90°", AnyView(s.hueRotation(.degrees(90))), [102, 42, 91, 128]),
            ("invert", AnyView(s.colorInvert()), [102, 64, 26, 128]),
            ("multiply by translucent", AnyView(s.colorMultiply(Color(.sRGB, red: 0.5, green: 1, blue: 0.25, opacity: 0.5))), [6, 32, 13, 64]),
            ("luminance to alpha", AnyView(s.luminanceToAlpha()), [0, 0, 0, 117]),
        ]
        for (name, view, ios) in cases { expectClose(try center(view), ios, within: 2, Comment(rawValue: name)) }
    }

    /// What's clear stays clear: brightening a small view doesn't fill its frame.
    @Test func colorFiltersLeaveClearPixelsClear() throws {
        let view = ZStack { Rectangle().fill(Color.red).frame(width: 2, height: 2) }.frame(width: 8, height: 8).brightness(0.5)
        let (width, pixels) = try render(view, width: 8, height: 8)
        #expect(pixels[3] == 0)
        #expect(pixels[4 * (4 * width + 4) + 3] == 255)
    }

    /// A blur's edge follows a Gaussian whose standard deviation is the radius, and spreads past the view's frame.
    @Test func blurSpreadsAsAGaussianOfTheRadius() throws {
        let square = ZStack { Rectangle().fill(Color.black).frame(width: 30, height: 30).blur(radius: 4) }
        let alpha = try row(square, size: 90, channel: 3)
        // The square covers 30..<60; iOS gives these across its left edge.
        expectClose(Array(alpha[20...40]), [2, 4, 7, 13, 21, 33, 48, 67, 90, 115, 140, 165, 188, 207, 222, 234, 242, 248, 251, 253, 254],
                    within: 3, "the edge at radius 4")
        #expect(alpha[45] == 255)
        #expect(alpha[5] == 0)
        let narrow = try row(ZStack { Rectangle().fill(Color.black).frame(width: 30, height: 30).blur(radius: 2) }, size: 90, channel: 3)
        expectClose(Array(narrow[24...36]), [1, 3, 10, 26, 57, 102, 153, 198, 229, 245, 252, 254, 255], within: 3, "the edge at radius 2")
    }

    /// An opaque blur stays inside the view's frame, repeats the edge pixels there (a black border stays black) and
    /// is opaque.
    @Test func opaqueBlurStaysInsideTheFrame() throws {
        let content = ZStack { Color.black; Color.white.frame(width: 20, height: 20) }.frame(width: 40, height: 40)
        let view = ZStack { content.drawingGroup().blur(radius: 4, opaque: true) }
        let red = try row(view, size: 60, channel: 0), alpha = try row(view, size: 60, channel: 3)
        #expect(alpha[5] == 0 && alpha[55] == 0)
        #expect(alpha[10...49].allSatisfy { $0 == 255 })
        expectClose(Array(red[11...29]), [5, 9, 14, 22, 33, 47, 65, 87, 112, 137, 162, 184, 204, 220, 232, 241, 246, 249, 250],
                    within: 4, "across the white square")
        #expect(red[10] <= 3)
    }

    /// Without a group, a faded stack's overlapping views show through each other; `compositingGroup` fades the
    /// flattened stack instead.
    @Test func compositingGroupFadesTheFlattenedView() throws {
        func stack() -> some View {
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.red).frame(width: 6, height: 8)
                Rectangle().fill(Color.red).frame(width: 6, height: 8).offset(x: 2)
            }
            .frame(width: 8, height: 8, alignment: .topLeading)
        }
        let apart = try center(stack().opacity(0.5))
        let grouped = try center(stack().compositingGroup().opacity(0.5))
        #expect(abs(grouped[3] - 128) <= 1)
        #expect(apart[3] > 180)
        #expect(try center(stack().drawingGroup().opacity(0.5))[3] == grouped[3])
    }

    /// `visualEffect`'s filters draw as the view modifiers do.
    @Test func visualEffectFiltersMatchTheModifiers() throws {
        let s = Rectangle().fill(Self.swatch)
        #expect(try center(s.visualEffect { effect, _ in effect.grayscale(1) }) == center(s.grayscale(1)))
        #expect(try center(s.visualEffect { effect, _ in effect.brightness(0.2).saturation(2) }) == center(s.brightness(0.2).saturation(2)))
        let blurred = ZStack { Rectangle().fill(Color.black).frame(width: 30, height: 30).visualEffect { effect, _ in effect.blur(radius: 4) } }
        let plain = ZStack { Rectangle().fill(Color.black).frame(width: 30, height: 30).blur(radius: 4) }
        #expect(try row(blurred, size: 90, channel: 3) == row(plain, size: 90, channel: 3))
    }
}
}
