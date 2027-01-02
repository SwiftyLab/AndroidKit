import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

/// A layout that builds its attributes in `prepare()` only while its cache is empty and empties the cache
/// in `invalidateLayout()`, a common way to write a custom layout. It counts the invalidations it hears.
@MainActor private final class CachingLayout: UICollectionViewLayout {
    var cache: [UICollectionViewLayoutAttributes] = []
    var invalidations: [(everything: Bool, counts: Bool)] = []
    var plainInvalidations = 0
    var asksForSizeChanges = false

    override func invalidateLayout() {
        plainInvalidations += 1
        super.invalidateLayout()
        cache = []
    }

    override func invalidateLayout(with context: UICollectionViewLayoutInvalidationContext) {
        invalidations.append((context.invalidateEverything, context.invalidateDataSourceCounts))
        super.invalidateLayout(with: context)
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        asksForSizeChanges && newBounds.size != collectionView?.bounds.size
    }

    override func prepare() {
        guard cache.isEmpty, let cv = collectionView else { return }
        for i in 0..<cv.numberOfItems(inSection: 0) {
            let a = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
            a.frame = CGRect(x: 0, y: CGFloat(i) * 100, width: cv.bounds.width, height: 99)
            cache.append(a)
        }
    }

    override var collectionViewContentSize: CGSize {
        CGSize(width: collectionView?.bounds.width ?? 0, height: CGFloat(cache.count) * 100)
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        cache.filter { $0.frame.intersects(rect) }
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        cache.first { $0.indexPath == indexPath }
    }
}

@MainActor private final class Counted: NSObject, UICollectionViewDataSource {
    var count: Int
    var configure: ((UICollectionViewCell, IndexPath) -> Void)?
    init(_ count: Int) { self.count = count }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        configure?(cell, indexPath)
        return cell
    }
}

@MainActor private final class PlainRows: NSObject, UITableViewDataSource {
    var configure: ((UITableViewCell) -> Void)?
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 2 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row") ?? UITableViewCell(style: .default, reuseIdentifier: "row")
        cell.textLabel?.text = "Row \(indexPath.row)"
        configure?(cell)
        return cell
    }
}

/// A layout with one cell, one hidden cell, a hidden zero-size header (a common way to have "no header"), a hidden
/// sized header and a showing zero-size footer.
@MainActor private final class HiddenElementsLayout: UICollectionViewLayout {
    var hideFirstCell = false
    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        let first = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: 0, section: 0))
        first.frame = CGRect(x: 0, y: 0, width: 50, height: 50)
        first.isHidden = hideFirstCell
        let second = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: 1, section: 0))
        second.frame = CGRect(x: 60, y: 0, width: 50, height: 50)
        second.isHidden = true
        var out = [first, second]
        for (kind, size, hidden) in [("Empty", CGSize.zero, true), ("Sized", CGSize(width: 20, height: 20), true),
                                     ("Showing", CGSize.zero, false)] {
            let a = UICollectionViewLayoutAttributes(forSupplementaryViewOfKind: kind, with: IndexPath(item: 0, section: 0))
            a.frame = CGRect(origin: CGPoint(x: 10, y: 10), size: size)
            a.isHidden = hidden
            out.append(a)
        }
        return out
    }
    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    override var collectionViewContentSize: CGSize { CGSize(width: 300, height: 300) }
}

@MainActor private final class AskedFor: NSObject, UICollectionViewDataSource {
    var cells: [Int] = []
    var kinds: [String] = []
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 2 }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        cells.append(indexPath.item)
        return collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
    }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        kinds.append(kind)
        // Only the showing kind is registered, as an app that has no header registers none: dequeuing another traps.
        return collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "view", for: indexPath)
    }
}

