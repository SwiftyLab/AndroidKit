import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

// The numbers these tests expect are what an iOS 27 simulator gives for the same code.

/// Records the geometry dequeued views have while the data source configures them.
@MainActor private final class GeometryRecordingModel: NSObject, UICollectionViewDataSource, UITableViewDataSource, UITableViewDelegate {
    struct Seen { var frame: CGRect; var bounds: CGRect; var content: CGRect; var inList: Bool }
    var items = 2
    var rowHeight: CGFloat = 60
    var cells: [IndexPath: Seen] = [:]
    var supplementaries: [IndexPath: Seen] = [:]

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        if cells[indexPath] == nil {
            cells[indexPath] = Seen(frame: cell.frame, bounds: cell.bounds, content: cell.contentView.frame, inList: cell.superview === collectionView)
        }
        return cell
    }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        let view = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "supp", for: indexPath)
        supplementaries[indexPath] = Seen(frame: view.frame, bounds: view.bounds, content: view.bounds, inList: view.superview === collectionView)
        return view
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items }
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat { rowHeight }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cells[indexPath] = Seen(frame: cell.frame, bounds: cell.bounds, content: cell.contentView.frame, inList: cell.superview === tableView)
        return cell
    }
}

/// A row of a title, a flexible spacer and a 32-point button, 16 points from the top and bottom: 64 points tall.
@MainActor private final class StackRowCell: UICollectionViewCell {
    override init(frame: CGRect) {
        super.init(frame: frame)
        let stack = UIStackView()
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        let label = UILabel()
        label.text = "Title"
        label.numberOfLines = 0
        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        let button = UIButton(type: .system)
        button.setTitle("Action", for: .normal)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 32).isActive = true
        for v in [label, spacer, button] { stack.addArrangedSubview(v) }
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Counts the setters Auto Layout and the frame go through.
@MainActor private final class SetterCountingView: UIView {
    var boundsSets = 0
    var centerSets = 0
    override var bounds: CGRect { didSet { boundsSets += 1 } }
    override var center: CGPoint { didSet { centerSets += 1 } }
}

/// Rounds itself into a circle whenever its bounds are set, a common way to make a round view.
@MainActor private final class SelfRoundingView: UIView {
    override var bounds: CGRect { didSet { layer.cornerRadius = min(bounds.width, bounds.height) / 2 } }
}

/// A table cell used as a section header: a vertical stack 32 points from the top and 16 from the bottom of a
/// title and a detail line that's hidden unless set.
@MainActor private final class StackHeaderCell: UITableViewCell {
    let stack = UIStackView()
    let title = UILabel()
    let detail = UILabel()
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setContentHuggingPriority(.required, for: .vertical)
        stack.setContentCompressionResistancePriority(.required, for: .vertical)
        title.numberOfLines = 0
        title.setContentHuggingPriority(UILayoutPriority(750), for: .vertical)
        title.setContentCompressionResistancePriority(.required, for: .vertical)
        detail.numberOfLines = 0
        detail.setContentHuggingPriority(UILayoutPriority(751), for: .vertical)
        detail.setContentCompressionResistancePriority(UILayoutPriority(999), for: .vertical)
        detail.isHidden = true
        stack.addArrangedSubview(title)
        stack.addArrangedSubview(detail)
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 32),
            contentView.bottomAnchor.constraint(equalTo: stack.bottomAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            contentView.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: 16),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Text whose lines are exactly `lineHeight` tall, whatever the font.
    static func text(_ s: String, lineHeight: CGFloat, font: UIFont) -> NSAttributedString {
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = lineHeight
        p.maximumLineHeight = lineHeight
        p.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: s, attributes: [.paragraphStyle: p, .font: font])
    }
}

/// Three grouped sections whose headers are cells dequeued from the table; only the first has a detail line.
@MainActor private final class CellHeaderModel: NSObject, UITableViewDataSource, UITableViewDelegate {
    var headers: [Int: StackHeaderCell] = [:]
    func numberOfSections(in tableView: UITableView) -> Int { 3 }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 2 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
    }
    func tableView(_ tableView: UITableView, estimatedHeightForHeaderInSection section: Int) -> CGFloat { 90 }
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat { .leastNonzeroMagnitude }
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let cell = tableView.dequeueReusableCell(withIdentifier: "header") as! StackHeaderCell
        cell.title.attributedText = StackHeaderCell.text(section == 1 ? "Second" : "First", lineHeight: 24, font: cell.title.font)
        if section == 0 {
            cell.detail.isHidden = false
            cell.detail.attributedText = StackHeaderCell.text("Detail", lineHeight: 17, font: cell.detail.font)
        }
        headers[section] = cell
        return cell
    }
}

@MainActor private func makeWindow() -> UIWindow {
    useTestFonts()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    return window
}

