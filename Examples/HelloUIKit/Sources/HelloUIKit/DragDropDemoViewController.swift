import UIKit

/// Drag and drop and friends: drag letters between two collection views and a table (or reorder them),
/// drop onto a spring-loaded folder, drag selected text inside a text view, select dots with a mouse band,
/// pinch a grid between two layouts, an auto-advancing page control, a slider with ticks and search
/// suggestions.
final class DragDropDemoViewController: UIViewController {
    private let status = UILabel()
    private var lists: [LetterList] = []
    private var folderCount = 0
    private let folderLabel = UILabel()
    private lazy var folderDrop = FolderDrop(demo: self)
    private var dots: [UIView] = []
    private var grid: UICollectionView!
    private let gridItems = (1...12).map(String.init)
    private var small = UICollectionViewFlowLayout()
    private var large = UICollectionViewFlowLayout()
    private var transition: UICollectionViewTransitionLayout?
    private let pages = UIPageControl()
    private let pageLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Drag and Drop"
        view.backgroundColor = .systemGroupedBackground

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        view.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])

        status.font = .preferredFont(forTextStyle: .footnote)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        status.text = "Press and hold a letter, then drag it."
        stack.addArrangedSubview(status)

        stack.addArrangedSubview(header("Drag between lists (or reorder)"))
        let top = LetterList(letters: ["A", "B", "C", "D", "E"], color: .systemBlue, demo: self)
        let bottom = LetterList(letters: ["F", "G", "H"], color: .systemGreen, demo: self)
        let table = LetterTable(letters: ["I", "J", "K"], demo: self)
        lists = [top, bottom]
        stack.addArrangedSubview(top.view)
        stack.addArrangedSubview(bottom.view)
        stack.addArrangedSubview(table.view)
        retained.append(table)

        stack.addArrangedSubview(header("Spring-loaded folder (hover a letter over it)"))
        stack.addArrangedSubview(makeFolder())

        stack.addArrangedSubview(header("Text (select words, then drag them)"))
        stack.addArrangedSubview(makeText())

        stack.addArrangedSubview(header("Band selection (drag with a mouse)"))
        stack.addArrangedSubview(makeBand())

        stack.addArrangedSubview(header("Layout transition (pinch the grid)"))
        stack.addArrangedSubview(makeGrid())

        stack.addArrangedSubview(header("Auto-advancing page control"))
        stack.addArrangedSubview(makePages())

        stack.addArrangedSubview(header("Slider with ticks"))
        stack.addArrangedSubview(makeSlider())

        stack.addArrangedSubview(header("Search suggestions"))
        stack.addArrangedSubview(makeSearch())
    }

    /// Keeps the table's delegate object alive.
    private var retained: [AnyObject] = []

    func note(_ text: String) { status.text = text }

    private func header(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = text
        label.accessibilityTraits = .header
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        return label
    }

    private func card(height: CGFloat) -> UIView {
        let v = UIView()
        v.backgroundColor = .secondarySystemGroupedBackground
        v.layer.cornerRadius = 12
        v.translatesAutoresizingMaskIntoConstraints = false
        v.heightAnchor.constraint(equalToConstant: height).isActive = true
        return v
    }

    // MARK: Folder

    private func makeFolder() -> UIView {
        let folder = card(height: 90)
        folderLabel.text = "📁 Folder (0 letters)"
        folderLabel.textAlignment = .center
        folderLabel.font = .preferredFont(forTextStyle: .headline)
        folderLabel.translatesAutoresizingMaskIntoConstraints = false
        folder.addSubview(folderLabel)
        NSLayoutConstraint.activate([
            folderLabel.centerXAnchor.constraint(equalTo: folder.centerXAnchor),
            folderLabel.centerYAnchor.constraint(equalTo: folder.centerYAnchor),
        ])
        folder.addInteraction(UIDropInteraction(delegate: folderDrop))
        folder.addInteraction(UISpringLoadedInteraction { [weak self] _, _ in
            self?.note("The folder sprang open")
            self?.folderLabel.text = "📂 Opened (\(self?.folderCount ?? 0) letters)"
        })
        return folder
    }

    func folderReceived(_ letters: [String]) {
        folderCount += letters.count
        folderLabel.text = "📁 Folder (\(folderCount) letters)"
        note("Dropped \(letters.joined(separator: ", ")) into the folder")
    }

    // MARK: Text

    private func makeText() -> UIView {
        let text = UITextView()
        text.text = "Select some words and drag them elsewhere in this text, or into the search field below."
        text.font = .preferredFont(forTextStyle: .body)
        text.layer.cornerRadius = 12
        text.translatesAutoresizingMaskIntoConstraints = false
        text.heightAnchor.constraint(equalToConstant: 110).isActive = true
        return text
    }

    // MARK: Band selection

    private func makeBand() -> UIView {
        let canvas = card(height: 140)
        for row in 0..<3 {
            for column in 0..<8 {
                let dot = UIView(frame: CGRect(x: 16 + CGFloat(column) * 40, y: 20 + CGFloat(row) * 40, width: 20, height: 20))
                dot.layer.cornerRadius = 10
                dot.backgroundColor = .systemGray3
                canvas.addSubview(dot)
                dots.append(dot)
            }
        }
        canvas.addInteraction(UIBandSelectionInteraction { [weak self] band in
            guard let self, let rect = band.selectionRect ?? (band.state == .ended ? nil : .zero) else { return }
            var count = 0
            for dot in self.dots {
                let on = rect.intersects(dot.frame)
                dot.backgroundColor = on ? .systemBlue : .systemGray3
                if on { count += 1 }
            }
            self.note("Band selection: \(count) dots")
        })
        return canvas
    }

    // MARK: Layout transition

    private func makeGrid() -> UIView {
        small.itemSize = CGSize(width: 44, height: 44)
        small.minimumInteritemSpacing = 8
        small.minimumLineSpacing = 8
        large.itemSize = CGSize(width: 96, height: 96)
        large.minimumInteritemSpacing = 8
        large.minimumLineSpacing = 8
        grid = UICollectionView(frame: .zero, collectionViewLayout: small)
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.dataSource = gridSource
        grid.layer.cornerRadius = 12
        grid.contentInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.heightAnchor.constraint(equalToConstant: 220).isActive = true
        grid.addGestureRecognizer(UIPinchGestureRecognizer { [weak self] g in self?.pinched(g as! UIPinchGestureRecognizer) })
        return grid
    }

    private lazy var gridSource = GridSource(items: gridItems)

    private func pinched(_ pinch: UIPinchGestureRecognizer) {
        switch pinch.state {
        case .began:
            let target = grid.collectionViewLayout === small ? large : small
            transition = grid.startInteractiveTransition(to: target) { [weak self] completed, _ in
                self?.note(completed ? "Switched layouts" : "Kept the layout")
            }
        case .changed:
            guard let transition else { return }
            let growing = transition.nextLayout === large
            let progress = growing ? (pinch.scale - 1) : (1 - pinch.scale) * 2
            transition.transitionProgress = min(1, max(0, progress))
        case .ended:
            guard let transition else { return }
            transition.transitionProgress > 0.5 ? grid.finishInteractiveTransition() : grid.cancelInteractiveTransition()
            self.transition = nil
        default:
            if transition != nil { grid.cancelInteractiveTransition() }
            transition = nil
        }
    }

    // MARK: Page control

    private func makePages() -> UIView {
        let box = card(height: 70)
        pages.numberOfPages = 5
        pages.currentPageIndicatorTintColor = .systemBlue
        pages.pageIndicatorTintColor = .systemGray4
        let progress = UIPageControlTimerProgress(preferredDuration: 3)
        pages.progress = progress
        progress.resumeTimer()
        pages.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.pageLabel.text = "Page \(self.pages.currentPage + 1)"
        }, for: .valueChanged)
        pageLabel.text = "Page 1"
        pageLabel.textAlignment = .center
        for v in [pages, pageLabel] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(v)
        }
        NSLayoutConstraint.activate([
            pages.topAnchor.constraint(equalTo: box.topAnchor, constant: 6),
            pages.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            pageLabel.topAnchor.constraint(equalTo: pages.bottomAnchor, constant: 2),
            pageLabel.centerXAnchor.constraint(equalTo: box.centerXAnchor),
        ])
        return box
    }

    // MARK: Slider

    private func makeSlider() -> UIView {
        let slider = UISlider()
        slider.trackConfiguration = UISlider.TrackConfiguration(allowsTickValuesOnly: true, neutralValue: 0.5, numberOfTicks: 9)
        slider.value = 0.5
        slider.addAction(UIAction { [weak self, weak slider] _ in self?.note(String(format: "Slider: %.3f", slider?.value ?? 0)) }, for: .valueChanged)
        return slider
    }

    // MARK: Search

    private func makeSearch() -> UIView {
        let field = UISearchTextField()
        field.placeholder = "Fruit"
        field.searchSuggestions = ["Apples", "Bananas", "Cherries"].map {
            UISearchSuggestionItem(localizedSuggestion: $0, localizedDescription: "Fruit", iconImage: UIImage(systemName: "leaf"))
        }
        field.delegate = searchDelegate
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: 36).isActive = true
        return field
    }

    private lazy var searchDelegate = SearchDelegate(demo: self)
}

