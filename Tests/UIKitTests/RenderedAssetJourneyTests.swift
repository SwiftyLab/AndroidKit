import Foundation
import CoreImage
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct RenderedAssetJourneyTests {
        @Test func bitmapAndPathRenderingRestoreTheOuterContext() throws {
            let rect = CGRect(x: 0, y: 0, width: 24, height: 16)
            let format = UIGraphicsImageRendererFormat(for: UITraitCollection(displayScale: 1))
            #expect(!format.supportsHighDynamicRange)
            #expect(UIGraphicsRendererFormat.preferred().bounds == UIGraphicsRendererFormat.default().bounds)
            #expect(UIGraphicsRenderer().allowsImageOutput && UIGraphicsImageRenderer().format.bounds.isEmpty)
            #expect(UIGraphicsRenderer.rendererContextClass() == UIGraphicsRendererContext.self)
            let path = try #require(UIBezierPath(coder: NSCoder()))
            let arc = UIBezierPath(arcCenter: CGPoint(x: 6, y: 6), radius: 3, startAngle: 0, endAngle: .pi, clockwise: true)
            path.cgPath = arc.cgPath
            path.addQuadCurve(to: CGPoint(x: 10, y: 10), controlPoint: CGPoint(x: 6, y: 12))
            path.addCurve(to: .zero, controlPoint1: CGPoint(x: 4, y: 6), controlPoint2: CGPoint(x: 2, y: 6))
            #expect(path.currentPoint == .zero && !path.reversing().isEmpty)
            path.setLineDash([2, 3], count: 2, phase: 1)
            var dashes: [CGFloat] = [0, 0]
            var count = 0
            var phase: CGFloat = 0
            path.getLineDash(&dashes, count: &count, phase: &phase)
            #expect(dashes == [2, 3] && count == 2 && phase == 1)
            UIGraphicsBeginImageContext(rect.size)
            defer { UIGraphicsEndImageContext() }
            let outer = try #require(UIGraphicsGetCurrentContext())
            UIRectClip(rect)
            UIColor.red.setFill()
            UIRectFillUsingBlendMode(rect, .copy)
            UIRectFrame(rect)
            UIRectFrameUsingBlendMode(rect, .normal)
            path.fill(with: .normal, alpha: 0.4)
            path.stroke(with: .normal, alpha: 0.8)
            var order: [String] = []
            try UIGraphicsRenderer(bounds: rect).runDrawingActions({ context in
                #expect(UIGraphicsGetCurrentContext() === context.cgContext)
                context.clip(to: rect)
                context.fill(rect, blendMode: .copy)
                context.stroke(rect)
                context.stroke(rect, blendMode: .normal)
                order.append("drawing")
            }, completionActions: { _ in
                #expect(UIGraphicsGetCurrentContext() === outer)
                order.append("complete")
            })
            #expect(order == ["drawing", "complete"])
            let image = try #require(UIGraphicsGetImageFromCurrentImageContext())
            let rendered = UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
                image.draw(at: .zero, blendMode: .normal, alpha: 1)
                image.draw(in: rect, blendMode: .normal, alpha: 0.5)
                image.drawAsPattern(in: rect)
                #expect(context.currentImage.size == rect.size)
            }
            #expect(rendered.pngData() != nil && rendered.size == rect.size)
            path.removeAllPoints()
            #expect(path.isEmpty)
        }

        @Test func editingAnImagePreservesItsSourceAndAnimationFrames() async throws {
            let size = CGSize(width: 16, height: 16)
            let source = UIGraphicsImageRenderer(size: size).image { $0.fill(CGRect(origin: .zero, size: size)) }
            let flip = source.withHorizontallyFlippedOrientation()
            #expect(flip.imageOrientation == .upMirrored && source.imageOrientation == .up)
            let animation = try #require(UIImage.animatedImage(with: [source, flip], duration: 0.75))
            #expect(animation.images?.last === flip && animation.duration == 0.75)
            let stretch = source.stretchableImage(withLeftCapWidth: 2, topCapHeight: 3)
            #expect(stretch.leftCapWidth == 2 && stretch.topCapHeight == 3 && stretch.resizingMode == .stretch)
            let insets = UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
            let aligned = stretch.withAlignmentRectInsets(insets)
            #expect(UIEdgeInsetsEqualToEdgeInsets(aligned.alignmentRectInsets, insets))
            #expect(source.alignmentRectInsets == .zero && source.preferredPresentationSizeForItemProvider == size)
            #expect(!source.flipsForRightToLeftLayoutDirection && source.imageFlippedForRightToLeftLayoutDirection() === source)
            #expect(!source.isHighDynamicRange && source.imageRestrictedToStandardDynamicRange() === source)
            let marked = source.withBaselineOffset(fromBottom: 3)
            #expect(marked.baselineOffsetFromBottom == 3 && marked.imageWithoutBaseline().size == size)
            #expect(source.preparingForDisplay() === source && source.heicData() == nil)
            #expect(source.imageRendererFormat.scale == source.scale)
            #expect(Set([source, source]).count == 1)
            let bitmap = try #require(source.cgImage)
            let restored = UIImage(ciImage: CIImage(cgImage: bitmap), scale: source.scale, orientation: .down)
            #expect(restored.imageOrientation == .down && restored.size == size)
            let displaySize = await withCheckedContinuation { completion in
                source.prepareForDisplay { completion.resume(returning: $0?.size) }
            }
            let thumbSize = await withCheckedContinuation { completion in
                source.prepareThumbnail(of: CGSize(width: 8, height: 8)) { completion.resume(returning: $0?.size) }
            }
            #expect(displaySize == size && thumbSize == CGSize(width: 8, height: 8))
        }

        @Test func assetSelectionUsesConfigurationAndTraits() throws {
            let locale = Locale(identifier: "fr")
            let base = UIImage.Configuration(locale: locale)
            let traits = UITraitCollection(userInterfaceStyle: .dark)
            let dark = base.withTraitCollection(traits)
            let copy = try #require(dark.copy(with: nil) as? UIImage.Configuration)
            #expect(copy.locale == locale && copy.hash == dark.hash)
            #expect(copy.withLocale(nil).locale == nil && base.traitCollection == nil)
            let asset = try #require(UIImageAsset(coder: NSCoder()))
            let image = UIImage.add
            asset.register(image, with: dark)
            #expect(asset.image(with: dark).size == image.size)
            asset.unregisterImage(with: dark)
            asset.register(UIImage.remove, with: traits)
            #expect(asset.image(with: traits).imageAsset === asset)
            asset.unregister(imageWith: traits)
            #expect(UIImage.Configuration(coder: NSCoder()) != nil && UIImage(coder: NSCoder()) != nil)
            #expect(UIImage(systemName: "plus", compatibleWith: traits) != nil)
            #expect(UIImage(systemName: "plus", variableValue: 0.5, configuration: dark) != nil)
            #expect(UIImage.actions.size.width > 0 && UIImage.strokedCheckmark.size.width > 0)
            let missing = "missing-animated-swatch"
            #expect(UIImage(named: missing, in: nil, with: dark) == nil)
            #expect(UIImage(named: missing, in: nil, variableValue: 0.5, configuration: dark) == nil)
            #expect(UIImage.animatedImageNamed(missing, duration: 1) == nil)
            #expect(UIImage.animatedResizableImageNamed(missing, capInsets: .zero, duration: 1) == nil)
            #expect(UIImage.animatedResizableImageNamed(missing, capInsets: .zero, resizingMode: .tile, duration: 1) == nil)
        }

        @Test func strippingOverridesRestoresTheUnderlyingSymbolConfiguration() throws {
            typealias Config = UIImage.SymbolConfiguration
            let base = Config(pointSize: 16, weight: .bold, scale: .large)
            #expect(base.configurationWithoutScale().isEqual(to: Config(pointSize: 16, weight: .bold)))
            #expect(base.configurationWithoutWeight().configurationWithoutScale().isEqual(to: Config(pointSize: 16)))
            #expect(base.configurationWithoutPointSizeAndWeight().isEqual(to: Config(scale: .large)))
            let body = Config(textStyle: .body, scale: .small)
            #expect(body.configurationWithoutScale().isEqual(to: Config(textStyle: .body)))
            #expect(body.configurationWithoutTextStyle().isEqual(to: Config(scale: .small)))
            let decoded = try #require(Config(coder: NSCoder()))
            #expect(decoded.hash == Config.unspecified.hash && decoded.isEqual(to: Config.preferringMonochrome()))
            let options: [Config] = [.preferringMulticolor(), .init(font: .systemFont(ofSize: 12), scale: .medium),
                .init(hierarchicalColor: .red), .init(paletteColors: [.red, .white]),
                .init(colorRenderingMode: .gradient), .init(variableValueMode: .draw)]
            for option in options {
                let clone = try #require(option.copy(with: nil) as? Config)
                #expect(clone.isEqual(to: option) && clone.hash == option.hash)
            }
        }
    }
}