extension SharedStateTests {
/// Collection and table views drawn as iOS draws them: custom layouts hear about reloads and size changes,
/// cells keep the accessibility identifiers of their elements, and separators follow the inset reference.
@MainActor @Suite(.serialized) struct ListRenderingRegressionTests {
    private func window() -> UIWindow {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        window.isHidden = false
        return window
    }

    private func grid(_ layout: UICollectionViewLayout, _ model: Counted, frame: CGRect, in window: UIWindow) -> UICollectionView {
        let cv = UICollectionView(frame: frame, collectionViewLayout: layout)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        cv.dataSource = model
        window.addSubview(cv)
        window.layoutIfNeeded()
        return cv
    }

    // MARK: Layout invalidation

    /// iOS calls the layout's `invalidateLayout()` on `reloadData()` (everything and the counts, measured on
    /// an iOS 27 simulator), so a caching layout picks up the new items.
    @Test func reloadDataInvalidatesACachingLayout() {
        let w = window()
        let layout = CachingLayout()
        let model = Counted(0)
        let cv = grid(layout, model, frame: CGRect(x: 0, y: 0, width: 300, height: 600), in: w)
        #expect(cv.visibleCells.isEmpty)

        model.count = 5
        layout.invalidations = []
        layout.plainInvalidations = 0
        cv.reloadData()
        #expect(layout.plainInvalidations == 1)
        #expect(layout.invalidations.count == 1)
        #expect(layout.invalidations.first?.everything == true && layout.invalidations.first?.counts == true)
        cv.layoutIfNeeded()
        #expect(cv.visibleCells.count == 5)
        #expect(cv.contentSize == CGSize(width: 300, height: 500))
        #expect(cv.cellForItem(at: IndexPath(item: 4, section: 0))?.frame == CGRect(x: 0, y: 400, width: 300, height: 99))
    }

    /// Batch updates invalidate the data source counts (not everything), as on iOS.
    @Test func batchUpdatesInvalidateTheCounts() {
        let w = window()
        let layout = CachingLayout()
        let model = Counted(3)
        let cv = grid(layout, model, frame: CGRect(x: 0, y: 0, width: 300, height: 600), in: w)
        #expect(cv.visibleCells.count == 3)
        layout.invalidations = []
        model.count = 4
        cv.insertItems(at: [IndexPath(item: 3, section: 0)])
        #expect(layout.invalidations.count == 1)
        #expect(layout.invalidations.first?.everything == false && layout.invalidations.first?.counts == true)
        cv.layoutIfNeeded()
        #expect(cv.visibleCells.count == 4)
    }

    /// A new layout starts over, even one used before.
    @Test func installingALayoutInvalidatesIt() {
        let w = window()
        let first = CachingLayout()
        let model = Counted(2)
        let cv = grid(first, model, frame: CGRect(x: 0, y: 0, width: 300, height: 600), in: w)
        let second = CachingLayout()
        cv.collectionViewLayout = second
        #expect(second.invalidations.first?.everything == true && second.invalidations.first?.counts == true)
        model.count = 3
        cv.reloadData()
        cv.collectionViewLayout = first
        cv.layoutIfNeeded()
        #expect(cv.visibleCells.count == 3)
    }

    /// A layout that asks for bounds changes is asked with the new bounds before they take effect (it
    /// compares them with `collectionView.bounds`), then invalidated, as on iOS.
    @Test func aBoundsChangeTheLayoutAsksForInvalidatesIt() {
        let w = window()
        let layout = CachingLayout()
        layout.asksForSizeChanges = true
        let model = Counted(3)
        let cv = grid(layout, model, frame: CGRect(x: 0, y: 0, width: 300, height: 600), in: w)
        layout.invalidations = []
        layout.plainInvalidations = 0
        cv.frame.size.width = 200
        #expect(layout.plainInvalidations == 1)
        #expect(layout.invalidations.count == 1 && layout.invalidations.first?.everything == false)
        cv.layoutIfNeeded()
        #expect(cv.cellForItem(at: IndexPath(item: 0, section: 0))?.frame == CGRect(x: 0, y: 0, width: 200, height: 99))

        // Scrolling doesn't change the size: no invalidation.
        cv.contentOffset.y = 10
        #expect(layout.plainInvalidations == 1)
    }

