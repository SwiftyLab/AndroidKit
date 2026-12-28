import UIKit
import UniformTypeIdentifiers

/// Exercise the app's actual window, trait environment, fonts and file services before handing it to the UI tests.
@MainActor
func testUIKitFlows(in window: UIWindow) async throws {
    let original = window.rootViewController
    defer { window.rootViewController = original }
    let catalog = UIViewController()
    window.rootViewController = catalog
    window.layoutIfNeeded()
    try testCard(in: catalog.view)
    try testLists(in: catalog.view)
    try testTypesetting(in: catalog.view)
    try testDeviceAPIs(in: catalog.view)
    try await testExport(in: catalog.view)
    try testControllers(in: window)
}

@MainActor
private func testCard(in host: UIView) throws {
    let card = UIView()
    host.addSubview(card)
    defer { card.removeFromSuperview() }
    card.translatesAutoresizingMaskIntoConstraints = false
    let width = card.widthAnchor.constraint(equalToConstant: 200)
    NSLayoutConstraint.activate([
        width, card.heightAnchor.constraint(equalToConstant: 80),
        card.centerXAnchor.constraint(equalTo: host.centerXAnchor),
        card.topAnchor.constraint(equalTo: host.topAnchor, constant: 60)
    ])
    host.layoutIfNeeded()
    let initial = card.frame
    width.constant = 240
    host.layoutIfNeeded()
    try check("UIKit.Layout", initial.width == 200 && card.frame.width == 240
              && card.frame.minX == initial.minX - 20 && card.frame.midX == host.bounds.midX)

    let badge = UIView(frame: CGRect(x: 12, y: 12, width: 56, height: 56))
    badge.backgroundColor = .red
    card.addSubview(badge)
    let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { badge.center.x += 100 }
    var completed: UIViewAnimatingPosition?
    animator.addCompletion { completed = $0 }
    animator.fractionComplete = 0.5
    let paused = animator.state == .active && !animator.isRunning
    animator.stopAnimation(false)
    animator.finishAnimation(at: .start)
    try check("UIKit.Animation", paused && completed == .start && badge.center.x == 40 && animator.state == .inactive)

    let save = UIAction(title: "Save") { action in
        if action.sender as? UIView === badge { action.state = .on }
    }
    let menu = UIMenu(title: "Actions", children: [save])
    save.performWithSender(badge, target: nil)
    let updated = menu.replacingChildren([])
    try check("UIKit.Menus", menu.selectedElements.first === save && save.sender == nil
              && updated.identifier == menu.identifier && updated.selectedElements.isEmpty)

    var events: [UIGestureRecognizer.State] = []
    let pan = UIPanGestureRecognizer { events.append($0.state) }
    badge.addGestureRecognizer(pan)
    pan.state = .began
    pan.setTranslation(CGPoint(x: 12, y: 8), in: card)
    pan.state = .changed
    let delta = pan.translation(in: card)
    pan.isEnabled = false
    badge.removeGestureRecognizer(pan)
    try check("UIKit.Gestures", events == [.began, .changed, .cancelled] && delta == CGPoint(x: 12, y: 8) && pan.view == nil)

    badge.isAccessibilityElement = true
    badge.accessibilityTraits = .button
    badge.accessibilityLabel = "Save workshop"
    badge.accessibilityActivateBlock = { [weak badge] in
        badge?.accessibilityTraits.insert(.selected)
        return true
    }
    card.accessibilityElements = [badge]
    let element = card.accessibilityElement(at: 0) as? UIView
    try check("UIKit.Accessibility", card.accessibilityElementCount() == 1 && element === badge
              && element?.accessibilityActivate() == true && badge.accessibilityTraits.contains(.selected)
              && UIAccessibility.convertToScreenCoordinates(badge.bounds, in: badge) == badge.convert(badge.bounds, to: nil))
}

