import Foundation
import LinkPresentation
import Testing
import UIKitPlatform
import UniformTypeIdentifiers
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SharingSceneFallbackTests {
        @Test func unregisteredContentKeepsItsBytesAndDoesNotInventAnExtension() async throws {
            let payload = Data([7, 3, 5, 0, 255])
            let opaque = NSItemProvider(item: payload, typeIdentifier: "org.example.opaque-attachment")
            opaque.suggestedName = "Ledger"
            let values = await withCheckedContinuation { ready in
                UIActivityViewController._load([opaque, NSItemProvider()]) { ready.resume(returning: $0) }
            }
            try #require(values.count == 1)
            let copy = try #require(values.first as? URL)
            let directory = copy.deletingLastPathComponent()
            try #require(copy.isFileURL && UUID(uuidString: directory.lastPathComponent) != nil)
            defer { try? FileManager.default.removeItem(at: directory) }
            #expect(copy.lastPathComponent == "Ledger")
            #expect(try Data(contentsOf: copy) == payload)
        }

        @Test func unknownShareModesRetainOtherSettingsWithoutEnablingArbitraryTypes() throws {
            let archive = NSKeyedArchiver(requiringSecureCoding: false)
            archive.encode(999, forKey: "displayMode")
            archive.encode(999, forKey: "disabledMode")
            archive.encode(5.0, forKey: "cornerRadius")
            archive.encode("unexpected", forKey: "acceptableTypeIdentifiers")
            archive.encode("Not available", forKey: "alertMessage")
            for key in ["alertTitle", "alertDismissButtonTitle", "alertRecoverySuggestionButtonTitle", "alertRecoverySuggestionButtonLaunchURL"] {
                archive.encode(nil as NSString?, forKey: key)
            }
            archive.finishEncoding()
            let reader = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            reader.requiresSecureCoding = false
            defer { reader.finishDecoding() }
            let restriction = try #require(UIActivityViewController.CollaborationModeRestriction(coder: reader))
            #expect(restriction.disabledMode == .sendCopy)
            #expect(restriction.alertMessage == "Not available" && restriction.alertTitle == nil)
            let settings = try #require(UIPasteConfiguration(coder: reader))
            let appearance = try #require(UIPasteControl.Configuration(coder: reader))
            #expect(settings.acceptableTypeIdentifiers.isEmpty)
            #expect(appearance.displayMode == .iconAndLabel && appearance.cornerRadius == 5)
            let text = NSItemProvider(object: "entry" as NSString)
            #expect(!settings._accepts(text))
            settings.addTypeIdentifiers(forAccepting: NSString.self)
            #expect(settings._accepts(text))
        }

        private final class PasteSink: UIView {
            var values: [String] = []
            override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { action == "paste:" }
            override func paste(_ sender: Any?) {
                if let value = UIPasteboard.general.string { values.append(value) }
            }
        }

        @Test func thePasteButtonRechecksTypeConformanceWhenItsRecipientChanges() throws {
            useTestFonts()
            let board = UIPasteboard.general
            let saved = board.items
            defer { board.items = saved }
            let address = "https://example.org/ledger"
            board.string = address
            let sink = PasteSink()
            let control = UIPasteControl(configuration: UIPasteControl.Configuration())
            let button = try #require(control.subviews.compactMap { $0 as? UIButton }.first)
            sink.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.png.identifier])
            control.target = sink
            #expect(!control.isEnabled && !button.isEnabled)
            sink.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.url.identifier])
            control.target = sink
            #expect(control.isEnabled && button.isEnabled)
            sink.pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
            control.target = sink
            var deliveries = 0
            control.addAction(UIAction { _ in deliveries += 1 }, for: .primaryActionTriggered)
            button.sendActions(for: .primaryActionTriggered)
            #expect(deliveries == 1 && sink.values == [address])
            control.target = nil
            button.sendActions(for: .primaryActionTriggered)
            #expect(!control.isEnabled && deliveries == 1)
        }

        @Test func replacingLinkMetadataDropsStaleArtworkAndRelayoutsThePreview() async throws {
            useTestFonts()
            let obsolete = LPLinkMetadata()
            let current = LPLinkMetadata()
            func provider(width: CGFloat, height: CGFloat) -> NSItemProvider {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { _ in }
                return NSItemProvider(object: image)
            }
            obsolete.title = "First"
            obsolete.imageProvider = provider(width: 10, height: 20)
            let card = LPLinkView(metadata: obsolete)
            current.title = "Latest"
            current.url = URL(string: "https://example.org/latest")
            current.imageProvider = provider(width: 20, height: 10)
            current.iconProvider = provider(width: 10, height: 10)
            card.metadata = current
            let images = card.subviews.compactMap { $0 as? UIImageView }
            try #require(images.count == 2)
            let deadline = Date().addingTimeInterval(10)
            while images.contains(where: { $0.image == nil }) && Date() < deadline {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            try #require(images.allSatisfy { $0.image != nil })
            let width: CGFloat = 200
            let size = card.sizeThatFits(CGSize(width: width, height: 400))
            card.frame = CGRect(origin: .zero, size: size)
            card.layoutIfNeeded()
            #expect(card.accessibilityLabel == "Latest, example.org")
            #expect(images[0].frame == CGRect(x: 0, y: 0, width: 200, height: 100))
            #expect(images[1].frame == CGRect(x: 12, y: 112, width: 32, height: 32))
            current.imageProvider = nil
            current.iconProvider = nil
            card.metadata = current
            card.layoutIfNeeded()
            #expect(images.allSatisfy { $0.image == nil })
            #expect(images[1].frame == .zero && card.intrinsicContentSize.height < size.height)
        }
    }
}