    /// One that doesn't ask keeps its attributes when the size changes, as on iOS (300 wide cells in a 200
    /// wide collection view there too).
    @Test func aLayoutThatDoesNotAskKeepsItsAttributes() {
        let w = window()
        let layout = CachingLayout()
        let model = Counted(3)
        let cv = grid(layout, model, frame: CGRect(x: 0, y: 0, width: 300, height: 600), in: w)
        layout.plainInvalidations = 0
        cv.frame.size.width = 200
        cv.layoutIfNeeded()
        #expect(layout.plainInvalidations == 0)
        #expect(cv.cellForItem(at: IndexPath(item: 0, section: 0))?.frame.width == 300)
    }

    /// Laid out before it had a size (as Android's first passes are), a caching layout starts over at its
    /// real size.
    @Test func aLayoutPreparedAtZeroSizeStartsOverAtTheRealSize() {
        let w = window()
        let layout = CachingLayout()
        let model = Counted(3)
        let cv = grid(layout, model, frame: .zero, in: w)
        #expect(layout.cache.count == 3 && layout.cache[0].frame.width == 0)
        cv.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
        cv.layoutIfNeeded()
        #expect(cv.visibleCells.count == 3)
        #expect(cv.cellForItem(at: IndexPath(item: 2, section: 0))?.frame == CGRect(x: 0, y: 200, width: 320, height: 99))
        #expect(cv.contentSize == CGSize(width: 320, height: 300))
    }

    // MARK: Accessibility

    /// A cell whose content view the app made the element: on iOS the content view is the element, with its
    /// identifier, inside the cell (XCUITest on an iOS 27 simulator: Cell 'cell.0' > Other 'content.0').
    @Test func aCellsContentViewElementKeepsItsIdentifier() {
        let w = window()
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 120, height: 40)
        let model = Counted(2)
        model.configure = { cell, ip in
            if cell.contentView.subviews.isEmpty {
                let label = UILabel(frame: cell.contentView.bounds)
                cell.contentView.addSubview(label)
            }
            (cell.contentView.subviews.first as? UILabel)?.text = "Item \(ip.item)"
            cell.contentView.isAccessibilityElement = true
            cell.contentView.accessibilityLabel = "Filter \(ip.item)"
            cell.contentView.accessibilityIdentifier = "filter.\(ip.item)"
        }
        _ = grid(layout, model, frame: CGRect(x: 0, y: 0, width: 402, height: 200), in: w)
        let tree = _AccessibilityTree.shared.build(windows: [w], scale: 1)
        let node = tree.ordered.first { $0.identifier == "filter.1" }
        #expect(node?.label == "Filter 1")
        #expect(node?.isFocusable == true)
        // The label isn't also read as part of a combined cell.
        #expect(!tree.ordered.contains { $0.label == "Item 1" || $0.label == "Filter 1, Item 1" })
    }