@MainActor
private func testLists(in host: UIView) throws {
    let table = UITableView(frame: CGRect(x: 16, y: 50, width: 320, height: 210), style: .plain)
    table.rowHeight = 44
    table.register(UITableViewCell.self, forCellReuseIdentifier: "place")
    host.addSubview(table)
    defer { table.removeFromSuperview() }
    let places = UITableViewDiffableDataSource<String, Int>(tableView: table) { table, path, number in
        let cell = table.dequeueReusableCell(withIdentifier: "place", for: path)
        cell.textLabel?.text = "Studio \(number)"
        return cell
    }
    var items = NSDiffableDataSourceSnapshot<String, Int>()
    items.appendSections(["Nearby"])
    items.appendItems(Array(1...48))
    places.apply(items, animatingDifferences: false)
    host.layoutIfNeeded()
    items.deleteItems([2])
    items.moveItem(3, beforeItem: 1)
    places.apply(items, animatingDifferences: false)
    host.layoutIfNeeded()
    let first = IndexPath(row: 0, section: 0)
    try check("UIKit.Table", table.numberOfRows(inSection: 0) == 47 && places.itemIdentifier(for: first) == 3
              && table.cellForRow(at: first)?.textLabel?.text == "Studio 3")
    let last = IndexPath(row: 46, section: 0)
    table.scrollToRow(at: last, at: .bottom, animated: false)
    table.selectRow(at: last, animated: false, scrollPosition: .none)
    table.layoutIfNeeded()
    try check("UIKit.Scrolling", table.contentOffset.y > 0 && table.cellForRow(at: first) == nil
              && table.cellForRow(at: last)?.textLabel?.text == "Studio 48" && table.indexPathForSelectedRow == last)

    let layout = UICollectionViewFlowLayout()
    layout.itemSize = CGSize(width: 90, height: 64)
    let grid = UICollectionView(frame: CGRect(x: 16, y: 280, width: 320, height: 180), collectionViewLayout: layout)
    host.addSubview(grid)
    defer { grid.removeFromSuperview() }
    let registration = UICollectionView.CellRegistration<UICollectionViewCell, Int> { cell, _, item in cell.tag = item }
    let tiles = UICollectionViewDiffableDataSource<String, Int>(collectionView: grid) { grid, path, item in
        grid.dequeueConfiguredReusableCell(using: registration, for: path, item: item)
    }
    tiles.apply(places.snapshot(), animatingDifferences: false)
    host.layoutIfNeeded()
    grid.selectItem(at: first, animated: false, scrollPosition: [])
    try check("UIKit.Collection", grid.cellForItem(at: first)?.tag == 3 && tiles.indexPath(for: 48) == last
              && grid.indexPathsForSelectedItems == [first] && grid.contentSize.height > grid.bounds.height)
}

@MainActor
private func testTypesetting(in host: UIView) throws {
    let text = NSAttributedString(string: "Materials\n" + String(repeating: "Paper and ink ", count: 8),
                                  attributes: [.font: UIFont.systemFont(ofSize: 16)])
    let note = UITextView(frame: CGRect(x: 20, y: 50, width: 200, height: 260), textContainer: nil)
    host.addSubview(note)
    defer { note.removeFromSuperview() }
    note.attributedText = text
    note.layoutIfNeeded()
    let layout = note.layoutManager
    layout.ensureLayout(for: note.textContainer)
    let before = layout.usedRect(for: note.textContainer)
    note.textStorage.replaceCharacters(in: NSRange(location: 9, length: text.length - 9), with: "")
    layout.ensureLayout(for: note.textContainer)
    try check("UIKit.TextKit1", note.text == "Materials" && layout.numberOfGlyphs > 0
              && before.height > layout.usedRect(for: note.textContainer).height)

    let storage = NSTextContentStorage()
    storage.attributedString = text
    let manager = NSTextLayoutManager()
    let container = NSTextContainer(size: CGSize(width: 120, height: 0))
    manager.textContainer = container
    storage.addTextLayoutManager(manager)
    var frames: [CGRect] = []
    manager.enumerateTextLayoutFragments(from: nil, options: .ensuresLayout) { fragment in
        frames.append(fragment.layoutFragmentFrame)
        return true
    }
    container.size.width = 320
    manager.ensureLayout(for: storage.documentRange)
    try check("UIKit.TextKit2", frames.count == 2 && frames[0].maxY == frames[1].minY
              && manager.usageBoundsForTextContainer.height < frames[1].maxY)
}

