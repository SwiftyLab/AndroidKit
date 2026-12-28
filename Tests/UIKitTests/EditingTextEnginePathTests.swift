import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct EditingTextEnginePathTests {
        @Test func changingTheVisibilityOfOneGlyphReflowsTheLineWithoutChangingItsCharacterIndices() throws {
            useTestFonts()
            let font = UIFont.systemFont(ofSize: 20)
            let storage = NSTextStorage(string: "AWWB", attributes: [.font: font])
            let layout = NSLayoutManager()
            let container = NSTextContainer(size: CGSize(width: 320, height: 100))
            storage.addLayoutManager(layout)
            layout.addTextContainer(container)
            let before = layout.usedRect(for: container)
            let second = layout.glyph(at: 1)
            let region = NSRange(location: 1, length: 2)
            layout.setGlyphs([second, second], properties: [.null, []], characterIndexes: [1, 2],
                             font: font, forGlyphRange: region)
            let collapsed = layout.usedRect(for: container)
            #expect(collapsed.width < before.width)
            #expect(layout.propertyForGlyph(at: 1).contains(.null))
            #expect(!layout.propertyForGlyph(at: 2).contains(.null))
            #expect(layout.characterIndexForGlyph(at: 3) == 3 && layout.numberOfGlyphs == storage.length)
            let end = storage.length
            var effective = region
            let outside = layout.lineFragmentRect(forGlyphAt: end, effectiveRange: &effective)
            #expect(outside == .zero && effective.location == NSNotFound)
            #expect(layout.propertyForGlyph(at: end).isEmpty)
            let endCarets = layout.getLineFragmentInsertionPoints(forCharacterAt: end, alternatePositions: false,
                                                                  inDisplayOrder: true, positions: nil, characterIndexes: nil)
            let beyond = layout.getLineFragmentInsertionPoints(forCharacterAt: end + 1, alternatePositions: false,
                                                               inDisplayOrder: true, positions: nil, characterIndexes: nil)
            #expect(endCarets > 0 && beyond == 0)
            let offPage = layout.boundingRect(forGlyphRange: NSRange(location: end + 1, length: 0), in: container)
            #expect(offPage == .zero)
            layout.setGlyphs([second, second], properties: [[], []], characterIndexes: [1, 2],
                             font: font, forGlyphRange: region)
            #expect(layout.usedRect(for: container) == before)
            #expect(storage.string == "AWWB")
        }

        @Test func tableBordersRemainInsideTheReportedUsedRectAfterResizingTheContainer() throws {
            useTestFonts()
            let font = UIFont.systemFont(ofSize: 16)
            let table = NSTextTable()
            table.numberOfColumns = 2
            let storage = NSTextStorage()
            for (index, text) in ["Time\n", "Room"].enumerated() {
                let cell = NSTextTableBlock(table: table, startingRow: 0, rowSpan: 1, startingColumn: index, columnSpan: 1)
                cell.setWidth(3, type: .absolute, for: .border)
                cell.setWidth(8, type: .absolute, for: .padding)
                cell.backgroundColor = index == 0 ? .red : .blue
                let style = NSMutableParagraphStyle()
                style.textBlocks = [cell]
                storage.append(NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: style]))
            }
            let layout = NSLayoutManager()
            storage.addLayoutManager(layout)
            let container = NSTextContainer(size: CGSize(width: 320, height: 200))
            layout.addTextContainer(container)
            var previous: CGRect?
            for width: CGFloat in [320, 220] {
                container.size.width = width
                let used = layout.usedRect(for: container)
                let left = layout.boundingRect(forGlyphRange: NSRange(location: 0, length: 4), in: container)
                let right = layout.boundingRect(forGlyphRange: NSRange(location: 5, length: 4), in: container)
                #expect(left.maxX < right.minX)
                #expect(used.minX < left.minX && used.maxX > right.maxX)
                #expect(used.minY < left.minY && used.maxY > right.maxY)
                if let previous { #expect(previous.width > used.width) }
                previous = used
                let renderer = UIGraphicsImageRenderer(size: container.size)
                let image = renderer.image { _ in
                    layout.drawBackground(forGlyphRange: NSRange(location: 0, length: storage.length), at: .zero)
                }
                let empty = renderer.image { _ in }
                #expect(image.pngData() != empty.pngData())
            }
        }

        @Test func longPressAndCancelledHandleDragRetainTheWordAndRestoreTheMenu() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 710))
            let field = UITextField(frame: CGRect(x: 24, y: 270, width: 320, height: 46))
            field.text = "Morning shift"
            window.addSubview(field)
            window.isHidden = false
            defer {
                field.resignFirstResponder()
                _TextSelectionUI.active?.tearDown()
                _MenuPresentation.dismissAll(in: window, animated: false)
                window.isHidden = true
            }
            window.layoutIfNeeded()
            let hold = try #require(field.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first)
            let touch = UITouch(id: ScrollTouchDriver.newID())
            touch.window = window
            touch.view = field
            touch._location = field.convert(CGPoint(x: 24, y: 23), to: window)
            hold._lastTouches = [touch]
            hold.state = .began
            hold.state = .ended
            #expect(field.isFirstResponder)
            #expect(field.selectedTextRange.flatMap { field.text(in: $0) } == "Morning")
            let ui = try #require(_TextSelectionUI.active)
            #expect(ui.isMenuVisible)
            ui.toggleMenu(menuWasJustClosed: false)
            #expect(!ui.isMenuVisible)
            ui.toggleMenu(menuWasJustClosed: true)
            #expect(!ui.isMenuVisible)
            ui.toggleMenu(menuWasJustClosed: false)
            #expect(ui.isMenuVisible)
            let end = ui.endHandle.convert(ui.endHandle.bounds, to: window)
            touch._location = CGPoint(x: end.midX, y: end.midY)
            let drag = try #require(ui.handleTouchView(at: touch._location, in: window))
            let event = UIEvent()
            drag.touchesBegan([touch], with: event)
            #expect(!ui.isMenuVisible)
            drag.touchesCancelled([touch], with: event)
            #expect(ui.isMenuVisible)
            #expect(field.selectedTextRange.flatMap { field.text(in: $0) } == "Morning")
        }

        @Test func formattingAtAnEmptyCaretAffectsNewTypingAndTheClearButtonRemovesIt() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 710))
            window.isHidden = false
            let field = UITextField(frame: CGRect(x: 10, y: 100, width: 340, height: 48))
            field.clearButtonMode = .always
            field.allowsEditingTextAttributes = true
            field.font = .systemFont(ofSize: 21)
            window.addSubview(field)
            defer {
                field.resignFirstResponder()
                window.isHidden = true
            }
            let began = field.becomeFirstResponder()
            try #require(began)
            field.typingAttributes = [.foregroundColor: UIColor.blue]
            field.toggleBoldface(nil)
            let font = try #require(field.typingAttributes?[.font] as? UIFont)
            #expect(font.pointSize == 21 && font.fontDescriptor.symbolicTraits.contains(.traitBold))
            field.insertText("Lunch")
            let typed = try #require(field.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
            #expect(typed.fontDescriptor.symbolicTraits.contains(.traitBold))
            window.layoutIfNeeded()
            let clear = try #require(field.subviews.compactMap { $0 as? _TextFieldClearButton }.first)
            let decoded = try #require(_TextFieldClearButton(coder: NSCoder()))
            decoded.bounds = clear.bounds
            for control in [decoded, clear] {
                control.isHighlighted = true
                #expect(control.point(inside: CGPoint(x: -7, y: 1), with: nil))
                #expect(!control.point(inside: CGPoint(x: -9, y: 1), with: nil))
                control.isHighlighted = false
            }
            clear.sendActions(for: .touchUpInside)
            #expect(field.text == "" && field.isFirstResponder)
        }
    }
}
