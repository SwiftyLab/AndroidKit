import Foundation
import Testing
import UIKitPlatform
import UniformTypeIdentifiers
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DocumentBrowserImportTests {
        private final class BrowserDelegate: NSObject, UIDocumentBrowserViewControllerDelegate {
            var picks: [[URL]] = []
            var failed: [URL] = []
            func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentsAt documentURLs: [URL]) {
                picks.append(documentURLs)
            }
            func documentBrowser(_ controller: UIDocumentBrowserViewController, failedToImportDocumentAt documentURL: URL, error: (any Error)?) {
                failed.append(documentURL)
            }
        }

        @Test func pickingThenRenamingAndDeletingOnlyTheImportedDraft() throws {
            useTestFonts()
            let service = FakeDocuments()
            let previous = DocumentServicesOverride.documents
            DocumentServicesOverride.documents = service
            defer { DocumentServicesOverride.documents = previous }
            let folder = _DocumentPlatform.documentsDirectory
            let stem = "schedule-" + UUID().uuidString
            let old = folder.appendingPathComponent(stem + "-old.txt")
            let copied = folder.appendingPathComponent(stem + ".txt")
            let edited = folder.appendingPathComponent(stem + "-final.txt")
            let files = FileManager.default
            try Data("Earlier".utf8).write(to: old, options: .withoutOverwriting)
            defer { for url in [old, copied, edited] { try? files.removeItem(at: url) } }
            try files.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_600_000_000)], ofItemAtPath: old.path)
            let browser = UIDocumentBrowserViewController(forOpening: [.plainText])
            let log = BrowserDelegate()
            browser.delegate = log
            browser.allowsPickingMultipleItems = true
            browser.shouldShowFileExtensions = true
            var selected: [URL] = []
            let inspect = UIDocumentBrowserAction(identifier: "inspect", localizedTitle: "Inspect", availability: .menu) { selected = $0 }
            inspect.supportedContentTypes = [UTType.text.identifier]
            let printPhoto = UIDocumentBrowserAction(identifier: "photo", localizedTitle: "Photo", availability: .menu) { _ in
                Issue.record("An image-only action was offered for plain text")
            }
            printPhoto.supportedContentTypes = [UTType.image.identifier]
            browser.customActions = [inspect, printPhoto]
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
            window.rootViewController = browser
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            window.layoutIfNeeded()
            let list = browser._list
            let table = try #require(list.tableView)
            let browse = try #require(list.navigationItem.rightBarButtonItems?.first { $0.primaryAction?.title == "Browse" })
            browse.primaryAction?._perform(sender: browse)
            let request = try #require(service.opened.first)
            #expect(request.multiple && !request.folders)
            let scratch = URL(fileURLWithPath: request.directory)
            let source = scratch.appendingPathComponent(copied.lastPathComponent)
            let missing = scratch.appendingPathComponent("missing.txt")
            try Data("Departures".utf8).write(to: source)
            service.pending?(.picked([PickedFile(path: source.path, name: copied.lastPathComponent),
                                      PickedFile(path: missing.path, name: missing.lastPathComponent)]))
            #expect(log.failed.map(\.path) == [missing.path])
            #expect(log.picks.first?.map(\.path) == [copied.path])
            let index = try #require(list.urls.firstIndex { $0.path == copied.path })
            let earlier = try #require(list.urls.firstIndex { $0.path == old.path })
            #expect(index < earlier)
            let position = IndexPath(row: index, section: 0)
            let row = list.tableView(table, cellForRowAt: position)
            #expect(row.textLabel?.text == copied.lastPathComponent)
            list.tableView(table, didSelectRowAt: position)
            #expect(log.picks.count == 2)
            func menu(at path: IndexPath) throws -> [UIAction] {
                let config = try #require(list.tableView(table, contextMenuConfigurationForRowAt: path, point: .zero))
                let menu = try #require(config._actionProvider?([]))
                return menu.children.compactMap { $0 as? UIAction }
            }
            let entries = try menu(at: position)
            #expect(entries.map(\.title) == ["Inspect", "Rename", "Share", "Delete"])
            entries.first { $0.title == "Inspect" }?._perform(sender: row)
            #expect(selected.map(\.path) == [copied.path])
            entries.first { $0.title == "Rename" }?._perform(sender: row)
            let alert = try #require(list.presentedViewController as? UIAlertController)
            alert._transitionCoordinator?.completeTransition(true)
            let field = try #require(alert.textFields?.first)
            #expect(field.text == stem)
            field.text = stem + "-final"
            let confirm = try #require(alert.actions.first { $0.title == "Rename" })
            alert._perform(confirm)
            alert._transitionCoordinator?.completeTransition(true)
            let contents = try Data(contentsOf: edited)
            #expect(contents == Data("Departures".utf8))
            let editedRow = try #require(list.urls.firstIndex { $0.path == edited.path })
            let finalMenu = try menu(at: IndexPath(row: editedRow, section: 0))
            let remove = try #require(finalMenu.first { $0.title == "Delete" })
            #expect(remove.attributes.contains(.destructive))
            remove._perform(sender: row)
            #expect(!files.fileExists(atPath: edited.path) && files.fileExists(atPath: old.path))
        }
    }
}
