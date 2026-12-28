import DeveloperToolsSupport
import Foundation
import Testing

@MainActor
@Suite struct PreviewBuilderTests {
    @PreviewBodyBuilder<ImageResource>
    private func body(compact: Bool) -> ImageResource {
        if compact {
            ImageResource(name: "Small", bundle: .main)
        } else {
            ImageResource(name: "Large", bundle: .main)
        }
        ImageResource(name: "Fallback", bundle: .main)
    }

    @PreviewMacroBodyBuilder<ImageResource>
    private func macroBody(compact: Bool) -> ImageResource {
        if compact {
            ImageResource(name: "Small", bundle: .main)
        } else {
            ImageResource(name: "Large", bundle: .main)
        }
        ImageResource(name: "Fallback", bundle: .main)
    }

    @Test func bothBuildersSelectTheFirstResourceAndPreserveItsCacheKey() {
        typealias Body = PreviewBodyBuilder<ImageResource>
        typealias Macro = PreviewMacroBodyBuilder<ImageResource>
        let cache = [body(compact: true): 16, body(compact: false): 32]
        for compact in [true, false] {
            let resource = body(compact: compact)
            let macro = macroBody(compact: compact)
            #expect(resource.name == (compact ? "Small" : "Large"))
            #expect(cache[macro] == (compact ? 16 : 32))
            #expect(macro.hashValue == resource.hashValue)
            #expect(Body.buildOptional(Body.buildLimitedAvailability(resource)) == macro)
            #expect(Macro.buildOptional(Macro.buildLimitedAvailability(macro)) == resource)
        }
    }

    @available(*, deprecated)
    @Test func registryCanSupplyAnEmptyPreviewWhenCreationIsUnavailable() {
        let fallback: Preview? = (try? BadgePreviewRegistry.makePreview()) ?? BadgePreviewRegistry.preview
        #expect(fallback != nil)
    }
}
