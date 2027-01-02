import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct ListControllerJourneyTests {
    private final class Folders: UITableViewController {
        var visited: [Int] = []
        override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 30 }
        override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = tableView.dequeueReusableCell(withIdentifier: "folder", for: indexPath)
            cell.textLabel?.text = "Folder \(indexPath.row)"
            return cell
        }
        override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
            visited.append(indexPath.row)
            let contents = Documents(collectionViewLayout: UICollectionViewFlowLayout())
            contents.title = "Folder \(indexPath.row)"
            navigationController?.pushViewController(contents, animated: false)
        }
    }

    private final class Documents: UICollectionViewController {
        override func viewDidLoad() {
            super.viewDidLoad()
            collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "document")
        }
        override func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 40 }
        override func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "document", for: indexPath)
            cell.accessibilityLabel = "Document \(indexPath.item)"
            return cell
        }
        override func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
            let preview = UIViewController()
            preview.title = collectionView.cellForItem(at: indexPath)?.accessibilityLabel
            navigationController?.pushViewController(preview, animated: false)
        }
    }

    private func mount(_ root: UIViewController) -> UIWindow {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        window.rootViewController = root
        window.layoutIfNeeded()
        return window
    }

    @Test func selectingARowThenAnItemUsesBothControllersSelectionPolicies() throws {
        let folders = Folders(style: .plain)
        folders.tableView.register(UITableViewCell.self, forCellReuseIdentifier: "folder")
        folders.clearsSelectionOnViewWillAppear = false
        let refresh = UIRefreshControl()
        folders.refreshControl = refresh
        let nav = UINavigationController(rootViewController: folders)
        let window = mount(nav)
        defer { window.isHidden = true }
        let driver = ScrollTouchDriver(window: window)
        let path = IndexPath(row: 4, section: 0)
        let row = try #require(folders.tableView.cellForRow(at: path))
        #expect(folders.refreshControl === refresh && folders.tableView.refreshControl === refresh)
        driver.tap(row.convert(CGPoint(x: 60, y: row.bounds.midY), to: window))
        #expect(folders.visited == [4])
        let contents = try #require(nav.topViewController as? Documents)
        window.layoutIfNeeded()
        let collection = try #require(contents.collectionView)
        let item = IndexPath(item: 12, section: 0)
        let cell = try #require(collection.cellForItem(at: item))
        driver.tap(cell.convert(CGPoint(x: cell.bounds.midX, y: cell.bounds.midY), to: window))
        #expect(nav.topViewController?.title == "Document 12")
        #expect(collection.indexPathsForSelectedItems == [item])
        nav.popViewController(animated: false)
        #expect(nav.topViewController === contents && collection.indexPathsForSelectedItems?.isEmpty == true)
        nav.popViewController(animated: false)
        #expect(folders.tableView.indexPathForSelectedRow == path)
        folders.setEditing(true, animated: false)
        #expect(folders.isEditing && folders.tableView.isEditing)
        folders.refreshControl = nil
        #expect(folders.tableView.refreshControl == nil)
    }

    @Test func replacingTheCollectionSwitchesLayoutAndMovementGesture() throws {
        let original = UICollectionViewFlowLayout()
        let contents = Documents(collectionViewLayout: original)
        #expect(contents.collectionViewLayout === original && !contents.isViewLoaded)
        let collection = try #require(contents.collectionView)
        let gestures = collection.gestureRecognizers?.count ?? 0
        contents.installsStandardGestureForInteractiveMovement = false
        #expect(collection.gestureRecognizers?.count == gestures - 1)
        contents.installsStandardGestureForInteractiveMovement = true
        #expect(collection.gestureRecognizers?.count == gestures)
        let replacement = UICollectionViewFlowLayout()
        replacement.scrollDirection = .horizontal
        let gallery = UICollectionView(frame: collection.bounds, collectionViewLayout: replacement)
        contents.collectionView = gallery
        #expect(contents.view === gallery && contents.collectionViewLayout === replacement)
        contents.setEditing(true, animated: false)
        #expect(gallery.isEditing && !collection.isEditing)
    }

    @Test func keyboardOverlapFollowsTheVisibleListAndPreservesItsExistingInset() {
        let table = UITableViewController(style: .plain)
        let grid = Documents(collectionViewLayout: UICollectionViewFlowLayout())
        let tabs = UITabBarController()
        tabs.viewControllers = [table, grid]
        let window = mount(tabs)
        defer { window.isHidden = true }
        func keyboard(height: CGFloat) {
            let frame = CGRect(x: 0, y: 800 - height, width: 400, height: height)
            NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
                                            userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: frame)])
        }
        table.tableView.contentInset.bottom = 12
        keyboard(height: 250)
        let overlap = 250 - table.tableView.safeAreaInsets.bottom
        #expect(table.tableView.contentInset.bottom == 12 + overlap)
        #expect(table.tableView.verticalScrollIndicatorInsets.bottom == overlap)
        keyboard(height: 250)
        #expect(table.tableView.contentInset.bottom == 12 + overlap)
        keyboard(height: 0)
        #expect(table.tableView.contentInset.bottom == 12)
        tabs.selectedIndex = 1
        window.layoutIfNeeded()
        keyboard(height: 220)
        #expect(table.tableView.contentInset.bottom == 12)
        #expect(grid.collectionView.contentInset.bottom == 220 - grid.collectionView.safeAreaInsets.bottom)
        keyboard(height: 0)
        #expect(grid.collectionView.contentInset.bottom == 0)
    }
}
}