// MARK: - Helpers

private final class GridSource: NSObject, UICollectionViewDataSource {
    let items: [String]
    init(items: [String]) { self.items = items }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        cell.contentView.backgroundColor = UIColor(hue: CGFloat(indexPath.item) / 12, saturation: 0.5, brightness: 0.95, alpha: 1)
        cell.contentView.layer.cornerRadius = 8
        return cell
    }
}

private final class SearchDelegate: NSObject, UISearchTextFieldDelegate {
    weak var demo: DragDropDemoViewController?
    init(demo: DragDropDemoViewController) { self.demo = demo }
    func searchTextField(_ searchTextField: UISearchTextField, didSelect suggestion: any UISearchSuggestion) {
        searchTextField.text = suggestion.localizedSuggestion
        demo?.note("Chose the suggestion \(suggestion.localizedSuggestion ?? "")")
    }
}

private final class FolderDrop: NSObject, UIDropInteractionDelegate {
    weak var demo: DragDropDemoViewController?
    init(demo: DragDropDemoViewController) { self.demo = demo }
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
        session.canLoadObjects(ofClass: NSString.self)
    }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
        UIDropProposal(operation: .copy)
    }
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
        _ = session.loadObjects(ofClass: String.self) { [weak self] letters in self?.demo?.folderReceived(letters) }
    }
}