    /// An element of its own inside a cell (a static-text view the app made an element) keeps its focus and
    /// identifier; the cell, which has one too, holds it.
    @Test func anIdentifiedCellHoldsItsElements() {
        let w = window()
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 200, height: 40)
        let model = Counted(1)
        model.configure = { cell, _ in
            guard cell.contentView.subviews.isEmpty else { return }
            let title = UILabel(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
            title.text = "Title"
            let slot = UIView(frame: CGRect(x: 100, y: 0, width: 100, height: 40))
            slot.isAccessibilityElement = true
            slot.accessibilityTraits = .staticText
            slot.accessibilityLabel = "Slot"
            slot.accessibilityIdentifier = "slot.0"
            cell.contentView.addSubview(title)
            cell.contentView.addSubview(slot)
            cell.accessibilityIdentifier = "row.0"
        }
        let cv = grid(layout, model, frame: CGRect(x: 0, y: 0, width: 402, height: 200), in: w)
        let tree = _AccessibilityTree.shared.build(windows: [w], scale: 1)
        let slot = tree.ordered.first { $0.identifier == "slot.0" }
        #expect(slot?.label == "Slot" && slot?.role == .staticText)
        let row = tree.ordered.first { $0.identifier == "row.0" }
        #expect(row?.isFocusable == false && row?.children.count == 2)
        #expect(slot?.parent == row?.id)
        #expect(row?.collectionItemInfo == .init(row: 0))
        let grid = tree.ordered.first { $0.role == .grid }
        #expect(row?.parent == grid?.id)
        #expect(cv.cellForItem(at: IndexPath(item: 0, section: 0))?.isAccessibilityElement == false)
    }

