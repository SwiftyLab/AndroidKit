import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct DocumentAccessJourneyTests {
        @Test func revertUpdatesTheURLAndActivityAfterReadingFromDisk() async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
            try Data("note".utf8).write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            let document = UIDocument()
            document.disableEditing()
            #expect(document.documentState.contains(.editingDisabled))
            document.enableEditing()
            document.userInteractionNoLongerPermitted(forError: CocoaError(.fileReadUnknown))
            #expect(!document.documentState.contains(.editingDisabled))
            let success = await withCheckedContinuation { continuation in
                document.revert(toContentsOf: url) { continuation.resume(returning: $0) }
            }
            #expect(success && document.fileURL == url)
            #expect(document.fileModificationDate != nil && document.progress == nil)
            #expect(document.fileNameExtension(forType: nil, saveOperation: .forOverwriting) == "txt")
            let bytes = try document.contents(forType: "txt") as? Data
            #expect(bytes?.isEmpty == true)
            let manager = UndoManager()
            document.undoManager = manager
            #expect(document.undoManager === manager)
            let activity = NSUserActivity(activityType: "example.note")
            document.updateUserActivityState(activity)
            document.restoreUserActivityState(activity)
            #expect(activity.userInfo?[UIDocument.userActivityURLKey] as? String == url.absoluteString)
        }

        @Test func managedDocumentReportsUnavailableAdditionalStorage() {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let document = UIManagedDocument(fileURL: url)
            #expect(document.managedObjectContext.persistentStoreCoordinator == nil)
            #expect(document.managedObjectModel.entities.isEmpty)
            #expect(document.persistentStoreType(forFileType: "draft") == "SQLite")
            #expect(throws: CocoaError.self) { try document.additionalContent(for: url) }
            #expect(throws: CocoaError.self) { try document.readAdditionalContent(from: url) }
            #expect(throws: CocoaError.self) { try document.writeAdditionalContent(Data(), to: url, originalContentsURL: nil) }
            #expect(throws: CocoaError.self) { try document.contents(forType: "draft") }
        }

        @Test func launchingAnEditorCreatesAStandaloneBrowser() throws {
            let decoder = NSCoder()
            let editor = try #require(UIDocumentViewController(coder: decoder))
            let browser = editor.launchOptions.browserViewController
            #expect(browser.activeDocumentCreationIntent == nil && !browser.contentTypesForRecentDocuments.isEmpty)
            #expect(UIDocumentBrowserViewController(coder: decoder)?.activeDocumentCreationIntent == nil)
            #expect(UIDocumentBrowserViewController(nibName: nil, bundle: nil).contentTypesForRecentDocuments.count == 1)
            #expect(UIDocumentViewController(nibName: nil, bundle: nil).document == nil)
            editor.documentDidOpen()
            let action = UIDocumentBrowserAction(identifier: "archive", localizedTitle: "Archive", availability: .navigationBar) { _ in }
            #expect(action.identifier == "archive" && action.localizedTitle == "Archive" && action.availability == .navigationBar)
            #expect(UIDocumentBrowserAction().availability == .menu)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("editor.txt")
            let transition = browser.transitionController(forDocumentURL: url)
            #expect(transition.transitionDuration(using: nil) > 0)
            transition.animateTransition(using: _TransitionContext(sizeTransitionIn: UIWindow()))
            let properties = UIDocumentProperties()
            properties.metadata.title = "Editor"
            #expect(UIDocumentProperties(metadata: properties.metadata).metadata.title == "Editor")
            #expect(UIDocumentBrowserError.generic != UIDocumentBrowserError.noLocationAvailable)
        }

        @Test func exportPickersAndUnattachedFileMenus() {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("example.txt")
            let picker = UIDocumentPickerViewController(url: url, in: .exportToService)
            #expect(picker.documentPickerMode == .exportToService)
            #expect(UIDocumentPickerViewController(urls: [url], in: .moveToService).documentPickerMode == .moveToService)
            #expect(UIDocumentPickerViewController(nibName: nil, bundle: nil).documentPickerMode == .import)
            #expect(UIDocumentPickerViewController(coder: NSCoder())?.documentPickerMode == .import)
            let menu = UIDocumentMenuViewController(url: url, in: .exportToService)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
            window.rootViewController = menu
            defer { window.isHidden = true }
            UIView.performWithoutAnimation {
                window.isHidden = false
                menu.viewDidAppear(false)
            }
            #expect(menu.presentedViewController is UIAlertController)
            menu.dismiss(animated: false)
            #expect(UIDocumentMenuViewController(nibName: nil, bundle: nil).presentedViewController == nil)
            #expect(UIDocumentMenuViewController(coder: NSCoder()) != nil)
            let provider = UIDocumentPickerExtensionViewController()
            #expect(provider.providerIdentifier == (Bundle.main.bundleIdentifier ?? ""))
            provider.dismissGrantingAccess(to: nil)
            let controller = UIDocumentInteractionController()
            controller.uti = "public.plain-text"
            controller.name = "Note"
            #expect(controller.name == "Note" && controller.uti == "public.plain-text")
            #expect(controller.icons.count <= 1)
            let source = UIBarButtonItem()
            #expect(!controller.presentOpenInMenu(from: source, animated: false))
            #expect(!controller.presentOptionsMenu(from: source, animated: false))
            controller.dismissMenu(animated: false)
            controller.dismissPreview(animated: false)
        }
    }
}
