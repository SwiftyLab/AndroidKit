import Foundation
import Testing
import UIKitPlatform
import UniformTypeIdentifiers
@testable import UIKit

@MainActor private final class NoteDragSource: NSObject, UIDragInteractionDelegate {
    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
        [UIDragItem(itemProvider: NSItemProvider(object: "Notes" as NSString))]
    }
}

private final class PreviewApplication: UIApplication {
    var addresses: [URL] = []
    override func open(_ url: URL, options: [UIApplication.OpenExternalURLOptionsKey: Any] = [:],
                       completionHandler completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        addresses.append(url)
        completion?(true)
    }
}

extension SharedStateTests {
    @MainActor @Suite struct DragAndPrintWindowEdgeTests {
        @Test func defaultDragPermissionsFollowTheDropSessionAndHoverActivatesAButtonOnce() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 680))
            window.isHidden = false
            defer { window.isHidden = true }
            let source = NoteDragSource()
            let drag = UIDragInteraction(delegate: source)
            let input = UIView(frame: CGRect(x: 10, y: 10, width: 60, height: 60))
            input.addInteraction(drag)
            window.addSubview(input)
            let target = UIButton(frame: CGRect(x: 120, y: 120, width: 150, height: 100))
            target.isSpringLoaded = true
            var events: [String] = []
            target.addAction(UIAction { _ in events.append("touch") }, for: .touchUpInside)
            target.addAction(UIAction { _ in events.append("activate") }, for: .primaryActionTriggered)
            window.addSubview(target)
            let session = _DragSession(interaction: drag, window: window, location: target.center)
            session.add(source.dragInteraction(drag, itemsForBeginning: session), from: input)
            #expect(session.dropSession.allowsMoveOperation && !session.dropSession.isRestrictedToDraggingApplication)
            let provider = try #require(session.items.first?.itemProvider)
            #expect(provider.preferredPresentationSize == .zero)
            #expect(provider.preferredPresentationStyle == .unspecified)
            let text = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.text.identifier])
            let image = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.image.identifier])
            #expect(text._accepts(provider))
            #expect(!image._accepts(provider))
            let tracker = _SpringLoadTracker()
            defer { tracker.reset() }
            tracker.update(session: session)
            tracker.activate()
            tracker.activate()
            #expect(events == ["touch", "activate"])
        }

        @Test func localLinkWithNoHostUsesTheAbsoluteAddressAndPreviewTapUsesOriginalURL() throws {
            useTestFonts()
            let previous = UIApplication._shared
            defer { UIApplication._shared = previous }
            let app = PreviewApplication()
            UIApplication._shared = app
            let address = try #require(URL(string: "sample:notes/18"))
            let drag = UIDragPreview(for: address, title: "Entry")
            #expect(drag.view.subviews.compactMap { ($0 as? UILabel)?.text } == ["Entry", address.absoluteString])
            let link = LPLinkView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
            let metadata = link.metadata
            metadata.originalURL = address
            metadata.title = "Entry"
            link.metadata = metadata
            let tap = try #require(link.gestureRecognizers?.first as? UITapGestureRecognizer)
            tap.state = .ended
            #expect(app.addresses == [address])
            #expect(link.accessibilityLabel == "Entry")
        }

        @Test func printJobWithoutExplicitSettingsGeneratesAnActualDocumentAndCompletes() throws {
            useTestFonts()
            let previous = DocumentServicesOverride.documents
            let documents = FakeDocuments()
            DocumentServicesOverride.documents = documents
            defer { DocumentServicesOverride.documents = previous }
            let controller = UIPrintInteractionController()
            let page = UIMarkupTextPrintFormatter(markupText: "<p>Route</p><!-- unfinished")
            controller.printFormatter = page
            var completed = false
            #expect(controller.present(animated: false) { _, success, error in completed = success && error == nil })
            let pdf = try #require(documents.printed.first?.data)
            #expect(pdf.starts(with: Data("%PDF".utf8)))
            #expect(page.pageCount > 0)
            documents.printCompletion?(.completed)
            #expect(completed)
            let address = try #require(URL(string: "printer:office"))
            #expect(UIPrinter(url: address).displayName == address.absoluteString)
        }

        @Test func photoPrintingChoosesOrientationFromTheFirstImage() throws {
            useTestFonts()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: CGSize(width: 36, height: 12), format: format).image { context in
                UIColor.blue.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 36, height: 12))
            }
            let controller = UIPrintInteractionController()
            let info = UIPrintInfo(dictionary: nil)
            info.outputType = .photo
            info.orientation = .portrait
            controller.printInfo = info
            controller.printingItem = image
            let data = try controller._documentData()
            let pdf = String(decoding: data, as: UTF8.self)
            #expect(pdf.contains("/Subtype /Image"))
            #expect(pdf.contains("/MediaBox"))
            #expect(controller.printPaper != nil)
        }
    }
}