private final class Receipt: UIDocument, @unchecked Sendable {
    var data = Data()
    override func contents(forType typeName: String) throws -> Any { data }
    override func load(fromContents contents: Any, ofType typeName: String?) throws {
        guard let bytes = contents as? Data else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }
}

@MainActor
private func testExport(in host: UIView) async throws {
    let stamp = UIView(frame: CGRect(x: 20, y: 50, width: 48, height: 48))
    stamp.backgroundColor = .red
    host.addSubview(stamp)
    defer { stamp.removeFromSuperview() }
    var drew = false
    let image = UIGraphicsImageRenderer(size: stamp.bounds.size).image { _ in
        drew = stamp.drawHierarchy(in: stamp.bounds, afterScreenUpdates: true)
    }
    let decoded = image.pngData().flatMap { UIImage(data: $0) }
    try check("UIKit.Drawing", drew && decoded?.cgImage?.width == image.cgImage?.width
              && decoded?.cgImage?.bitmap.pixels.prefix(4) == [255, 0, 0, 255])

    let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 120, height: 120)).pdfData { context in
        context.beginPage()
        image.draw(at: CGPoint(x: 10, y: 10))
        context.beginPage()
        ("One workshop" as NSString).draw(at: .zero, withAttributes: [.font: UIFont.systemFont(ofSize: 12)])
    }
    try check("UIKit.Printing", UIPrintInteractionController.isPrintingAvailable && UIPrintInteractionController.canPrint(pdf)
              && pdf.range(of: Data("/Count 2".utf8)) != nil && !UIPrintInteractionController.canPrint(Data()))

    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
    defer { try? FileManager.default.removeItem(at: url) }
    let writer = Receipt(fileURL: url)
    writer.data = pdf
    let saved = await withCheckedContinuation { continuation in
        writer.save(to: url, for: .forCreating) { continuation.resume(returning: $0) }
    }
    let closed = await withCheckedContinuation { continuation in
        writer.close { continuation.resume(returning: $0) }
    }
    let reader = Receipt(fileURL: url)
    let opened = await withCheckedContinuation { continuation in
        reader.open { continuation.resume(returning: $0) }
    }
    let finished = await withCheckedContinuation { continuation in
        reader.close { continuation.resume(returning: $0) }
    }
    let preview = UIDocumentInteractionController(url: url)
    try check("UIKit.Documents", saved && closed && opened && finished && reader.data == pdf
              && preview.uti == UTType.pdf.identifier && UIPrintInteractionController.canPrint(url))

    let provider = NSItemProvider()
    provider.registerDataRepresentation(for: .pdf) { complete in
        complete(pdf, nil)
        return nil
    }
    let share = UIActivityItemsConfiguration(itemProviders: [provider])
    share.metadataProvider = { $0 == .title ? "Workshop receipt" : nil }
    host.activityItemsConfiguration = share
    defer { host.activityItemsConfiguration = nil }
    let configuration = host.activityItemsConfiguration
    try check("UIKit.Sharing", configuration?.activityItemsConfigurationSupports(interaction: .share) == true
              && configuration?.activityItemsConfigurationMetadata(key: .title) as? String == "Workshop receipt")
    guard let exported = configuration?.itemProvidersForActivityItemsConfiguration.first else {
        throw CheckFailure(module: "UIKit.DragDrop")
    }
    let item = UIDragItem(itemProvider: exported)
    item.previewProvider = { UIDragPreview(view: stamp) }
    let payload: Data? = await withCheckedContinuation { continuation in
        item.itemProvider.loadDataRepresentation(for: .pdf) { data, _ in continuation.resume(returning: data) }
    }
    let lifted = UITargetedDragPreview(view: stamp)
    let target = UIDragPreviewTarget(container: host, center: CGPoint(x: 120, y: 180))
    let dropped = lifted.retargetedPreview(with: target)
    try check("UIKit.DragDrop", item.previewProvider?()?.view === stamp && payload == reader.data
              && lifted.target.center == stamp.center && dropped.target === target && dropped.view === stamp)
}

