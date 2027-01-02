import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

/// A platform accessibility service that records what UIKit sends it.
private final class RecordingService: AccessibilityService {
    var exposesElements = true
    weak var treeClient: (any AccessibilityTreeClient)?
    var trees: [AccessibilityTree] = []
    var events: [AccessibilityEvent] = []
    func currentSettings() -> AccessibilitySettings { AccessibilitySettings() }
    func announce(_ text: String) {}
    func update(_ tree: AccessibilityTree) { trees.append(tree) }
    func send(_ event: AccessibilityEvent) { events.append(event) }
}

private final class FontScaleService: AccessibilityService {
    var settings = AccessibilitySettings()
    func currentSettings() -> AccessibilitySettings { settings }
    func announce(_ text: String) {}
}

/// Numbered rows, optionally with a text field in some of them.
@MainActor private final class Numbers: NSObject, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {
    var count: Int
    var highlight = true
    var fieldRows: Set<Int> = []
    var didEndEditing: (() -> Void)?

    init(_ count: Int) { self.count = count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row") ?? UITableViewCell(style: .default, reuseIdentifier: "row")
        cell.textLabel?.text = "Row \(indexPath.row)"
        let field = cell.contentView.subviews.first { $0 is UITextField } as? UITextField
        if fieldRows.contains(indexPath.row) {
            let f = field ?? {
                let f = UITextField(frame: CGRect(x: 200, y: 5, width: 150, height: 30))
                f.delegate = self
                cell.contentView.addSubview(f)
                return f
            }()
            f.isHidden = false
        } else {
            field?.isHidden = true
        }
        return cell
    }
    func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool { highlight }
    func textFieldDidEndEditing(_ textField: UITextField) { didEndEditing?() }
}

@MainActor private final class Strip: NSObject, UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 20 }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        let label = cell.contentView.subviews.first as? UILabel ?? {
            let l = UILabel(frame: cell.contentView.bounds)
            cell.contentView.addSubview(l)
            return l
        }()
        label.text = "Item \(indexPath.item)"
        return cell
    }
}

extension SharedStateTests {
/// Regression tests for accessibility, text input, lists and layout.
@MainActor @Suite(.serialized) struct AccessibilityAndLayoutRegressionTests {
    let builder = _AccessibilityTree.shared

    private func window() -> UIWindow {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        return window
    }

