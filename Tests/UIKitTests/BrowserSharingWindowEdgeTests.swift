import Foundation
import Testing
import UIKitPlatform
import UniformTypeIdentifiers
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct BrowserSharingWindowEdgeTests {
        private final class BrowserEvents: NSObject, UIDocumentBrowserViewControllerDelegate {
            var shared: [URL] = []
            weak var sheet: UIActivityViewController?
            var creating = false

            func documentBrowser(_ controller: UIDocumentBrowserViewController,
                                 applicationActivitiesForDocumentURLs documentURLs: [URL]) -> [UIActivity] {
                shared = documentURLs
                return []
            }

            func documentBrowser(_ controller: UIDocumentBrowserViewController, willPresent activityViewController: UIActivityViewController) {
                sheet = activityViewController
            }

            func documentBrowser(_ controller: UIDocumentBrowserViewController,
                                 didRequestDocumentCreationWithHandler importHandler: @escaping (URL?, UIDocumentBrowserViewController.ImportMode) -> Void) {
                creating = MainActor.assumeIsolated { controller.activeDocumentCreationIntent != nil }
                importHandler(nil, .none)
            }
        }

        @Test func documentCommandsFollowTheBrowserAndDoNotShareNeighboringFiles() throws {
            useTestFonts()
            let previous = UIApplication._shared
            let priorService = DocumentServicesOverride.documents
            let service = FakeDocuments()
            DocumentServicesOverride.documents = service
            UIApplication._shared = UIApplication()
            defer {
                UIApplication._shared = previous
                DocumentServicesOverride.documents = priorService
            }
            let directory = _DocumentPlatform.documentsDirectory
            let item = directory.appendingPathComponent(UUID().uuidString)
            try Data("Receipt".utf8).write(to: item, options: .withoutOverwriting)
            defer { try? FileManager.default.removeItem(at: item) }
            let browser = UIDocumentBrowserViewController(forOpeningFilesWithContentTypes: ["public.data", "sample.ledger"])
            #expect(browser.allowedContentTypes == ["public.data", "sample.ledger"])
            #expect(browser._accepts(item))
            #expect(!browser._accepts(directory.appendingPathComponent("Folder", isDirectory: true)))
            let folders = UIDocumentBrowserViewController(forOpeningFilesWithContentTypes: ["public.directory"])
            #expect(folders._accepts(directory.appendingPathComponent("Folder", isDirectory: true)))
            let all = UIDocumentBrowserViewController(forOpening: nil)
            #expect(all.allowedContentTypes == [UTType.item.identifier])
            let events = BrowserEvents()
            browser.delegate = events
            let include = UIDocumentBrowserAction(identifier: "read", localizedTitle: "Read", availability: .menu) { _ in }
            include.supportedContentTypes = []
            let exclude = UIDocumentBrowserAction(identifier: "open", localizedTitle: "Open Image", availability: .menu) { _ in }
            exclude.supportedContentTypes = ["sample.missing", UTType.image.identifier]
            browser.customActions = [include, exclude]
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 660))
            window.rootViewController = browser
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.rootViewController = nil }
            window.layoutIfNeeded()
            let create = UIDocumentViewController.LaunchOptions.createDocumentAction(withIntent: .default)
            create._perform(sender: browser)
            #expect(events.creating && browser.activeDocumentCreationIntent == nil)
            let list = browser._list
            let table = try #require(list.tableView)
            let index = try #require(list.urls.firstIndex { $0.lastPathComponent == item.lastPathComponent })
            let config = try #require(list.tableView(table, contextMenuConfigurationForRowAt: IndexPath(row: index, section: 0), point: .zero))
            let menu = try #require(config._actionProvider?([]))
            #expect(menu.children.map(\.title) == ["Read", "Rename", "Share", "Delete"])
            let share = try #require(menu.children.first { $0.title == "Share" } as? UIAction)
            share._perform(sender: table)
            #expect(events.shared.map(\.path) == [item.path])
            #expect(events.sheet != nil)
            #expect(service.sharedFiles.allSatisfy { $0.paths == [item.path] })
            browser.presentedViewController?._transitionCoordinator?.completeTransition(true)
            browser.dismiss(animated: false)
        }

        private final class PreviewEvents: NSObject, UIDocumentInteractionControllerDelegate {
            var events: [String] = []
            let presenter: UIViewController
            init(presenter: UIViewController) { self.presenter = presenter; super.init() }
            func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController { presenter }
            func documentInteractionControllerWillBeginPreview(_ controller: UIDocumentInteractionController) { events.append("preview") }
            func documentInteractionControllerDidEndPreview(_ controller: UIDocumentInteractionController) { events.append("close") }
            func documentInteractionControllerWillPresentOptionsMenu(_ controller: UIDocumentInteractionController) { events.append("share") }
            func documentInteractionControllerDidDismissOptionsMenu(_ controller: UIDocumentInteractionController) { events.append("done") }
        }

        @Test func documentGesturesPreviewAndShareThroughThePlatformAndFinishUponReturn() throws {
            useTestFonts()
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try Data("Notes".utf8).write(to: file, options: .withoutOverwriting)
            defer { try? FileManager.default.removeItem(at: file) }
            let previous = DocumentServicesOverride.documents
            let fake = FakeDocuments()
            DocumentServicesOverride.documents = fake
            defer { DocumentServicesOverride.documents = previous }
            let preview = UIDocumentInteractionController(url: file)
            let events = PreviewEvents(presenter: UIViewController())
            preview.delegate = events
            let source = UIView()
            let tap = try #require(preview.gestureRecognizers.first as? UITapGestureRecognizer)
            let hold = try #require(preview.gestureRecognizers.last as? UILongPressGestureRecognizer)
            source.addGestureRecognizer(tap)
            source.addGestureRecognizer(hold)
            tap.state = .ended
            #expect(fake.viewed.first?.path == file.path)
            #expect(fake.viewed.first?.mime == "application/octet-stream")
            func returnToApp() {
                NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
                NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
            }
            returnToApp()
            hold.state = .began
            hold.state = .ended
            #expect(fake.sharedFiles.first?.paths == [file.path])
            returnToApp()
            #expect(events.events == ["preview", "close", "share", "done"])
        }
    }
}

