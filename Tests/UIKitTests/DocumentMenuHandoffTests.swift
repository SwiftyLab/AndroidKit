import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DocumentMenuHandoffTests {
        @MainActor private final class Delegate: NSObject, UIDocumentMenuDelegate {
            var events: [String] = []
            var picked: UIDocumentPickerViewController?

            func documentMenu(_ documentMenu: UIDocumentMenuViewController, didPickDocumentPicker picker: UIDocumentPickerViewController) {
                events.append("Browse")
                picked = picker
            }

            func documentMenuWasCancelled(_ documentMenu: UIDocumentMenuViewController) { events.append("Cancel") }
        }

        @Test func actionsBeforeAndAfterBrowseCloseTheMenuBeforeHandingOff() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 680))
            let root = UIViewController()
            window.rootViewController = root
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            window.layoutIfNeeded()
            let log = Delegate()
            let titles = ["Recent", "Browse", "New", "Cancel"]
            for title in titles {
                let menu = UIDocumentMenuViewController(documentTypes: ["public.plain-text"], in: .open)
                menu.delegate = log
                menu.addOption(withTitle: "New", image: nil, order: .last) { log.events.append("New") }
                menu.addOption(withTitle: "Recent", image: nil, order: .first) { log.events.append("Recent") }
                root.present(menu, animated: false)
                let sheet = try #require(menu.presentedViewController as? UIAlertController)
                sheet._transitionCoordinator?.completeTransition(true)
                #expect(sheet.actions.compactMap { $0.title } == titles)
                let action = try #require(sheet.actions.first { $0.title == title })
                sheet._perform(action)
                sheet._transitionCoordinator?.completeTransition(true)
                #expect(root.presentedViewController == nil)
                #expect(log.events.last == title)
            }
            #expect(log.events == titles)
            #expect(log.picked?.documentPickerMode == .open)
            let file = URL(fileURLWithPath: "/tmp/example.txt")
            let export = UIDocumentMenuViewController(url: file, in: .exportToService)
            #expect(export._makePicker().documentPickerMode == .exportToService)
        }

        @Test func rootEditorReceivesBrowserSelectionsAndImportsAtTheDestinationURL() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 680))
            let editor = UIDocumentViewController(document: nil)
            window.rootViewController = editor
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            window.layoutIfNeeded()
            editor.viewDidAppear(false)
            let browser = try #require(editor.presentedViewController as? UIDocumentBrowserViewController)
            let delegate = try #require(browser.delegate)
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let original = folder.appendingPathComponent("source.txt")
            let copy = folder.appendingPathComponent("import.txt")
            try Data("Example".utf8).write(to: original)
            try Data("Imported".utf8).write(to: copy)
            delegate.documentBrowser(browser, didPickDocumentsAt: [])
            #expect(editor.document == nil)
            delegate.documentBrowser(browser, didPickDocumentsAt: [original])
            browser._transitionCoordinator?.completeTransition(true)
            #expect(editor.document?.fileURL == original)
            #expect(editor.presentedViewController == nil)
            delegate.documentBrowser(browser, didImportDocumentAt: original, toDestinationURL: copy)
            #expect(editor.document?.fileURL == copy)
        }
    }
}
