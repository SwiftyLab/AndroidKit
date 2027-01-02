import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct DocumentControllerJourneyTests {
    @Test func importingNextToAnExistingDocumentPreservesBothVersions() throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let source = folder.appendingPathComponent("Notes.txt")
        let neighbour = folder.appendingPathComponent("Folder/Notes.txt")
        try files.createDirectory(at: neighbour.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        try Data("original".utf8).write(to: neighbour)
        try Data("draft".utf8).write(to: source)
        let browser = UIDocumentBrowserViewController(forOpeningFilesWithContentTypes: ["public.plain-text"])
        browser.browserUserInterfaceStyle = .dark
        browser.loadViewIfNeeded()
        #expect(browser.recentDocumentsContentTypes == ["public.plain-text"])
        #expect(browser.overrideUserInterfaceStyle == .dark)
        var imported: [URL] = []
        var failures: [any Error] = []
        for mode in [UIDocumentBrowserViewController.ImportMode.none, .copy, .move, .copy] {
            browser.importDocument(at: source, nextToDocumentAt: neighbour, mode: mode) { url, error in
                if let url { imported.append(url) }
                if let error { failures.append(error) }
            }
        }
        #expect(imported.map(\.lastPathComponent) == ["Notes.txt", "Notes 2.txt", "Notes 3.txt"])
        #expect(imported.first == source && !files.fileExists(atPath: source.path))
        #expect(failures.count == 1)
        #expect(try Data(contentsOf: neighbour) == Data("original".utf8))
        for url in imported.dropFirst() {
            #expect(try Data(contentsOf: url) == Data("draft".utf8))
        }
        let moved = try #require(imported.last)
        var renamed: URL?
        browser.renameDocument(at: moved, proposedName: "New/Notes") { url, _ in renamed = url }
        #expect(renamed?.lastPathComponent == "New-Notes.txt")
        #expect(!files.fileExists(atPath: moved.path))
    }

    @Test func replacingPopoverContentKeepsTheNavigationBarAnchor() throws {
        let previous = UIApplication._shared
        UIApplication._shared = UIApplication()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1024, height: 768))
        defer {
            window.isHidden = true
            UIApplication._shared = previous
        }
        let root = UIViewController()
        let send = UIBarButtonItem(barButtonSystemItem: .action, target: nil, action: nil)
        root.navigationItem.rightBarButtonItem = send
        let nav = UINavigationController(rootViewController: root)
        window.rootViewController = nav
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let first = UIViewController(), second = UIViewController()
        first.preferredContentSize = CGSize(width: 200, height: 160)
        let popover = UIPopoverController(contentViewController: first)
        #expect(popover.contentSize == first.preferredContentSize)
        popover.present(from: send, permittedArrowDirections: .up, animated: false)
        #expect(popover.isPopoverVisible && nav.presentedViewController === first)
        popover.contentSize = CGSize(width: 220, height: 180)
        popover.passthroughViews = [nav.navigationBar]
        popover.backgroundColor = .blue
        popover.layoutMargins = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
        let initial = try #require(first.popoverPresentationController)
        #expect(initial.barButtonItem === send && initial.passthroughViews?.first === nav.navigationBar)
        #expect(initial.backgroundColor == .blue && initial.popoverLayoutMargins == popover.layoutMargins)
        popover.contentViewController = second
        let replacement = try #require(second.popoverPresentationController)
        #expect(first.presentingViewController == nil && nav.presentedViewController === second)
        #expect(replacement.barButtonItem === send && replacement.permittedArrowDirections == .up)
        #expect(second.preferredContentSize == popover.contentSize)
        popover.dismiss(animated: false)
        #expect(!popover.isPopoverVisible && popover.arrowDirection == .unknown)
        #expect(nav.presentedViewController == nil)
    }

    @Test func shareSheetLoadsTheConfiguredItemsAndReturnsACancelledActivity() async throws {
        final class Review: UIActivity {
            let editor: UIViewController
            init(editor: UIViewController) {
                self.editor = editor
                super.init()
            }
            var items: [String] = []
            override var activityType: UIActivity.ActivityType? { .init("test.review") }
            override var activityTitle: String? { "Review" }
            override var activityViewController: UIViewController? { editor }
            override func canPerform(withActivityItems activityItems: [Any]) -> Bool { true }
            override func prepare(withActivityItems activityItems: [Any]) { items = activityItems.compactMap { $0 as? String } }
        }
        @MainActor func waitUntil(_ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(5)
            while !condition() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            try #require(condition())
        }
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        let review = Review(editor: UIViewController())
        let configuration = UIActivityItemsConfiguration(objects: ["draft" as NSString, "notes" as NSString])
        configuration.applicationActivitiesProvider = { [review] }
        let share = UIActivityViewController(activityItemsConfiguration: configuration)
        share.excludedActivityTypes = [.copyToPasteboard, .print]
        var completed: [Bool] = []
        var chosen: UIActivity.ActivityType?
        share.completionHandler = { chosen = $0; completed.append($1) }
        root.present(share, animated: false)
        try await waitUntil { share.presentedViewController?.isBeingPresented == false }
        let sheet = try #require(share.presentedViewController as? UIAlertController)
        #expect(!sheet.actions.contains { $0.title == "Copy" })
        let action = try #require(sheet.actions.first { $0.title == "Review" })
        sheet.dismiss(animated: false)
        action._handler?(action)
        try await waitUntil { review.editor.presentingViewController != nil && !review.editor.isBeingPresented }
        #expect(review.items == ["draft", "notes"])
        review.activityDidFinish(false)
        try await waitUntil { !completed.isEmpty }
        #expect(chosen == review.activityType && completed == [false])
        #expect(root.presentedViewController == nil && review.editor.presentingViewController == nil)
    }
}
}
