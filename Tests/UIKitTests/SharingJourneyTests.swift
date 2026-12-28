import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SharingJourneyTests {
        @Test func itemProviderResolvesTheChosenActivityAndSizesItsPreview() throws {
            let item = UIActivityItemProvider(placeholderItem: "City map")
            let custom = UIActivity()
            let sheet = UIActivityViewController(activityItems: [item], applicationActivities: [custom])
            let initial = item.activityViewControllerPlaceholderItem(sheet) as? String
            #expect(initial == "City map" && item.placeholderItem as? String == initial)
            item.start()
            #expect(item.isFinished && item.item as? String == initial)
            let result = item.activityViewController(sheet, itemForActivityType: .mail) as? String
            #expect(result == initial && item.activityType == .mail)
            #expect(item.activityViewController(sheet, subjectForActivityType: .mail).isEmpty)
            #expect(item.activityViewControllerLinkMetadata(sheet) == nil)
            #expect(UIActivity.activityCategory == .action && !custom.canPerform(withActivityItems: [item]))
            custom.prepare(withActivityItems: [item])
            custom.perform()
            #expect(custom.activityType == nil && custom.activityTitle == nil && custom.activityImage == nil)
            let empty = UIActivityItemsConfiguration()
            #expect(empty.itemProvidersForActivityItemsConfiguration.isEmpty)
            let preview = NSItemProvider(object: "Map preview" as NSString)
            preview.teamData = Data([4, 9])
            let config = UIActivityItemsConfiguration(itemProviders: [preview])
            config.previewProvider = { index, intent, size in
                guard index == 0 && intent == .thumbnail else { return nil }
                preview.preferredPresentationSize = size
                return preview
            }
            let size = CGSize(width: 100, height: 80)
            let thumbnail = try #require(config.activityItemsConfigurationPreviewForItem(at: 0, intent: .thumbnail,
                                                                                       suggestedSize: size))
            #expect(thumbnail.teamData == Data([4, 9]) && thumbnail.preferredPresentationSize == size)
            #expect(config.activityItemsConfigurationPreviewForItem(at: 0, intent: .fullSize, suggestedSize: size) == nil)
        }

        @Test func sharingAnAttributedCaptionAndAColorRoundTripsTheirPayloads() async throws {
            let caption = NSAttributedString(string: "Café", attributes: [.underlineStyle: 1])
            let textID = try #require(NSAttributedString.writableTypeIdentifiersForItemProvider.first)
            #expect(NSAttributedString.readableTypeIdentifiersForItemProvider.contains(textID))
            let textData: Data? = await withCheckedContinuation { continuation in
                caption.loadData(withTypeIdentifier: textID) { data, _ in continuation.resume(returning: data) }
            }
            let text = try NSAttributedString.object(withItemProviderData: #require(textData), typeIdentifier: textID)
            #expect(text.string == caption.string && text.attributes(at: 0, effectiveRange: nil).isEmpty)
            let color = UIColor(red: 0.5, green: 0.25, blue: 0.75, alpha: 0.5)
            let colorID = try #require(UIColor.writableTypeIdentifiersForItemProvider.first)
            #expect(UIColor.readableTypeIdentifiersForItemProvider.contains(colorID))
            let colorData: Data? = await withCheckedContinuation { continuation in
                color.loadData(withTypeIdentifier: colorID) { data, _ in continuation.resume(returning: data) }
            }
            let restored = try UIColor.object(withItemProviderData: #require(colorData), typeIdentifier: colorID)
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            restored.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            #expect(red == 0.5 && green == 0.25 && blue == 0.75 && alpha == 0.5)
            #expect(throws: (any Error).self) {
                try UIColor.object(withItemProviderData: Data("red".utf8), typeIdentifier: colorID)
            }
        }

        @Test func linkCardUpdatesFromURLToMetadataAndLaysOutItsTitle() throws {
            useTestFonts()
            let address = try #require(URL(string: "https://example.org/map"))
            let initial = LPLinkView(url: address)
            #expect(initial.metadata.originalURL == address && initial.metadata.url == address)
            let metadata = initial.metadata
            metadata.title = "City map"
            let fromArchive = try #require(LPLinkView(coder: NSCoder()))
            for card in [fromArchive, LPLinkView(frame: .zero), LPLinkView(metadata: metadata)] {
                card.metadata = metadata
                let size = card.sizeThatFits(CGSize(width: 240, height: 300))
                card.frame = CGRect(origin: .zero, size: size)
                card.layoutIfNeeded()
                #expect(size.width == 240 && size.height > 0 && card.intrinsicContentSize.height == size.height)
                #expect(card.accessibilityLabel == "City map, example.org")
                let labels = card.subviews.compactMap { $0 as? UILabel }
                #expect(labels.contains { $0.text == "City map" && $0.frame.width > 0 })
            }
        }

        @Test func restoringTheShareSheetRetainsTheDisabledModeAndRecoveryLink() throws {
            typealias Restriction = UIActivityViewController.CollaborationModeRestriction
            let initial = UIActivityViewController(nibName: nil, bundle: nil)
            #expect(initial.modalPresentationStyle == .overFullScreen && initial.modalTransitionStyle == .crossDissolve)
            let decoded = try #require(UIActivityViewController(coder: NSCoder()))
            #expect(decoded.excludedActivityTypes == nil)
            #expect(Restriction().disabledMode == .sendCopy && Restriction.supportsSecureCoding)
            #expect(Restriction(disabledMode: .collaborate).alertMessage == nil)
            let basic = Restriction(disabledMode: .sendCopy, alertTitle: "Private",
                                    alertMessage: "Restricted", alertDismissButtonTitle: "Close")
            #expect(basic.alertDismissButtonTitle == "Close" && basic.alertRecoverySuggestionButtonTitle == nil)
            let link = try #require(URL(string: "https://example.org/access"))
            let full = Restriction(disabledMode: .collaborate, alertTitle: "Read only", alertMessage: "Request access",
                                   alertDismissButtonTitle: "Later", alertRecoverySuggestionButtonTitle: "Request",
                                   alertRecoverySuggestionButtonLaunch: link)
            let encoder = NSKeyedArchiver(requiringSecureCoding: false)
            full.encode(with: encoder)
            encoder.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: encoder.encodedData)
            decoder.requiresSecureCoding = false
            defer { decoder.finishDecoding() }
            let restored = try #require(Restriction(coder: decoder))
            #expect(restored.disabledMode == .collaborate && restored.alertTitle == "Read only")
            #expect(restored.alertRecoverySuggestionButtonLaunchURL == link && restored.alertRecoverySuggestionButtonTitle == "Request")
            #expect(restored.alertMessage == "Request access" && restored.alertDismissButtonTitle == "Later")
        }

        @Test func restoringPasteSettingsKeepsAcceptedTypesAndControlSizing() throws {
            useTestFonts()
            let ids = NSAttributedString.readableTypeIdentifiersForItemProvider
            let encoder = NSKeyedArchiver(requiringSecureCoding: false)
            encoder.encode(ids, forKey: "acceptableTypeIdentifiers")
            encoder.encode(0, forKey: "displayMode")
            encoder.encode(7.0, forKey: "cornerRadius")
            encoder.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: encoder.encodedData)
            decoder.requiresSecureCoding = false
            defer { decoder.finishDecoding() }
            let settings = try #require(UIPasteConfiguration(coder: decoder))
            let appearance = try #require(UIPasteControl.Configuration(coder: decoder))
            #expect(settings.acceptableTypeIdentifiers == ids)
            let control = UIPasteControl(configuration: appearance)
            #expect(control.configuration.cornerRadius == 7)
            let decoded = try #require(UIPasteControl(coder: NSCoder()))
            #expect(decoded.sizeThatFits(CGSize(width: 200, height: 80)).height > 0)
        }
    }
}