@MainActor
private func testControllers(in window: UIWindow) throws {
    let list = UIViewController()
    list.title = "Workshops"
    let nav = UINavigationController(rootViewController: list)
    let tabs = UITabBarController()
    let saved = UIViewController()
    tabs.viewControllers = [nav, saved]
    window.rootViewController = tabs
    window.layoutIfNeeded()
    let detail = UIViewController()
    detail.title = "Letterpress"
    nav.pushViewController(detail, animated: false)
    window.layoutIfNeeded()
    let pushed = nav.topViewController === detail && nav.navigationBar.topItem === detail.navigationItem
        && detail.view.window === window
    let popped = nav.popViewController(animated: false)
    try check("UIKit.Navigation", pushed && popped === detail && nav.topViewController === list && detail.parent == nil)

    tabs.selectedIndex = 1
    window.layoutIfNeeded()
    try check("UIKit.Containers", tabs.selectedViewController === saved && saved.view.window === window
              && nav.view.superview == nil && tabs.tabBar.selectedItem === saved.tabBarItem)
    let receipt = UIViewController()
    receipt.modalPresentationStyle = .fullScreen
    var presented = false
    tabs.present(receipt, animated: false) { presented = true }
    let visible = receipt.view.window === window && receipt.presentingViewController === tabs
    var dismissed = false
    receipt.dismiss(animated: false) { dismissed = true }
    try check("UIKit.Presentation", presented && visible && dismissed && tabs.presentedViewController == nil
              && tabs.view.window === window && receipt.view.window == nil)
}

@MainActor
private final class NavigationPolicy: NSObject, UIWebViewDelegate {
    var inspected: URL?

    func webView(_ webView: UIWebView, shouldStartLoadWith request: URLRequest,
                 navigationType: UIWebView.NavigationType) -> Bool {
        inspected = request.url
        return false
    }
}

@MainActor
private func testDeviceAPIs(in host: UIView) throws {
    let library = UIImagePickerController()
    library.sourceType = .photoLibrary
    let supported = UIImagePickerController.availableMediaTypes(for: library.sourceType) ?? []
    try check("UIKit.Media", UIImagePickerController.isSourceTypeAvailable(library.sourceType)
              && supported.contains(UTType.image.identifier) && supported.contains(UTType.movie.identifier)
              && library.mediaTypes == [UTType.image.identifier])

    // Schedule and immediately cancel one app-owned alarm. A delivered notification would require permission.
    let reminder = UILocalNotification()
    reminder.fireDate = Date(timeIntervalSinceNow: 3600)
    reminder.alertTitle = "Pack supplies"
    reminder.category = UUID().uuidString
    let app = UIApplication.shared
    app.scheduleLocalNotification(reminder)
    let pending = app.scheduledLocalNotifications?.first { $0.category == reminder.category }
    app.cancelLocalNotification(reminder)
    try check("UIKit.Notifications", pending?.alertTitle == reminder.alertTitle
              && app.scheduledLocalNotifications?.contains { $0.category == reminder.category } == false)

    // WebKit covers the successful navigation. Exercise UIKit's delegate veto before a load starts.
    let web = UIWebView(frame: host.bounds)
    host.addSubview(web)
    defer { web.removeFromSuperview() }
    let policy = NavigationPolicy()
    web.delegate = policy
    let url = URL(string: "about:blank")!
    web.loadRequest(URLRequest(url: url))
    try check("UIKit.Web", policy.inspected == url && !web.isLoading && web.request == nil)
}