    /// A cell that is itself the element keeps its identifier.
    @Test func anElementCellKeepsItsIdentifier() {
        let w = window()
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 100, height: 40)
        let model = Counted(1)
        model.configure = { cell, _ in
            cell.isAccessibilityElement = true
            cell.accessibilityTraits = .button
            cell.accessibilityLabel = "7:00 PM"
            cell.accessibilityIdentifier = "time.7pm"
        }
        _ = grid(layout, model, frame: CGRect(x: 0, y: 0, width: 402, height: 200), in: w)
        let tree = _AccessibilityTree.shared.build(windows: [w], scale: 1)
        let node = tree.ordered.first { $0.identifier == "time.7pm" }
        #expect(node?.label == "7:00 PM" && node?.role == .button && node?.isFocusable == true)
    }

    /// As on iOS, title insets narrow the title only to the width they leave and keep its fitted height: a
    /// 48-point button with 16-point insets all round still shows its whole title, centered.
    @Test func titleInsetsKeepTheTitlesHeight() {
        let button = UIButton(type: .custom)
        button.frame = CGRect(x: 0, y: 0, width: 382, height: 48)
        button.titleEdgeInsets = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        button.setTitle("Ask something", for: .normal)
        button.layoutIfNeeded()
        let label = button.titleLabel!, fitted = label.intrinsicContentSize
        #expect(label.frame.size == fitted)
        #expect(abs(label.frame.midX - 191) < 0.5 && abs(label.frame.midY - 24) < 0.5)
        // A narrow button narrows the title to what its insets leave.
        button.frame.size.width = 60
        button.layoutIfNeeded()
        #expect(label.frame.width == 28 && label.frame.height == fitted.height && label.frame.minX == 16)
        // Uneven insets move the title by half their difference, as iOS does.
        button.frame.size.width = 382
        button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: -8)
        button.layoutIfNeeded()
        #expect(abs(label.frame.midX - 199) < 0.5)
    }

    /// A button whose traits the app set to `[.selected]` (a selected tab) is still a button, as XCUITest
    /// shows it on iOS ("Button, ..., Selected").
    @Test func aSelectedButtonWithItsOwnTraitsIsStillAButton() {
        let w = window()
        let header = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
        let first = UIButton(type: .custom)
        first.setTitle("First", for: .normal)
        first.frame = CGRect(x: 0, y: 0, width: 100, height: 44)
        first.isAccessibilityElement = true
        first.accessibilityTraits = [.selected]
        first.accessibilityIdentifier = "tab.0"
        let second = UIButton(type: .custom)
        second.setTitle("Second", for: .normal)
        second.frame = CGRect(x: 110, y: 0, width: 100, height: 44)
        second.accessibilityTraits = [.button]
        header.addSubview(first)
        header.addSubview(second)
        header.accessibilityElements = [first, second]
        w.addSubview(header)
        let tree = _AccessibilityTree.shared.build(windows: [w], scale: 1)
        let tab = tree.ordered.first { $0.identifier == "tab.0" }
        #expect(tab?.role == .button && tab?.isSelected == true && tab?.isClickable == true)
        #expect(tree.ordered.first { $0.label == "Second" }?.role == .button)
        // A link stays a link.
        second.accessibilityTraits = [.link]
        let again = _AccessibilityTree.shared.build(windows: [w], scale: 1)
        #expect(again.ordered.first { $0.label == "Second" }?.role == .link)
    }

    // MARK: Separators

    private func separatorFrames(_ configure: (UITableView) -> Void, cell: ((UITableViewCell) -> Void)? = nil) -> [CGRect] {
        let w = window()
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 402, height: 300), style: .plain)
        table.rowHeight = 52
        table.separatorStyle = .singleLine
        configure(table)
        let rows = PlainRows()
        rows.configure = cell
        table.dataSource = rows
        w.addSubview(table)
        w.layoutIfNeeded()
        return table.visibleCells.map { c in
            c.layoutIfNeeded()
            return c._separatorView.isHidden ? .null : c._separatorView.frame
        }
    }

    /// `.fromAutomaticInsets` with a zero inset: the separator runs between the cell's margins, 16 pt from
    /// each edge of a 402 pt wide table (iOS 27 simulator: x 16, width 370).
    @Test func automaticInsetsKeepTheSeparatorOffBothEdges() {
        let frames = separatorFrames { table in
            table.cellLayoutMarginsFollowReadableWidth = true
            table.separatorInsetReference = .fromAutomaticInsets
            table.separatorInset = .zero
        }
        #expect(frames.count == 2)
        for f in frames { #expect(f.minX == 16 && f.width == 370) }
    }

    /// The cell's own zero inset is relative to the automatic insets too (the same 16 and 370 on iOS).
    @Test func aCellsOwnInsetIsRelativeToTheAutomaticInsets() {
        let frames = separatorFrames({ table in
            table.separatorInsetReference = .fromAutomaticInsets
            table.separatorInset = .zero
        }, cell: { $0.separatorInset = .zero })
        for f in frames { #expect(f.minX == 16 && f.width == 370) }
    }

    /// Insets add to the automatic ones: 5 and 7 give x 21, width 358 on iOS.
    @Test func automaticInsetsAddTheTablesInset() {
        let frames = separatorFrames { table in
            table.separatorInsetReference = .fromAutomaticInsets
            table.separatorInset = UIEdgeInsets(top: 0, left: 5, bottom: 0, right: 7)
        }
        for f in frames { #expect(f.minX == 21 && f.width == 358) }
    }

    /// From the cell edges, both insets count: 16 and 16 give x 16, width 370; 30 and 10 give x 30, width 362.
    @Test func cellEdgeInsetsUseTheTrailingInset() {
        for f in separatorFrames({ $0.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16) }) {
            #expect(f.minX == 16 && f.width == 370)
        }
        for f in separatorFrames({ $0.separatorInset = UIEdgeInsets(top: 0, left: 30, bottom: 0, right: 10) }) {
            #expect(f.minX == 30 && f.width == 362)
        }
        // A zero inset from the cell edges runs edge to edge (x 0, width 402 on iOS).
        for f in separatorFrames({ $0.separatorInset = .zero }) { #expect(f.minX == 0 && f.width == 402) }
    }

    /// Switching the reference lays the visible separators out again.
    @Test func changingTheReferenceMovesTheSeparators() {
        let w = window()
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 402, height: 300), style: .plain)
        table.rowHeight = 52
        table.separatorStyle = .singleLine
        table.separatorInset = .zero
        let rows = PlainRows()
        table.dataSource = rows
        w.addSubview(table)
        w.layoutIfNeeded()
        let cell = table.visibleCells[0]
        #expect(cell._separatorView.frame.minX == 0)
        table.separatorInsetReference = .fromAutomaticInsets
        w.layoutIfNeeded()
        cell.layoutIfNeeded()
        #expect(cell._separatorView.frame.minX == 16 && cell._separatorView.frame.width == 370)
    }

    // MARK: Hidden elements

    /// iOS asks for no view for an element whose attributes are hidden, sized or not, and takes a showing one off
    /// screen when its attributes become hidden (measured on an iOS 27 simulator). A zero-size element that isn't
    /// hidden still gets its view.
    @Test func hiddenAttributesGetNoView() {
        let w = window()
        let layout = HiddenElementsLayout()
        let model = AskedFor()
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), collectionViewLayout: layout)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        cv.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "Showing", withReuseIdentifier: "view")
        cv.dataSource = model
        w.addSubview(cv)
        w.layoutIfNeeded()
        #expect(model.cells == [0])
        #expect(model.kinds == ["Showing"])
        #expect(cv.indexPathsForVisibleItems == [IndexPath(item: 0, section: 0)])
        #expect(cv.visibleSupplementaryViews(ofKind: "Sized").isEmpty)

        layout.hideFirstCell = true
        cv.setNeedsLayout()
        cv.layoutIfNeeded()
        #expect(cv.visibleCells.isEmpty)
        #expect(model.cells == [0])
    }

    /// A data source that lays out the cell it dequeued (to size an image to it) while the collection view is marked
    /// for layout again doesn't lay the collection view out from inside its own layout: on iOS it finishes, once per
    /// cell, and the next pass picks up the mark.
    @Test func aCellLaidOutInCellForItemDoesNotReenterTheCollectionViewsLayout() {
        let w = window()
        let flow = UICollectionViewFlowLayout()
        flow.itemSize = CGSize(width: 100, height: 80)
        let model = Counted(4)
        var asked = 0
        var sizes: [CGSize] = []
        model.configure = { cell, _ in
            asked += 1
            guard asked < 50 else { return }
            let label = UILabel()
            label.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 8),
                label.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 8),
            ])
            cell.superview?.setNeedsLayout()
            cell.layoutIfNeeded()
            sizes.append(cell.contentView.bounds.size)
        }
        let cv = grid(flow, model, frame: CGRect(x: 0, y: 0, width: 402, height: 400), in: w)
        #expect(asked == 4)
        #expect(sizes.allSatisfy { $0 == CGSize(width: 100, height: 80) })
        w.layoutIfNeeded()
        #expect(asked == 4)
        #expect(cv.visibleCells.count == 4)
    }
}
}

