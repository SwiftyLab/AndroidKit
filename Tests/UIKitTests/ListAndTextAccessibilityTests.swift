import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

/// Rows in sections, with optional header titles and a checkmarked row, recording selections.
@MainActor private final class Rows: NSObject, UITableViewDataSource, UITableViewDelegate {
    var rows: [Int]
    var headers: [String?] = []
    var checked: IndexPath?
    var selected: [IndexPath] = []
    var configure: ((UITableViewCell, IndexPath) -> Void)?

    init(_ rows: [Int]) { self.rows = rows }

    func numberOfSections(in tableView: UITableView) -> Int { rows.count }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows[section] }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "subtitle")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "subtitle")
        cell.textLabel?.text = "Row \(indexPath.section).\(indexPath.row)"
        cell.detailTextLabel?.text = indexPath.row == 0 ? "First" : nil
        cell.accessoryType = indexPath == checked ? .checkmark : .none
        configure?(cell, indexPath)
        return cell
    }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section < headers.count ? headers[section] : nil
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) { selected.append(indexPath) }
}

@MainActor private final class Items: NSObject, UICollectionViewDataSource, UICollectionViewDelegate {
    var selected: [IndexPath] = []
    func numberOfSections(in collectionView: UICollectionView) -> Int { 2 }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 10 }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        let label = cell.contentView.subviews.first as? UILabel ?? {
            let l = UILabel(frame: cell.contentView.bounds)
            cell.contentView.addSubview(l)
            return l
        }()
        label.text = "\(indexPath.section)-\(indexPath.item)"
        return cell
    }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath)
        let label = header.subviews.first as? UILabel ?? {
            let l = UILabel(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
            header.addSubview(l)
            return l
        }()
        label.text = "Section \(indexPath.section)"
        return header
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { selected.append(indexPath) }
}

@MainActor private final class EditDelegate: NSObject, UITextFieldDelegate {
    var allow = true
    var asked: [String] = []
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        asked.append(string)
        return allow
    }
}

extension SharedStateTests {
/// Table and collection view cells, section headers and text controls as TalkBack sees them.
@MainActor @Suite(.serialized) struct ListAndTextAccessibilityTests {
    let builder = _AccessibilityTree.shared

    private func window() -> UIWindow {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        return window
    }

