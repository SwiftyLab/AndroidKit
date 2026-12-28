import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct InteractionContinuationTests {
        private final class DragSource: NSObject, UIDragInteractionDelegate {
            var candidates = 0
            let extra = UIDragItem(itemProvider: NSItemProvider(object: "Transfer" as NSString))

            func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
                [UIDragItem(itemProvider: NSItemProvider(object: "Ticket" as NSString))]
            }

            func dragInteraction(_ interaction: UIDragInteraction, sessionForAddingItems sessions: [any UIDragSession],
                                 withTouchAt point: CGPoint) -> (any UIDragSession)? {
                candidates = sessions.count
                return nil
            }

            func dragInteraction(_ interaction: UIDragInteraction, itemsForAddingTo session: any UIDragSession,
                                 withTouchAt point: CGPoint) -> [UIDragItem] { [extra] }
        }

        private final class DropZone: NSObject, UIDropInteractionDelegate {
            var arrivals = 0
            var drops = 0
            func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: any UIDropSession) { arrivals += 1 }
            func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) { drops += 1 }
        }

        @Test func overlappingDragsRespectDropExclusivityAndAddToTheFirstSessionByDefault() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 700))
            window.isHidden = false
            let source = DragSource(), sink = DropZone()
            let scroller = UIScrollView(frame: CGRect(x: 20, y: 200, width: 350, height: 300))
            scroller.contentSize = CGSize(width: 350, height: 900)
            window.addSubview(scroller)
            let zone = UIDropInteraction(delegate: sink)
            scroller.addInteraction(zone)
            let first = UIDragInteraction(delegate: source), second = UIDragInteraction(delegate: source)
            let animations = UIView.areAnimationsEnabled
            UIView.setAnimationsEnabled(false)
            defer {
                for drag in [first, second] where drag._session != nil { drag._lift.state = .cancelled }
                UIView.setAnimationsEnabled(animations)
                window.isHidden = true
            }
            func start(_ drag: UIDragInteraction, finger: Int, x: CGFloat) throws -> (_DragSession, UITouch) {
                let card = UIView(frame: CGRect(x: x, y: 60, width: 80, height: 50))
                window.addSubview(card)
                card.addInteraction(drag)
                let touch = UITouch(id: finger)
                touch.window = window
                touch.view = card
                touch._location = card.center
                drag._lift._lastTouches = [touch]
                drag._lift.state = .began
                let session = try #require(drag._session)
                touch._location = CGPoint(x: card.center.x, y: scroller.frame.maxY - 10)
                drag._lift.state = .changed
                #expect(session.didBegin)
                return (session, touch)
            }
            let (a, _) = try start(first, finger: 1, x: 45)
            #expect(a.target === zone && a.proposal?.operation == .cancel)
            #expect(scroller.contentOffset.y > 0)
            #expect(!first._shouldBegin(first._pointerDrag))
            let (b, touch) = try start(second, finger: 2, x: 190)
            #expect(b.target == nil && sink.arrivals == 1)
            zone.allowsSimultaneousDropSessions = true
            touch._location.y -= 80
            second._lift.state = .changed
            #expect(a.target === zone && b.target === zone)
            #expect(sink.arrivals == 2)
            let card = try #require(second.view)
            let extra = UITouch(id: 3)
            extra.window = window
            extra.view = card
            extra._location = card.center
            second._addTap._lastTouches = [extra]
            second._addTap.state = .ended
            #expect(source.candidates == 2)
            #expect(a.items.count == 2 && a.items.last === source.extra)
            #expect(b.items.count == 1)
            first._lift.state = .ended
            second._lift.state = .ended
            #expect(a.isEnded && b.isEnded && sink.drops == 0)
        }

        private final class ReadOnlyText: UITextView {
            override var selectedTextRange: UITextRange? {
                get { isSelectable ? super.selectedTextRange : nil }
                set { super.selectedTextRange = newValue }
            }

            override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
        }

        private final class ReadObserver: NSObject, UITextInteractionDelegate {
            var events: [String] = []
            func interactionWillBegin(_ interaction: UITextInteraction) { events.append("begin") }
            func interactionDidEnd(_ interaction: UITextInteraction) { events.append("end") }
        }

        @Test func readOnlyInputWithoutHighlightsUsesEndpointCaretsAndDismissesOnTap() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 650))
            window.isHidden = false
            let input = ReadOnlyText(frame: CGRect(x: 10, y: 140, width: 330, height: 140))
            input.text = "City station"
            input.isEditable = false
            input.isSelectable = false
            window.addSubview(input)
            let view = UIView(frame: input.frame)
            window.addSubview(view)
            let interaction = UITextInteraction(for: .nonEditable)
            let observer = ReadObserver()
            interaction.delegate = observer
            interaction.textInput = input
            view.addInteraction(interaction)
            defer {
                view.removeInteraction(interaction)
                _EditMenuView.dismissAll(animated: false)
                window.isHidden = true
            }
            window.layoutIfNeeded()
            let display = interaction._display
            #expect(!display.isActivated)
            input.isSelectable = true
            input.selectedRange = NSRange(location: 1, length: 1)
            interaction.updateActivation()
            let selection = try #require(input.selectedTextRange)
            let geometry = try #require(display.geometry())
            #expect(display.isActivated && geometry.rects.isEmpty)
            #expect(geometry.startCaret == input.convert(input.caretRect(for: selection.start), to: view))
            #expect(geometry.endCaret == input.convert(input.caretRect(for: selection.end), to: view))
            display.layoutManagedSubviews()
            let end = try #require(display.handleViews.last)
            let middle = end.convert(CGPoint(x: end.bounds.midX, y: end.bounds.midY), to: view)
            #expect(interaction.handle(at: middle) == 1)
            interaction.showMenu()
            #expect(_EditMenuView.active.contains { !$0.isDismissing && $0.window === window })
            let taps = interaction.gesturesForFailureRequirements.compactMap { $0 as? UITapGestureRecognizer }
            let touch = UITouch(id: 5)
            touch.window = window
            touch.view = view
            touch._location = view.center
            func tap(_ count: Int) throws {
                let gesture = try #require(taps.first { $0.numberOfTapsRequired == count })
                gesture._lastTouches = [touch]
                gesture.state = .ended
            }
            try tap(1)
            #expect(input.selectedRange == NSRange(location: 1, length: 0))
            #expect(!display.isActivated)
            input.text = ""
            try tap(2)
            #expect(input.selectedRange == NSRange(location: 0, length: 0))
            #expect(observer.events == ["begin", "end", "begin", "end"])
        }
    }
}

