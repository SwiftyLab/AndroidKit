import Foundation
import Testing
import UIKit

// What UIKit does when an app gets something wrong, with the outcome measured on iOS 27.3: the mistakes iOS ends the
// app for end it here too, and the ones iOS tolerates (returning nil, clamping or ignoring the call) behave as there.
// A port must find its bugs the way the iOS build would.

@MainActor final class MisuseSource: NSObject, UITableViewDataSource, UICollectionViewDataSource {
    var rows = 3
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
    }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { rows }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
    }
}

@MainActor final class ThreeRowPicker: NSObject, UIPickerViewDataSource {
    func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { 3 }
}

@MainActor func misuseTable(registered: Bool, source: MisuseSource) -> UITableView {
    let table = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
    if registered { table.register(UITableViewCell.self, forCellReuseIdentifier: "row") }
    table.dataSource = source
    table.layoutIfNeeded()
    return table
}

@MainActor func misuseGrid(registered: Bool, source: MisuseSource) -> UICollectionView {
    let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 400), collectionViewLayout: UICollectionViewFlowLayout())
    if registered { grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell") }
    grid.dataSource = source
    grid.layoutIfNeeded()
    return grid
}

extension SharedStateTests {
    /// The mistakes iOS tolerates.
    @MainActor @Suite struct ToleratedMisuseTests {
        @Test func snapshotMovesAnItemAppendedToASecondSection() {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0, 1])
            snapshot.appendItems(["a"], toSection: 0)
            snapshot.appendItems(["a"], toSection: 1)
            #expect(snapshot.numberOfItems == 1)
            #expect(snapshot.numberOfItems(inSection: 0) == 0 && snapshot.numberOfItems(inSection: 1) == 1)
            #expect(snapshot.sectionIdentifier(containingItem: "a") == 1)
        }

        @Test func snapshotMovesAnItemInsertedOrAppendedAgain() {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0, 1])
            snapshot.appendItems(["a"], toSection: 0)
            snapshot.appendItems(["b"], toSection: 1)
            snapshot.insertItems(["a"], beforeItem: "b")
            #expect(snapshot.itemIdentifiers(inSection: 0).isEmpty && snapshot.itemIdentifiers(inSection: 1) == ["a", "b"])
            snapshot.appendItems(["c"], toSection: 1)
            snapshot.appendItems(["a"], toSection: 1)
            #expect(snapshot.itemIdentifiers(inSection: 1) == ["b", "c", "a"])
        }

        @Test func snapshotIgnoresDeletingAMissingSection() {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.deleteSections([5])
            #expect(snapshot.numberOfSections == 1)
        }

        @Test func snapshotIgnoresDeletingAMissingItemAndFindsNothingForIt() {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(["a"])
            snapshot.deleteItems(["zz"])
            #expect(snapshot.numberOfItems == 1)
            #expect(snapshot.indexOfItem("zz") == nil && snapshot.sectionIdentifier(containingItem: "zz") == nil)
        }

        @Test func tableAnswersNilForRowsItDoesNotHave() {
            let source = MisuseSource()
            #expect(UITableView(frame: .zero).dequeueReusableCell(withIdentifier: "row") == nil)
            let table = misuseTable(registered: true, source: source)
            #expect(table.cellForRow(at: IndexPath(row: 9, section: 0)) == nil)
            #expect(table.cellForRow(at: IndexPath(row: 0, section: 4)) == nil)
            #expect(table.rectForRow(at: IndexPath(row: 9, section: 0)) == .zero)
        }

        @Test func tableKeepsASelectionOutsideItsRows() {
            let source = MisuseSource()
            let table = misuseTable(registered: true, source: source)
            table.selectRow(at: IndexPath(row: 9, section: 0), animated: false, scrollPosition: .none)
            #expect(table.indexPathForSelectedRow == IndexPath(row: 9, section: 0))
            table.selectRow(at: IndexPath(row: 0, section: 3), animated: false, scrollPosition: .none)
            #expect(table.indexPathForSelectedRow == IndexPath(row: 0, section: 3))
        }

        @Test func tableIgnoresReloadingRowsItDoesNotHave() {
            let source = MisuseSource()
            let table = misuseTable(registered: true, source: source)
            table.reloadRows(at: [IndexPath(row: 9, section: 0)], with: .none)
            #expect(table.numberOfRows(inSection: 0) == 3)
        }

        @Test func updatesBeforeTheFirstLayoutFollowTheDataSource() {
            let source = MisuseSource()
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
            table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
            table.dataSource = source
            source.rows = 4
            table.insertRows(at: [IndexPath(row: 0, section: 0)], with: .none)
            #expect(table.numberOfRows(inSection: 0) == 4)
            // Off screen and never asked for its counts, a table reloads instead of checking the update.
            let offscreen = MisuseSource()
            let unread = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
            unread.register(UITableViewCell.self, forCellReuseIdentifier: "row")
            unread.dataSource = offscreen
            unread.insertRows(at: [IndexPath(row: 0, section: 0)], with: .none)
            #expect(unread.numberOfRows(inSection: 0) == 3)
            // A collection view that hasn't read its counts reloads instead, even on screen.
            let items = MisuseSource()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.isHidden = false
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 400), collectionViewLayout: UICollectionViewFlowLayout())
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = items
            window.addSubview(grid)
            grid.insertItems(at: [IndexPath(item: 0, section: 0)])
            #expect(grid.numberOfItems(inSection: 0) == 3)
            window.isHidden = true
        }

        @Test func navigationMovesAControllerFromAnotherStackAndIgnoresMissingOnes() {
            let moved = UIViewController()
            let first = UINavigationController(rootViewController: moved)
            let second = UINavigationController(rootViewController: UIViewController())
            second.pushViewController(moved, animated: false)
            #expect(first.viewControllers.isEmpty && second.viewControllers.count == 2 && moved.navigationController === second)
            #expect(second.popToViewController(UIViewController(), animated: false) == nil)
            let tabs = UITabBarController()
            let tab = UIViewController()
            tabs.viewControllers = [tab, tab]
            #expect(tabs.viewControllers?.count == 1)
        }

        @Test func presentingAgainWhilePresentingIsIgnored() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            let root = UIViewController()
            window.rootViewController = root
            window.isHidden = false
            let first = UIViewController()
            root.present(first, animated: false)
            root.present(first, animated: false)
            #expect(root.presentedViewController === first && first.presentingViewController === root)
            root.present(UIViewController(), animated: false)
            #expect(root.presentedViewController === first)
            root.dismiss(animated: false)
            window.isHidden = true
        }

        @Test func conflictingConstraintsKeepTheFirstOne() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.isHidden = false
            let box = UIView()
            box.translatesAutoresizingMaskIntoConstraints = false
            window.addSubview(box)
            NSLayoutConstraint.activate([
                box.widthAnchor.constraint(equalToConstant: 10),
                box.widthAnchor.constraint(equalToConstant: 20),
                box.heightAnchor.constraint(equalToConstant: 5),
                box.leadingAnchor.constraint(equalTo: window.leadingAnchor),
                box.topAnchor.constraint(equalTo: window.topAnchor),
            ])
            window.layoutIfNeeded()
            #expect(box.frame.width == 10)
            window.isHidden = true
        }

        @Test func addingAChildToASecondParentMovesIt() {
            let first = UIViewController(), second = UIViewController(), child = UIViewController()
            first.addChild(child)
            second.addChild(child)
            #expect(child.parent === second)
            #expect(first.children.isEmpty && second.children.count == 1)
        }

        @Test func controlsClampOrIgnoreIndexesOutOfRange() {
            let segments = UISegmentedControl(items: ["a", "b"])
            segments.selectedSegmentIndex = 5
            #expect(segments.selectedSegmentIndex == UISegmentedControl.noSegment)
            let tabs = UITabBarController()
            tabs.viewControllers = [UIViewController(), UIViewController()]
            tabs.selectedIndex = 7
            #expect(tabs.selectedIndex == 0)
            let source = ThreeRowPicker()
            let picker = UIPickerView()
            picker.dataSource = source
            picker.selectRow(9, inComponent: 0, animated: false)
            #expect(picker.selectedRow(inComponent: 0) == 0)
            picker.selectRow(1, inComponent: 0, animated: false)
            picker.selectRow(9, inComponent: 0, animated: false)
            #expect(picker.selectedRow(inComponent: 0) == 1)
            let more = UISegmentedControl(items: ["a"])
            more.insertSegment(withTitle: "b", at: 9, animated: false)
            #expect(more.numberOfSegments == 2 && more.titleForSegment(at: 1) == "b")
            more.removeSegment(at: 4, animated: false)
            #expect(more.numberOfSegments == 2)
        }

        @Test func viewHierarchyIgnoresIndexesOutOfRange() {
            let stack = UIStackView()
            stack.removeArrangedSubview(UIView())
            #expect(stack.arrangedSubviews.isEmpty)
            let parent = UIView()
            let child = UIView()
            parent.insertSubview(child, at: 10)
            #expect(parent.subviews.count == 1 && parent.subviews.first === child)
            parent.exchangeSubview(at: 0, withSubviewAt: 3)
            #expect(parent.subviews.count == 1 && parent.subviews.first === child)
            let ends = UIStackView(arrangedSubviews: [UIView()])
            ends.insertArrangedSubview(UIView(), at: 1)
            #expect(ends.arrangedSubviews.count == 2)
            // Siblings' constraints belong to their parent.
            let left = UIView(), right = UIView()
            let shared = UIView()
            shared.addSubview(left)
            shared.addSubview(right)
            left.widthAnchor.constraint(equalTo: right.widthAnchor).isActive = true
            #expect(shared.constraints.count == 1)
        }

        @Test func missingResourcesAreNil() {
            #expect(UIImage(named: "no-such-image") == nil)
            #expect(UIImage(systemName: "no.such.symbol") == nil)
            #expect(UIFont(name: "NoSuchFont", size: 12) == nil)
            #expect(UIColor(named: "NoSuchColor") == nil)
        }
    }
}

