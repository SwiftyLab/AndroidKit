import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TraitArchiveJourneyTests {
        private enum Scale: UITraitDefinition { static var defaultValue: CGFloat? { nil } }
        private enum Score: UITraitDefinition { static var defaultValue: Double { 0 } }
        private enum Limit: UITraitDefinition { static var defaultValue: Double? { nil } }
        private enum Page: UITraitDefinition { static var defaultValue: Int { 0 } }
        private enum Selection: UITraitDefinition { static var defaultValue: Int? { nil } }
        private enum Weight: UITraitDefinition { static var defaultValue: UIFont.Weight { .regular } }
        private enum Rate: UITraitDefinition {
            enum Speed: Double { case normal = 1, fast = 2 }
            static var defaultValue: Speed { .normal }
        }

        @Test func environmentMergesAndOverridesRetainIndependentDisplaySettings() {
            let language = Locale.Language(identifier: "fr")
            let input: [UITraitCollection] = [
                .init(displayScale: 2), .init(accessibilityContrast: .high), .init(activeAppearance: .active),
                .init(displayGamut: .P3), .init(forceTouchCapability: .available), .init(hdrHeadroomUsageLimit: .active),
                .init(imageDynamicRange: .high), .init(legibilityWeight: .bold), .init(listEnvironment: .grouped),
                .init(sceneCaptureState: .active), .init(tabAccessoryEnvironment: .inline), .init(toolbarItemPresentationSize: .large),
                .init(resolvesNaturalAlignmentWithBaseWritingDirection: true), .init(systemPrefersReducedResourceUsage: true),
                .init(typesettingLanguage: language)
            ]
            let traits = UITraitCollection(traitsFrom: input)
            #expect(traits.activeAppearance == .active && traits.displayGamut == .P3 && traits.forceTouchCapability == .available)
            #expect(traits.hdrHeadroomUsageLimit == .active && traits.imageDynamicRange == .high)
            #expect(traits.listEnvironment == .grouped && traits.navigationTitleAlignment == .automatic)
            #expect(traits.sceneCaptureState == .active && traits.splitViewControllerLayoutEnvironment == .none)
            #expect(traits.toolbarItemPresentationSize == .large && traits.tabAccessoryEnvironment == .inline)
            #expect(traits.resolvesNaturalAlignmentWithBaseWritingDirection && traits.systemPrefersReducedResourceUsage)
            #expect(traits.typesettingLanguage == language && traits.verticalBarEdge == .unspecified)
            #expect(traits.imageConfiguration.traitCollection == traits)
            #expect(Set([traits, UITraitCollection(traitsFrom: input.reversed().map { $0 })]).count == 1)
            #expect(UITraitCollection.systemTraitsAffectingColorAppearance.contains { $0 == UITraitTheme.self })
            #expect(UITraitCollection.systemTraitsAffectingImageLookup.contains { $0 == UITraitDisplayScale.self })
            #expect(UITraitCollection.systemTraitsAffectingVerticalBarEdge.contains { $0 == UITraitUserInterfaceIdiom.self })
            let local = traits.modifyingTraits { settings in
                settings.theme = .material
                #expect(settings.theme == .material)
            }
            #expect(local.theme == .material && UITraitTheme.name == "theme")
            #expect(UITraitTheme.identifier == "AndroidKit.Theme")
        }

        @Test func replacingTypedTraitsKeepsTheOriginalCollectionImmutable() {
            let base = UITraitCollection()
            let layout = base.replacing(UITraitDisplayScale.self, value: 2)
                .replacing(UITraitSystemPrefersReducedResourceUsage.self, value: true)
                .replacing(UITraitUserInterfaceStyle.self, value: .dark)
                .replacing(UITraitPreferredContentSizeCategory.self, value: .extraLarge)
            let custom = layout.replacing(Scale.self, value: 1.25).replacing(Score.self, value: 7.5)
                .replacing(Limit.self, value: 9.5).replacing(Page.self, value: 2)
                .replacing(Selection.self, value: 3).replacing(Rate.self, value: .fast)
                .replacing(Weight.self, value: .bold).replacing(UITraitTheme.self, value: .material)
            #expect(custom[UITraitDisplayScale.self] == 2 && custom[UITraitSystemPrefersReducedResourceUsage.self])
            #expect(custom[UITraitUserInterfaceStyle.self] == .dark)
            #expect(custom[UITraitPreferredContentSizeCategory.self] == .extraLarge)
            #expect(custom[Scale.self] == 1.25 && custom[Score.self] == 7.5 && custom[Limit.self] == 9.5)
            #expect(custom[Page.self] == 2 && custom[Selection.self] == 3)
            #expect(custom[Rate.self] == .fast && custom[Weight.self] == .bold)
            #expect(base[Page.self] == 0 && layout[Selection.self] == nil && base.displayScale == 0)
        }

        @Test func archiveRestoresLayoutGeometryAndDefaultControllerSettings() throws {
            let rect = CGRect(x: -8, y: 0.5, width: 320, height: 180)
            let vector = CGVector(dx: 9, dy: -3)
            let transform = CGAffineTransform(translationX: 22, y: -4)
            let insets = NSDirectionalEdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)
            let offset = UIOffset(horizontal: 11, vertical: -4)
            let encoder = NSKeyedArchiver(requiringSecureCoding: false)
            encoder.encode(NSCoder.string(for: rect), forKey: "rect")
            encoder.encode(NSCoder.string(for: rect.origin), forKey: "origin")
            encoder.encode(NSCoder.string(for: rect.size), forKey: "size")
            encoder.encode(vector, forKey: "vector")
            encoder.encode(transform, forKey: "transform")
            encoder.encode(insets, forKey: "insets")
            encoder.encode(offset, forKey: "offset")
            encoder.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: encoder.encodedData)
            defer { decoder.finishDecoding() }
            #expect(decoder.decodeCGPoint(forKey: "origin") == rect.origin)
            #expect(decoder.decodeCGSize(forKey: "size") == rect.size)
            #expect(decoder.decodeCGRect(forKey: "rect") == rect)
            #expect(decoder.decodeCGVector(forKey: "vector") == vector)
            #expect(decoder.decodeCGAffineTransform(forKey: "transform") == transform)
            #expect(decoder.decodeDirectionalEdgeInsets(forKey: "insets") == insets)
            #expect(decoder.decodeUIOffset(forKey: "offset") == offset)
            let json = JSONEncoder()
            #expect(try JSONDecoder().decode(NSDirectionalEdgeInsets.self, from: json.encode(insets)) == insets)
            #expect(try JSONDecoder().decode(UIOffset.self, from: json.encode(offset)) == offset)
            #expect(UITraitCollection(coder: decoder) == UITraitCollection())
            #expect(NSParagraphStyle(coder: decoder) == NSParagraphStyle.default)
            #expect(NSShadow(coder: decoder)?.shadowOffset == .zero)
            let restored = try #require(UICollectionViewController(coder: decoder))
            #expect(restored.collectionViewLayout is UICollectionViewFlowLayout)
        }
    }
}
