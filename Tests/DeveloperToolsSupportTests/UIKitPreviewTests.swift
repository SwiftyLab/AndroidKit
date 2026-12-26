// The previews in UIKitPreviews.swift never run, and the preview types come through UIKit.
import Testing
@testable import UIKit

@MainActor
@Suite struct UIKitPreviewTests {
    @Test func previewsNeverRun() {
        #expect(previewBodiesRun == 0)
    }

    @Test func traitsAndLayoutsCompile() {
        let traits: [PreviewTrait<Preview.ViewTraits>] = [
            .defaultLayout, .sizeThatFitsLayout, .fixedLayout(width: 1, height: 2), .fixedLayout(width: 1, height: 2, depth: 3),
            .portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight, .assistiveAccess,
            PreviewTrait(.sizeThatFitsLayout, .portrait),
        ]
        #expect(traits.count == 10)
        let layouts: [PreviewLayout] = [.device, .sizeThatFits, .fixed(width: 1, height: 2), .fixed3D(width: 1, height: 2, depth: 3)]
        #expect(layouts.count == 4)
    }

    @Test func registryThrowsUnavailable() {
        #expect(throws: PreviewUnavailable.self) { try BadgePreviewRegistry.makePreview() }
        #expect(BadgePreviewRegistry.fileID.hasSuffix("UIKitPreviews.swift"))
    }

    @Test func assetResourcesStillComeThroughUIKit() {
        let color = ColorResource(name: "Accent", bundle: .main)
        #expect(color.name == "Accent")
    }
}