    private func table(_ model: Rows, in window: UIWindow, style: UITableView.Style = .plain) -> UITableView {
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), style: style)
        table.rowHeight = 50
        table.dataSource = model
        table.delegate = model
        window.addSubview(table)
        window.layoutIfNeeded()
        return table
    }

    @Test func tableCellsAreElementsOfAList() {
        let w = window()
        let model = Rows([3, 4])
        model.headers = ["Fruit", "Vegetables"]
        model.checked = IndexPath(row: 1, section: 0)
        let table = table(model, in: w)
        let tree = builder.build(windows: [w], scale: 1)

        let list = tree.ordered.first { $0.role == .list }
        #expect(list?.collectionInfo == .init(rowCount: 7, columnCount: 1))
        #expect(list?.isFocusable == false && list?.canScrollForward == true)

        let cell = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        #expect(cell.isAccessibilityElement)
        #expect(cell.accessibilityLabel == "Row 0.0, First")
        let cellNode = tree.ordered.first { $0.label == "Row 0.0, First" }
        #expect(cellNode?.isClickable == true && cellNode?.collectionItemInfo == .init(row: 0))
        // The cell is the element: its labels aren't read again on their own.
        #expect(!tree.ordered.contains { $0.label == "First" })

        let checked = tree.ordered.first { $0.label == "Row 0.1" }
        #expect(checked?.isSelected == true)
        #expect(tree.ordered.first { $0.label == "Row 0.2" }?.isSelected == false)
        // Rows count on across sections.
        #expect(tree.ordered.first { $0.label == "Row 1.0, First" }?.collectionItemInfo?.row == 3)

        // Section headers are headings.
        let header = tree.ordered.first { $0.label == "Fruit" }
        #expect(header?.isHeader == true && header?.collectionItemInfo == nil)
    }

    @Test func doubleTapSelectsTheRowThroughTheDelegate() {
        let w = window()
        let model = Rows([5])
        let table = table(model, in: w)
        let cell = table.cellForRow(at: IndexPath(row: 2, section: 0))!
        _AccessibilityActions.perform(.activate, on: cell)
        #expect(model.selected == [IndexPath(row: 2, section: 0)])
        #expect(cell.isSelected && cell.accessibilityTraits.contains(.selected))
        table.allowsSelection = false
        _AccessibilityActions.perform(.activate, on: table.cellForRow(at: IndexPath(row: 3, section: 0))!)
        #expect(model.selected.count == 1)
    }

    @Test func cellsWithControlsStayContainers() {
        let w = window()
        let model = Rows([3])
        model.configure = { cell, ip in
            guard ip.row == 1, !cell.contentView.subviews.contains(where: { $0 is UITextField }) else { return }
            let field = UITextField(frame: CGRect(x: 200, y: 5, width: 150, height: 30))
            field.placeholder = "Value"
            cell.contentView.addSubview(field)
        }
        let table = table(model, in: w)
        let tree = builder.build(windows: [w], scale: 1)
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0))!.isAccessibilityElement)
        #expect(!table.cellForRow(at: IndexPath(row: 1, section: 0))!.isAccessibilityElement)
        // The field and the cell's label are read separately.
        #expect(tree.ordered.contains { $0.role == .textField && $0.placeholder == "Value" })
        #expect(tree.ordered.contains { $0.label == "Row 0.1" && $0.role == .staticText })
    }

    @Test func scrollingTheListPagesIt() {
        let w = window()
        let model = Rows([40])
        let table = table(model, in: w)
        let cell = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        _AccessibilityActions.perform(.scrollForward, on: cell)
        #expect(table.contentOffset.y == 300)
        _AccessibilityActions.perform(.scrollBackward, on: table)
        #expect(table.contentOffset.y == 0)
    }

    @Test func collectionViewsAreGrids() {
        let w = window()
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 90, height: 90)
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 10
        layout.headerReferenceSize = CGSize(width: 0, height: 30)
        let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 600), collectionViewLayout: layout)
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.register(UICollectionReusableView.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                      withReuseIdentifier: "header")
        let model = Items()
        grid.dataSource = model
        grid.delegate = model
        w.addSubview(grid)
        w.layoutIfNeeded()

        let tree = builder.build(windows: [w], scale: 1)
        let node = tree.ordered.first { $0.role == .grid }
        // Four columns of 90 points fit in 400: 3 rows of 10 items in each section.
        #expect(node?.collectionInfo == .init(rowCount: 6, columnCount: 4))
        #expect(tree.ordered.first { $0.label == "0-5" }?.collectionItemInfo == .init(row: 1, column: 1))
        #expect(tree.ordered.first { $0.label == "1-0" }?.collectionItemInfo == .init(row: 3, column: 0))
        #expect(tree.ordered.first { $0.label == "Section 0" }?.isHeader == true)

        let cell = grid.cellForItem(at: IndexPath(item: 5, section: 0))!
        _AccessibilityActions.perform(.activate, on: cell)
        #expect(model.selected == [IndexPath(item: 5, section: 0)])
        #expect(cell.accessibilityTraits.contains(.selected))
    }

    // MARK: Text controls

    @Test func textFieldsAreEditTextsWithTheirPlaceholderAsHint() {
        let w = window()
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        field.placeholder = "Name"
        field.text = "Ada"
        let secure = UITextField(frame: CGRect(x: 0, y: 50, width: 200, height: 34))
        secure.placeholder = "Password"
        secure.isSecureTextEntry = true
        secure.text = "abc"
        let view = UITextView(frame: CGRect(x: 0, y: 100, width: 200, height: 100))
        view.text = "Notes"
        for v in [field, secure, view] { w.addSubview(v) }

        #expect(field.accessibilityLabel == nil && field.accessibilityValue == "Ada")
        let nodes = builder.build(windows: [w], scale: 1).ordered
        #expect(nodes.map(\.role) == [.textField, .textField, .textField])
        #expect(nodes[0].placeholder == "Name" && nodes[0].value == "Ada" && !nodes[0].isPassword && nodes[0].isEditable)
        #expect(nodes[1].isPassword && nodes[1].value == "\u{2022}\u{2022}\u{2022}" && nodes[1].placeholder == "Password")
        #expect(nodes[2].value == "Notes" && nodes[2].placeholder == nil)
        #expect(!nodes[0].isInputFocused)
    }

    @Test func setTextEditsThroughTheDelegate() {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        field.text = "old"
        let delegate = EditDelegate()
        field.delegate = delegate
        var changes = 0
        field.addAction(UIAction { _ in changes += 1 }, for: .editingChanged)

        delegate.allow = false
        _AccessibilityActions.perform(.setText("new"), on: field)
        #expect(field.text == "old" && delegate.asked == ["new"] && changes == 0)
        delegate.allow = true
        _AccessibilityActions.perform(.setText("new"), on: field)
        #expect(field.text == "new" && changes == 1)

        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        _AccessibilityActions.perform(.setText("Typed by TalkBack"), on: view)
        #expect(view.text == "Typed by TalkBack")
        view.isEditable = false
        _AccessibilityActions.perform(.setText("Nope"), on: view)
        #expect(view.text == "Typed by TalkBack")
    }

    @Test func focusingATextFieldMakesItFirstResponder() {
        let platform = HeadlessPlatform()
        Platforms.current = platform
        let w = window()
        w.makeKeyAndVisible()
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        w.addSubview(field)
        _AccessibilityActions.perform(.focus, on: field)
        #expect(field.isFirstResponder)
        #expect(builder.build(windows: [w], scale: 1).ordered.first?.isInputFocused == true)
        _AccessibilityActions.perform(.clearFocus, on: field)
        #expect(!field.isFirstResponder)
        // Activating (a double tap) focuses it too.
        _AccessibilityActions.perform(.activate, on: field)
        #expect(field.isFirstResponder)
        field.resignFirstResponder()
    }
}
}
