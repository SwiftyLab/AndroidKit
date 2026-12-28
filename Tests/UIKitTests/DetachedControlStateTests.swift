import Foundation
import Testing
import UIKitPlatform
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct DetachedControlStateTests {
        private final class Landmark: NSObject, UIFocusItem {
            let canBecomeFocused = true
            let frame = CGRect(x: 12, y: 16, width: 60, height: 22)
            let focusGroupIdentifier: String? = "trail-map"
            var focusItemContainer: (any UIFocusItemContainer)? { nil }
            var parentFocusEnvironment: (any UIFocusEnvironment)? { nil }
            var preferredFocusEnvironments: [any UIFocusEnvironment] { [] }
            func setNeedsFocusUpdate() {}
            func updateFocusIfNeeded() {}
            func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool { true }
            func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {}
        }

        @Test func mixedFocusGroupPrefersThePrioritizedControlThenFallsBackToTheFirstLandmark() {
            let landmark = Landmark()
            let zoom = UIButton()
            let group = _FocusEngine.Group(identifier: "trail-map", items: [landmark, zoom])
            zoom.focusGroupPriority = .prioritized
            #expect(_FocusEngine.entryItem(of: group) === zoom)
            zoom.focusGroupPriority = .ignored
            #expect(_FocusEngine.entryItem(of: group) === landmark)
            #expect(landmark.focusGroupPriorityValue == UIFocusGroupPriority.ignored.rawValue)
        }

        @Test func queuedSelectionFromDetachedDateWheelsCannotCreateAZeroLengthCountdown() throws {
            useTestFonts()
            let animations = UIView.areAnimationsEnabled
            UIView.setAnimationsEnabled(false)
            defer { UIView.setAnimationsEnabled(animations) }
            let picker = UIDatePicker(frame: CGRect(x: 0, y: 0, width: 330, height: 220))
            picker.preferredDatePickerStyle = .wheels
            picker.datePickerMode = .date
            picker.minuteInterval = 5
            let old = try #require(picker._content as? _DatePickerWheels)
            let selection = old.wheels.selectedRow(inComponent: 0)
            picker.datePickerMode = .countDownTimer
            picker.countDownDuration = 3600
            let current = try #require(picker._content as? _DatePickerWheels)
            try #require(old !== current && old.superview == nil)
            var changes = 0
            picker.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
            // A selection queued by the previous data source arrives after the picker changed modes.
            old.pickerView(old.wheels, didSelectRow: selection, inComponent: 0)
            #expect(picker.datePickerMode == .countDownTimer)
            #expect(picker.countDownDuration == 300 && changes == 1)
            #expect(current.wheels.selectedRow(inComponent: 0) % 24 == 0)
            #expect(current.wheels.selectedRow(inComponent: 1) % 12 == 1)
            old.pickerView(old.wheels, didSelectRow: selection, inComponent: 0)
            #expect(changes == 1)
        }

        private enum Connection: _IBOptionalOutlet {
            case missing
            case attached(UILabel)
            static var _none: Self { .missing }
        }

        @Test func missingOutletValueReportsTheConnectionAndPreservesAlreadyTypedValues() {
            let label = UILabel()
            let original = Platforms.current
            let platform = HeadlessPlatform()
            Platforms.current = platform
            defer { Platforms.current = original }
            let missing: Connection = IBRuntime.cast(nil, connection: "Summary.title")
            guard case .missing = missing else {
                Issue.record("Unexpected object for a missing outlet")
                return
            }
            #expect(platform.logs.contains { $0.1.contains("Summary.title") && $0.1.contains("has a nil") })
            let count = platform.logs.count
            let typed: Connection = IBRuntime.cast(Connection.attached(label), connection: "Summary.title")
            guard case .attached(let connected) = typed else {
                Issue.record("An existing outlet lost its value")
                return
            }
            #expect(connected === label && platform.logs.count == count)
        }
    }
}

