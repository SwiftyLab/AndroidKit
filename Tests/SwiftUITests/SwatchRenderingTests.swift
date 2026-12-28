// lint-allow: description: Color's description is the hex form iOS gives.
import Foundation
import Testing
import UIKitPlatform
@testable import CoreGraphics
@testable import SwiftUI

private struct SchemeSwatch: Hashable, ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let dark = environment.colorScheme == .dark
        return .init(red: dark ? 0 : 1, green: 0, blue: dark ? 1 : 0)
    }
}

private struct WideSwatch: Hashable, ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.ResolvedHDR {
        .init(SchemeSwatch().resolve(in: environment), headroom: 2)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct SwatchRenderingTests {
    private func sample(_ style: some ShapeStyle, scheme: ColorScheme = .light) throws -> [Int] {
        Platforms.current = HeadlessPlatform()
        let view = Rectangle().fill(style).frame(width: 12, height: 12).environment(\.colorScheme, scheme)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let start = 4 * (image.width * 6 + 6)
        return image.bitmap.pixels[start..<(start + 4)].map(Int.init)
    }

    @Test func resolvedChannelsRoundTripThroughAnimationStorageAndRendering() throws {
        var color = Color.Resolved(colorSpace: .sRGBLinear, red: 0, green: 0, blue: 0)
        color.red = 1
        color.green = 0.2
        color.blue = 0.4
        color.opacity = 0.8
        #expect(color.description == "#FF3366CC")
        #expect(abs(color.cgColor.alpha - 0.8) < 0.001)
        let stored = try JSONEncoder().encode(color)
        var restored = try JSONDecoder().decode(Color.Resolved.self, from: stored)
        #expect(Set([color, restored]).count == 1)
        restored.animatableData = Color.Resolved(red: 0, green: 1, blue: 0).animatableData
        #expect(try sample(restored) == [0, 255, 0, 255])
        #expect(try sample(Color(restored)) == sample(restored))

        var wide = Color.ResolvedHDR(restored, headroom: 2)
        wide.red = 0.4
        wide.green = 0.2
        wide.blue = 1
        wide.opacity = 0.8
        #expect(abs(wide.red - 0.4) < 0.001 && abs(wide.green - 0.2) < 0.001)
        #expect(abs(wide.blue - 1) < 0.001 && wide.opacity == 0.8)
        let saved = try JSONEncoder().encode(wide)
        var decoded = try JSONDecoder().decode(Color.ResolvedHDR.self, from: saved)
        #expect(Set([wide, decoded]).count == 1)
        decoded.linearRed = 0
        decoded.linearGreen = 1
        decoded.linearBlue = 0
        decoded.opacity = 1
        wide.animatableData = decoded.animatableData
        #expect(wide.linearRed == 0 && wide.linearGreen == 1 && wide.linearBlue == 0)
        #expect(try sample(wide) == sample(Color(wide).headroom(1)))
        #expect(try sample(wide) == sample(restored))
    }

    @Test func dynamicColorsKeepTheirSchemeAndExposure() throws {
        for color in [Color(SchemeSwatch()), Color(WideSwatch())] {
            #expect(try sample(color) == [255, 0, 0, 255])
            #expect(try sample(color, scheme: .dark) == [0, 0, 255, 255])
        }
        let gray = Color(Color.Resolved(colorSpace: .sRGBLinear, red: 0.25, green: 0.25, blue: 0.25))
        let darker = gray.exposureAdjust(-1).resolve(in: EnvironmentValues())
        let lighter = gray.exposureAdjust(1).resolveHDR(in: EnvironmentValues())
        #expect(abs(darker.linearRed - 0.125) < 0.001)
        #expect(abs(lighter.linearGreen - 0.5) < 0.001)
        #expect(try sample(gray.exposureAdjust(3)) == [255, 255, 255, 255])
    }

    @Test func hierarchicalStylesDecreaseOpacityAndSemanticStylesUseTheEnvironment() throws {
        let base = Color(red: 1, green: 0, blue: 0)
        let levels = [AnyShapeStyle(base.secondary), AnyShapeStyle(base.tertiary),
                      AnyShapeStyle(base.quaternary), AnyShapeStyle(base.quinary)]
        let alpha = try levels.map { try sample($0)[3] }
        #expect(alpha[0] > alpha[1] && alpha[1] > alpha[2] && alpha[2] > alpha[3] && alpha[3] > 0)
        let background = WindowBackgroundShapeStyle.windowBackground
        #expect(try sample(background)[0] > sample(background, scheme: .dark)[0])
        let selection = try sample(SelectionShapeStyle.selection)
        #expect((70...85).contains(selection[3]))
        for style in [AnyShapeStyle(.fill), AnyShapeStyle(.placeholder), AnyShapeStyle(.link)] {
            #expect(try sample(style)[3] > 0)
        }
        let drop = ShadowStyle.drop(radius: 2)
        let inner = ShadowStyle.inner(radius: 2)
        #expect(drop != inner)
        let styled = base.shadow(drop).blendMode(.normal).in(CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(try sample(styled) == sample(base.shadow(inner)))
    }


    @Test func gradientFactoriesRenderTheSameStopsForConcreteAndErasedStyles() throws {
        let colors = [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1)]
        let stops = [Gradient.Stop(color: colors[0], location: 0), Gradient.Stop(color: colors[1], location: 1)]
        let gradient = Gradient(stops: stops)
        let erased = AnyGradient(gradient)
        let linear: [AnyShapeStyle] = [
            .init(.linearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)),
            .init(.linearGradient(erased, startPoint: .leading, endPoint: .trailing)),
        ]
        let radial: [AnyShapeStyle] = [
            .init(.radialGradient(gradient, center: .center, startRadius: 0, endRadius: 6)),
            .init(.radialGradient(colors: colors, center: .center, startRadius: 0, endRadius: 6)),
            .init(.radialGradient(stops: stops, center: .center, startRadius: 0, endRadius: 6)),
            .init(.radialGradient(erased, center: .center, startRadius: 0, endRadius: 6)),
        ]
        let elliptical: [AnyShapeStyle] = [
            .init(.ellipticalGradient(gradient)), .init(.ellipticalGradient(colors: colors)),
            .init(.ellipticalGradient(stops: stops)), .init(.ellipticalGradient(erased)),
        ]
        let angular: [AnyShapeStyle] = [
            .init(.angularGradient(gradient, center: .center, startAngle: .zero, endAngle: .degrees(360))),
            .init(.angularGradient(colors: colors, center: .center, startAngle: .zero, endAngle: .degrees(360))),
            .init(.angularGradient(stops: stops, center: .center, startAngle: .zero, endAngle: .degrees(360))),
            .init(.angularGradient(erased, center: .center, startAngle: .zero, endAngle: .degrees(360))),
            .init(.conicGradient(gradient, center: .center)), .init(.conicGradient(colors: colors, center: .center)),
            .init(.conicGradient(stops: stops, center: .center)), .init(.conicGradient(erased)),
        ]
        for styles in [linear, radial, elliptical, angular] {
            let samples = try styles.map { try sample($0) }
            #expect(Set(samples).count == 1)
            #expect(samples[0][3] == 255)
        }
    }
}
}