#if !os(Android)
// Exit tests run each body in a child process. Swift Testing doesn't offer them on Android, so these run on Linux.
@Suite struct FatalMisuseTests {
    @Test func snapshotsRejectDuplicateIdentifiers() async {
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(["a", "a"])
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0, 0])
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0, 1])
            snapshot.insertSections([1], beforeSection: 0)
        }
    }

    @Test func snapshotsRejectChangesToIdentifiersTheyDoNotHave() async {
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(["a"])
            snapshot.reconfigureItems(["zz"])
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.reloadSections([7])
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(["a"])
            snapshot.moveItem("zz", afterItem: "a")
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(["a"])
            snapshot.moveItem("a", afterItem: "zz")
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.moveSection(9, afterSection: 0)
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            _ = snapshot.itemIdentifiers(inSection: 4)
        }
    }

    @Test func snapshotsRejectItemsWithoutASection() async {
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendItems(["a"])
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(["a"])
            snapshot.insertItems(["b"], beforeItem: "zz")
        }
        await #expect(processExitsWith: .failure) {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(["a"])
            snapshot.reloadItems(["zz"])
        }
    }

    @Test func dequeuingAnUnregisteredCellEndsTheApp() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                _ = misuseTable(registered: false, source: source)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                _ = misuseGrid(registered: false, source: source)
            }
        }
    }

    @Test func scrollingToARowOutOfRangeEndsTheApp() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                misuseTable(registered: true, source: source).scrollToRow(at: IndexPath(row: 9, section: 0), at: .top, animated: false)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                misuseGrid(registered: true, source: source).scrollToItem(at: IndexPath(item: 9, section: 0), at: .top, animated: false)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                misuseTable(registered: true, source: source).selectRow(at: IndexPath(row: 9, section: 0), animated: false, scrollPosition: .top)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                misuseGrid(registered: true, source: source).selectItem(at: IndexPath(item: 9, section: 0), animated: false, scrollPosition: [])
            }
        }
    }

    @Test func anUpdateTheDataSourceDoesNotMatchEndsTheApp() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                misuseTable(registered: true, source: source).insertRows(at: [IndexPath(row: 0, section: 0)], with: .none)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                misuseGrid(registered: true, source: source).insertItems(at: [IndexPath(item: 0, section: 0)])
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                misuseTable(registered: true, source: source).deleteRows(at: [IndexPath(row: 0, section: 0)], with: .none)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                // A table on screen checks the update against the data source even before its first layout.
                let source = MisuseSource()
                let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
                window.isHidden = false
                let table = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
                table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
                table.dataSource = source
                window.addSubview(table)
                table.insertRows(at: [IndexPath(row: 0, section: 0)], with: .none)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                // So does one that was asked for its counts.
                let source = MisuseSource()
                let table = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
                table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
                table.dataSource = source
                _ = table.numberOfRows(inSection: 0)
                table.insertRows(at: [IndexPath(row: 0, section: 0)], with: .none)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = MisuseSource()
                let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 400), collectionViewLayout: UICollectionViewFlowLayout())
                grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
                grid.dataSource = source
                _ = grid.numberOfItems(inSection: 0)
                grid.insertItems(at: [IndexPath(item: 0, section: 0)])
            }
        }
    }

    @Test func navigationRejectsWhatItCannotStack() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let navigation = UINavigationController(rootViewController: UIViewController())
                let pushed = UIViewController()
                navigation.pushViewController(pushed, animated: false)
                navigation.pushViewController(pushed, animated: false)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                UINavigationController(rootViewController: UIViewController())
                    .pushViewController(UINavigationController(), animated: false)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
                    .setViewControllers([UIViewController(), UIViewController()], direction: .forward, animated: false)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
                    .setViewControllers([], direction: .forward, animated: false)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let repeated = UIViewController()
                UINavigationController().setViewControllers([repeated, repeated], animated: false)
            }
        }
    }

    @Test func viewHierarchiesRejectCycles() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let view = UIView()
                view.addSubview(view)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let outer = UIView(), inner = UIView()
                outer.addSubview(inner)
                inner.addSubview(outer)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                UIView().widthAnchor.constraint(equalTo: UIView().widthAnchor).isActive = true
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run { UIStackView().insertArrangedSubview(UIView(), at: 3) }
        }
    }

    @Test func controlsRejectReadsOutOfRange() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run { _ = UISegmentedControl(items: ["a", "b"]).titleForSegment(at: 7) }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = ThreeRowPicker()
                let picker = UIPickerView()
                picker.dataSource = source
                _ = picker.selectedRow(inComponent: 4)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run { UISegmentedControl(items: ["a"]).setTitle("x", forSegmentAt: 4) }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = ThreeRowPicker()
                let picker = UIPickerView()
                picker.dataSource = source
                picker.selectRow(-3, inComponent: 0, animated: false)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run { _ = UISegmentedControl(items: ["a"]).isEnabledForSegment(at: 4) }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = ThreeRowPicker()
                let picker = UIPickerView()
                picker.dataSource = source
                picker.selectRow(0, inComponent: 3, animated: false)
            }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let source = ThreeRowPicker()
                let picker = UIPickerView()
                picker.dataSource = source
                _ = picker.numberOfRows(inComponent: 3)
            }
        }
    }

    @Test func loadingAMissingStoryboardOrNibEndsTheApp() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run { _ = UIStoryboard(name: "NoSuchStoryboard", bundle: nil) }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run { _ = UINib(nibName: "NoSuchNib", bundle: nil).instantiate(withOwner: nil) }
        }
        await #expect(processExitsWith: .failure) {
            await MainActor.run { _ = Bundle.main.loadNibNamed("NoSuchNib", owner: nil) }
        }
    }
}
#endif
