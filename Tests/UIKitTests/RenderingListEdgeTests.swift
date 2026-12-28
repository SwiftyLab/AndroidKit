import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct RenderingListEdgeTests {
        private func drawsInk(_ view: UIView) -> Bool {
            guard view.bounds.width > 0, view.bounds.height > 0 else { return false }
            let image = UIGraphicsImageRenderer(size: view.bounds.size).image { _ in view.draw(view.bounds) }
            return image.cgImage?.bitmap.pixels.contains(where: { $0 != 0 }) == true
        }

        @Test func editControlsIdentifyTheirActionsAndRenderAReorderHandle() throws {
            useTestFonts()
            let model = EditableTableModel(["New stop", "Museum"])
            let first = IndexPath(row: 0, section: 0)
            model.styles[first] = .insert
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 260))
            window.isHidden = false
            defer { window.isHidden = true }
            let table = UITableView(frame: window.bounds, style: .plain)
            table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
            table.dataSource = model
            table.delegate = model
            table.rowHeight = 50
            window.addSubview(table)
            window.layoutIfNeeded()
            table.setEditing(true, animated: true)
            window.layoutIfNeeded()
            CALayer._advanceAnimations(to: CACurrentMediaTime() + 1)
            for (row, label) in ["Insert", "Delete"].enumerated() {
                let cell = try #require(table.cellForRow(at: IndexPath(row: row, section: 0)))
                let edit = try #require(cell.subviews.compactMap { $0 as? _UITableViewCellEditControl }.first)
                edit.accessibilityLabel = "Action"
                #expect(edit.accessibilityLabel == label)
                let grip = try #require(cell.subviews.compactMap { $0 as? _UITableViewCellReorderControl }.first)
                #expect(grip.accessibilityLabel == "Reorder")
                #expect(drawsInk(grip))
                #expect(grip.frame.minX > edit.frame.maxX)
            }
            table.setEditing(false, animated: false)
            #expect(table.cellForRow(at: first)?.isEditing == false)
        }

        @Test func searchGlyphGivesWayToCustomImageWhenResultsChange() throws {
            useTestFonts()
            var state = UIContentUnavailableConfigurationState(traitCollection: UITraitCollection())
            state.searchText = "Museum"
            var config = UIContentUnavailableConfiguration.search().updated(for: state)
            config.imageProperties.tintColor = .red
            #expect(state.searchText == "Museum")
            #expect(config.text?.contains("Museum") == true)
            #expect(config.secondaryText?.contains("Check the spelling") == true)
            #expect(config.imageProperties.tintColor == .red)
            let empty = UIContentUnavailableView(configuration: config)
            empty.frame = CGRect(x: 0, y: 0, width: 320, height: 400)
            empty.layoutIfNeeded()
            let glyph = try #require(empty.subviews.flatMap(\.subviews).compactMap { $0 as? _UIContentUnavailableGlyphView }.first)
            #expect(!glyph.isHidden && drawsInk(glyph))
            config.image = UIImage.checkmark
            empty.configuration = config
            #expect(glyph.isHidden)
        }

        @Test func sidebarContentMirrorsImageGeometryAndTransformsInheritedAndExplicitTints() throws {
            useTestFonts()
            var configuration = UIListContentConfiguration.sidebarSubtitleCell()
            configuration.text = "Museum"
            configuration.secondaryText = "Four stops"
            configuration.image = UIImage.add
            configuration.imageProperties.tintColor = .red
            configuration.imageProperties.tintColorTransformer = UIConfigurationColorTransformer { $0 == .red ? .blue : .green }
            let view = UIListContentView(configuration: configuration)
            view.frame = CGRect(x: 0, y: 0, width: 340, height: 84)
            view.semanticContentAttribute = .forceLeftToRight
            view.layoutIfNeeded()
            let image = try #require(view.subviews.compactMap { $0 as? UIImageView }.first)
            let leading = image.frame
            #expect(image.tintColor == .blue)
            #expect(configuration.secondaryText == "Four stops")
            #expect(configuration.imageProperties.tintColor == .red)
            #expect(Set([configuration, configuration]).count == 1)
            configuration.imageProperties.tintColor = nil
            view.tintColor = .orange
            view.semanticContentAttribute = .forceRightToLeft
            view.configuration = configuration
            view.layoutIfNeeded()
            #expect(image.frame.minX > leading.minX && image.frame.maxX == view.bounds.width - leading.minX)
            #expect(image.tintColor == .green)

            var state = UICellConfigurationState(traitCollection: view.traitCollection)
            state[_listAppearanceStateKey] = AnyHashable(UICollectionLayoutListConfiguration.Appearance.sidebar)
            var background = UIBackgroundConfiguration.listCell().updated(for: state)
            background.strokeColor = .red
            background.strokeColorTransformer = UIConfigurationColorTransformer { $0 == .red ? .purple : .orange }
            #expect(background.resolvedStrokeColor(for: .green) == .purple)
        }
    }
}

extension SharedStateTests.RenderingListEdgeTests {
    @Test func materialSelectionBoxesFillWhenCheckedAndRevertOnDeselection() throws {
        let control = _UICellAccessoryView(accessory: .multiselect())
        control.traitOverrides.theme = .material
        control.bounds = CGRect(x: 0, y: 0, width: 32, height: 32)
        let renderer = UIGraphicsImageRenderer(size: control.bounds.size)
        func pixels() throws -> Data {
            let image = renderer.image { _ in control.draw(control.bounds) }
            return try #require(image.pngData())
        }
        let empty = try pixels()
        control.isCellSelected = true
        let checked = try pixels()
        #expect(empty != checked)
        control.isCellSelected = false
        let restored = try pixels()
        #expect(restored == empty)
    }

    @Test func editingHidesCustomTrailingAccessoryUnlessEditingViewIsProvided() {
        useTestFonts()
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.traitOverrides.theme = .material
        cell.frame = CGRect(x: 0, y: 0, width: 340, height: 52)
        cell.textLabel?.text = "Show platform"
        let badge = UIView(frame: CGRect(x: 0, y: 0, width: 42, height: 24))
        cell.accessoryView = badge
        cell.layoutIfNeeded()
        #expect(badge.frame.midY == cell.bounds.midY)
        #expect(cell.contentView.frame.maxX <= badge.frame.minX)
        cell.setEditing(true, animated: false)
        #expect(badge.alpha == 0)
        cell.setEditing(false, animated: false)
        #expect(badge.alpha == 1)
        cell.editingAccessoryView = badge
        cell.setEditing(true, animated: false)
        #expect(badge.alpha == 1)
    }

    @Test func listImageStrokeInheritsTintAndClearsOnReuse() throws {
        useTestFonts()
        var configuration = UIListContentConfiguration.cell()
        configuration.image = UIImage.add
        configuration.imageProperties.strokeWidth = 2
        configuration.imageProperties.strokeColorTransformer = UIConfigurationColorTransformer { $0 == .orange ? .blue : .red }
        let view = UIListContentView(configuration: configuration)
        view.tintColor = .orange
        view.configuration = configuration
        let image = try #require(view.subviews.compactMap { $0 as? UIImageView }.first)
        #expect(image.layer.borderWidth == 2)
        #expect(image.layer.borderColor == UIColor.blue.cgColor)
        configuration.imageProperties.strokeWidth = 0
        view.configuration = configuration
        #expect(image.layer.borderColor == nil)
    }
}
