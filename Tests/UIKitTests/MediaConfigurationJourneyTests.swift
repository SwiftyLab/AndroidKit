import Foundation
import Photos
import Testing
import UIKit

extension SharedStateTests {
    @MainActor @Suite struct MediaConfigurationJourneyTests {
        @Test func editingRequiresExplicitSupportForTheAdjustmentVersion() {
            let options = PHContentEditingInputRequestOptions()
            let edit = PHAdjustmentData(formatIdentifier: "example.crop", formatVersion: "1", data: Data([2, 6]))
            let future = PHAdjustmentData(formatIdentifier: "example.crop", formatVersion: "2", data: Data([3, 7]))
            #expect(!options.canHandleAdjustmentData(edit))
            options.canHandleAdjustmentData = { $0.formatIdentifier == "example.crop" && $0.formatVersion == "1" }
            #expect(options.canHandleAdjustmentData(edit))
            #expect(!options.canHandleAdjustmentData(future))
            #expect(!PHContentEditingInputRequestOptions().canHandleAdjustmentData(edit))
        }

        @Test func viewSymbolOverridesCanBeRemovedWithoutReplacingTheImage() throws {
            let plus = try #require(UIImage(systemName: "plus"))
            let icon = UIImageView(image: plus)
            let original = try #require(icon.layer.contents as? CGImage)
            icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 48)
            let larger = try #require(icon.layer.contents as? CGImage)
            #expect(larger.width > original.width)
            icon.preferredSymbolConfiguration = nil
            let restored = try #require(icon.layer.contents as? CGImage)
            #expect(restored.width == original.width && icon.image === plus)
        }
    }
}