private final class UntitledExport: UIActivity {
    override func canPerform(withActivityItems activityItems: [Any]) -> Bool { activityItems.contains { $0 is UIImage } }
}

extension SharedStateTests.BrowserSharingWindowEdgeTests {
    @Test(arguments: ["Save to Photos", "Print", "More…"])
    func sharingImagesForwardsEachCommandAndReportsItsCompletion(_ choice: String) async throws {
        useTestFonts()
        let platform = FakeDocuments()
        let previous = DocumentServicesOverride.documents
        DocumentServicesOverride.documents = platform
        let printJob = UIPrintInteractionController.shared
        let previousItems = printJob.printingItems
        let previousRenderer = printJob.printPageRenderer
        let previousFormatter = printJob.printFormatter
        printJob.printPageRenderer = nil
        printJob.printFormatter = nil
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 720))
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
            printJob.printingItems = previousItems
            printJob.printPageRenderer = previousRenderer
            printJob.printFormatter = previousFormatter
            DocumentServicesOverride.documents = previous
        }
        let icon = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { renderer in
            UIColor.orange.setFill()
            renderer.fill(CGRect(x: 1, y: 1, width: 8, height: 8))
        }
        let share = UIActivityViewController(activityItems: ["Two samples", icon, icon], applicationActivities: [UntitledExport()])
        share.excludedActivityTypes = [.copyToPasteboard]
        var result: [Bool] = []
        var type: UIActivity.ActivityType?
        share.completionWithItemsHandler = { selected, completed, _, _ in
            type = selected
            result.append(completed)
        }
        root.present(share, animated: false)
        share._transitionCoordinator?.completeTransition(true)
        let sheet = try #require(share.presentedViewController as? UIAlertController)
        sheet._transitionCoordinator?.completeTransition(true)
        #expect(!sheet.actions.contains { $0.title == "Copy" })
        #expect(sheet.actions.first?.title == "")
        let command = try #require(sheet.actions.first { $0.title == choice })
        sheet._perform(command)
        sheet._transitionCoordinator?.completeTransition(true)
        switch choice {
        case "Save to Photos":
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(platform.saved.count == 2)
            #expect(platform.saved.allSatisfy { $0.mime == "image/png" && !$0.video })
            #expect(type == .saveToCameraRoll)
        case "Print":
            #expect(result.isEmpty && platform.printed.count == 1)
            #expect(platform.printed.first?.data.starts(with: Data("%PDF".utf8)) == true)
            platform.printCompletion?(.completed)
            #expect(type == .print)
        default:
            let files = try #require(platform.sharedFiles.first)
            #expect(files.paths.count == 2 && files.text == "Two samples")
            #expect(result.isEmpty)
            let center = NotificationCenter.default
            center.post(name: UIApplication.willResignActiveNotification, object: nil)
            center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
            #expect(type == nil)
        }
        #expect(result == [true])
        #expect(root.presentedViewController == nil)
    }

    @Test func tappingTheEmptyChooserCoverReportsCancellation() throws {
        let share = UIActivityViewController(activityItems: [], applicationActivities: nil)
        var completion: [Bool] = []
        share.completionHandler = { _, completed in completion.append(completed) }
        let tap = try #require(share.view.gestureRecognizers?.first as? UITapGestureRecognizer)
        tap.state = .ended
        #expect(completion == [false])
    }
}

private final class FileExportActivity: UIActivity {
    override var activityTitle: String? { "Export document" }
    override func canPerform(withActivityItems activityItems: [Any]) -> Bool { !activityItems.isEmpty }
}

extension SharedStateTests.BrowserSharingWindowEdgeTests {
    @Test func sharingOnlyAFileOffersPrintingAccordingToItsContentsAndStillOffersCopy() throws {
        useTestFonts()
        let previous = DocumentServicesOverride.documents
        let service = FakeDocuments()
        DocumentServicesOverride.documents = service
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer {
            DocumentServicesOverride.documents = previous
            try? FileManager.default.removeItem(at: url)
        }
        for printable in [true, false] {
            let payload = printable ? "%PDF-1.7\n%%EOF" : "Unrecognized document"
            try Data(payload.utf8).write(to: url)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 720))
            let root = UIViewController()
            window.rootViewController = root
            window.isHidden = false
            defer {
                root.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
            }
            let share = UIActivityViewController(activityItems: [url], applicationActivities: [FileExportActivity()])
            root.present(share, animated: false)
            share._transitionCoordinator?.completeTransition(true)
            let sheet = try #require(share.presentedViewController as? UIAlertController)
            sheet._transitionCoordinator?.completeTransition(true)
            let commands = sheet.actions.compactMap(\.title)
            #expect(commands.contains("Export document"))
            #expect(commands.contains("Copy"))
            #expect(commands.contains("Print") == printable)
            #expect(!commands.contains("Save to Photos"))
        }
    }
}