/// A child controller's view pinned inside a container in a stack: text that arrives after the first layout,
/// while the container is hidden, must still size the container once it's shown.
@MainActor @Suite struct EmbeddedTextSizingTests {
    @Test(arguments: [false, true]) func longerTextGrowsItsContainer(hiddenFirst: Bool) throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let root = UIView(frame: window.bounds)
        window.addSubview(root)
        let outer = UIStackView()
        outer.axis = .vertical
        outer.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(outer)
        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: root.topAnchor),
            outer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            outer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
        ])
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let child = UIView()
        child.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: container.topAnchor),
            child.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            container.bottomAnchor.constraint(equalTo: child.bottomAnchor),
            container.trailingAnchor.constraint(equalTo: child.trailingAnchor),
        ])
        let inner = UIStackView()
        inner.axis = .vertical
        inner.spacing = 4
        inner.translatesAutoresizingMaskIntoConstraints = false
        child.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: child.topAnchor, constant: 8),
            inner.leadingAnchor.constraint(equalTo: child.leadingAnchor, constant: 16),
            child.trailingAnchor.constraint(equalTo: inner.trailingAnchor, constant: 16),
            child.bottomAnchor.constraint(equalTo: inner.bottomAnchor),
        ])
        let title = UILabel()
        title.text = "Title"
        let body = UILabel()
        body.numberOfLines = 0
        body.text = "A short placeholder that wraps onto a second line at this width, maybe a third."
        inner.addArrangedSubview(title)
        inner.addArrangedSubview(body)
        let button = UIButton(type: .system)
        button.setTitle("Next", for: .normal)
        outer.addArrangedSubview(container)
        outer.addArrangedSubview(button)
        if hiddenFirst { container.isHidden = true }
        window.layoutIfNeeded()

        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = 24
        style.maximumLineHeight = 24
        let long = String(repeating: "Several more words arrive later from the network. ", count: 8)
        body.attributedText = NSAttributedString(string: long, attributes: [.font: UIFont.systemFont(ofSize: 16), .paragraphStyle: style])
        container.isHidden = false
        window.layoutIfNeeded()

        let needed = body.sizeThatFits(CGSize(width: body.bounds.width, height: .greatestFiniteMagnitude)).height
        #expect(body.bounds.height >= needed - 1)
        #expect(button.frame.minY >= container.frame.maxY - 0.5)
        #expect(container.convert(body.frame, from: inner).maxY <= container.bounds.height + 0.5)
        #expect(needed > 24 * 5)
    }

    /// An empty stack that's hidden keeps the zero height it had: the button below it still sizes its view.
    @Test func aHiddenEmptyStackStillAnchorsTheViewBelowIt() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let root = UIView(frame: window.bounds)
        window.addSubview(root)
        let outer = UIStackView()
        outer.axis = .vertical
        outer.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(outer)
        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: root.topAnchor),
            outer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            outer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
        ])
        let above = UIView()
        above.translatesAutoresizingMaskIntoConstraints = false
        above.heightAnchor.constraint(equalToConstant: 100).isActive = true
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let child = UIView()
        child.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: container.topAnchor),
            child.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            container.bottomAnchor.constraint(equalTo: child.bottomAnchor),
            container.trailingAnchor.constraint(equalTo: child.trailingAnchor),
        ])
        let stack = UIStackView()
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        let button = UIButton(type: .custom)
        button.setTitle("All", for: .normal)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addConstraint(NSLayoutConstraint(item: button, attribute: .height, relatedBy: .equal, toItem: nil,
                                                attribute: .notAnAttribute, multiplier: 1, constant: 48))
        child.addSubview(stack)
        child.addSubview(button)
        let guide = child.safeAreaLayoutGuide
        child.addConstraint(NSLayoutConstraint(item: guide, attribute: .trailing, relatedBy: .equal, toItem: button, attribute: .trailing, multiplier: 1, constant: 16))
        child.addConstraint(NSLayoutConstraint(item: stack, attribute: .leading, relatedBy: .equal, toItem: guide, attribute: .leading, multiplier: 1, constant: 16))
        child.addConstraint(NSLayoutConstraint(item: button, attribute: .top, relatedBy: .equal, toItem: stack, attribute: .bottom, multiplier: 1, constant: 32))
        child.addConstraint(NSLayoutConstraint(item: stack, attribute: .top, relatedBy: .equal, toItem: child, attribute: .top, multiplier: 1, constant: 0))
        child.addConstraint(NSLayoutConstraint(item: button, attribute: .leading, relatedBy: .equal, toItem: guide, attribute: .leading, multiplier: 1, constant: 16))
        child.addConstraint(NSLayoutConstraint(item: button, attribute: .bottom, relatedBy: .equal, toItem: child, attribute: .bottom, multiplier: 1, constant: -16))
        child.addConstraint(NSLayoutConstraint(item: guide, attribute: .trailing, relatedBy: .equal, toItem: stack, attribute: .trailing, multiplier: 1, constant: 16))
        outer.addArrangedSubview(above)
        outer.addArrangedSubview(container)
        window.layoutIfNeeded()
        stack.isHidden = true
        window.layoutIfNeeded()

        #expect(container.frame.minY == 100)
        #expect(container.frame.height == 96)
        #expect(button.frame == CGRect(x: 16, y: 32, width: 368, height: 48))
    }

}
