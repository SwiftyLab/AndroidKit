import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct AccessoryCalendarPathTests {
        @Test(arguments: [true, false])
        func draggingTheReorderHandleCommitsOrRollsBackTheDateRow(cancel: Bool) throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 700))
            window.isHidden = false
            defer { window.isHidden = true }
            let layout = UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain))
            let list = UICollectionView(frame: window.bounds, collectionViewLayout: layout)
            let model = ListGridModel([4])
            list.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: "cell")
            list.dataSource = model
            list.delegate = model
            window.addSubview(list)
            window.layoutIfNeeded()
            let from = IndexPath(item: 0, section: 0)
            let to = IndexPath(item: 2, section: 0)
            let source = try #require(list.cellForItem(at: from) as? UICollectionViewListCell)
            let destination = try #require(list.cellForItem(at: to))
            source.accessories = [.label(text: "Friday"), .reorder(displayed: .always)]
            source.layoutIfNeeded()
            let handle = try #require(source.subviews.compactMap { $0 as? _UICellAccessoryView }.first {
                $0.accessibilityLabel == "Reorder"
            })
            let gesture = try #require(handle.gestureRecognizers?.compactMap { $0 as? _UIImmediatePanGestureRecognizer }.first)
            let finger = UITouch(id: ScrollTouchDriver.newID())
            finger.window = window
            finger.view = handle
            let begin = handle.convert(CGPoint(x: handle.bounds.midX, y: handle.bounds.midY), to: window)
            let end = destination.convert(CGPoint(x: destination.bounds.midX, y: destination.bounds.midY), to: window)
            finger._location = begin
            gesture._lastTouches = [finger]
            let event = UIEvent()
            gesture.touchesBegan([finger], with: event)
            let movement = try #require(list._movement)
            defer { if list._movement != nil { list.cancelInteractiveMovement() } }
            #expect(movement.original == from && source._isReordering)
            let column = movement.position.x
            finger._location = CGPoint(x: begin.x - 120, y: end.y)
            gesture.touchesMoved([finger], with: event)
            #expect(movement.position.x == column && movement.current == to)
            if cancel {
                gesture.touchesCancelled([finger], with: event)
                #expect(model.moves.isEmpty)
                #expect(list.indexPath(for: source) == from)
            } else {
                gesture.touchesEnded([finger], with: event)
                #expect(model.moves.count == 1)
                #expect(model.moves.first?.0 == from && model.moves.first?.1 == to)
            }
            #expect(list._movement == nil && !source._isReordering)
        }

        private final class Badge: UIView {
            override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: 26, height: 16) }
        }

        @Test func fixedBadgesOccupyOppositeEdgesAndFollowTheReadingDirection() throws {
            useTestFonts()
            let cell = UICollectionViewListCell(frame: CGRect(x: 0, y: 0, width: 420, height: 68))
            cell.semanticContentAttribute = .forceLeftToRight
            let day = Badge()
            let period = Badge()
            let leading = UICellAccessory.customView(configuration: .init(customView: day, placement: .leading(),
                                                                          maintainsFixedSize: true))
            let trailing = UICellAccessory.customView(configuration: .init(customView: period, placement: .trailing(),
                                                                           maintainsFixedSize: true))
            let status = UICellAccessory.label(text: "Selected")
            let remove = UICellAccessory.delete(displayed: .always)
            cell.accessories = [leading, trailing, status, remove]
            cell.layoutIfNeeded()
            let views = cell.subviews.compactMap { $0 as? _UICellAccessoryView }
            let label = try #require(views.first { $0.accessibilityLabel == "Selected" })
            let delete = try #require(views.first { $0.accessibilityLabel == "Delete" })
            let text = try #require(label.subviews.compactMap { $0 as? UILabel }.first)
            #expect(text.adjustsFontForContentSizeCategory)
            let daySlot = try #require(day.superview)
            let periodSlot = try #require(period.superview)
            #expect(day.frame.size == CGSize(width: 26, height: 16) && period.frame.size == day.frame.size)
            #expect(delete.center.x < daySlot.center.x && periodSlot.center.x > label.center.x)
            cell.semanticContentAttribute = .forceRightToLeft
            cell.setNeedsLayout()
            cell.layoutIfNeeded()
            #expect(delete.center.x > daySlot.center.x && periodSlot.center.x < label.center.x)
            let missing = UICellAccessory.insert()
            let before = UICellAccessory.Placement.position(before: missing)
            let after = UICellAccessory.Placement.position(after: missing)
            #expect(before([remove, status]) == 0 && after([remove, status]) == 2)
        }

        @Test func selectingADayPartUpdatesTheMenuLabelUntilAnExplicitAccessibilityOverride() {
            let early = UIAction(title: "Morning") { _ in }
            let late = UIAction(title: "Evening") { _ in }
            let choices = UIMenu(title: "Time", children: [early, UIMenu(options: .displayInline, children: [late])])
            var selected: [String] = []
            let accessory = UICellAccessory.popUpMenu(choices) { menu in
                selected.append(contentsOf: menu.selectedElements.map(\.title))
            }
            let button = _UICellAccessoryView(accessory: accessory)
            #expect(button.accessibilityLabel == "Time" && button.isAccessibilityElement)
            button._popUpMenuDidPerform(late)
            button._popUpMenuDidPerform(late)
            #expect(button.accessibilityLabel == "Evening" && selected == ["Evening"])
            button.accessibilityLabel = "Start time"
            button.accessibilityTraits = [.selected]
            button.isAccessibilityElement = false
            button._popUpMenuDidPerform(early)
            #expect(selected == ["Evening", "Morning"])
            #expect(late.state == .off && early.state == .on)
            #expect(button.accessibilityLabel == "Start time" && !button.isAccessibilityElement)
            #expect(button.accessibilityTraits.contains(.selected) && button.accessibilityTraits.contains(.button))
            button.accessibilityLabel = nil
            #expect(button.accessibilityLabel == "Morning")
        }

        @Test func accessoryGlyphsAndExpandedChevronsReflectSelectionAndDirection() throws {
            useTestFonts()
            let size = CGSize(width: 32, height: 32)
            let renderer = UIGraphicsImageRenderer(size: size)
            func render(_ control: _UICellAccessoryView) throws -> Data {
                control.traitOverrides.theme = .iOSCompatible
                control.bounds = CGRect(origin: .zero, size: size)
                let image = renderer.image { _ in control.draw(control.bounds) }
                return try #require(image.pngData())
            }
            let symbols: [UICellAccessory] = [.delete(), .insert(), .multiselect(), .reorder(), .outlineDisclosure(),
                                              .popUpMenu(UIMenu(children: []))]
            let blank = renderer.image { _ in }.pngData()
            var images = Set<Data>()
            for accessory in symbols {
                let control = _UICellAccessoryView(accessory: accessory)
                let glyph = try render(control)
                #expect(glyph != blank)
                images.insert(glyph)
                if case .multiselect = accessory.accessoryType {
                    control.isCellSelected = true
                    let checked = try render(control)
                    #expect(checked != glyph)
                }
            }
            #expect(images.count == symbols.count)
            let chevron = _UICellAccessoryView(accessory: .outlineDisclosure())
            chevron.semanticContentAttribute = .forceLeftToRight
            chevron.isExpanded = true
            #expect(chevron.transform.b > 0 && chevron.accessibilityLabel == "Collapse")
            chevron.semanticContentAttribute = .forceRightToLeft
            chevron.update(.outlineDisclosure())
            #expect(chevron.transform.b < 0)
            chevron.isExpanded = false
            #expect(chevron.transform == .identity && chevron.accessibilityLabel == "Expand")
        }
    }
}