extension SharedStateTests.DetachedControlStateTests {
    private final class MeasuringIcon: UIImage, @unchecked Sendable {
        var onMeasure: (@MainActor () -> Void)?
        override var size: CGSize {
            MainActor.assumeIsolated {
                let callback = onMeasure
                onMeasure = nil
                callback?()
            }
            return CGSize(width: 18, height: 18)
        }
    }

    @Test func replacingAnotherSegmentDuringImageMeasurementKeepsTheSelectedTitle() throws {
        useTestFonts()
        let icon = MeasuringIcon()
        let next = try #require(UIImage(systemName: "star"))
        let segments = UISegmentedControl(items: [icon, next])
        segments.frame = CGRect(x: 0, y: 0, width: 260, height: 44)
        segments.apportionsSegmentWidthsByContent = false
        segments.selectedSegmentIndex = 1
        segments.layoutIfNeeded()
        icon.onMeasure = { [weak segments] in
            segments?.setTitle("Favorites", forSegmentAt: 1)
        }
        segments.setNeedsLayout()
        segments.layoutIfNeeded()
        segments.setNeedsLayout()
        segments.layoutIfNeeded()
        #expect(segments.imageForSegment(at: 0) === icon)
        #expect(segments.titleForSegment(at: 1) == "Favorites")
        #expect(segments.imageForSegment(at: 1) == nil)
        #expect(segments.selectedSegmentIndex == 1)
        let title = try #require(segments.subviews.compactMap { $0 as? UILabel }.first)
        #expect(title.bounds.width > 0 && segments.bounds.contains(title.center))
    }

    private final class DelayedAction: UIContextualAction {
        var onTitleRead: (() -> Void)?
        override var title: String? {
            get {
                let callback = onTitleRead
                onTitleRead = nil
                callback?()
                return super.title
            }
            set { super.title = newValue }
        }
    }

    private final class SwipeOwner: UIScrollView, _UISwipeActionsOwner {
        var configuration: UISwipeActionsConfiguration?
        let row = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 52))
        var changes: [Bool] = []
        func _swipeConfiguration(at indexPath: IndexPath, leading: Bool) -> UISwipeActionsConfiguration? { configuration }
        func _swipeIndexPath(at point: CGPoint) -> IndexPath? { IndexPath(row: 0, section: 0) }
        func _swipeCell(at indexPath: IndexPath) -> UIView? { row }
        func _swipeStateDidChange(_ cell: UIView, swiped: Bool) { changes.append(swiped) }
    }

    @Test func swipeDuringActionSetupResistsUntilTheButtonsHaveAWidth() throws {
        useTestFonts()
        let owner = SwipeOwner(frame: CGRect(x: 0, y: 0, width: 300, height: 180))
        owner.addSubview(owner.row)
        let controller = _UISwipeActionsController(owner: owner)
        let pan = try #require(owner.gestureRecognizers?.compactMap { $0 as? _UISwipeActionsPanGestureRecognizer }.first)
        var performed = false
        let action = DelayedAction(_style: .normal, title: "Save") { _, _, done in
            performed = true
            done(true)
        }
        let configuration = UISwipeActionsConfiguration(actions: [action])
        configuration.performsFirstActionWithFullSwipe = false
        owner.configuration = configuration
        var initial: CGFloat?
        action.onTitleRead = {
            pan.setTranslation(CGPoint(x: -20, y: 0), in: owner)
            pan.state = .began
            pan.state = .changed
            initial = controller.displacement(for: owner.row)
        }
        defer {
            action.onTitleRead = nil
            controller.close(animated: false)
        }
        UIView.performWithoutAnimation {
            controller.reveal(at: IndexPath(row: 0, section: 0), leading: false)
        }
        #expect(initial == -5)
        #expect(controller.isOpen && controller.offset <= -74)
        UIView.performWithoutAnimation { pan.state = .cancelled }
        #expect(!controller.isOpen && owner.row.frame.minX == 0)
        #expect(owner.changes == [true, false] && !performed)
    }
}

