import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform
@testable import QuartzCore

extension SharedStateTests {
/// Tables and list collection views in themes: Material's rows, sections and colors, what the app sets in them, and changes
/// of the theme at runtime.
@MainActor @Suite struct ThemeListsTests {
    private static let traits = UITraitCollection { $0.userInterfaceStyle = .light; $0.theme = .material }

    private func color(_ path: KeyPath<UITheme.Colors, UITheme.Color>) -> UIColor { UITheme.StyleColor(path).resolved(with: Self.traits) }
    private func resolved(_ color: UIColor?) -> UIColor? { color?.resolvedColor(with: Self.traits) }

    private final class Source: NSObject, UITableViewDataSource, UITableViewDelegate {
        var rows = [3, 2]
        var configure: (UITableViewCell, IndexPath) -> Void = { cell, ip in
            var content = cell.defaultContentConfiguration()
            content.text = "Row \(ip.row)"
            if ip.row == 1 { content.secondaryText = "Second line" }
            cell.contentConfiguration = content
        }
        var style = UITableViewCell.CellStyle.default
        func numberOfSections(in tableView: UITableView) -> Int { rows.count }
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows[section] }
        func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { "Title" }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = tableView.dequeueReusableCell(withIdentifier: "cell") ?? UITableViewCell(style: style, reuseIdentifier: "cell")
            configure(cell, indexPath)
            return cell
        }
    }

    /// Runs `body` with `view` in a visible window, with the app in `theme` and the light appearance.
    private func withWindow(_ view: UIView, _ theme: UITheme = .material, _ body: @MainActor (UIWindow) throws -> Void) rethrows {
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        UITheme.current = theme
        defer {
            UITheme.current = .iOSCompatible
            app._windows = windows
            UIApplication._shared = savedShared
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.overrideUserInterfaceStyle = .light
        view.frame = window.bounds
        window.addSubview(view)
        window.isHidden = false
        _TraitChanges.updateAll(fallback: nil)
        window.layoutIfNeeded()
        try body(window)
    }

    private func table(_ style: UITableView.Style, _ source: Source) -> UITableView {
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), style: style)
        table.dataSource = source
        table.delegate = source
        return table
    }

    private func cell(_ table: UITableView, _ row: Int, _ section: Int = 0) throws -> UITableViewCell {
        try #require(table.cellForRow(at: IndexPath(row: row, section: section)))
    }

    private func corners(_ a: Float, _ b: Float) -> SIMD4<Float> { SIMD4(a, a, b, b) }

    // MARK: Tables

    @Test func insetGroupedRowsAreSegments() throws {
        let source = Source(), table = table(.insetGrouped, source)
        try withWindow(table) { _ in
            let cells = try (0..<3).map { try cell(table, $0) }
            #expect(cells.map(\.frame.height) == [56, 72, 56])
            #expect(cells[1].frame.minY - cells[0].frame.maxY == 2 && cells[2].frame.minY - cells[1].frame.maxY == 2)
            #expect(table.rectForRow(at: IndexPath(row: 2, section: 0)).minY == cells[2].frame.minY)
            #expect(cells.map { $0.layer._cornerRadii } == [corners(16, 4), corners(4, 4), corners(4, 16)])
            #expect(cells.allSatisfy { !$0._showsSeparator && !$0._showsTopSeparator })

            table.selectRow(at: IndexPath(row: 1, section: 0), animated: false, scrollPosition: .none)
            #expect(cells[1].layer._cornerRadii == corners(16, 16))
            let background = try #require(cells[1].selectedBackgroundView)
            #expect(background.alpha == 1 && resolved(background.backgroundColor) == color(\.secondaryContainer))
            table.deselectRow(at: IndexPath(row: 1, section: 0), animated: false)
            #expect(cells[1].layer._cornerRadii == corners(4, 4) && background.alpha == 0)

            cells[0].setHighlighted(true, animated: false)
            let ripple = try #require(_Ripple.of(cells[0]))
            #expect(ripple.isPressed && resolved(ripple.circle?.backgroundColor) == color(\.onSurface) && abs(ripple.alpha - 0.1) < 1e-6)
            #expect(ripple.layer.cornerRadius == 16 && cells[0].selectedBackgroundView?.alpha ?? 0 == 0)
        }
    }

    @Test func segmentsFollowInsertedAndDeletedRows() throws {
        let source = Source(), table = table(.insetGrouped, source)
        try withWindow(table) { window in
            _ = try cell(table, 0)
            source.rows = [2, 2]
            table.deleteRows(at: [IndexPath(row: 0, section: 0)], with: .automatic)
            window.layoutIfNeeded()
            #expect(try (0..<2).map { try cell(table, $0).layer._cornerRadii } == [corners(16, 4), corners(4, 16)])
            source.rows = [1, 2]
            table.deleteRows(at: [IndexPath(row: 1, section: 0)], with: .none)
            window.layoutIfNeeded()
            #expect(try cell(table, 0).layer._cornerRadii == corners(16, 16))
            source.rows = [3, 2]
            table.insertRows(at: [IndexPath(row: 0, section: 0), IndexPath(row: 2, section: 0)], with: .fade)
            window.layoutIfNeeded()
            let cells = try (0..<3).map { try cell(table, $0) }
            #expect(cells.map { $0.layer._cornerRadii } == [corners(16, 4), corners(4, 4), corners(4, 16)])
            #expect((1..<3).allSatisfy { table.rectForRow(at: IndexPath(row: $0, section: 0)).minY == table.rectForRow(at: IndexPath(row: $0 - 1, section: 0)).maxY + 2 })
        }
    }

    @Test func updatedAndUntouchedConfigurationsStayEqual() {
        let cell = UIListContentConfiguration.cell()
        var state = UICellConfigurationState(traitCollection: UITraitCollection { $0.theme = .iOS })
        state.isSelected = true
        #expect(cell.updated(for: state) == cell)
        var same = cell
        same.imageToTextPadding = cell.imageToTextPadding
        #expect(same == cell && same.hashValue == cell.hashValue)
    }

    @Test func appsSeparatorsTakeTheGapsPlace() throws {
        let source = Source(), table = table(.insetGrouped, source)
        try withWindow(table) { window in
            table.separatorStyle = .singleLine
            window.layoutIfNeeded()
            let first = try cell(table, 0), second = try cell(table, 1), last = try cell(table, 2)
            #expect(second.frame.minY == first.frame.maxY)
            #expect(second._showsSeparator && second._showsTopSeparator && !last._showsSeparator)
            #expect(first.layer._cornerRadii == corners(16, 0))
            table.separatorStyle = .none
            window.layoutIfNeeded()
            #expect(second.frame.minY == first.frame.maxY + 2 && !second._showsSeparator)
        }
    }

    @Test func plainRowsHaveNoSeparators() throws {
        let source = Source(), table = table(.plain, source)
        try withWindow(table) { _ in
            let first = try cell(table, 0), second = try cell(table, 1)
            #expect(!first._showsSeparator && second.frame.minY == first.frame.maxY && first.layer.cornerRadius == 0)
            table.separatorColor = .red
            #expect(first._showsSeparator)
        }
    }

    @Test func appsRowHeightsWin() throws {
        let source = Source(), table = table(.plain, source)
        table.rowHeight = 50
        try withWindow(table) { _ in
            let second = try cell(table, 1)
            #expect(second.frame.height == 50)
        }
    }

    @Test func builtInLabelsAndAccessories() throws {
        let source = Source(), table = table(.grouped, source)
        source.style = .value1
        source.configure = { cell, ip in
            cell.textLabel?.text = "Title"
            cell.detailTextLabel?.text = "Value"
            if ip.row == 1 { cell.detailTextLabel?.font = .systemFont(ofSize: 20) }
            cell.accessoryType = .disclosureIndicator
            cell.imageView?.image = UIImage()
        }
        try withWindow(table) { window in
            let first = try cell(table, 0), second = try cell(table, 1)
            #expect(first.frame.height == 56 && first.layer._cornerRadii == nil && second.frame.minY == first.frame.maxY + 2)
            #expect(first.detailTextLabel?.font.pointSize == 11 && second.detailTextLabel?.font.pointSize == 20)
            #expect(resolved(first.imageView?.tintColor) == color(\.onSurfaceVariant))
            let end = first.contentView.frame.minX + (first.detailTextLabel?.frame.maxX ?? 0)
            #expect(end == 348) // the margin, the icon and the space before it

            // What's on selected and dragged rows goes with their background.
            second.textLabel?.textColor = .red
            for c in [first, second] { c.setSelected(true, animated: false) }
            #expect(resolved(first.textLabel?.textColor) == color(\.onSecondaryContainer) && second.textLabel?.textColor == .red)
            first._isReordering = true
            #expect(resolved(first.detailTextLabel?.textColor) == color(\.onTertiaryContainer))
            first._isReordering = false
            first.setSelected(false, animated: false)
            #expect(resolved(first.textLabel?.textColor) == color(\.onSurface) && resolved(first.detailTextLabel?.textColor) == color(\.onSurfaceVariant))

            second.imageView?.tintColor = .red
            second.setNeedsLayout()
            UITheme.current = .iOSCompatible
            window.layoutIfNeeded()
            let cells = try (0..<2).map { try cell(table, $0) }
            #expect(cells[0].frame.height == 44 && cells[1].frame.minY == cells[0].frame.maxY)
            #expect(cells[0].detailTextLabel?.font.pointSize == 17 && cells[0].imageView?.tintColor === UIColor.tintColor)
            #expect(cells[1].imageView?.tintColor == .red)
        }
    }

    @Test func headersAreTitlesInPrimary() throws {
        let source = Source()
        for (style, expected) in [(UITableView.Style.insetGrouped, color(\.primary)), (.plain, color(\.onSurfaceVariant))] {
            let table = table(style, source)
            try withWindow(table) { window in
                var label = try #require(table.headerView(forSection: 0)?.textLabel)
                #expect(label.text == "Title" && label.font.pointSize == 14 && label.font.fontDescriptor.object(forKey: .traits) != nil)
                #expect(resolved(label.textColor) == expected)
                UITheme.current = .iOSCompatible
                window.layoutIfNeeded()
                label = try #require(table.headerView(forSection: 0)?.textLabel)
                #expect(label.text == (style == .plain ? "Title" : "TITLE") && label.font.pointSize == (style == .plain ? 15 : 13))
            }
        }
    }

    @Test func tableFollowsTheTheme() throws {
        let source = Source(), table = table(.insetGrouped, source)
        source.rows = [3, 200]
        try withWindow(table, .iOS) { window in
            let first = try cell(table, 0)
            #expect(first.frame.height == 44 && first.layer.cornerRadius == 10 && first.layer._cornerRadii == nil)
            let height = table.contentSize.height
            window.traitOverrides.theme = .material
            _TraitChanges.updateAll(fallback: nil)
            window.layoutIfNeeded()
            let same = try cell(table, 0)
            #expect(same === first && first.frame.height == 56 && first.layer._cornerRadii == corners(16, 4))
            #expect(table.contentSize.height > height + 200 * 12)
            window.traitOverrides.theme = .iOS
            _TraitChanges.updateAll(fallback: nil)
            window.layoutIfNeeded()
            #expect(first.frame.height == 44 && first.layer.cornerRadius == 10 && first.layer._cornerRadii == nil)
            #expect(first.layer.maskedCorners == [.layerMinXMinYCorner, .layerMaxXMinYCorner])
            let second = try cell(table, 1)
            #expect(second._showsTopSeparator)
        }
    }

    // MARK: Configurations

    @Test func contentTakesTheThemesValuesWhereTheAppSetNone() throws {
        var config = UIListContentConfiguration.valueCell()
        (config.text, config.secondaryText, config.image) = ("Title", "Value", UIImage())
        let look = _ListLook.of(.material)
        var shown = config._themed(look)
        #expect(shown.directionalLayoutMargins.top == 10 && shown.imageToTextPadding == 12 && shown.secondaryTextProperties.font.pointSize == 11)
        #expect(config._themed(_ListLook.of(.iOS)) == config)

        config.directionalLayoutMargins.top = 11
        config.imageToTextPadding = 16
        config.secondaryTextProperties.font = .systemFont(ofSize: 20)
        config.textProperties.color = .red
        shown = config._themed(look)
        #expect(shown.directionalLayoutMargins.top == 11 && shown.imageToTextPadding == 16 && shown.secondaryTextProperties.font.pointSize == 20)

        var state = UICellConfigurationState(traitCollection: Self.traits)
        state.isSelected = true
        shown = config.updated(for: state)._themed(look)
        #expect(shown.textProperties.color == .red && resolved(shown.secondaryTextProperties.color) == color(\.onSecondaryContainer))

        config.textProperties.color = .label
        shown = config.updated(for: state)._themed(look)
        #expect(resolved(shown.textProperties.color) == color(\.onSecondaryContainer))

        let header = UIListContentConfiguration.groupedHeader()._themed(look)
        #expect(header.textProperties.transform == .none && resolved(header.textProperties.color) == color(\.primary))
    }

    @Test func backgroundsHaveStateLayers() {
        var state = UICellConfigurationState(traitCollection: Self.traits)
        let cell = UIBackgroundConfiguration.listGroupedCell()
        #expect(cell.updated(for: state) == cell)
        state.isSelected = true
        #expect(resolved(cell.updated(for: state).backgroundColor) == color(\.secondaryContainer))
        state.isSelected = false
        state.isHighlighted = true
        #expect(cell.updated(for: state).backgroundColor == cell.backgroundColor) // the ripple shows it
        var theme = UITheme.material
        theme.motion.ripples = false
        state.traitCollection = UITraitCollection { $0.userInterfaceStyle = .light; $0.theme = theme }
        let pressed = resolved(cell.updated(for: state).backgroundColor)
        let top = color(\.onSurface), bottom = color(\.surfaceContainerLowest)
        #expect(abs((pressed?._r ?? 0) - (top._r * 0.1 + bottom._r * 0.9)) < 0.001 && pressed?._a == 1)
        state.traitCollection = Self.traits
        state.isHighlighted = false
        state.isReordering = true
        #expect(resolved(cell.updated(for: state).backgroundColor) == color(\.tertiaryContainer))
        let sidebar = UIBackgroundConfiguration.listSidebarCell().updated(for: state)
        #expect(sidebar.cornerRadius == 28)
        #expect(UIBackgroundConfiguration.clear().updated(for: state) == .clear())
    }

    @Test func cellWithABackgroundConfigurationRoundsItsView() throws {
        let source = Source(), table = table(.insetGrouped, source)
        let configure = source.configure
        source.configure = { cell, ip in
            configure(cell, ip)
            cell.backgroundConfiguration = .listGroupedCell()
        }
        try withWindow(table) { _ in
            let first = try cell(table, 0)
            #expect(first.layer.cornerRadius == 0 && first._backgroundRadii == corners(16, 4))
        }
    }

    // MARK: List layouts

    private final class Items: NSObject, UICollectionViewDataSource {
        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 3 }
        func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as! UICollectionViewListCell
            var content = cell.defaultContentConfiguration()
            content.text = "Item"
            cell.contentConfiguration = content
            cell.accessories = [.disclosureIndicator()]
            return cell
        }
    }

    private func list(_ configuration: UICollectionLayoutListConfiguration, _ items: Items) -> UICollectionView {
        let view = UICollectionView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), collectionViewLayout: UICollectionViewCompositionalLayout.list(using: configuration))
        view.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: "cell")
        view.dataSource = items
        return view
    }

    private func cells(_ view: UICollectionView) -> [UICollectionViewCell] {
        (0..<3).compactMap { view.cellForItem(at: IndexPath(item: $0, section: 0)) }
    }

    @Test func listLayoutsAreSegmentedAndFollowTheTheme() throws {
        let items = Items(), view = list(.init(appearance: .insetGrouped), items)
        try withWindow(view) { window in
            var all = cells(view)
            try #require(all.count == 3)
            #expect(all.allSatisfy { $0.frame.height == 56 } && all[1].frame.minY == all[0].frame.maxY + 2)
            #expect(all.map { $0._backgroundConfigurationView?._listRadii } == [corners(16, 4), corners(4, 4), corners(4, 16)])
            all[1].isSelected = true
            window.layoutIfNeeded()
            #expect(all[1]._backgroundConfigurationView?._listRadii == corners(16, 16))
            #expect(resolved(all[1]._backgroundConfigurationView?.backgroundColor) == color(\.secondaryContainer))
            all[1].isSelected = false

            UITheme.current = .iOSCompatible
            window.layoutIfNeeded()
            all = cells(view)
            #expect(all.allSatisfy { $0.frame.height == 44 } && all[1].frame.minY == all[0].frame.maxY)
            #expect(all[0].layer.cornerRadius == 10 && all[0]._backgroundConfigurationView?._listRadii == nil)
        }
    }

    @Test func listLayoutKeepsTheAppsSeparators() throws {
        var configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        configuration.showsSeparators = true
        let items = Items(), view = list(configuration, items)
        try withWindow(view) { _ in
            let cells = cells(view)
            try #require(cells.count == 3)
            let (first, second) = (cells[0], cells[1])
            #expect(second.frame.minY == first.frame.maxY && first._listInfo?.separator != nil)
        }
    }

    // MARK: Swipe actions and theme files

    @Test func swipeActionsHaveTheThemesColors() {
        let action = UIContextualAction(style: .destructive, title: "Delete") { _, _, _ in }
        let style = UITheme.material.controls.list
        #expect(resolved(action._colors(style).background) == color(\.error) && resolved(action._colors(style).content) == color(\.onError))
        action.backgroundColor = .blue
        #expect(action._colors(style).background == .blue && action._colors(style).content == .white)
    }

    @Test func themeFilesChangeLists() throws {
        let theme = try JSONDecoder().decode(UITheme.self, from: Data(#"{ "base": "material", "controls": { "list": { "height": 60, "segments": { "gap": 4 }, "showsSeparators": true } } }"#.utf8))
        #expect(theme.controls.list.height == 60 && theme.controls.list.segments?.gap == 4 && theme.controls.list.segments?.corner == .extraSmall)
        #expect(theme.controls.list.showsSeparators)
    }
}
}