extension SharedStateTests {
@MainActor @Suite struct ListGeometryRegressionTests {
    @Test func dequeuedCellHasItsItemsGeometryInCellForItem() {
        let window = makeWindow()
        let model = GeometryRecordingModel()
        let flow = UICollectionViewFlowLayout()
        flow.itemSize = CGSize(width: 100, height: 50)
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 600), collectionViewLayout: flow)
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        cv.dataSource = model
        window.addSubview(cv)
        window.layoutIfNeeded()
        for item in 0..<2 {
            let ip = IndexPath(item: item, section: 0)
            let seen = try! #require(model.cells[ip])
            #expect(seen.frame == flow.layoutAttributesForItem(at: ip)?.frame)
            #expect(seen.bounds == CGRect(x: 0, y: 0, width: 100, height: 50))
            #expect(seen.content == CGRect(x: 0, y: 0, width: 100, height: 50))
            #expect(seen.inList)
        }
    }

    @Test func dequeuedSupplementaryAndCellsOfACompositionalLayoutArePlaced() {
        let window = makeWindow()
        let model = GeometryRecordingModel()
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(0.5), heightDimension: .absolute(80)))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(80)),
                                                       subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.boundarySupplementaryItems = [NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(30)), elementKind: "head", alignment: .top)]
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 600), collectionViewLayout: UICollectionViewCompositionalLayout(section: section))
        cv.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        cv.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "head", withReuseIdentifier: "supp")
        cv.dataSource = model
        window.addSubview(cv)
        window.layoutIfNeeded()
        #expect(model.cells[IndexPath(item: 0, section: 0)]?.frame == CGRect(x: 0, y: 30, width: 200, height: 80))
        #expect(model.cells[IndexPath(item: 1, section: 0)]?.frame == CGRect(x: 200, y: 30, width: 200, height: 80))
        #expect(model.cells[IndexPath(item: 1, section: 0)]?.content == CGRect(x: 0, y: 0, width: 200, height: 80))
        #expect(model.supplementaries[IndexPath(item: 0, section: 0)]?.frame == CGRect(x: 0, y: 0, width: 400, height: 30))
        #expect(model.supplementaries[IndexPath(item: 0, section: 0)]?.inList == true)
    }

    @Test func estimatedCompositionalItemsSizeToTheirContent() {
        let window = makeWindow()
        let model = GeometryRecordingModel()
        let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(450))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = 8
        let layout = UICollectionViewCompositionalLayout(section: section)
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: layout)
        cv.register(StackRowCell.self, forCellWithReuseIdentifier: "cell")
        cv.dataSource = model
        window.addSubview(cv)
        window.layoutIfNeeded()
        // The data source sees the estimate first, as on iOS...
        #expect(model.cells[IndexPath(item: 0, section: 0)]?.bounds == CGRect(x: 0, y: 0, width: 400, height: 450))
        #expect(model.cells[IndexPath(item: 0, section: 0)]?.content == CGRect(x: 0, y: 0, width: 400, height: 450))
        // ...and the items end up as tall as their content.
        #expect(layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame == CGRect(x: 0, y: 0, width: 400, height: 64))
        #expect(layout.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))?.frame == CGRect(x: 0, y: 72, width: 400, height: 64))
        #expect(cv.cellForItem(at: IndexPath(item: 1, section: 0))?.frame == CGRect(x: 0, y: 72, width: 400, height: 64))
        #expect(cv.contentSize == CGSize(width: 400, height: 136))
    }

    @Test func stackThatDoesntStretchItsViewsHugsThemWhenFittedLoosely() {
        for alignment in [UIStackView.Alignment.center, .leading, .fill] {
            let host = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 450))
            let stack = UIStackView()
            stack.alignment = alignment
            stack.translatesAutoresizingMaskIntoConstraints = false
            let spacer = UIView()
            let fixed = UIView()
            fixed.translatesAutoresizingMaskIntoConstraints = false
            fixed.heightAnchor.constraint(equalToConstant: 32).isActive = true
            fixed.widthAnchor.constraint(equalToConstant: 60).isActive = true
            stack.addArrangedSubview(spacer)
            stack.addArrangedSubview(fixed)
            host.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: host.topAnchor, constant: 16), stack.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -16),
                stack.leadingAnchor.constraint(equalTo: host.leadingAnchor), stack.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            ])
            let fit = host.systemLayoutSizeFitting(CGSize(width: 400, height: 450), withHorizontalFittingPriority: .required,
                                                   verticalFittingPriority: .fittingSizeLevel)
            #expect(fit == CGSize(width: 400, height: 64), "\(alignment.rawValue)")
            guard alignment != .fill else { continue }
            host.layoutIfNeeded()
            // At the host's own height, a spacer that sizes nothing across stays flat.
            #expect(spacer.frame.height == 0, "\(alignment.rawValue)")
            #expect(spacer.frame.minY == (alignment == .center ? 209 : 0), "\(alignment.rawValue)")
        }
    }

    @Test func dequeuedTableCellHasItsRowsFrameInCellForRow() {
        let window = makeWindow()
        let model = GeometryRecordingModel()
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 600), style: .plain)
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.dataSource = model
        table.delegate = model
        window.addSubview(table)
        window.layoutIfNeeded()
        #expect(model.cells[IndexPath(row: 0, section: 0)]?.frame == CGRect(x: 0, y: 0, width: 400, height: 60))
        #expect(model.cells[IndexPath(row: 1, section: 0)]?.frame == CGRect(x: 0, y: 60, width: 400, height: 60))
        #expect(model.cells[IndexPath(row: 1, section: 0)]?.content == CGRect(x: 0, y: 0, width: 400, height: 60))
        #expect(model.cells[IndexPath(row: 1, section: 0)]?.inList == true)
        // Without an index path the table can't know the row: the cell keeps its size.
        #expect(table.dequeueReusableCell(withIdentifier: "cell")?.frame.size == CGSize(width: 320, height: 44))
    }

    @Test func autoLayoutSetsBoundsEachPassButAFrameDoesnt() {
        // Assigning the frame doesn't go through the bounds and center setters.
        let plain = SetterCountingView(frame: .zero)
        plain.frame = CGRect(x: 10, y: 20, width: 30, height: 40)
        #expect(plain.boundsSets == 0 && plain.centerSets == 0)

        // Auto Layout does: the bounds every time it lays the view out, even at the same size; the center when it moves.
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        let placed = SetterCountingView(frame: CGRect(x: 10, y: 10, width: 48, height: 48))
        placed.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(placed)
        NSLayoutConstraint.activate([
            placed.widthAnchor.constraint(equalToConstant: 48), placed.heightAnchor.constraint(equalToConstant: 48),
            placed.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 10), placed.topAnchor.constraint(equalTo: host.topAnchor, constant: 10),
        ])
        placed.boundsSets = 0
        placed.centerSets = 0
        host.layoutIfNeeded()
        #expect(placed.boundsSets == 1 && placed.centerSets == 0)
        host.setNeedsLayout()
        host.layoutIfNeeded()
        #expect(placed.boundsSets == 2 && placed.centerSets == 0)

        let moved = SetterCountingView(frame: .zero)
        moved.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(moved)
        NSLayoutConstraint.activate([
            moved.widthAnchor.constraint(equalToConstant: 48), moved.heightAnchor.constraint(equalToConstant: 48),
            moved.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 70), moved.topAnchor.constraint(equalTo: host.topAnchor, constant: 10),
        ])
        moved.boundsSets = 0
        moved.centerSets = 0
        host.layoutIfNeeded()
        #expect(moved.boundsSets == 1 && moved.centerSets == 1)
        #expect(moved.center == CGPoint(x: 94, y: 34))
    }

    @Test func viewThatRoundsItselfInBoundsIsRoundAfterLayoutAtItsStartingSize() {
        // Its starting frame (from a document, say) is already the size its constraints give it.
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        let round = SelfRoundingView(frame: CGRect(x: 10, y: 10, width: 48, height: 48))
        round.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(round)
        NSLayoutConstraint.activate([
            round.widthAnchor.constraint(equalToConstant: 48), round.heightAnchor.constraint(equalToConstant: 48),
            round.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 10), round.topAnchor.constraint(equalTo: host.topAnchor, constant: 10),
        ])
        #expect(round.layer.cornerRadius == 0)
        host.layoutIfNeeded()
        #expect(round.layer.cornerRadius == 24)
    }

    @Test func cellUsedAsAGroupedHeaderSizesToItsContent() {
        let window = makeWindow()
        let model = CellHeaderModel()
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: .grouped)
        table.register(StackHeaderCell.self, forCellReuseIdentifier: "header")
        table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.sectionHeaderTopPadding = 0
        table.dataSource = model
        table.delegate = model
        window.addSubview(table)
        window.layoutIfNeeded()
        // 32 + 24 + 8 + 17 + 16, and a point for the cell's separator; the hidden detail line takes no spacing.
        #expect(table.rectForHeader(inSection: 0).height == 98)
        #expect(table.rectForHeader(inSection: 1).height == 73)
        #expect(table.rectForHeader(inSection: 2).height == 73)
        #expect(model.headers[0]?.stack.frame == CGRect(x: 16, y: 32, width: 368, height: 50))
        #expect(model.headers[1]?.stack.frame == CGRect(x: 16, y: 32, width: 368, height: 25))
        #expect(model.headers[1]?.title.frame.height == 25)
    }

    @Test func tableCellFittingSizeAddsAPointForTheSeparator() {
        let cell = StackHeaderCell(style: .default, reuseIdentifier: nil)
        cell.title.attributedText = StackHeaderCell.text("Title", lineHeight: 24, font: cell.title.font)
        let content = cell.contentView.systemLayoutSizeFitting(CGSize(width: 400, height: 0), withHorizontalFittingPriority: .required,
                                                               verticalFittingPriority: .fittingSizeLevel)
        let whole = cell.systemLayoutSizeFitting(CGSize(width: 400, height: 0), withHorizontalFittingPriority: .required,
                                                 verticalFittingPriority: .fittingSizeLevel)
        #expect(content == CGSize(width: 400, height: 72))
        #expect(whole == CGSize(width: 400, height: 73))
    }
}
}