    private func table(_ model: Numbers, in window: UIWindow) -> UITableView {
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), style: .plain)
        table.rowHeight = 50
        table.dataSource = model
        table.delegate = model
        window.addSubview(table)
        window.layoutIfNeeded()
        return table
    }

    private func id(_ label: String, in tree: AccessibilityTree) -> Int32? {
        tree.ordered.first { $0.label == label }?.id
    }

    // MARK: Accessibility

    @Test func rowIDsBelongToRowsNotToReusedCells() {
        let w = window()
        let model = Numbers(20)
        let table = table(model, in: w)
        var tree = builder.build(windows: [w], scale: 1)
        let before = (0..<6).map { id("Row \($0)", in: tree) }
        #expect(!before.contains(nil))

        // Reloading hands the cells to rows in another order: each row keeps its ID.
        table.reloadData()
        w.layoutIfNeeded()
        tree = builder.build(windows: [w], scale: 1)
        for row in 0..<6 {
            #expect(id("Row \(row)", in: tree) == before[row])
            #expect(builder.object(for: before[row]!) === table.cellForRow(at: IndexPath(row: row, section: 0)))
        }

        // Scrolling reuses the cells of rows 0 and 1 for rows 6 and 7, which get IDs of their own.
        table.contentOffset.y = 100
        w.layoutIfNeeded()
        tree = builder.build(windows: [w], scale: 1)
        #expect(id("Row 2", in: tree) == before[2])
        #expect(tree[before[0]!] == nil)
        for row in [6, 7] {
            let new = id("Row \(row)", in: tree)
            #expect(new != nil && !before.contains(new))
        }
        w.isHidden = true
    }

    @Test func focusStaysOnTheRowWhenItsCellChanges() {
        let service = RecordingService()
        let platform = HeadlessPlatform()
        platform.accessibility = service
        Platforms.current = platform
        let savedApp = UIApplication._shared
        let app = UIApplication()
        UIApplication._shared = app
        defer { UIApplication._shared = savedApp }
        let w = window()
        let model = Numbers(20)
        let table = table(model, in: w)
        builder.update()
        let row2 = IndexPath(row: 2, section: 0)
        let id = builder.id(of: table.cellForRow(at: row2)!)!
        builder.accessibilityFocusDidChange(to: id, from: nil)
        for _ in 0..<3 {
            table.reloadData()
            w.layoutIfNeeded()
            builder.update()
            #expect(builder.id(of: table.cellForRow(at: row2)!) == id)
            #expect(builder.focusedObject === table.cellForRow(at: row2))
        }

        // A double tap is reported once the tree shows what it did.
        service.events = []
        let button = UIButton(frame: CGRect(x: 0, y: 400, width: 100, height: 40))
        button.setTitle("Tap", for: .normal)
        w.addSubview(button)
        builder.update()
        let buttonID = builder.id(of: button)!
        builder.accessibilityPerform(.activate, on: buttonID)
        builder.update()
        #expect(service.events == [.clicked(buttonID)])

        // A new service (a recreated activity) starts with nothing focused, and so does UIKit.
        let focused = builder.focusedObject
        #expect(focused != nil)
        platform.accessibility = RecordingService()
        builder.update()
        #expect(builder.focusedObject == nil)
        #expect(focused?.accessibilityElementIsFocused() == false)
        w.isHidden = true
    }

    @Test func treeChangesDescribeEditsStatesAndKeyboardFocus() {
        let old = AccessibilityTree(roots: [1, 2, 3], nodes: [
            1: AccessibilityNode(id: 1, role: .textField, value: "hello", isEditable: true),
            2: AccessibilityNode(id: 2, role: .toggle, value: "0"),
            3: AccessibilityNode(id: 3, role: .staticText, label: "Same"),
        ])
        var new = old
        new.nodes[1]!.value = "help!"
        new.nodes[1]!.isInputFocused = true
        new.nodes[2]!.value = "1"
        new.nodes[2]!.isChecked = true
        #expect(new.changes(from: old) == [.text(id: 1, before: "hello", from: 3, removed: 2, added: 2), .inputFocus(1), .state(2)])
        #expect(new.inputFocused == 1 && old.inputFocused == nil)
        #expect(old.changes(from: old).isEmpty)
    }

    @Test func readOnlyTextViewsAreStaticText() {
        let w = window()
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        view.text = "Terms"
        view.isEditable = false
        w.addSubview(view)
        var node = builder.build(windows: [w], scale: 1).ordered.first
        #expect(node?.role == .staticText && node?.label == "Terms" && node?.value == nil)
        #expect(node?.isEditable == false && node?.isClickable == false)
        view.isEditable = true
        node = builder.build(windows: [w], scale: 1).ordered.first
        #expect(node?.role == .textField && node?.isEditable == true && node?.value == "Terms")
        w.isHidden = true
    }

    @Test func barButtonItemsHaveAccessibleNames() {
        let w = window()
        let add = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
        let gear = UIBarButtonItem(title: "\u{2699}", style: .plain, target: nil, action: nil)
        gear.accessibilityLabel = "Settings"
        gear.accessibilityIdentifier = "settings"
        let addView = add._makeView(), gearView = gear._makeView()
        addView.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        gearView.frame = CGRect(x: 100, y: 0, width: 44, height: 44)
        w.addSubview(addView)
        w.addSubview(gearView)
        var nodes = builder.build(windows: [w], scale: 1).ordered
        #expect(nodes.map(\.label) == ["Add", "Settings"])
        #expect(nodes.map(\.role) == [.button, .button])
        #expect(nodes[1].identifier == "settings")
        gear.accessibilityLabel = "Preferences"
        nodes = builder.build(windows: [w], scale: 1).ordered
        #expect(nodes[1].label == "Preferences")
        w.isHidden = true
    }

    @Test func touchExplorationFindsTheFrontmostElement() {
        let w = window()
        let title = UILabel(frame: CGRect(x: 20, y: 20, width: 200, height: 30))
        title.text = "Title"
        let card = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        card.isAccessibilityElement = true
        card.accessibilityLabel = "Card"
        w.addSubview(title)
        w.addSubview(card) // dragged over the title
        // A container's own elements share its depth: the smaller one under the finger wins.
        let container = UIView(frame: CGRect(x: 0, y: 400, width: 300, height: 300))
        let big = UIAccessibilityElement(accessibilityContainer: container)
        big.accessibilityLabel = "Big"
        big.accessibilityFrameInContainerSpace = CGRect(x: 0, y: 0, width: 200, height: 200)
        let small = UIAccessibilityElement(accessibilityContainer: container)
        small.accessibilityLabel = "Small"
        small.accessibilityFrameInContainerSpace = CGRect(x: 50, y: 50, width: 20, height: 20)
        container.accessibilityElements = [small, big]
        w.addSubview(container)

        let t = builder.build(windows: [w], scale: 1)
        #expect(t.hitTest(x: 50, y: 30).flatMap { t[$0]?.label } == "Card")
        #expect(t.hitTest(x: 60, y: 460).flatMap { t[$0]?.label } == "Small")
        #expect(t.hitTest(x: 10, y: 410).flatMap { t[$0]?.label } == "Big")
        #expect(w.accessibilityHitTest(CGPoint(x: 50, y: 30), event: nil) as AnyObject === card)
        // Brought back to the front, the title is found again.
        w.bringSubviewToFront(title)
        let again = builder.build(windows: [w], scale: 1)
        #expect(again.hitTest(x: 50, y: 30).flatMap { again[$0]?.label } == "Title")
        w.isHidden = true
    }

    @Test func onlyNearbyTapRecognizersMakeElementsClickable() {
        let w = window()
        let controller = UIViewController()
        controller.view.frame = w.bounds
        w.addSubview(controller.view)
        // The common tap on the root view that dismisses the keyboard.
        controller.view.addGestureRecognizer(UITapGestureRecognizer(target: nil, action: nil))
        let plain = UILabel(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
        plain.text = "Plain"
        let tappable = UILabel(frame: CGRect(x: 0, y: 100, width: 200, height: 30))
        tappable.text = "Tappable"
        tappable.addGestureRecognizer(UITapGestureRecognizer(target: nil, action: nil))
        let box = UIView(frame: CGRect(x: 0, y: 200, width: 200, height: 60))
        box.addGestureRecognizer(UITapGestureRecognizer(target: nil, action: nil))
        let inBox = UILabel(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
        inBox.text = "In box"
        box.addSubview(inBox)
        for v in [plain, tappable, box] { controller.view.addSubview(v) }
        #expect(!plain.accessibilityRespondsToUserInteraction)
        #expect(tappable.accessibilityRespondsToUserInteraction)
        #expect(inBox.accessibilityRespondsToUserInteraction)
        w.isHidden = true
    }

    @Test func cellsAreClickableOnlyWhenTheListSelectsThem() {
        let w = window()
        let model = Numbers(5)
        let table = table(model, in: w)
        func clickable() -> Bool? { builder.build(windows: [w], scale: 1).ordered.first { $0.label == "Row 1" }?.isClickable }
        #expect(clickable() == true)
        model.highlight = false
        #expect(clickable() == false)
        model.highlight = true
        table.allowsSelection = false
        #expect(clickable() == false)
        w.isHidden = true
    }

    @Test func horizontalGridsSwapRowsAndColumns() {
        let w = window()
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 90, height: 90)
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 10
        let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 200), collectionViewLayout: layout)
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        let model = Strip()
        grid.dataSource = model
        w.addSubview(grid)
        w.layoutIfNeeded()
        let tree = builder.build(windows: [w], scale: 1)
        // Two items fit in each column: 2 rows of 10 columns.
        #expect(tree.ordered.first { $0.role == .grid }?.collectionInfo == .init(rowCount: 2, columnCount: 10))
        #expect(tree.ordered.first { $0.label == "Item 3" }?.collectionItemInfo == .init(row: 1, column: 1))
        #expect(tree.ordered.first { $0.label == "Item 4" }?.collectionItemInfo == .init(row: 0, column: 2))
        w.isHidden = true
    }

    @Test func setTextKeepsATextFieldOnOneLine() {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        _AccessibilityActions.perform(.setText("line1\nline2\tend"), on: field)
        #expect(field.text == "line1 line2end")
    }

    // MARK: Text input

    private func install() -> HeadlessPlatform {
        let platform = HeadlessPlatform()
        Platforms.current = platform
        _ = UIResponder._firstResponder?.resignFirstResponder()
        return platform
    }

    @Test func movingAnEditingFieldWithinItsWindowKeepsEditing() {
        _ = install()
        let w = window()
        w.makeKeyAndVisible()
        let a = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 100))
        let b = UIView(frame: CGRect(x: 0, y: 100, width: 400, height: 100))
        w.addSubview(a)
        w.addSubview(b)
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        a.addSubview(field)
        #expect(field.becomeFirstResponder())
        b.addSubview(field)
        #expect(field.isFirstResponder)
        // Leaving the window ends editing.
        let other = UIView()
        other.addSubview(field)
        #expect(!field.isFirstResponder)
        w.isHidden = true
    }

    @Test func reloadingFromEndEditingDuringAReloadKeepsCellsDistinct() {
        _ = install()
        let w = window()
        w.makeKeyAndVisible()
        let model = Numbers(30)
        model.fieldRows = [1]
        let table = table(model, in: w)
        model.didEndEditing = { table.reloadData() }
        let cell = table.cellForRow(at: IndexPath(row: 1, section: 0))!
        let field = cell.contentView.subviews.first { $0 is UITextField } as! UITextField
        #expect(field.becomeFirstResponder())
        table.reloadData()
        #expect(!field.isFirstResponder)
        for offset in [0, 200, 600, 1000, 300, 0] as [CGFloat] {
            table.contentOffset.y = offset
            w.layoutIfNeeded()
            let cells = table.visibleCells
            #expect(Set(cells.map(ObjectIdentifier.init)).count == cells.count)
            for (i, ip) in table.indexPathsForVisibleRows!.enumerated() {
                #expect(cells[i].textLabel?.text == "Row \(ip.row)")
                #expect(cells[i].superview === table)
            }
        }
        w.isHidden = true
    }

    @Test func anEditingTextViewKeepsItsCaretInViewWhenItShrinks() {
        _ = install()
        let w = window()
        w.makeKeyAndVisible()
        let tv = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 600))
        tv.text = (1...80).map { "line \($0)" }.joined(separator: "\n")
        w.addSubview(tv)
        w.layoutIfNeeded()
        #expect(tv.becomeFirstResponder())
        // A line near the bottom of the tall view.
        tv.contentOffset = .zero
        let offset = (tv.text as NSString).range(of: "line 20").location
        tv.selectedRange = NSRange(location: offset, length: 0)
        let caret = tv.caretRect(for: tv.selectedTextRange!.start)
        #expect(tv.bounds.contains(CGPoint(x: caret.midX, y: caret.midY)))
        #expect(caret.minY > 200)
        // The keyboard comes up under the view, which shrinks to 150 points.
        tv.frame.size.height = 150
        w.layoutIfNeeded()
        let shown = tv.caretRect(for: tv.selectedTextRange!.start)
        #expect(tv.bounds.contains(CGPoint(x: shown.midX, y: shown.midY)))
        _ = tv.resignFirstResponder()
        w.isHidden = true
    }

    @Test func theNextFieldScrollsIntoViewAboveTheKeyboard() {
        _ = install()
        let saved = UIScreen.main._display
        defer {
            _KeyboardFrames.update(height: 0, screen: UIScreen.main.bounds)
            UIScreen.main._update(saved)
        }
        UIScreen.main._update(DisplayInfo(width: 400, height: 800, scale: 1, safeArea: SIMD4(0, 0, 0, 0)))
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.makeKeyAndVisible()
        let root = UIView(frame: w.bounds)
        w.addSubview(root)
        // As in the demo app's text input screen: fields in a scroll view that ends above the keyboard.
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(scrollView)
        let fields = (0..<3).map { _ in UITextField() }
        var constraints = [
            scrollView.topAnchor.constraint(equalTo: root.topAnchor, constant: 100),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.keyboardLayoutGuide.topAnchor),
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ]
        var above = scrollView.contentLayoutGuide.topAnchor
        for field in fields {
            field.translatesAutoresizingMaskIntoConstraints = false
            scrollView.addSubview(field)
            constraints += [
                field.topAnchor.constraint(equalTo: above, constant: 16),
                field.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 16),
                field.widthAnchor.constraint(equalToConstant: 300),
                field.heightAnchor.constraint(equalToConstant: 44),
            ]
            above = field.bottomAnchor
        }
        constraints.append(scrollView.contentLayoutGuide.bottomAnchor.constraint(equalTo: above, constant: 300))
        NSLayoutConstraint.activate(constraints)
        w.layoutIfNeeded()
        let touches = ScrollTouchDriver(window: w)
        #expect(fields[0].becomeFirstResponder())
        // The keyboard leaves 70 points of the scroll view.
        _KeyboardFrames.update(height: 630, screen: UIScreen.main.bounds)
        w.layoutIfNeeded()
        #expect(scrollView.bounds.height == 70)
        // Return moves on to the next field, as the keyboard stays up.
        for next in fields.dropFirst() {
            #expect(next.becomeFirstResponder())
            w.layoutIfNeeded()
            touches.runFrames(scrollView)
            let shown = next.convert(next.bounds, to: scrollView)
            #expect(scrollView.bounds.contains(CGPoint(x: shown.midX, y: shown.midY)), "\(shown) in \(scrollView.bounds)")
        }
        _ = fields[2].resignFirstResponder()
        w.isHidden = true
    }

    @Test func aDragAScrollViewTakesOverLeavesTheSelectionAlone() {
        _ = install()
        let w = window()
        w.makeKeyAndVisible()
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 300, height: 34))
        field.text = "some text to select"
        w.addSubview(field)
        #expect(field.becomeFirstResponder())
        field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.beginningOfDocument)
        let before = field._editor.selection
        let touch = UITouch(id: 7)
        touch._location = CGPoint(x: 10, y: 17)
        field.touchesBegan([touch], with: nil)
        touch._location = CGPoint(x: 19, y: 17)
        field.touchesMoved([touch], with: nil)
        touch._location = CGPoint(x: 150, y: 17)
        field.touchesMoved([touch], with: nil)
        #expect(field._editor.selection != before)
        // The scroll view's pan began: the touch is cancelled and the selection goes back.
        field.touchesCancelled([touch], with: nil)
        #expect(field._editor.selection == before)
        _ = field.resignFirstResponder()
        w.isHidden = true
    }

    // MARK: Scroll views, layout and traits

    @Test func aRestingOffsetIsClampedWhenTheRangeShrinks() {
        let w = window()
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 500))
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.contentSize = CGSize(width: 400, height: 2000)
        w.addSubview(scrollView)
        scrollView.contentOffset.y = 1500
        // Taller (the keyboard went away): the end of the content stays at the bottom.
        scrollView.frame.size.height = 700
        #expect(scrollView.contentOffset.y == 1300)
        // Less content.
        scrollView.contentSize.height = 1000
        #expect(scrollView.contentOffset.y == 300)
        scrollView.contentSize.height = 500
        #expect(scrollView.contentOffset.y == 0)
        w.isHidden = true
    }

    @Test func constraintsAcrossAScrollViewFollowItsOffset() {
        let w = window()
        let root = UIView(frame: w.bounds)
        w.addSubview(root)
        let scrollView = UIScrollView()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(scrollView)
        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        // A header inside the scroll view pinned to the root's top floats over the content.
        let header = UIView()
        header.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(header)
        // A bar outside it, under the scroll view's frame guide.
        let bar = UIView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(bar)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor, constant: 100),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.heightAnchor.constraint(equalToConstant: 400),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(equalToConstant: 2000),
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: 120),
            header.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor),
            header.widthAnchor.constraint(equalToConstant: 100),
            header.heightAnchor.constraint(equalToConstant: 20),
            bar.topAnchor.constraint(equalTo: scrollView.frameLayoutGuide.bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            bar.widthAnchor.constraint(equalToConstant: 100),
            bar.heightAnchor.constraint(equalToConstant: 30),
        ])
        w.layoutIfNeeded()
        #expect(header.frame.minY == 20)
        #expect(bar.frame.minY == 500)
        scrollView.contentOffset.y = 300
        w.layoutIfNeeded()
        // Still 120 points below the root's top, in content coordinates 300 further down.
        #expect(header.frame.minY == 320)
        #expect(header.convert(CGPoint.zero, to: root).y == 120)
        #expect(bar.frame.minY == 500)
        w.isHidden = true
    }

    @Test func anIconBesideAStretchingButtonKeepsItsImagesSize() {
        // A search box as Interface Builder makes them: an icon sized by its image, a button after it that
        // takes the rest, and a stack of two labels over the button.
        let w = window()
        let box = UIView(frame: CGRect(x: 0, y: 0, width: 380, height: 40))
        w.addSubview(box)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { _ in }
        let icon = UIImageView(image: image)
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.setContentHuggingPriority(UILayoutPriority(253), for: .horizontal)
        icon.setContentCompressionResistancePriority(UILayoutPriority(752), for: .horizontal)
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.contentHorizontalAlignment = .left
        let title = UILabel(), detail = UILabel()
        title.text = "Search"
        detail.text = "Current Location"
        title.setContentHuggingPriority(UILayoutPriority(252), for: .horizontal)
        detail.setContentHuggingPriority(UILayoutPriority(251), for: .horizontal)
        let stack = UIStackView(arrangedSubviews: [title, detail])
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        for v in [icon, stack, button] as [UIView] { box.addSubview(v) }
        NSLayoutConstraint.activate([
            title.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor, multiplier: 0.5),
            icon.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 7),
            icon.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            button.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            button.topAnchor.constraint(equalTo: box.topAnchor),
            button.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            box.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: 40),
            stack.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            stack.topAnchor.constraint(equalTo: button.topAnchor),
            stack.bottomAnchor.constraint(equalTo: button.bottomAnchor),
            box.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
        ])
        box.layoutIfNeeded()
        #expect(icon.frame.size == CGSize(width: 24, height: 24))
        #expect(button.frame.minX == 39)
        w.isHidden = true
    }

    @Test func constraintsToAScrollViewsEdgesSizeItsContent() {
        // As Interface Builder makes them: a stack view pinned to the scroll view's own edges, with its width
        // tied to the view outside. On iOS the edges are the content's, so the content is as tall as the stack.
        let w = window()
        let root = UIView(frame: w.bounds)
        w.addSubview(root)
        let scrollView = UIScrollView()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(scrollView)
        // The middle view has nothing sizing it, as an empty container view.
        let first = UIView(), empty = UIView(), second = UIView()
        let stack = UIStackView(arrangedSubviews: [first, empty, second])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        let bottom = scrollView.bottomAnchor.constraint(equalTo: stack.bottomAnchor)
        bottom.priority = UILayoutPriority(750)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
            scrollView.bottomAnchor.constraint(greaterThanOrEqualTo: stack.bottomAnchor),
            bottom,
            stack.widthAnchor.constraint(equalTo: root.widthAnchor),
            first.heightAnchor.constraint(equalToConstant: 700),
            second.heightAnchor.constraint(equalToConstant: 600),
        ])
        w.layoutIfNeeded()
        #expect(stack.frame == CGRect(x: 0, y: 0, width: 400, height: 1300))
        #expect(empty.frame.height == 0)
        #expect(second.frame.minY == 700)
        #expect(scrollView.contentSize == CGSize(width: 400, height: 1300))
        #expect(scrollView.frame.height == 800)
        // A view in the content pinned to the root (a stretching header) makes each scroll solve again.
        let header = UIView()
        header.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(header)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            header.widthAnchor.constraint(equalToConstant: 10),
            header.heightAnchor.constraint(equalToConstant: 10),
        ])
        w.layoutIfNeeded()
        scrollView.contentOffset.y = 450
        w.layoutIfNeeded()
        #expect(scrollView.contentOffset.y == 450)
        #expect(scrollView.contentSize.height == 1300)
        w.isHidden = true
    }

    @Test func aScrollViewsSizeAndCentreInItsContentsConstraintsAreItsFrames() {
        // As Interface Builder makes them: content pinned to the scroll view's edges, with equal widths to the
        // scroll view, and a badge centred on it. On iOS only the edges are the content's: the width and the
        // centre are the scroll view's frame, so the content is as wide as the screen, not as wide as itself.
        let w = window()
        let root = UIView(frame: w.bounds)
        w.addSubview(root)
        let scrollView = UIScrollView()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(scrollView)
        let content = UIView(), badge = UIView()
        for v in [content, badge] {
            v.translatesAutoresizingMaskIntoConstraints = false
            scrollView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            content.topAnchor.constraint(equalTo: scrollView.topAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            content.heightAnchor.constraint(equalToConstant: 2000),
            badge.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            badge.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            badge.widthAnchor.constraint(equalToConstant: 20),
            badge.heightAnchor.constraint(equalToConstant: 20),
        ])
        w.layoutIfNeeded()
        #expect(content.frame == CGRect(x: 0, y: 0, width: 400, height: 2000))
        #expect(scrollView.contentSize == CGSize(width: 400, height: 2000))
        #expect(badge.frame == CGRect(x: 190, y: 390, width: 20, height: 20))
        w.isHidden = true
    }

    @Test func anEmptyViewInAStackThatSizesScrollContentStaysAtZero() {
        // A stack with an empty container between two fixed views, pinned to the content layout guide: the
        // empty container, with nothing sizing it, stays at zero height rather than going below it, and the
        // content shrinks when the stack does.
        let w = window()
        let root = UIView(frame: w.bounds)
        w.addSubview(root)
        let scrollView = UIScrollView()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentSize = CGSize(width: 400, height: 5000)
        root.addSubview(scrollView)
        let first = UIView(), empty = UIView(), second = UIView()
        let stack = UIStackView(arrangedSubviews: [first, empty, second])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        let content = scrollView.contentLayoutGuide
        let secondHeight = second.heightAnchor.constraint(equalToConstant: 3000)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            first.heightAnchor.constraint(equalToConstant: 700),
            secondHeight,
        ])
        w.layoutIfNeeded()
        #expect(empty.frame.height == 0)
        #expect(scrollView.contentSize == CGSize(width: 400, height: 3700))
        secondHeight.constant = 600
        w.layoutIfNeeded()
        #expect(empty.frame.height == 0)
        #expect(second.frame.minY == 700)
        #expect(scrollView.contentSize == CGSize(width: 400, height: 1300))
        w.isHidden = true
    }

    @Test(arguments: [false, true]) func aMinimumHeightInContentSizedByConstraintsIsntStretchedToTheSizeSetInCode(scrollViewEdges: Bool) {
        // A view with only a minimum height between two fixed views, chained from the content's top to its
        // bottom (through the content layout guide, or the scroll view's own edges as Interface Builder makes
        // them): the constraints size the content, so neither a content size set in code nor the one from the
        // last layout stretches the view past its minimum to keep that size.
        let w = window()
        let root = UIView(frame: w.bounds)
        w.addSubview(root)
        let scrollView = UIScrollView()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentSize = CGSize(width: 400, height: 5000)
        root.addSubview(scrollView)
        let first = UIView(), middle = UIView(), second = UIView()
        for v in [first, middle, second] {
            v.translatesAutoresizingMaskIntoConstraints = false
            scrollView.addSubview(v)
        }
        let guide = scrollView.contentLayoutGuide
        let top = scrollViewEdges ? scrollView.topAnchor : guide.topAnchor
        let bottom = scrollViewEdges ? scrollView.bottomAnchor : guide.bottomAnchor
        let leading = scrollViewEdges ? scrollView.leadingAnchor : guide.leadingAnchor
        let trailing = scrollViewEdges ? scrollView.trailingAnchor : guide.trailingAnchor
        let secondHeight = second.heightAnchor.constraint(equalToConstant: 3000)
        var constraints = [
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            first.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            first.topAnchor.constraint(equalTo: top),
            middle.topAnchor.constraint(equalTo: first.bottomAnchor),
            second.topAnchor.constraint(equalTo: middle.bottomAnchor),
            bottom.constraint(equalTo: second.bottomAnchor),
            first.heightAnchor.constraint(equalToConstant: 700),
            middle.heightAnchor.constraint(greaterThanOrEqualToConstant: 100),
            secondHeight,
        ]
        for v in [first, middle, second] {
            constraints += [
                v.leadingAnchor.constraint(equalTo: leading),
                trailing.constraint(equalTo: v.trailingAnchor),
            ]
        }
        NSLayoutConstraint.activate(constraints)
        w.layoutIfNeeded()
        #expect(middle.frame.height == 100)
        #expect(scrollView.contentSize == CGSize(width: 400, height: 3800))
        secondHeight.constant = 600
        w.layoutIfNeeded()
        #expect(middle.frame.height == 100)
        #expect(second.frame.minY == 800)
        #expect(scrollView.contentSize == CGSize(width: 400, height: 1400))
        w.isHidden = true
    }

    @Test func aScrollViewsConstraintsBetweenItsOwnEdgesAreItsFrames() {
        // Only constraints to a view inside it mean the content's edges: one between the scroll view's own
        // edges sizes its frame, and a content size set in code stays.
        let w = window()
        let root = UIView(frame: w.bounds)
        w.addSubview(root)
        let scrollView = UIScrollView()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentSize = CGSize(width: 400, height: 3000)
        root.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.widthAnchor.constraint(equalTo: root.widthAnchor),
            scrollView.bottomAnchor.constraint(equalTo: scrollView.topAnchor, constant: 300),
        ])
        w.layoutIfNeeded()
        #expect(scrollView.frame == CGRect(x: 0, y: 10, width: 400, height: 300))
        #expect(scrollView.contentSize == CGSize(width: 400, height: 3000))
        w.isHidden = true
    }

    @Test func aTransformedRootViewKeepsItsLayout() {
        // A navigation transition slides the outgoing controller's view with a transform; what's laid out
        // inside it, through a scroll view's guides, mustn't move or shrink when the layout is solved again.
        let w = window()
        let root = UIView(frame: w.bounds)
        w.addSubview(root)
        let scrollView = UIScrollView()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(scrollView)
        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        let height = content.heightAnchor.constraint(equalToConstant: 1000)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 10),
            content.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -10),
            height,
        ])
        w.layoutIfNeeded()
        let before = content.frame
        #expect(before.minX == 10 && before.width == w.bounds.width - 20)
        root.transform = CGAffineTransform(translationX: -w.bounds.width / 3, y: 0)
        height.constant = 1200
        w.layoutIfNeeded()
        #expect(content.frame == CGRect(x: before.minX, y: before.minY, width: before.width, height: 1200))
        #expect(scrollView.frame == root.bounds)
        root.transform = .identity
        w.isHidden = true

        // The same when the transformed view is the top of its tree, out of a window.
        let alone = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 500))
        let child = UIView()
        child.translatesAutoresizingMaskIntoConstraints = false
        alone.addSubview(child)
        let childHeight = child.heightAnchor.constraint(equalToConstant: 50)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: alone.leadingAnchor, constant: 10),
            child.trailingAnchor.constraint(equalTo: alone.trailingAnchor, constant: -10),
            child.topAnchor.constraint(equalTo: alone.topAnchor),
            childHeight,
        ])
        alone.layoutIfNeeded()
        #expect(child.frame == CGRect(x: 10, y: 0, width: 280, height: 50))
        alone.transform = CGAffineTransform(translationX: -100, y: 0)
        childHeight.constant = 60
        alone.layoutIfNeeded()
        #expect(child.frame == CGRect(x: 10, y: 0, width: 280, height: 60))
    }

    @Test func aLayoutPassDuringAPushKeepsTheViewsSliding() {
        let w = window()
        let first = UIViewController(), second = UIViewController()
        // Content laid out with a scroll view's guides, as on the demo app's home screen.
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        first.view.addSubview(scrollView)
        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        let height = content.heightAnchor.constraint(equalToConstant: 1000)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: first.view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: first.view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: first.view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: first.view.trailingAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 10),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -20),
            height,
        ])
        let nav = UINavigationController(rootViewController: first)
        w.rootViewController = nav
        w.layoutIfNeeded()
        let restingCenter = first.view.center
        let contentFrame = content.frame
        nav.pushViewController(second, animated: true)
        // The animation's completion comes later: mid-slide, the outgoing view's model transform is already
        // its final one, a third of the width to the left.
        #expect(first.view.transform.tx < 0)
        // Something lays the container out again (a rotation, a text size change).
        height.constant = 1200
        nav.view.setNeedsLayout()
        w.layoutIfNeeded()
        #expect(first.view.center == restingCenter)
        #expect(second.view.center == restingCenter)
        // The content inside the sliding view is laid out as at rest: the transform doesn't move it.
        #expect(content.frame == CGRect(x: contentFrame.minX, y: contentFrame.minY, width: contentFrame.width, height: 1200))
        #expect(scrollView.frame == first.view.bounds)
        w.isHidden = true
    }

    @Test func viewsOutOfTheWindowHearOfTraitChangesWhenTheyReturn() {
        final class Watcher: UIView {
            var previous: [UIContentSizeCategory?] = []
            override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
                previous.append(previousTraitCollection?.preferredContentSizeCategory)
            }
        }
        let platform = HeadlessPlatform(), service = FontScaleService()
        platform.accessibility = service
        Platforms.current = platform
        _AccessibilityState.refresh(posting: false)
        defer {
            service.settings = AccessibilitySettings()
            _AccessibilityState.refresh(posting: true)
        }
        let w = window()
        let watcher = Watcher(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        w.addSubview(watcher)
        let start = watcher.traitCollection.preferredContentSizeCategory
        watcher.removeFromSuperview()
        service.settings.fontScale = 2
        _AccessibilityState.refresh(posting: true)
        #expect(watcher.previous.isEmpty)
        w.addSubview(watcher)
        #expect(watcher.previous == [start])
        #expect(watcher.traitCollection.preferredContentSizeCategory != start)
        // Once only.
        watcher.removeFromSuperview()
        w.addSubview(watcher)
        #expect(watcher.previous.count == 1)
        w.isHidden = true
    }

    @Test func selfSizingItemsAreMeasuredWhenTheyShow() {
        final class Counting: NSObject, UICollectionViewDataSource {
            var configured: [Int] = []
            func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 500 }
            func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
                configured.append(indexPath.item)
                return collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
            }
        }
        final class Fixed: UICollectionViewCell {
            override func preferredLayoutAttributesFitting(_ layoutAttributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
                let a = layoutAttributes.copy() as! UICollectionViewLayoutAttributes
                a.size = CGSize(width: 400, height: 40)
                return a
            }
        }
        let w = window()
        let flow = UICollectionViewFlowLayout()
        flow.estimatedItemSize = CGSize(width: 400, height: 100)
        flow.minimumLineSpacing = 0
        let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 400), collectionViewLayout: flow)
        grid.register(Fixed.self, forCellWithReuseIdentifier: "cell")
        let model = Counting()
        grid.dataSource = model
        w.addSubview(grid)
        w.layoutIfNeeded()
        // Only what shows (and the passes it takes to fill the view) is configured, not all 500 items.
        #expect(Set(model.configured).count < 30)
        #expect(grid.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.size == CGSize(width: 400, height: 40))
        #expect(grid.cellForItem(at: IndexPath(item: 9, section: 0))?.frame == CGRect(x: 0, y: 360, width: 400, height: 40))
        // Unmeasured items keep the estimate.
        #expect(grid.layoutAttributesForItem(at: IndexPath(item: 400, section: 0))?.size.height == 100)
        w.isHidden = true
    }
}
}
