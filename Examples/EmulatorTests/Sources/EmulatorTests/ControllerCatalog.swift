import Foundation
import UIKit
import UniformTypeIdentifiers

// A third-party configuration can return a different representation from NSObject.copy().
private final class ArchivedFontOptions: UIFontPickerViewController.Configuration {
    nonisolated override func copy() -> Any { NSDictionary() }
}

/// A file left at the expected directory path must not prevent the browser from
/// opening. Use only the fresh APK's empty home and never overwrite an existing item.
@MainActor
func testDocumentDirectoryRecovery() throws {
    let files = FileManager.default
    guard let documents = files.urls(for: .documentDirectory, in: .userDomainMask).first,
          documents.deletingLastPathComponent().standardizedFileURL.path == NSHomeDirectory(),
          !files.fileExists(atPath: documents.path) else { return }
    let marker = URL(fileURLWithPath: documents.path, isDirectory: false)
    try Data("pending".utf8).write(to: marker, options: .withoutOverwriting)
    let browser = UIDocumentBrowserViewController(forOpening: [.plainText])
    browser.loadViewIfNeeded()
    guard let navigation = browser.children.first as? UINavigationController,
          let list = navigation.topViewController as? UITableViewController else {
        throw CheckFailure(module: "Browser contents")
    }
    list.loadViewIfNeeded()
    try check("Unavailable document directory", list.tableView.numberOfRows(inSection: 0) == 0
              && (try Data(contentsOf: marker)) == Data("pending".utf8))
    try files.removeItem(at: marker)
    try files.createDirectory(at: documents, withIntermediateDirectories: false)
    let note = documents.appendingPathComponent("Review.txt")
    try Data("ready".utf8).write(to: note)
    defer { try? files.removeItem(at: note) }
    browser.viewWillAppear(false)
    try check("Document directory recovery", list.tableView.numberOfRows(inSection: 0) == 1)
}

@MainActor
func testUIKitControllers(in window: UIWindow) throws {
    let previous = window.rootViewController
    defer { window.rootViewController = previous }
    let root = UIViewController()
    try check("Focus before loading", root.preferredFocusEnvironments.isEmpty && !root.isViewLoaded)
    window.rootViewController = root
    window.layoutIfNeeded()
    try check("Focus after attaching", root.preferredFocusEnvironments.first === root.view)
    let alert = UIAlertController(title: "Add a note", message: nil, preferredStyle: .alert)
    alert.addTextField { $0.text = "Bring an apron" }
    let save = UIAlertAction(title: "Save", style: .default)
    alert.addAction(save)
    alert.preferredAction = save
    root.present(alert, animated: false)
    try check("Controllers.UIAlertController", alert.view.window === window && alert.preferredAction === save
              && alert.textFields?.first?.text == "Bring an apron")
    alert.dismiss(animated: false)
    try check("Controllers.UIViewController", root.presentedViewController == nil && root.view.window === window
              && alert.view.window == nil && alert.presentingViewController == nil)

    let results = UITableViewController(style: .plain)
    let search = UISearchController(searchResultsController: results)
    let container = UISearchContainerViewController(searchController: search)
    window.rootViewController = container
    window.layoutIfNeeded()
    try check("Controllers.UISearchContainerViewController", results.parent === container
              && search.searchBar.window === window && results.view.frame.minY == search.searchBar.frame.maxY)

    let grid = UICollectionViewController(collectionViewLayout: UICollectionViewFlowLayout())
    window.rootViewController = grid
    grid.setEditing(true, animated: false)
    let layout = UICollectionViewFlowLayout()
    grid.collectionView.setCollectionViewLayout(layout, animated: false)
    window.layoutIfNeeded()
    try check("Controllers.UICollectionViewController", grid.collectionView.delegate === grid
              && grid.collectionView.dataSource === grid && grid.collectionView.isEditing
              && grid.collectionViewLayout === layout && grid.collectionView.window === window)

    let pages = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
    let first = UIViewController(), next = UIViewController()
    pages.setViewControllers([first], direction: .forward, animated: false)
    window.rootViewController = pages
    window.layoutIfNeeded()
    pages.setViewControllers([next], direction: .forward, animated: false)
    try check("Controllers.UIPageViewController", pages.viewControllers == [next] && first.parent == nil
              && next.view.window === window)

    let split = UISplitViewController(style: .doubleColumn)
    let stack = UINavigationController(rootViewController: UIViewController())
    split.viewControllers = [stack, UIViewController()]
    window.rootViewController = split
    window.layoutIfNeeded()
    split.setViewController(first, for: .secondary)
    let opened = split.isCollapsed && stack.topViewController === first
    split.hide(.secondary)
    try check("Controllers.UISplitViewController", opened && stack.viewControllers.count == 1 && split.isShowing(.primary))

    let arrangement = UIArrangementViewController()
    let child = UIViewController()
    arrangement.setViewController(child, for: .primary)
    window.rootViewController = arrangement
    window.layoutIfNeeded()
    let mounted = child.view.window === window && arrangement.placement(for: child) == .primary
    arrangement.setViewController(nil, for: .primary)
    try check("Controllers.UIArrangementViewController", mounted && child.parent == nil && child.view.window == nil)
    try testEditingControllers()
    try testDocumentControllers()
}