/// A horizontal row of letter tiles that drags its letters out and takes others in.
private final class LetterList: NSObject, UICollectionViewDataSource, UICollectionViewDragDelegate, UICollectionViewDropDelegate {
    var letters: [String]
    let color: UIColor
    weak var demo: DragDropDemoViewController?
    let view: UICollectionView

    init(letters: [String], color: UIColor, demo: DragDropDemoViewController) {
        self.letters = letters
        self.color = color
        self.demo = demo
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 64, height: 64)
        layout.minimumLineSpacing = 8
        view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init()
        view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "tile")
        view.dataSource = self
        view.dragDelegate = self
        view.dropDelegate = self
        view.backgroundColor = .secondarySystemGroupedBackground
        view.layer.cornerRadius = 12
        view.contentInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.heightAnchor.constraint(equalToConstant: 80).isActive = true
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { letters.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "tile", for: indexPath)
        var config = UIListContentConfiguration.cell()
        config.text = letters[indexPath.item]
        config.textProperties.color = .white
        config.textProperties.font = .preferredFont(forTextStyle: .title2)
        config.textProperties.alignment = .center
        cell.contentConfiguration = config
        cell.contentView.backgroundColor = color
        cell.contentView.layer.cornerRadius = 12
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: any UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        let item = UIDragItem(itemProvider: NSItemProvider(object: letters[indexPath.item] as NSString))
        item.localObject = letters[indexPath.item]
        return [item]
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: any UIDropSession,
                        withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
        UICollectionViewDropProposal(operation: collectionView.hasActiveDrag ? .move : .copy, intent: .insertAtDestinationIndexPath)
    }

    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: any UICollectionViewDropCoordinator) {
        let destination = coordinator.destinationIndexPath ?? IndexPath(item: letters.count, section: 0)
        for item in coordinator.items {
            if let source = item.sourceIndexPath {
                // A reorder within this row.
                let to = IndexPath(item: min(destination.item, letters.count - 1), section: 0)
                collectionView.performBatchUpdates {
                    self.letters.insert(self.letters.remove(at: source.item), at: to.item)
                    collectionView.moveItem(at: source, to: to)
                }
                coordinator.drop(item.dragItem, toItemAt: destination)
            } else {
                _ = item.dragItem.itemProvider.loadObject(ofClass: NSString.self) { [weak self] object, _ in
                    DispatchQueue.main.async {
                        guard let self, let letter = (object as? NSString).map({ String(describing: $0) }) else { return }
                        let at = min(destination.item, self.letters.count)
                        collectionView.performBatchUpdates {
                            self.letters.insert(letter, at: at)
                            collectionView.insertItems(at: [IndexPath(item: at, section: 0)])
                        }
                        self.demo?.note("Copied \(letter) into the row")
                    }
                }
            }
        }
    }
}