extension SharedStateTests.DetachedControlStateTests {
    private final class ImmediateDrop: NSObject, UITextDropDelegate {
        var proposals: [UIDropOperation] = []
        func textDroppableView(_ view: any UIView & UITextDroppable, dropSessionDidUpdate session: any UIDropSession) {
            // The destination accepts synchronously, before the update has returned its proposal.
            guard let interaction = view.textDropInteraction else { return }
            interaction.delegate?.dropInteraction(interaction, performDrop: session)
        }
        func textDroppableView(_ view: any UIView & UITextDroppable, willPerformDrop request: any UITextDropRequest) {
            proposals.append(request.suggestedProposal.operation)
            request.suggestedProposal.dropPerformer = .delegate
            guard let text = request.dropSession.items.first?.localObject as? String else { return }
            (view as? UITextView)?.text = text.uppercased()
        }
    }

    @Test func immediateAcceptanceDuringTheFirstDropUpdateCopiesOnceThroughTheDelegate() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 430))
        let field = UITextField(frame: CGRect(x: 8, y: 24, width: 290, height: 44))
        let destination = UITextView(frame: CGRect(x: 8, y: 94, width: 290, height: 130))
        window.addSubview(field)
        window.addSubview(destination)
        field.text = "ridge"
        destination.text = "Draft"
        let delegate = ImmediateDrop()
        destination.textDropDelegate = delegate
        window.layoutIfNeeded()
        let drag = try #require(field.textDragInteraction)
        let session = _DragSession(interaction: drag, window: window, location: field.center)
        defer { session.markEnded() }
        let item = UIDragItem(itemProvider: NSItemProvider(object: "ridge" as NSString))
        item.localObject = field.text
        session.add([item], from: field)
        session.windowLocation = destination.center
        let interaction = try #require(destination.textDropInteraction)
        let target = try #require(interaction.delegate)
        let drop = session.dropSession
        try #require(target.dropInteraction(interaction, canHandle: drop))
        target.dropInteraction(interaction, sessionDidEnter: drop)
        let proposal = target.dropInteraction(interaction, sessionDidUpdate: drop)
        target.dropInteraction(interaction, sessionDidEnd: drop)
        #expect(proposal.operation == .copy && delegate.proposals == [.copy])
        #expect(field.text == "ridge" && destination.text == "RIDGE")
        #expect(!destination.isTextDropActive)
    }
}

extension SharedStateTests.DetachedControlStateTests {
    @Test func calendarDetachingDuringWeekLookupRecoversDayFramesAndAccessibilityOnReattachment() {
        useTestFonts()
        let grid = _CalendarGridView(frame: CGRect(x: 0, y: 0, width: 340, height: 370))
        grid.calendar = Calendar(identifier: .gregorian)
        grid.dayRowHeight = 48
        grid.setMonth(year: 2024, month: 2, notify: false)
        grid.layoutIfNeeded()
        let days = grid.daysView
        let before = days.cellRect(for: 29)
        #expect(before.height == 48)
        grid.selectedWeekDay = { [weak days] in
            days?.removeFromSuperview()
            days?.grid = nil
            return nil
        }
        let renderer = UIGraphicsImageRenderer(size: days.bounds.size)
        let partial = renderer.image { _ in days.draw(days.bounds) }
        #expect(partial.cgImage != nil)
        #expect(days.grid == nil && days.cellRect(for: 29) == .zero)
        #expect(days.accessibilityElements?.isEmpty == true)

        grid.selectedWeekDay = { _Day(year: 2024, month: 2, day: 29) }
        days.grid = grid
        grid.addSubview(days)
        days.reload()
        grid.layoutIfNeeded()
        let restored = renderer.image { _ in days.draw(days.bounds) }
        #expect(restored.cgImage != nil && days.cellRect(for: 29) == before)
        #expect(days.accessibilityElements?.count == 29)
    }
}
