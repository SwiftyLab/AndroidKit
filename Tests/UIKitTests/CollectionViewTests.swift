import Testing
import UIKitPlatform
@testable import UIKit

@MainActor final class GridModel: NSObject, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    var items: [Int]
    var sizes: [IndexPath: CGSize] = [:]
    var headers = false
    var selected: [IndexPath] = []
    var deselected: [IndexPath] = []

    init(items: [Int]) { self.items = items }

    func numberOfSections(in collectionView: UICollectionView) -> Int { items.count }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items[section] }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
    }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath)
    }
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        sizes[indexPath] ?? (collectionViewLayout as! UICollectionViewFlowLayout).itemSize
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { selected.append(indexPath) }
    func collectionView(_ collectionView: UICollectionView, didDeselectItemAt indexPath: IndexPath) { deselected.append(indexPath) }
}

@MainActor private func makeGrid(_ model: GridModel, layout: UICollectionViewLayout? = nil, size: CGSize = CGSize(width: 400, height: 800))
    -> (UIWindow, UICollectionView, UICollectionViewFlowLayout?, ScrollTouchDriver) {
    useTestFonts()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let flow = layout == nil ? UICollectionViewFlowLayout() : nil
    flow?.itemSize = CGSize(width: 100, height: 100)
    flow?.minimumInteritemSpacing = 10
    flow?.minimumLineSpacing = 10
    let cv = UICollectionView(frame: CGRect(origin: .zero, size: size), collectionViewLayout: layout ?? flow!)
    cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
    cv.register(UICollectionReusableView.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "header")
    cv.dataSource = model
    cv.delegate = model
    window.addSubview(cv)
    window.layoutIfNeeded()
    return (window, cv, flow, ScrollTouchDriver(window: window))
}

