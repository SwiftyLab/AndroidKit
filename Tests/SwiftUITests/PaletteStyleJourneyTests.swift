import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct PaletteStyleJourneyTests {
    private func color<S: ShapeStyle>(_ style: S) -> UIColor {
        style._resolve(in: EnvironmentValues()).color
    }

    @Test func colorConversionsPreserveAlphaAndAssetNames() throws {
        let asset = Color("MissingSwatch", bundle: .main)
        #expect(asset.cgColor?.alpha == 0)
        let warm = Color(hue: 0, saturation: 1, brightness: 1, opacity: 0.5)
        let cg = try #require(warm.cgColor)
        let converted = [Color(cgColor: cg), Color(cg), Color(UIColor(cgColor: cg))]
        for sample in converted {
            #expect(sample.cgColor?.alpha == 0.5)
            #expect(sample.cgColor?.components == cg.components)
        }
        #expect(Set([warm, warm, asset]).count == 2)
        #expect(Set([Color.RGBColorSpace.sRGB, .sRGBLinear, .displayP3]).count == 3)
    }

    @Test func shorthandStylesResolveToTheirPaletteEntries() {
        let palette = [color(.white), color(.gray), color(.orange), color(.yellow), color(.pink),
                       color(.purple), color(.mint), color(.teal), color(.cyan), color(.indigo),
                       color(.brown), color(.clear)]
        let expected: [Color] = [.white, .gray, .orange, .yellow, .pink, .purple, .mint, .teal, .cyan, .indigo, .brown, .clear]
        #expect(palette.map { $0.cgColor.components } == expected.map { color($0).cgColor.components })
        let levels = [color(.primary), color(.tertiary), color(.quaternary), color(.quinary)]
        #expect(levels.map { $0.cgColor.alpha } == [1, 0.3, 0.18, 0.1])
        let materials = [color(.ultraThinMaterial), color(.thinMaterial), color(.regularMaterial),
                         color(.bar), color(.thickMaterial), color(.ultraThickMaterial)]
        #expect(materials.map { $0.cgColor.alpha } == [0.55, 0.7, 0.8, 0.85, 0.9, 0.95])
        #expect(color(Material.thick.materialActiveAppearance(.active)).cgColor.alpha == 0.9)
        #expect(color(HierarchicalShapeStyle.primary.materialActiveAppearance(.automatic)).cgColor.alpha == 1)
        #expect(color(.background).cgColor.alpha == 1)
        #expect(color(.separator).cgColor.alpha > 0)
        #expect(color(.opacity(0.5)).cgColor.alpha == 0.5)
        #expect(color(ForegroundStyle().opacity(0.25)).cgColor.alpha == 0.25)
        let foreground = color(.foreground).cgColor.components
        #expect(color(.shadow(.drop(radius: 2))).cgColor.components == foreground)
        #expect(color(.blendMode(.multiply)).cgColor.components == foreground)
    }

    private func tile<S: ShapeStyle>(_ style: S) -> some View {
        Rectangle().fill(style).frame(width: 50, height: 30)
    }

    @Test func gradientOverloadsInstallLayersOnEachTile() {
        let stops = Gradient(colors: [.blue, .yellow])
        let device = stops.colorSpace(.device)
        let perceptual = device.colorSpace(.perceptual)
        #expect(Set([device, perceptual]).count == 1)
        let hosted = Hosted(HStack {
            tile(.linearGradient(stops, startPoint: .leading, endPoint: .trailing))
            tile(.linearGradient(colors: [.blue, .yellow], startPoint: .top, endPoint: .bottom))
            tile(Color.indigo.gradient)
        })
        let layers = hosted.all(_ShapeHostView.self).compactMap(\.gradientLayer)
        #expect(layers.count == 3)
        #expect(layers.allSatisfy { $0.colors?.count == 2 })
    }

    @Test func fontResolutionTracksDynamicTypeAndCaseSelections() throws {
        var env = EnvironmentValues()
        let regular = env.fontResolutionContext
        #expect(regular == env.fontResolutionContext)
        env.dynamicTypeSize = .accessibility5
        let large = env.fontResolutionContext
        #expect(Set([regular, large]).count == 2)
        let system: (Font.TextStyle, Font.Design) -> Font = Font.system(_:design:)
        let face = system(.body, .monospaced).smallCaps().width(.expanded).leading(.loose)
        let resolved = face.resolve(in: regular)
        #expect(resolved.isSmallCaps && resolved.isMonospaced)
        #expect(resolved.width == .expanded && resolved.leading == .loose)
        #expect(Set([resolved, resolved]).count == 1)
        #expect(face.resolve(in: large).pointSize > resolved.pointSize)
        let lower = Font.default.lowercaseSmallCaps().resolve(in: regular)
        let upper = Font.default.uppercaseSmallCaps().resolve(in: regular)
        #expect(lower.isLowercaseSmallCaps && !lower.isUppercaseSmallCaps)
        #expect(upper.isUppercaseSmallCaps && !upper.isLowercaseSmallCaps)
        let fixed = Font.custom("MissingFont", fixedSize: 16).scaled(by: 1.5)
        #expect(fixed.resolve(in: large).pointSize == 24)
        let custom = Font.custom("MissingFont", size: 16)
        let relative = Font.custom("MissingFont", size: 16, relativeTo: .body)
        #expect(custom.resolve(in: regular).pointSize == relative.resolve(in: regular).pointSize)
        let styles: [Font.TextStyle] = [.headline, .title2, .caption, .body]
        let data = try JSONEncoder().encode(styles)
        let decoded = try JSONDecoder().decode([Font.TextStyle].self, from: data)
        #expect(styles == decoded)
    }

    @Test func imageVariantsPreserveLabelsAndTemplateRendering() throws {
        let named = Image("Signal", variableValue: 0.5, bundle: .main, label: Text("Half"))
        let decoration = Image(decorative: "Signal", variableValue: 0.5, bundle: .main)
        #expect(named.label == "Half")
        #expect(decoration.label == nil)
        let symbol = Image(systemName: "star", variableValue: 1)
            .interpolation(.high).antialiased(true).symbolRenderingMode(.monochrome).renderingMode(.template)
        let hosted = Hosted(symbol.resizable().frame(width: 36, height: 36))
        let imageView = try #require(hosted.all(UIImageView.self).first)
        #expect(imageView.frame.size == CGSize(width: 36, height: 36))
        #expect(imageView.image?.renderingMode == .alwaysTemplate)
    }
}
}
