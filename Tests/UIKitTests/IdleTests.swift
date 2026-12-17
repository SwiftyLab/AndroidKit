import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

extension SharedStateTests {
/// A screen at rest asks for no more frames: laying it out again changes nothing.
@MainActor @Suite struct IdleTests {
    private final class Rows: NSObject, UITableViewDataSource {
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 30 }
        func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { true }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = UITableViewCell(style: indexPath.row % 2 == 0 ? .subtitle : .value1, reuseIdentifier: nil)
            if indexPath.row % 3 == 0 {
                var content = cell.defaultContentConfiguration()
                content.text = "Row"
                cell.contentConfiguration = content
                cell.backgroundConfiguration = .listPlainCell()
            } else {
                cell.textLabel?.text = "Row"
                cell.detailTextLabel?.text = "Detail"
                cell.imageView?.image = UIImage(systemName: "star")
            }
            cell.accessoryType = .disclosureIndicator
            return cell
        }
    }

    private func settles(_ window: UIWindow) -> Bool {
        for _ in 0..<5 {
            window.layer.layoutIfNeeded()
            CATransaction.flush()
            window.layer.layoutIfNeeded()
            CALayer._clearDirty()
        }
        window.layer.layoutIfNeeded()
        CATransaction.flush()
        window.layer.layoutIfNeeded()
        return !CALayer.isDirty
    }

    @Test(arguments: [UITableView.Style.plain, .grouped, .insetGrouped], [UITheme.iOS, .material]) func tablesSettle(style: UITableView.Style, theme: UITheme) {
        let old = UITheme.current
        UITheme.current = theme
        defer { UITheme.current = old }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800)), root = UIViewController(), rows = Rows()
        let table = UITableView(frame: window.bounds, style: style)
        table.dataSource = rows
        root.view.addSubview(table)
        root.navigationItem.searchController = UISearchController(searchResultsController: nil)
        root.title = "Rows"
        window.rootViewController = UINavigationController(rootViewController: root)
        window.isHidden = false
        defer { window.isHidden = true }
        #expect(settles(window))
        table.setEditing(true, animated: false)
        #expect(settles(window))
        table.setEditing(false, animated: false)
        table.contentOffset.y += 300
        #expect(settles(window))
    }

    @Test(arguments: [UITheme.iOS, .material]) func collectionListsSettle(theme: UITheme) {
        let old = UITheme.current
        UITheme.current = theme
        defer { UITheme.current = old }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800)), root = UIViewController()
        let list = UICollectionView(frame: window.bounds, collectionViewLayout: UICollectionViewCompositionalLayout.list(using: .init(appearance: .insetGrouped)))
        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, Int> { cell, _, item in
            var content = cell.defaultContentConfiguration()
            content.text = "\(item)"
            cell.contentConfiguration = content
            cell.accessories = [.disclosureIndicator(), .checkmark()]
        }
        let source = UICollectionViewDiffableDataSource<Int, Int>(collectionView: list) { $0.dequeueConfiguredReusableCell(using: registration, for: $1, item: $2) }
        var snapshot = NSDiffableDataSourceSnapshot<Int, Int>()
        snapshot.appendSections([0])
        snapshot.appendItems(Array(0..<30))
        source.apply(snapshot, animatingDifferences: false)
        root.view.addSubview(list)
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        #expect(settles(window))
    }
}
}