extension SharedStateTests.InteractionContinuationTests {
    @Test func focusFollowsDefaultCollectionPolicyAndClearsWithoutDeselecting() throws {
        _FocusEngine.reset()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 720))
        window.isHidden = false
        defer {
            _FocusEngine.reset()
            window.isHidden = true
        }
        let model = ListGridModel([2])
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 310, height: 70)
        let grid = UICollectionView(frame: window.bounds, collectionViewLayout: layout)
        grid.dataSource = model
        grid.delegate = model
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.selectionFollowsFocus = true
        grid.allowsFocus = true
        window.addSubview(grid)
        window.layoutIfNeeded()
        let paths = [IndexPath(item: 0, section: 0), IndexPath(item: 1, section: 0)]
        for path in paths {
            let cell = try #require(grid.cellForItem(at: path))
            #expect(_FocusEngine.update(to: cell, heading: .down))
            #expect(cell.isSelected && cell.isFocused)
        }
        #expect(_FocusEngine.update(to: nil, heading: []))
        #expect(_FocusEngine.focusedItem == nil)
        #expect(grid.indexPathsForSelectedItems == [paths[1]])
        #expect(model.selected == paths)
    }

    @Test func finishingAnHourScrollAcrossAClockFormatChangeKeepsTheAfternoon() throws {
        useTestFonts()
        let picker = UIDatePicker(frame: CGRect(x: 0, y: 0, width: 350, height: 216))
        picker.preferredDatePickerStyle = .wheels
        picker.datePickerMode = .time
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        picker.calendar = calendar
        picker.timeZone = calendar.timeZone
        picker.locale = Locale(identifier: "en_GB")
        picker.date = try #require(calendar.date(from: DateComponents(year: 2024, month: 2, day: 29, hour: 15, minute: 20)))
        picker.layoutIfNeeded()
        let previous = try #require(picker._content as? _DatePickerWheels)
        let component = try #require(previous.columns.firstIndex(of: .hour))
        #expect(!previous.columns.contains(.dayPeriod))
        let hour = previous.wheels._wheels[component]
        let next = previous.wheels.selectedRow(inComponent: component) + 1
        hour.contentOffset.y = hour.offset(forRow: next)
        picker.locale = Locale(identifier: "en_US")
        hour.scrollViewDidEndDecelerating(hour)
        picker.layoutIfNeeded()
        let rebuilt = try #require(picker._content as? _DatePickerWheels)
        #expect(rebuilt !== previous && rebuilt.columns.contains(.dayPeriod))
        #expect(calendar.component(.hour, from: picker.date) == 16)
        #expect(calendar.component(.minute, from: picker.date) == 20)
    }

    @Test func dayAccessibilityAndHeadingRefreshAfterCalendarLosesItsLocale() throws {
        useTestFonts()
        let grid = _CalendarGridView(frame: CGRect(x: 0, y: 0, width: 350, height: 400))
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_GB")
        grid.calendar = calendar
        grid.setMonth(year: 2024, month: 2, notify: false)
        #expect(grid.daysView.accessibilityElements?.count == 29)
        calendar.locale = nil
        grid.calendar = calendar
        let leapTitle = grid.titleControl.title
        let leapDay = try #require(grid.daysView.accessibilityElements?.last as? _CalendarDayElement)
        #expect(leapDay.day == _Day(year: 2024, month: 2, day: 29))
        #expect(leapDay.accessibilityLabel?.isEmpty == false)
        grid.setMonth(year: 2025, month: 2, notify: false)
        #expect(!leapTitle.isEmpty && grid.titleControl.title != leapTitle)
        #expect(grid.daysView.accessibilityElements?.count == 28)
    }

    @Test func baselineTracksBothAFrameBasedLabelAndItsEmptyState() throws {
        useTestFonts()
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 360, height: 160))
        let label = UILabel(frame: CGRect(x: 12, y: 25, width: 140, height: 60))
        label.font = .systemFont(ofSize: 16)
        label.text = "Departure"
        host.addSubview(label)
        let marker = UIView()
        marker.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(marker)
        NSLayoutConstraint.activate([
            marker.topAnchor.constraint(equalTo: label.firstBaselineAnchor),
            marker.leadingAnchor.constraint(equalTo: label.trailingAnchor),
            marker.widthAnchor.constraint(equalToConstant: 50),
            marker.heightAnchor.constraint(equalToConstant: 1)
        ])
        host.layoutIfNeeded()
        let font = try #require(label.font)
        let line = label.frame.midY + font.ascender - label.intrinsicContentSize.height / 2
        #expect(abs(marker.frame.minY - line) < 1)
        label.text = nil
        host.setNeedsLayout()
        host.layoutIfNeeded()
        #expect(abs(marker.frame.minY - label.frame.maxY) < 1)
    }
}