// Exercise the system activity hosts without opening a system chooser or requesting permission.
@MainActor
private func testDocumentControllers() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("Materials.txt")
    let file = UIDocument(fileURL: url)
    let editor = UIDocumentViewController(document: file)
    editor.loadViewIfNeeded()
    try check("Controllers.UIDocumentViewController", editor.navigationItem.title == file.localizedName
              && editor.navigationItem.style == .editor && editor.document === file)

    let browser = UIDocumentBrowserViewController(forOpening: [.plainText])
    browser.browserUserInterfaceStyle = .dark
    browser.loadViewIfNeeded()
    try check("Controllers.UIDocumentBrowserViewController", browser.allowedContentTypes == [UTType.plainText.identifier]
              && browser.overrideUserInterfaceStyle == .dark)
    let menu = UIDocumentMenuViewController(documentTypes: browser.allowedContentTypes, in: .import)
    var invoked = false
    menu.addOption(withTitle: "New note", image: nil, order: .first) { invoked = true }
    menu.loadViewIfNeeded()
    try check("Controllers.UIDocumentMenuViewController", !invoked && menu.modalPresentationStyle == .overFullScreen
              && menu.view.bounds.size == UIScreen.main.bounds.size)
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.plainText], asCopy: true)
    picker.allowsMultipleSelection = true
    picker.loadViewIfNeeded()
    try check("Controllers.UIDocumentPickerViewController", picker.documentPickerMode == .import
              && picker.allowsMultipleSelection && picker.modalTransitionStyle == .crossDissolve)
    let provider = UIDocumentPickerExtensionViewController()
    provider.prepareForPresentation(in: picker.documentPickerMode)
    try check("Controllers.UIDocumentPickerExtensionViewController", provider.documentPickerMode == .import
              && provider.originalURL == nil && provider.validTypes == nil && provider.documentStorageURL == nil)

    let cloud = UICloudSharingController()
    cloud.availablePermissions = [.allowPrivate, .allowReadOnly]
    let item = cloud.activityItemSource()
    let sheet = UIActivityViewController(activityItems: [item], applicationActivities: nil)
    sheet.excludedActivityTypes = [.print]
    sheet.loadViewIfNeeded()
    try check("Controllers.UIActivityViewController", sheet.excludedActivityTypes == [.print] && sheet.view.window == nil)
    try check("Controllers.UICloudSharingController", cloud.availablePermissions.contains(.allowPrivate)
              && item.activityViewController(sheet, itemForActivityType: .copyToPasteboard) == nil)
}

@MainActor
private func testEditingControllers() throws {
    let colors = UIColorPickerViewController()
    colors.supportsAlpha = false
    colors.loadViewIfNeeded()
    colors.selectedColor = .red
    try check("Controllers.UIColorPickerViewController", !colors.supportsAlpha && colors.selectedColor == .red
              && colors.title == "Colors")
    let options = UIFontPickerViewController.Configuration()
    options.includeFaces = true
    let fonts = UIFontPickerViewController(configuration: options)
    options.includeFaces = false
    fonts.loadViewIfNeeded()
    let descriptor = UIFont.systemFont(ofSize: 18).fontDescriptor
    fonts.selectedFontDescriptor = descriptor
    try check("Controllers.UIFontPickerViewController", fonts.configuration.includeFaces && fonts.selectedFontDescriptor === descriptor)
    let archived = ArchivedFontOptions()
    archived.displayUsingSystemFont = true
    let fallback = UIFontPickerViewController(configuration: archived)
    fallback.loadViewIfNeeded()
    try check("Font options fallback", fallback.configuration === archived && fallback.configuration.displayUsingSystemFont)
    let panel = UITextFormattingViewController()
    panel.loadViewIfNeeded()
    try check("Controllers.UITextFormattingViewController", panel.configuration.groups.count > 3 && !panel.view.subviews.isEmpty)
    let keyboard = UIInputViewController()
    keyboard.loadViewIfNeeded()
    try check("Controllers.UIInputViewController", keyboard.view is UIInputView && !keyboard.hasFullAccess)
    let dictionary = UIReferenceLibraryViewController(term: "Kiln")
    let labels = dictionary.view.subviews.compactMap { ($0 as? UILabel)?.text }
    try check("Controllers.UIReferenceLibraryViewController", labels.contains("Kiln")
              && !UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: "Kiln"))
    let picker = UIImagePickerController()
    picker.mediaTypes = [UTType.movie.identifier]
    picker.loadViewIfNeeded()
    try check("Controllers.UIImagePickerController", picker.isNavigationBarHidden && picker.mediaTypes == [UTType.movie.identifier]
              && picker.modalPresentationStyle == .overFullScreen)
    let editor = UIVideoEditorController()
    editor.videoPath = "clip.mov"
    editor.loadViewIfNeeded()
    try check("Controllers.UIVideoEditorController", !UIVideoEditorController.canEditVideo(atPath: editor.videoPath)
              && editor.videoQuality == .typeMedium)
}
