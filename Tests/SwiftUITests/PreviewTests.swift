// The previews in SwiftUIPreviews.swift never run, and the preview types are DeveloperToolsSupport's.
import Testing
@testable import SwiftUI

extension SwiftUISharedStateTests {
@MainActor @Suite struct PreviewTests {
    @Test func previewsNeverRun() {
        #expect(swiftUIPreviewBodiesRun == 0)
    }

    @Test func previewTypesComeFromDeveloperToolsSupport() {
        let trait: DeveloperToolsSupport.PreviewTrait<Preview.ViewTraits> = .sizeThatFitsLayout
        let layout: DeveloperToolsSupport.PreviewLayout = .sizeThatFits
        _ = (trait, layout)
    }
}
}
