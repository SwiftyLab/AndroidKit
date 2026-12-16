import UIKit

/// A flow-layout grid of colored squares in six sections, each under a header that pins to the top
/// while its section scrolls. The column count follows the width, so rotating re-flows the grid; tap a
/// square to select it. The title counts the cells made so far.
final class CollectionViewDemoViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let layout = UICollectionViewFlowLayout()
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private var shownCount = -1

    private static let sections: [(String, UIColor)] = [
        ("Blues", .systemBlue), ("Pinks", .systemPink), ("Greens", .systemGreen),
        ("Oranges", .systemOrange), ("Purples", .systemPurple), ("Teals", .systemTeal),
    ]
    private static let itemsPerSection = 30

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 8, left: 12, bottom: 16, right: 12)
        layout.headerReferenceSize = CGSize(width: 0, height: 40)
        layout.sectionHeadersPinToVisibleBounds = true
        collectionView.register(SwatchCell.self, forCellWithReuseIdentifier: "swatch")
        collectionView.register(HeaderView.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "header")
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.alwaysBounceVertical = true
        view.addSubview(collectionView)
        updateTitle()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        collectionView.frame = view.bounds
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // The first cells are made in the collection view's first layout, which may come after this.
        DispatchQueue.main.async { self.updateTitle() }
    }

    private func updateTitle() {
        guard SwatchCell.made != shownCount else { return }
        shownCount = SwatchCell.made
        title = "Grid: \(shownCount) cells"
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { Self.sections.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { Self.itemsPerSection }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "swatch", for: indexPath) as! SwatchCell
        let base = Self.sections[indexPath.section].1
        let shade = 0.55 + 0.45 * CGFloat(indexPath.item % 10) / 9
        cell.contentView.backgroundColor = base.withAlphaComponent(shade)
        cell.label.text = "\(indexPath.item + 1)"
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath) as! HeaderView
        header.label.text = Self.sections[indexPath.section].0
        return header
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let inset = layout.sectionInset
        let width = collectionView.bounds.width - collectionView.safeAreaInsets.left - collectionView.safeAreaInsets.right - inset.left - inset.right
        let columns = max(3, Int((width + 8) / 98))
        let side = floor((width - CGFloat(columns - 1) * 8) / CGFloat(columns))
        return CGSize(width: side, height: side)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { updateTitle() }
}

private final class SwatchCell: UICollectionViewCell {
    static var made = 0
    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        Self.made += 1
        contentView.layer.cornerRadius = 12
        contentView.clipsToBounds = true
        label.font = .boldSystemFont(ofSize: 20)
        label.textColor = .white
        label.textAlignment = .center
        contentView.addSubview(label)
        let selected = UIView()
        selected.layer.cornerRadius = 16
        selected.layer.borderWidth = 4
        selected.layer.borderColor = UIColor.label.cgColor
        selectedBackgroundView = selected
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isHighlighted: Bool {
        didSet { contentView.alpha = isHighlighted ? 0.5 : 1 }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        contentView.frame = bounds.insetBy(dx: 6, dy: 6)
        label.frame = contentView.bounds
        selectedBackgroundView?.frame = bounds
    }
}

private final class HeaderView: UICollectionReusableView {
    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemBackground
        label.font = .systemFont(ofSize: 20, weight: .bold)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 16, dy: 0)
    }
}
