import Foundation
import Testing
import UIKitPlatform
@testable import CoreGraphics
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct CanvasRenderingTests {
    private let red = Color(red: 1, green: 0, blue: 0)
    private let blue = Color(red: 0, green: 0, blue: 1)

    private func render(_ draw: @escaping (inout GraphicsContext, CGSize) -> Void) throws -> CGImage {
        Platforms.current = HeadlessPlatform()
        let renderer = ImageRenderer(content: Canvas(renderer: draw).frame(width: 32, height: 32))
        let output = try #require(renderer.cgImage)
        try #require(output.width == 32 && output.height == 32)
        return output
    }

    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [Int] {
        let start = (y * image.width + x) * 4
        return image.bitmap.pixels[start..<(start + 4)].map(Int.init)
    }

    @Test func gradientsResolveFromBothShadingsAndShapeStyles() throws {
        let gradient = Gradient(colors: [red, blue])
        let erased = AnyGradient(gradient)
        let center = CGPoint(x: 16, y: 16)
        let end = CGPoint(x: 32, y: 0)
        let linear: [GraphicsContext.Shading] = [
            .linearGradient(gradient, startPoint: .zero, endPoint: end, options: .linearColor),
            .linearGradient(erased, startPoint: .zero, endPoint: end, options: .mirror),
            .style(LinearGradient(gradient: gradient, startPoint: .leading, endPoint: .trailing)),
        ]
        let radial: [GraphicsContext.Shading] = [
            .radialGradient(gradient, center: center, startRadius: 0, endRadius: 16, options: .repeat),
            .radialGradient(erased, center: center, startRadius: 0, endRadius: 16),
            .radialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: 16),
            .radialGradient(erased, startCenter: center, startRadius: 0, endCenter: center, endRadius: 16),
            .style(RadialGradient(gradient: gradient, center: .center, startRadius: 0, endRadius: 16)),
        ]
        for (shadings, start) in [(linear, 1), (radial, 16)] {
            for shading in shadings {
                let image = try render { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: shading)
                }
                #expect(pixel(image, start, 16)[0] > 200)
                #expect(pixel(image, 30, 16)[2] > 200)
            }
        }
        let conic: [GraphicsContext.Shading] = [
            .conicGradient(gradient, center: center), .conicGradient(erased, center: center),
            .style(AngularGradient(gradient: gradient, center: .center)),
        ]
        for shading in conic {
            let image = try render { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: shading)
            }
            let top = pixel(image, 25, 8)
            let bottom = pixel(image, 25, 24)
            #expect(top[2] > top[0])
            #expect(bottom[0] > bottom[2])
        }
    }

    @Test func strokesLeaveTheInteriorEmptyAndRespectTheClip() throws {
        let gradient = Gradient(colors: [red, blue])
        let image = try render { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.clip(to: Path(rect.insetBy(dx: 1, dy: 1)), style: FillStyle(eoFill: true))
            context.stroke(Path(rect.insetBy(dx: 3, dy: 3)), with: .palette([.color(white: 1), .foreground]), lineWidth: 4)
            context.stroke(Path(rect.insetBy(dx: 9, dy: 9)),
                           with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 32, y: 0)),
                           style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            context.fill(Path(rect), with: .backdrop)
        }
        #expect(pixel(image, 0, 16)[3] == 0)
        #expect(pixel(image, 3, 16) == [255, 255, 255, 255])
        #expect(pixel(image, 9, 16)[0] > pixel(image, 9, 16)[2])
        #expect(pixel(image, 16, 16)[3] == 0)
    }

    @Test func maskingAGroupUsesTheAlphaOfTheWholeLayer() throws {
        let image = try render { context, size in
            context.clipToLayer(opacity: 0.5) { mask in
                mask.fill(Path(CGRect(x: 0, y: 0, width: 20, height: 32)), with: .color(.white))
            }
            context.clipToLayer(options: .inverse) { mask in
                mask.fill(Path(CGRect(x: 0, y: 0, width: 8, height: 32)), with: .color(.black))
            }
            context.drawLayer { layer in
                layer.fill(Path(CGRect(origin: .zero, size: size)), with: .color(red: 0, green: 0, blue: 1))
                layer.fill(Path(CGRect(origin: .zero, size: size)), with: .color(red: 1, green: 0, blue: 0))
            }
        }
        #expect(pixel(image, 4, 16)[3] == 0 && pixel(image, 28, 16)[3] == 0)
        let middle = pixel(image, 16, 16)
        #expect((124...132).contains(middle[3]) && middle[0] == middle[3] && middle[2] == 0)
    }

    @Test func filtersMapOpaqueRedToTheExpectedRGBAComponents() throws {
        var swap = ColorMatrix()
        swap.r1 = 0
        swap.b1 = 1
        swap.b3 = 0
        let filters: [(GraphicsContext.Filter, [Int])] = [
            (.colorMatrix(swap), [0, 0, 255, 255]),
            (.colorMatrix(swap, isPremultiplied: true), [0, 0, 255, 255]),
            (.contrast(0), [128, 128, 128, 255]),
            (.brightness(-0.5), [128, 0, 0, 255]),
            (.grayscale(1), [54, 54, 54, 255]),
            (.saturation(1), [255, 0, 0, 255]),
            (.hueRotation(.degrees(180)), [0, 109, 109, 255]),
            (.colorInvert(1), [0, 255, 255, 255]),
            (.colorMultiply(blue), [0, 0, 0, 255]),
            (.alphaMultiply(blue), [0, 0, 255, 255]),
            (.luminanceToAlpha, [0, 0, 0, 54]),
            (.alphaThreshold(min: 0.5, color: blue), [0, 0, 255, 255]),
            (.alphaThreshold(min: 0.2, max: 0.8), [0, 0, 0, 0]),
        ]
        for (filter, rgba) in filters {
            let image = try render { context, size in
                context.addFilter(filter, options: .linearColor)
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(red: 1, green: 0, blue: 0))
            }
            let actual = pixel(image, 16, 16)
            #expect(zip(actual, rgba).allSatisfy { abs($0 - $1) <= 2 }, "\(filter) got \(actual), expected \(rgba)")
        }
    }

    @Test func shadowsBlursAndProjectionsMoveAndSpreadTheSource() throws {
        func filtered(_ filter: GraphicsContext.Filter) throws -> CGImage {
            try render { context, _ in
                context.addFilter(filter)
                let strip = CGRect(x: 0, y: 0, width: 12, height: 32)
                context.fill(Path(strip), with: .color(white: 1))
            }
        }
        let projection = ProjectionTransform(CGAffineTransform(translationX: 16, y: 0))
        let shifted = try filtered(.projectionTransform(projection))
        #expect(pixel(shifted, 5, 15)[3] == 0 && pixel(shifted, 20, 15)[3] == 255)
        let shadow = try filtered(.shadow(color: red, radius: 0, x: 16, options: [.shadowOnly, .disablesGroup]))
        #expect(pixel(shadow, 5, 15)[3] == 0 && pixel(shadow, 20, 15) == [255, 0, 0, 255])
        let inner = try filtered(.shadow(color: blue, radius: 0, x: 5, options: [.invertsAlpha, .shadowAbove]))
        #expect(pixel(inner, 2, 15) == [0, 0, 255, 255] && pixel(inner, 10, 15)[0] == 255)
        let blur = try filtered(.blur(radius: 4, options: [.opaque, .dithersResult]))
        #expect((1...254).contains(pixel(blur, 13, 15)[0]))
        #expect(pixel(blur, 30, 15) == [0, 0, 0, 255])
    }

    @Test func canvasImagesSupportTemplatesTilingAndAnchors() throws {
        Platforms.current = HeadlessPlatform()
        let swatch = try #require(ImageRenderer(content: red.frame(width: 8, height: 8)).uiImage)
        let source = Image(uiImage: swatch)
        let template = Image(uiImage: swatch.withRenderingMode(.alwaysTemplate))
        let tint = blue
        let output = try render { context, _ in
            let tile = CGRect(x: 0, y: 0, width: 32, height: 8)
            let crop = CGRect(x: 0, y: 0, width: 0.5, height: 1)
            context.fill(Path(tile), with: .tiledImage(source, origin: CGPoint(x: 2, y: 0), sourceRect: crop))
            context.draw(source, at: CGPoint(x: 0, y: 8), anchor: .topLeading)
            context.draw(source, in: CGRect(x: 0, y: 16, width: 16, height: 16))
            var icon = context.resolve(template)
            #expect(icon.size == CGSize(width: 8, height: 8))
            #expect(icon.baseline == icon.size.height)
            icon.shading = .color(tint)
            context.draw(icon, at: CGPoint(x: 32, y: 16), anchor: .bottomTrailing)
            context.draw(icon, in: CGRect(x: 16, y: 16, width: 16, height: 16))
        }
        for x in [1, 11, 21, 29] { #expect(pixel(output, x, 4)[0] == 255) }
        #expect(pixel(output, 4, 12)[0] == 255 && pixel(output, 28, 12)[2] == 255)
        #expect(pixel(output, 16, 12)[3] == 0)
        #expect(pixel(output, 7, 27)[0] == 255 && pixel(output, 23, 27)[2] == 255)
    }

    @Test func canvasUsesTheTaggedViewsSizeAndSkipsUnknownSymbols() throws {
        Platforms.current = HeadlessPlatform()
        let canvas = Canvas(opaque: false, colorMode: .linear, rendersAsynchronously: true) { context, size in
            #expect(context.resolveSymbol(id: 4) == nil)
            guard let badge = context.resolveSymbol(id: 3), let copy = context.resolveSymbol(id: 3) else {
                Issue.record("The canvas did not find its tagged badge")
                return
            }
            // A symbol is rasterized at the display scale and rounded up to a whole pixel.
            let pixelSize = 1 / max(context.environment.displayScale, 1)
            #expect(abs(badge.size.width - 8) < pixelSize && abs(badge.size.height - 6) < pixelSize)
            context.draw(badge, at: CGPoint(x: size.width / 2, y: size.height / 2))
            context.draw(copy, in: CGRect(x: 0, y: 0, width: 8, height: 6))
        } symbols: {
            red.frame(width: 8, height: 6).tag(3)
            blue.frame(width: 12, height: 12).tag(5)
        }
        let output = try #require(ImageRenderer(content: canvas.frame(width: 32, height: 32)).cgImage)
        #expect(pixel(output, 3, 3)[0] > 200 && pixel(output, 16, 16)[0] > 200)
        #expect(pixel(output, 9, 16)[3] == 0)
    }

    @Test func resolvedTextMeasuresAndDrawsBothLines() throws {
        Platforms.current = HeadlessPlatform()
        let canvas = Canvas { context, size in
            let text = Text("AB\nCD").font(.system(size: 16))
            var label = context.resolve(text)
            let measured = label.measure(in: size)
            #expect(measured.width > 0 && measured.height > 16)
            #expect(label.firstBaseline(in: size) < label.lastBaseline(in: size))
            label.shading = .color(red: 0, green: 0, blue: 1)
            context.draw(label, in: CGRect(origin: .zero, size: measured))
            context.draw(text, in: CGRect(x: 60, y: 0, width: 40, height: 54))
        }
        let output = try #require(ImageRenderer(content: canvas.frame(width: 100, height: 54)).cgImage)
        func containsInk(_ range: Range<Int>) -> Bool {
            for y in 0..<output.height {
                for x in range where pixel(output, x, y)[3] > 100 { return true }
            }
            return false
        }
        #expect(containsInk(0..<40) && containsInk(60..<100))
        #expect(!containsInk(40..<60))
    }

    @Test func cgDrawingInheritsTheTransformAndRestoresItsState() throws {
        let image = try render { context, size in
            context.translateBy(x: size.width, y: 0)
            context.rotate(by: .degrees(90))
            context.scaleBy(x: 2, y: 1)
            context.withCGContext { cg in
                cg.setFillColor(UIColor.white.cgColor)
                cg.fill(CGRect(x: 0, y: 0, width: 5, height: 10))
                cg.translateBy(x: 500, y: 500)
            }
            context.withCGContext { cg in
                cg.setFillColor(UIColor.white.cgColor)
                cg.fill(CGRect(x: 10, y: 0, width: 5, height: 10))
            }
        }
        #expect(pixel(image, 27, 5)[3] == 255 && pixel(image, 27, 25)[3] == 255)
        #expect(pixel(image, 27, 15)[3] == 0 && pixel(image, 5, 5)[3] == 0)
    }

    @Test func blendModesUseTheMatchingCoreGraphicsOperation() throws {
        let modes: [(GraphicsContext.BlendMode, CGBlendMode)] = [
            (.normal, .normal), (.multiply, .multiply), (.screen, .screen), (.overlay, .overlay),
            (.darken, .darken), (.lighten, .lighten), (.colorDodge, .colorDodge), (.colorBurn, .colorBurn),
            (.softLight, .softLight), (.hardLight, .hardLight), (.difference, .difference), (.exclusion, .exclusion),
            (.hue, .hue), (.saturation, .saturation), (.color, .color), (.luminosity, .luminosity),
            (.clear, .clear), (.copy, .copy), (.sourceIn, .sourceIn), (.sourceOut, .sourceOut),
            (.sourceAtop, .sourceAtop), (.destinationOver, .destinationOver), (.destinationIn, .destinationIn),
            (.destinationOut, .destinationOut), (.destinationAtop, .destinationAtop), (.xor, .xor),
            (.plusDarker, .plusDarker), (.plusLighter, .plusLighter),
        ]
        for (mode, cgMode) in modes {
            let rendered = try render { context, size in
                let rect = CGRect(origin: .zero, size: size)
                context.fill(Path(rect), with: .color(white: 0.25))
                var leftHalf = context
                leftHalf.blendMode = mode
                leftHalf.fill(Path(CGRect(x: 0, y: 0, width: 16, height: 32)), with: .color(white: 0.75))
                context.withCGContext { cg in
                    cg.setBlendMode(cgMode)
                    cg.setFillColor(UIColor(white: 0.75, alpha: 1).cgColor)
                    cg.fill(CGRect(x: 16, y: 0, width: 16, height: 32))
                }
            }
            #expect(pixel(rendered, 8, 16) == pixel(rendered, 24, 16), "\(cgMode)")
        }
    }
}
}

extension SwiftUISharedStateTests.CanvasRenderingTests {
    @Test func emptyOrOffImageSourceRectsRepeatTheOriginalTileWithoutLosingTheClip() throws {
        Platforms.current = HeadlessPlatform()
        let swatch = try #require(ImageRenderer(content: red.frame(width: 4, height: 4)).uiImage)
        let source = Image(uiImage: swatch)
        for crop in [CGRect.zero, CGRect(x: 2, y: 2, width: 1, height: 1)] {
            let output = try render { context, size in
                context.clip(to: Path(CGRect(x: 4, y: 4, width: 24, height: 24)))
                context.fill(Path(CGRect(origin: .zero, size: size)),
                             with: .tiledImage(source, origin: .zero, sourceRect: crop))
            }
            #expect(pixel(output, 1, 1)[3] == 0)
            for index in [5, 13, 25] { #expect(pixel(output, index, index) == [255, 0, 0, 255]) }
        }
    }
}