/// A table of letters that can be reordered and takes letters from elsewhere.
private final class LetterTable: NSObject, UITableViewDataSource, UITableViewDragDelegate, UITableViewDropDelegate {
    var letters: [String]
    weak var demo: DragDropDemoViewController?
    let view = UITableView(frame: .zero, style: .insetGrouped)

    init(letters: [String], demo: DragDropDemoViewController) {
        self.letters = letters
        self.demo = demo
        super.init()
        view.dataSource = self
        view.dragDelegate = self
        view.dropDelegate = self
        view.isScrollEnabled = false
        view.layer.cornerRadius = 12
        view.translatesAutoresizingMaskIntoConstraints = false
        view.heightAnchor.constraint(equalToConstant: 260).isActive = true
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { letters.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row") ?? UITableViewCell(style: .default, reuseIdentifier: "row")
        cell.textLabel?.text = "Letter \(letters[indexPath.row])"
        return cell
    }

    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { true }

    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        letters.insert(letters.remove(at: sourceIndexPath.row), at: destinationIndexPath.row)
        demo?.note("Moved a row to \(destinationIndexPath.row + 1)")
    }

    func tableView(_ tableView: UITableView, itemsForBeginning session: any UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        let item = UIDragItem(itemProvider: NSItemProvider(object: letters[indexPath.row] as NSString))
        item.localObject = letters[indexPath.row]
        return [item]
    }

    func tableView(_ tableView: UITableView, dropSessionDidUpdate session: any UIDropSession,
                   withDestinationIndexPath destinationIndexPath: IndexPath?) -> UITableViewDropProposal {
        UITableViewDropProposal(operation: tableView.hasActiveDrag ? .move : .copy, intent: .insertAtDestinationIndexPath)
    }

    func tableView(_ tableView: UITableView, performDropWith coordinator: any UITableViewDropCoordinator) {
        let destination = coordinator.destinationIndexPath ?? IndexPath(row: letters.count, section: 0)
        for item in coordinator.items {
            // Letters from elsewhere load into a placeholder row first.
            let placeholder = UITableViewDropPlaceholder(insertionIndexPath: destination, reuseIdentifier: "row", rowHeight: 44)
            placeholder.cellUpdateHandler = { $0.textLabel?.text = "Loading…" }
            let context = coordinator.drop(item.dragItem, to: placeholder)
            _ = item.dragItem.itemProvider.loadObject(ofClass: NSString.self) { [weak self] object, _ in
                DispatchQueue.main.async {
                    guard let self, let letter = (object as? NSString).map({ String(describing: $0) }) else {
                        _ = context.deletePlaceholder()
                        return
                    }
                    _ = context.commitInsertion { ip in self.letters.insert(letter, at: ip.row) }
                    self.demo?.note("Copied \(letter) into the table")
                }
            }
        }
    }
}