/// A cell that Auto Layout sizes to 120 x 30.
final class SizedCell: UICollectionViewCell {
    override init(frame: CGRect) {
        super.init(frame: frame)
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(box)
        NSLayoutConstraint.activate([
            box.topAnchor.constraint(equalTo: contentView.topAnchor),
            box.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            box.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            box.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            box.widthAnchor.constraint(equalToConstant: 120),
            box.heightAnchor.constraint(equalToConstant: 30),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// A layout that stacks every item in one column of 50-point rows.
final class ColumnLayout: UICollectionViewLayout {
    var prepared = 0
    private var count = 0
    override func prepare() {
        prepared += 1
        count = collectionView?.numberOfItems(inSection: 0) ?? 0
    }
    override var collectionViewContentSize: CGSize { CGSize(width: collectionView?.bounds.width ?? 0, height: CGFloat(count) * 50) }
    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        let first = max(0, Int(rect.minY / 50)), last = min(count - 1, Int(rect.maxY / 50))
        guard first <= last else { return [] }
        return (first...last).compactMap { layoutAttributesForItem(at: IndexPath(item: $0, section: 0)) }
    }
    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        let a = UICollectionViewLayoutAttributes(forCellWith: indexPath)
        a.frame = CGRect(x: 0, y: CGFloat(indexPath.item) * 50, width: collectionView?.bounds.width ?? 0, height: 50)
        return a
    }
}

extension SharedStateTests {
@MainActor @Suite struct CollectionViewTests {
    @Test func flowLayoutGrid() {
        let model = GridModel(items: [10])
        let (_, cv, flow, _) = makeGrid(model)
        // Three 100-point items fit in 400 points with 10-point spacing; the leftover space is spread out.
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame == CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))?.frame == CGRect(x: 150, y: 0, width: 100, height: 100))
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 2, section: 0))?.frame == CGRect(x: 300, y: 0, width: 100, height: 100))
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 3, section: 0))?.frame.minY == 110)
        // The last line's single item is centered on its own.
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 9, section: 0))?.frame.minY == 330)
        #expect(cv.contentSize == CGSize(width: 400, height: 430))
        #expect(cv.visibleCells.count == 10)
        #expect(cv.cellForItem(at: IndexPath(item: 4, section: 0))?.frame == CGRect(x: 150, y: 110, width: 100, height: 100))
        #expect(cv.indexPathForItem(at: CGPoint(x: 160, y: 120)) == IndexPath(item: 4, section: 0))
        #expect(cv.indexPathForItem(at: CGPoint(x: 120, y: 50)) == nil)  // in the spacing

        flow!.sectionInset = UIEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        cv.layoutIfNeeded()
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame.origin == CGPoint(x: 20, y: 20))
        #expect(cv.contentSize.height == CGFloat(20 + 4 * 100 + 3 * 10 + 20))
    }

    @Test func headersAndDelegateSizes() {
        let model = GridModel(items: [2, 2])
        model.sizes[IndexPath(item: 1, section: 1)] = CGSize(width: 100, height: 150)
        let (_, cv, flow, _) = makeGrid(model)
        flow!.headerReferenceSize = CGSize(width: 0, height: 40)
        cv.layoutIfNeeded()
        let header1 = cv.layoutAttributesForSupplementaryElement(ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 1))
        #expect(header1?.frame == CGRect(x: 0, y: 140, width: 400, height: 40))
        #expect(cv.supplementaryView(forElementKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 1))?.frame == header1?.frame)
        #expect(cv.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader).count == 2)
        // Items on a line are centered on the line's tallest.
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 0, section: 1))?.frame.midY == CGFloat(180 + 75))
        #expect(cv.contentSize.height == CGFloat(140 + 40 + 150))
    }

    @Test func horizontalFlow() {
        let model = GridModel(items: [20])
        let (_, cv, flow, _) = makeGrid(model, size: CGSize(width: 400, height: 210))
        flow!.scrollDirection = .horizontal
        cv.layoutIfNeeded()
        // Two rows of 100 fit in 210; items fill columns top to bottom.
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))?.frame.origin == CGPoint(x: 0, y: 110))
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 2, section: 0))?.frame.origin == CGPoint(x: 110, y: 0))
        #expect(cv.contentSize == CGSize(width: CGFloat(10 * 100 + 9 * 10), height: 210))
        cv.scrollToItem(at: IndexPath(item: 10, section: 0), at: .left, animated: false)
        #expect(cv.contentOffset.x == 550)
    }

    @Test func cellsAreReused() {
        let model = GridModel(items: [3000])
        let (_, cv, _, _) = makeGrid(model)
        let initial = cv.visibleCells.count
        #expect(initial == 24)  // 8 lines (800 / 110, rounded up) of 3
        for y in stride(from: 0, through: 50_000, by: 133) {
            cv.contentOffset = CGPoint(x: 0, y: CGFloat(y))
            cv.layoutIfNeeded()
        }
        #expect(cv._cellsCreated <= initial + 6)
        #expect(cv.visibleCells.count <= initial + 3)
    }

    @Test func tapSelects() {
        let model = GridModel(items: [6])
        let (_, cv, _, driver) = makeGrid(model)
        driver.tap(CGPoint(x: 50, y: 50))
        #expect(model.selected == [IndexPath(item: 0, section: 0)])
        #expect(cv.cellForItem(at: IndexPath(item: 0, section: 0))?.isSelected == true)
        driver.tap(CGPoint(x: 200, y: 160))
        #expect(model.selected.last == IndexPath(item: 4, section: 0))
        #expect(model.deselected == [IndexPath(item: 0, section: 0)])
        #expect(cv.indexPathsForSelectedItems == [IndexPath(item: 4, section: 0)])
        cv.deselectItem(at: IndexPath(item: 4, section: 0), animated: false)
        #expect(cv.indexPathsForSelectedItems?.isEmpty ?? true)
    }

    @Test func updatesKeepCells() {
        let model = GridModel(items: [6])
        let (_, cv, _, _) = makeGrid(model)
        let cell3 = cv.cellForItem(at: IndexPath(item: 3, section: 0))
        model.items = [7]
        cv.insertItems(at: [IndexPath(item: 0, section: 0)])
        cv.layoutIfNeeded()
        #expect(cv.cellForItem(at: IndexPath(item: 4, section: 0)) === cell3)
        #expect(cv.visibleCells.count == 7)
        model.items = [5]
        cv.performBatchUpdates {
            cv.deleteItems(at: [IndexPath(item: 0, section: 0), IndexPath(item: 6, section: 0)])
        }
        cv.layoutIfNeeded()
        #expect(cv.cellForItem(at: IndexPath(item: 3, section: 0)) === cell3)
        #expect(cv.numberOfItems(inSection: 0) == 5)
        model.items = [2]
        cv.reloadData()
        cv.layoutIfNeeded()
        #expect(cv.visibleCells.count == 2)
    }

    @Test func customLayoutSubclass() {
        let model = GridModel(items: [100])
        let layout = ColumnLayout()
        let (_, cv, _, _) = makeGrid(model, layout: layout)
        #expect(layout.collectionView === cv)
        #expect(layout.prepared >= 1)
        #expect(cv.contentSize == CGSize(width: 400, height: 5000))
        #expect(cv.visibleCells.count == 17)  // 0 through 16 touch the 800-point rect
        #expect(cv.cellForItem(at: IndexPath(item: 5, section: 0))?.frame == CGRect(x: 0, y: 250, width: 400, height: 50))
        cv.scrollToItem(at: IndexPath(item: 50, section: 0), at: .top, animated: false)
        cv.layoutIfNeeded()
        #expect(cv.contentOffset.y == 2500)
        #expect(cv.indexPathsForVisibleItems.first == IndexPath(item: 50, section: 0))
        let prepared = layout.prepared
        layout.invalidateLayout()
        cv.layoutIfNeeded()
        #expect(layout.prepared == prepared + 1)
    }

    @Test func pinnedHeadersStayAtTheTopUntilPushedOut() {
        let model = GridModel(items: [30, 30])
        let (_, cv, flow, _) = makeGrid(model)
        flow!.headerReferenceSize = CGSize(width: 0, height: 40)
        flow!.sectionHeadersPinToVisibleBounds = true
        cv.layoutIfNeeded()
        let kind = UICollectionView.elementKindSectionHeader
        // Section 0: a 40-point header and 10 lines of 100 with 10 between: 40 + 1090.
        cv.contentOffset = CGPoint(x: 0, y: 500)
        cv.layoutIfNeeded()
        let header0 = cv.supplementaryView(forElementKind: kind, at: IndexPath(item: 0, section: 0))
        #expect(header0?.frame.minY == 500)
        #expect(header0?.layer.zPosition ?? 0 > 0)
        // Near the end of section 0 the next header pushes it up.
        cv.contentOffset = CGPoint(x: 0, y: 1100)
        cv.layoutIfNeeded()
        #expect(cv.supplementaryView(forElementKind: kind, at: IndexPath(item: 0, section: 0))?.frame.maxY == 1130)
        #expect(cv.supplementaryView(forElementKind: kind, at: IndexPath(item: 0, section: 1))?.frame.minY == 1130)
    }

    @Test func tapOnPinnedHeaderDoesNotSelectTheItemUnderIt() {
        let model = GridModel(items: [60])
        let (window, cv, flow, driver) = makeGrid(model)
        flow!.headerReferenceSize = CGSize(width: 0, height: 40)
        flow!.sectionHeadersPinToVisibleBounds = true
        cv.contentOffset = CGPoint(x: 0, y: 500)
        cv.layoutIfNeeded()
        // The header covers 500...540, over the line of items at 480...580.
        #expect(cv.indexPathForItem(at: CGPoint(x: 50, y: 520)) != nil)
        #expect(window.hitTest(CGPoint(x: 50, y: 20), with: nil) is UICollectionReusableView)
        driver.tap(CGPoint(x: 50, y: 20))
        #expect(model.selected.isEmpty)
        driver.tap(CGPoint(x: 50, y: 60))
        #expect(model.selected.count == 1)
    }

    @Test func estimatedItemSizeMeasuresCells() {
        useTestFonts()
        let model = GridModel(items: [4])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        window.isHidden = false
        let flow = UICollectionViewFlowLayout()
        flow.estimatedItemSize = UICollectionViewFlowLayout.automaticSize
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: flow)
        cv.register(SizedCell.self, forCellWithReuseIdentifier: "cell")
        cv.dataSource = model
        window.addSubview(cv)
        window.layoutIfNeeded()
        #expect(cv.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.size == CGSize(width: 120, height: 30))
        #expect(cv.cellForItem(at: IndexPath(item: 3, section: 0))?.frame.size == CGSize(width: 120, height: 30))
    }

    @Test func layoutAttributesCopy() {
        let a = UICollectionViewLayoutAttributes(forSupplementaryViewOfKind: "kind", with: IndexPath(item: 1, section: 2))
        a.frame = CGRect(x: 1, y: 2, width: 3, height: 4)
        a.zIndex = 5
        let b = a.copy() as! UICollectionViewLayoutAttributes
        #expect(b.isEqual(a))
        #expect(b.representedElementKind == "kind" && b.representedElementCategory == .supplementaryView)
        #expect(b.center == CGPoint(x: 2.5, y: 4))
        b.alpha = 0.5
        #expect(!b.isEqual(a))
    }
}
}
