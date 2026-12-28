import UIKitPlatform
import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ControlGestureContinuationTests {
        @Test func segmentedPressCanLeaveTheControlAndReturnBeforeRelease() throws {
            useTestFonts()
            let tabs = UISegmentedControl(items: ["Next", "Later"])
            tabs.frame = CGRect(x: 0, y: 0, width: 200, height: 44)
            tabs.selectedSegmentIndex = 0
            tabs.setImage(.checkmark, forSegmentAt: 1)
            tabs.setTitleTextAttributes([.foregroundColor: NSNull()], for: .normal)
            tabs.layoutIfNeeded()
            let symbol = try #require(tabs.subviews.compactMap { $0 as? UIImageView }.first { $0.image != nil })
            let tint = try #require(symbol.tintColor)
            for style in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: style)
                #expect(tint.resolvedColor(with: traits) == UIColor.label.resolvedColor(with: traits))
            }
            let touch = UITouch()
            touch.view = tabs
            func pressAndExit() {
                touch._location = CGPoint(x: 150, y: 22)
                #expect(tabs.beginTracking(touch, with: nil))
                touch._location.y = 160
                #expect(tabs.continueTracking(touch, with: nil))
            }
            pressAndExit()
            tabs.endTracking(touch, with: nil)
            #expect(tabs.selectedSegmentIndex == 0)
            pressAndExit()
            touch._location.y = 22
            #expect(tabs.continueTracking(touch, with: nil))
            tabs.endTracking(touch, with: nil)
            #expect(tabs.selectedSegmentIndex == 1)
            tabs.setTitle(nil, forSegmentAt: 1)
            tabs.apportionsSegmentWidthsByContent = true
            #expect(tabs.intrinsicContentSize.width > 0)
            #expect(tabs._axLabel(ofSegment: 1) == nil)
        }

        @Test func crossingBetweenStepperButtonsDoesNotTriggerTheOtherDirection() {
            let stepper = UIStepper(frame: CGRect(x: 0, y: 0, width: 100, height: 44))
            stepper.autorepeat = false
            stepper.isContinuous = false
            stepper.value = 10
            var reported = [Double]()
            stepper.addAction(UIAction { [weak stepper] _ in
                if let stepper { reported.append(stepper.value) }
            }, for: .valueChanged)
            let touch = UITouch()
            touch.view = stepper
            touch._location = CGPoint(x: 75, y: 20)
            #expect(stepper.beginTracking(touch, with: nil))
            touch._location.x = 25
            #expect(stepper.continueTracking(touch, with: nil))
            #expect(reported.isEmpty)
            stepper.endTracking(touch, with: nil)
            #expect(reported == [11])
            #expect(stepper.beginTracking(touch, with: nil))
            stepper.endTracking(touch, with: nil)
            #expect(reported == [11, 10])
        }

        private final class NarrowSlider: UISlider {
            override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
        }

        @Test func trackTapsOutsideTheCustomHitAreaStillRespectVerticalBounds() {
            let slider = NarrowSlider(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
            let touch = UITouch()
            touch.view = slider
            touch._location = CGPoint(x: 225, y: 90)
            #expect(!slider.beginTracking(touch, with: nil))
            #expect(slider.value == 0)
            touch._location.y = 22
            #expect(slider.beginTracking(touch, with: nil))
            slider.endTracking(touch, with: nil)
            #expect(slider.value > 0.5 && slider.value < 1)
        }

        private final class UntintedButton: UIButton {
            override var tintColor: UIColor! {
                get { nil }
                set { super.tintColor = newValue }
            }
        }

        @Test func attributedActionAndSubtitleSupplyAccessibilityUntilOverridden() {
            useTestFonts()
            var style = UIButton.Configuration.filled()
            style.attributedTitle = AttributedString("Depart")
            style.attributedSubtitle = AttributedString("Platform 2")
            let button = UntintedButton(frame: CGRect(x: 0, y: 0, width: 180, height: 84))
            button.automaticallyUpdatesConfiguration = false
            button.configuration = style
            button.layoutIfNeeded()
            #expect(button.currentTitle == "Depart")
            #expect(button.accessibilityLabel == "Depart, Platform 2")
            button.setTitle("Board", for: .normal)
            #expect(button.accessibilityLabel == "Board, Platform 2")
            button.accessibilityLabel = "Express boarding"
            #expect(button.accessibilityLabel == "Express boarding")
        }

        private final class UntintedContent: UIListContentView {
            override var tintColor: UIColor! {
                get { nil }
                set { super.tintColor = newValue }
            }
        }

        @Test func footerWithoutAnInheritedTintUsesTheDefaultForItsImageAndStroke() throws {
            useTestFonts()
            let view = UntintedContent(frame: CGRect(x: 0, y: 0, width: 240, height: 54))
            var config = UIListContentConfiguration.plainFooter()
            config.image = .checkmark
            config.imageProperties.strokeWidth = 2
            config.imageProperties.tintColorTransformer = UIConfigurationColorTransformer { $0 == .tintColor ? .orange : .green }
            view.configuration = config
            view.layoutIfNeeded()
            let icon = try #require(view.subviews.compactMap { $0 as? UIImageView }.first)
            #expect(icon.tintColor == .orange)
            #expect(icon.layer.borderWidth == 2 && icon.layer.borderColor != nil)
            #expect(view.textLayoutGuide == nil && view.imageLayoutGuide != nil)
            config.attributedText = NSAttributedString(string: "Verified")
            config.image = nil
            view.configuration = config
            #expect(view.textLayoutGuide != nil && view.imageLayoutGuide == nil)
        }
    }
}

private extension UITheme.Colors {
    var stationAccent: UITheme.Color { primary }
}

extension SharedStateTests.ControlGestureContinuationTests {
    private final class MeasuringPicker: UIDatePicker {
        var interimSize: CGSize?
        override var datePickerStyle: UIDatePickerStyle {
            interimSize = intrinsicContentSize
            return super.datePickerStyle
        }
    }

    @Test func pickerReportsAnInterimSizeWhenStyleSelectionNeedsTheIntrinsicWidth() {
        useTestFonts()
        let picker = MeasuringPicker(frame: CGRect(x: 0, y: 0, width: 320, height: 216))
        picker.preferredDatePickerStyle = .wheels
        let wheels = picker.intrinsicContentSize
        #expect(picker.interimSize == UIPickerView._defaultSize)
        #expect(wheels.width > 0 && wheels.height > 0)
        picker.preferredDatePickerStyle = .compact
        let compact = picker.intrinsicContentSize
        #expect(picker.interimSize == UIPickerView._defaultSize)
        #expect(compact.width > 0 && compact.height < wheels.height)
    }

    @Test func aComputedColorAliasResolvesThroughThePrimaryThemeRole() {
        let alias = UITheme.StyleColor(\.stationAccent, opacity: 0.5)
        let primary = UITheme.StyleColor(\.primary, opacity: 0.5)
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            #expect(alias.resolved(with: traits) == primary.resolved(with: traits))
        }
    }

    private final class TintOnlyButton: UIButton {
        override func _defaultTitleColor(for state: UIControl.State) -> UIColor? { nil }
    }

    @Test func aDisabledSystemButtonCanDeferTemplateColorToItsOwnTint() {
        useTestFonts()
        let button = TintOnlyButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 80, height: 44)
        button.tintColor = .orange
        button.setImage(.checkmark, for: .normal)
        button.isEnabled = false
        button.layoutIfNeeded()
        #expect(button.imageView?.tintColor == .orange)
        button.tintColor = .purple
        button.layoutIfNeeded()
        #expect(button.imageView?.tintColor == .purple)
        button.isEnabled = true
        #expect(button.imageView?.tintColor == .purple)
    }
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct ActionContinuationTests {
        private final class Surface: UIView {}
        private final class Card: UIView {}

        @Test func darkContainerStyleWinsEvenWhenTheGeneralStyleWasRegisteredLast() {
            defer { _Appearance._reset() }
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            Card.appearance(for: dark, whenContainedInInstancesOf: [Surface.self]).backgroundColor = .blue
            Card.appearance(whenContainedInInstancesOf: [Surface.self]).backgroundColor = .green
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
            window.overrideUserInterfaceStyle = .light
            window.isHidden = false
            defer { window.isHidden = true }
            let container = Surface()
            let inside = Card(), outside = Card()
            window.addSubview(container)
            window.addSubview(outside)
            container.addSubview(inside)
            #expect(inside.backgroundColor == .green && outside.backgroundColor == nil)
            // Appearance is applied when a view enters its window.
            let night = UIWindow(frame: window.frame)
            night.overrideUserInterfaceStyle = .dark
            night.isHidden = false
            defer { night.isHidden = true }
            let nightSurface = Surface()
            night.addSubview(nightSurface)
            let nightCard = Card()
            nightSurface.addSubview(nightCard)
            #expect(nightCard.traitCollection.userInterfaceStyle == .dark)
            #expect(nightCard.backgroundColor == .blue)
            #expect(inside.backgroundColor == .green)
        }

        @Test func barTitlesGainContainerAttributesOnlyWhenDisplayedInThatBar() throws {
            defer { _Appearance._reset() }
            UIBarButtonItem.appearance().setTitleTextAttributes([.foregroundColor: UIColor.red], for: .normal)
            UIBarButtonItem.appearance(whenContainedInInstancesOf: [UIToolbar.self])
                .setTitleTextAttributes([.foregroundColor: UIColor.blue], for: .normal)
            let item = UIBarButtonItem(title: "Done", style: .plain, target: nil, action: nil)
            #expect(item._appearanceTitleAttributes(for: .normal)[.foregroundColor] as? UIColor == .red)
            let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 48))
            bar.items = [item]
            bar.layoutIfNeeded()
            #expect(item._appearanceTitleAttributes(for: .normal, in: bar)[.foregroundColor] as? UIColor == .blue)
            let request = UITabSidebarItem.Request()
            guard case .action(let action) = request.content else {
                Issue.record("Expected the default sidebar action")
                return
            }
            let button = UIButton()
            button.addAction(action, for: .primaryActionTriggered)
            button.performPrimaryAction()
            #expect(action.sender == nil)
        }

        @Test func removingBothButtonTitlesRestoresImageOnlyContent() throws {
            useTestFonts()
            var config = UIButton.Configuration.filled()
            config.attributedTitle = AttributedString("Book")
            config.attributedSubtitle = AttributedString("Tonight")
            let button = UIButton(configuration: config)
            #expect(button.accessibilityLabel == "Book, Tonight")
            config.attributedTitle = nil
            config.attributedSubtitle = nil
            config.image = .checkmark
            button.configuration = config
            button.sizeToFit()
            button.layoutIfNeeded()
            #expect(button.currentTitle == nil && button.currentAttributedTitle == nil)
            #expect(button.currentImage != nil && button.bounds.width > 0)
            #expect(button.accessibilityLabel != "Book, Tonight")
            button.setAttributedTitle(NSAttributedString(string: "Confirmed"), for: .normal)
            #expect(button.accessibilityLabel == "Confirmed")
        }

        @Test func overlappingAnimatorsCanBeStoppedAndFinishedIndependently() {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
            let alpha = UIViewPropertyAnimator(duration: 2, curve: .linear) { view.alpha = 0.4 }
            alpha.isInterruptible = false
            var results: [UIViewAnimatingPosition] = []
            alpha.addCompletion { results.append($0) }
            alpha.startAnimation()
            alpha.pauseAnimation()
            #expect(alpha.isRunning)
            let movement = UIViewPropertyAnimator.runningPropertyAnimator(
                withDuration: 1, delay: 0, options: UIView.AnimationOptions(rawValue: 15 << 16),
                animations: { view.center.x += 80 })
            movement.pauseAnimation()
            #expect(!movement.isRunning && alpha.isRunning)
            movement.stopAnimation(false)
            movement.finishAnimation(at: .start)
            #expect(view.center.x == 50 && results.isEmpty)
            alpha.stopAnimation(false)
            alpha.finishAnimation(at: .end)
            #expect(results == [.end] && abs(view.alpha - 0.4) < 0.001)
        }

        private final class PlaybackWindow: UIWindow {
            var received: [UIEvent.EventSubtype] = []
            override func remoteControlReceived(with event: UIEvent?) {
                if let event { received.append(event.subtype) }
            }
        }

        @Test func mediaKeyUsesTheFirstVisibleWindowUntilAnotherBecomesKey() {
            let previous = UIApplication._shared
            let app = UIApplication()
            UIApplication._shared = app
            let receiving = _RemoteControl.isReceiving
            _ = UIResponder._firstResponder?.resignFirstResponder()
            let front = PlaybackWindow(), back = PlaybackWindow()
            defer {
                front.isHidden = true
                back.isHidden = true
                if !receiving { app.endReceivingRemoteControlEvents() }
                UIApplication._shared = previous
            }
            #expect(_eventResponder() === app)
            back.isHidden = false
            app.beginReceivingRemoteControlEvents()
            let key = PlatformKey(code: 126, isDown: true, characters: "", modifiers: 0, timestamp: 0)
            #expect(_RemoteControl.handle(key))
            #expect(back.received == [.remoteControlPlay])
            front.makeKeyAndVisible()
            #expect(_RemoteControl.handle(key))
            #expect(front.received == [.remoteControlPlay] && back.received.count == 1)
        }

        private final class Parcel: NSObject, UIDragInteractionDelegate {
            func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
                [UIDragItem(itemProvider: NSItemProvider(object: "Parcel" as NSString))]
            }
        }

        @Test func holdingADragAtTheEdgeScrollsAgainUntilCancelled() async throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 640))
            window.isHidden = false
            let list = UIScrollView(frame: window.bounds)
            list.contentSize = CGSize(width: 360, height: 1600)
            window.addSubview(list)
            let source = Parcel()
            let interaction = UIDragInteraction(delegate: source)
            list.addInteraction(interaction)
            let session = _DragSession(interaction: interaction, window: window, location: CGPoint(x: 180, y: 635))
            defer {
                if !session.isEnded { session.markEnded() }
                window.isHidden = true
            }
            var offsets: [CGFloat] = []
            session.autoScroll { offsets.append(list.contentOffset.y) }
            for _ in 0..<100 where offsets.count < 2 {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            session.markEnded()
            try #require(offsets.count >= 2)
            #expect(offsets[0] > 0 && offsets[1] > offsets[0])
            #expect(session.isEnded)
            withExtendedLifetime(source) {}
        }
    }
}

extension SharedStateTests.ActionContinuationTests {
    @Test func tableFooterSpaceStillDropsOnTheFinalRowWhenEditing() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 350, height: 530))
        window.isHidden = false
        defer { window.isHidden = true }
        let model = EditableTableModel(["First", "Middle", "Last"])
        let table = UITableView(frame: window.bounds, style: .plain)
        table.rowHeight = 44
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.dataSource = model
        table.delegate = model
        table.tableFooterView = UIView(frame: CGRect(x: 0, y: 0, width: 350, height: 180))
        table.allowsFocus = false
        table.allowsFocusDuringEditing = true
        window.addSubview(table)
        window.layoutIfNeeded()
        let cell = try #require(table.cellForRow(at: IndexPath(row: 0, section: 0)))
        #expect(!cell.canBecomeFocused)
        table.setEditing(true, animated: false)
        #expect(cell.canBecomeFocused)
        let footer = try #require(table.tableFooterView)
        table._beginReorder(cell, at: cell.center)
        table._updateReorder(to: footer.center)
        table._endReorder(commit: true)
        #expect(model.items == ["Middle", "Last", "First"])
    }

    @Test func editingCanExposeAFocusDestinationWhichIsClearedAfterEditing() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 350, height: 530))
        window.isHidden = false
        defer { window.isHidden = true }
        let model = ListGridModel([2])
        let grid = UICollectionView(frame: window.bounds, collectionViewLayout: UICollectionViewFlowLayout())
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.dataSource = model
        grid.allowsFocus = false
        grid.allowsFocusDuringEditing = true
        window.addSubview(grid)
        window.layoutIfNeeded()
        let cell = try #require(grid.cellForItem(at: IndexPath(item: 0, section: 0)))
        #expect(!cell.canBecomeFocused)
        grid.isEditing = true
        #expect(cell.canBecomeFocused)
        let guide = UIFocusGuide()
        grid.addLayoutGuide(guide)
        guide.preferredFocusedView = cell
        #expect(guide.preferredFocusEnvironments.first === cell)
        grid.isEditing = false
        guide.preferredFocusedView = nil
        #expect(guide.preferredFocusEnvironments.isEmpty && !cell.canBecomeFocused)
        withExtendedLifetime(model) {}
    }

    @Test func emptyHeaderAndCustomEmptyStateHaveIndependentSizing() throws {
        useTestFonts()
        let header = UITableViewHeaderFooterView(reuseIdentifier: "Section")
        header.frame = CGRect(x: 0, y: 0, width: 320, height: 52)
        let label = try #require(header.textLabel)
        label.text = "Arrivals"
        header.layoutIfNeeded()
        #expect(!label.frame.isEmpty)
        label.text = nil
        header.setNeedsLayout()
        header.layoutIfNeeded()
        #expect(label.frame == .zero)
        label.attributedText = NSAttributedString(string: "")
        header.setNeedsLayout()
        header.layoutIfNeeded()
        #expect(label.frame == .zero)
        var empty = UIContentUnavailableConfiguration.empty()
        empty.text = "No arrivals"
        empty.secondaryText = "Try a different day"
        let cell = UITableViewCell(style: .default, reuseIdentifier: "Empty")
        cell.contentConfiguration = empty
        let height = cell._preferredHeight(forWidth: 320)
        #expect(height > 0 && height.isFinite)
        #expect((cell.contentConfiguration as? UIContentUnavailableConfiguration)?.text == empty.text)
    }
}

extension SharedStateTests.ActionContinuationTests {
    private final class RouteChoice: UIView {
        override var canBecomeFocused: Bool { true }
    }

    @Test func tabbingFromAnUnregisteredWindowUsesItsFirstAvailableGroup() {
        let previous = UIApplication._shared
        _FocusEngine.reset()
        UIApplication._shared = nil
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 540))
        window.isHidden = false
        defer {
            _FocusEngine.reset()
            window.isHidden = true
            UIApplication._shared = previous
        }
        let choice = RouteChoice(frame: CGRect(x: 20, y: 90, width: 260, height: 72))
        choice.focusGroupIdentifier = "Destination"
        window.addSubview(choice)
        #expect(_FocusEngine.moveGroup(from: window, forward: true))
        #expect(choice.isFocused)
    }

    private final class DefaultTiming: UICubicTimingParameters {
        override var cubicTimingParameters: UICubicTimingParameters? { nil }
    }

    @Test func unspecifiedTimingStillAllowsScrubbingAndCompleting() {
        let view = UIView()
        let animator = UIViewPropertyAnimator(duration: 2, timingParameters: DefaultTiming())
        animator.addAnimations { view.alpha = 0.25 }
        animator.pauseAnimation()
        animator.fractionComplete = 0.5
        #expect(animator.fractionComplete == 0.5)
        animator.continueAnimation(withTimingParameters: nil, durationFactor: 1)
        #expect(animator.isRunning)
        animator.stopAnimation(false)
        animator.finishAnimation(at: .end)
        #expect(view.alpha == 0.25)
    }
}

extension SharedStateTests.ActionContinuationTests {
    @Test func clearingTheColorEffectPreservesContentAndRemovesTheTint() throws {
        let effect = UIVisualEffectView(effect: UIColorEffect(color: .blue))
        let content = UILabel()
        effect.contentView.addSubview(content)
        let tint = try #require(effect.subviews.first { $0 !== effect.contentView })
        #expect(tint.backgroundColor == .blue)
        effect.effect = UIColorEffect(color: nil)
        #expect(tint.backgroundColor?.cgColor.alpha == 0)
        #expect(content.superview === effect.contentView && effect.contentView.alpha == 1)
    }
}
extension SharedStateTests.ActionContinuationTests {

    @Test func clearingAnAnimatedToolbarIgnoresLateUpdatesFromTheRemovedItem() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
        window.isHidden = false
        defer { window.isHidden = true }
        let bar = UIToolbar(frame: CGRect(x: 0, y: 60, width: 390, height: 50))
        window.addSubview(bar)
        let item = UIBarButtonItem(title: "Change", style: .plain, target: nil, action: nil)
        bar.items = [item]
        window.layoutIfNeeded()
        let original = try #require(item._view)
        #expect(original.isDescendant(of: bar))
        bar.setItems(nil, animated: true)
        let start = CACurrentMediaTime()
        for frame in 1...30 {
            let time = start + Double(frame) / 60
            CADisplayLink._tick(timestamp: time, duration: 1.0 / 60)
            CALayer._advanceAnimations(to: time)
        }
        item.title = "Late change"
        #expect(bar.items == nil && item._host == nil)
        #expect(!original.isDescendant(of: bar))
    }

    @Test func detachedInlineBadgeKeepsItsIconAndTitleAfterTheItemsAreReleased() throws {
        useTestFonts()
        func retainedButton() throws -> _TabBarButton {
            let bar = UITabBar(frame: CGRect(x: 0, y: 0, width: 600, height: 55))
            let item = UITabBarItem(title: "Inbox", image: .checkmark, tag: 1)
            item.badgeValue = "8"
            bar.selectedItem = item
            #expect(bar.selectedItem == nil)
            bar.traitOverrides.horizontalSizeClass = .regular
            bar.traitOverrides.verticalSizeClass = .regular
            bar.items = [item]
            bar.selectedItem = item
            bar.layoutIfNeeded()
            #expect(bar._layoutStyle == .inline && bar.selectedItem === item)
            let button = try #require(bar.subviews.compactMap { $0 as? _TabBarButton }.first)
            #expect(button.badgeLabel.text == "8")
            button.removeFromSuperview()
            return button
        }
        let button = try retainedButton()
        button.frame = CGRect(x: 0, y: 0, width: 260, height: 60)
        button.semanticContentAttribute = .forceRightToLeft
        button.setNeedsLayout()
        button.layoutIfNeeded()
        #expect(button.titleLabel.frame.midX < button.imageView.frame.midX)
        #expect(!button.badgeView.frame.isEmpty && button.badgeLabel.text == "8")
    }

    private final class CopySurface: UIView {
        var offersCopy = true
        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
            action == _StandardEditAction.copy && offersCopy
        }
    }

    @Test func suggestedEditMenuRechecksItsResponderAndOnlyDismissesInItsWindow() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 690))
        window.isHidden = false
        let surface = CopySurface(frame: window.bounds)
        window.addSubview(surface)
        let interaction = UIEditMenuInteraction(delegate: nil)
        surface.addInteraction(interaction)
        defer {
            _EditMenuView.dismissAll(animated: false)
            surface.removeInteraction(interaction)
            window.isHidden = true
        }
        interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: 150, y: 190)))
        let bar = try #require(_EditMenuView.active.last { !$0.isDismissing })
        #expect(bar.visibleTitles.contains("Copy"))
        interaction.reloadVisibleMenu()
        #expect(bar.visibleTitles.contains("Copy"))
        #expect(!_EditMenuView.dismissAll(in: UIWindow(), animated: false))
        #expect(_EditMenuView.dismissAll(in: window, animated: false))
        surface.offersCopy = false
        interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: .zero))
        #expect(!_EditMenuView.active.contains { !$0.isDismissing && $0.window === window })
    }

    private final class CaptionElement: UIMenuElement {
        override var title: String { "Details" }
    }

    @Test func nestedEditMenuHandlesAnElementWithoutLeafAttributes() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 690))
        window.isHidden = false
        defer {
            _EditMenuView.dismissAll(animated: false)
            window.isHidden = true
        }
        let submenu = UIMenu(title: "Options", children: [CaptionElement()])
        let menu = UIMenu(title: "", children: [submenu])
        let bar = _EditMenuView(menu: menu, target: CGRect(x: 120, y: 210, width: 40, height: 20), in: window)
        bar.present()
        func choose(_ title: String) throws {
            let rect = try #require(bar.frameOfItem(titled: title))
            let touch = UITouch(id: 101)
            touch.window = window
            touch._location = CGPoint(x: rect.midX, y: rect.midY)
            let event = UIEvent()
            bar.touchesBegan([touch], with: event)
            bar.touchesEnded([touch], with: event)
        }
        try choose("Options")
        #expect(bar.visibleTitles.contains("Details") && !bar.isDismissing)
        try choose("Details")
        #expect(bar.isDismissing || bar.superview == nil)
    }
}

extension SharedStateTests.ActionContinuationTests {
    @Test func aDetachedPreviewScalesBeforeTheMenuPanelIsAvailable() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 620))
        let photo = UIView()
        let preview = _MenuPreview(view: photo, size: CGSize(width: 800, height: 400),
                                   origin: nil, cornerRadius: 12, backgroundColor: .white, hiddenSource: nil)
        let menu = _MenuPresentation(menu: nil, in: window, sourceRect: .zero, preview: preview, dims: true)
        menu.layoutMenu()
        #expect(photo.bounds.width == 324 && photo.bounds.height == 162)
        menu.frame.size.width = 260
        menu.layoutMenu()
        #expect(photo.bounds.width == 244 && photo.bounds.height == 122)
    }

    @Test func anOffscreenFlingContinuesToTheEdgeAndReleasesItsStretch() {
        let oldTheme = UITheme.current
        UITheme.current = .material
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        defer {
            window.isHidden = true
            UITheme.current = oldTheme
        }
        let scroll = UIScrollView(frame: window.bounds)
        scroll.contentSize = CGSize(width: 400, height: 4000)
        window.addSubview(scroll)
        window.layoutIfNeeded()
        scroll.contentOffset.y = 2900
        let driver = ScrollTouchDriver(window: window)
        driver.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 300), duration: 0.1)
        #expect(scroll.isDecelerating)
        scroll.removeFromSuperview()
        var largest: CGFloat = 0
        for _ in 0..<600 {
            driver.time += 1.0 / 60
            scroll._advance(to: driver.time)
            largest = max(largest, scroll._stretch.y)
            if scroll._stretch == .zero && !scroll._isMoving { break }
        }
        #expect(scroll.contentOffset.y == 3200 && !scroll.isDecelerating)
        #expect(largest > 0 && scroll._stretch == .zero)
    }

    @Test func zoomReinstallsPinchAfterClearingGesturesAndChecksPressTypes() throws {
        let scroll = UIScrollView()
        scroll.gestureRecognizers = nil
        scroll.maximumZoomScale = 3
        let pinch = try #require(scroll.pinchGestureRecognizer)
        #expect(pinch.view === scroll)
        let press = UIPress(phase: .began, type: .select, timestamp: 1, key: nil, responder: nil, window: nil)
        let tap = UITapGestureRecognizer()
        tap.allowedPressTypes = [NSNumber(value: press.type.rawValue)]
        scroll.addGestureRecognizer(tap)
        #expect(tap._shouldReceive(press))
        tap.allowedPressTypes = []
        #expect(!tap._shouldReceive(press))
        scroll.maximumZoomScale = 1
        #expect(pinch.view == nil && tap.view === scroll)
    }

    @Test func changingTraitsReappliesTheContainerSpecificAppearance() {
        defer { _Appearance._reset() }
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        Card.appearance(for: dark, whenContainedInInstancesOf: [Surface.self]).tintColor = .purple
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
        window.overrideUserInterfaceStyle = .light
        window.isHidden = false
        defer { window.isHidden = true }
        let host = Surface()
        let card = Card()
        window.addSubview(host)
        host.addSubview(card)
        window.updateTraitsIfNeeded()
        #expect(card.traitCollection.userInterfaceStyle == .light)
        card.traitOverrides.userInterfaceStyle = .dark
        card.updateTraitsIfNeeded()
        #expect(card.traitCollection.userInterfaceStyle == .dark && card.tintColor == .purple)
    }
}

extension SharedStateTests.ActionContinuationTests {
    @Test func customMenuElementClosesThePanelWhenActivatedByAccessibility() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 660))
        window.isHidden = false
        defer {
            _MenuPresentation.dismissAll(in: window, animated: false)
            window.isHidden = true
        }
        var performed: String?
        let presentation = _MenuPresentation(menu: UIMenu(children: [CaptionElement()]), in: window,
                                             sourceRect: .zero, preview: nil, dims: false)
        presentation.didPerform = { performed = $0.title }
        presentation.present(in: window)
        presentation.layoutIfNeeded()
        let panel = try #require(presentation.panel)
        let surface = try #require(panel.scrollView.subviews.compactMap { $0 as? _MenuTouchSurface }.first)
        let row = try #require(surface.subviews.compactMap { $0 as? _MenuRowView }.first)
        #expect(row.accessibilityActivate())
        #expect(performed == "Details" && presentation.isDismissing)
    }

    @Test func savedTraitProviderFallsBackToButtonAfterToolbarRelease() throws {
        useTestFonts()
        func provider() throws -> AXTraitsReturnBlock {
            let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 390, height: 50))
            let item = UIBarButtonItem(title: "Info", style: .plain, target: nil, action: nil)
            toolbar.items = [item]
            let read = try #require(item._view?.accessibilityTraitsBlock)
            item.accessibilityTraits = .link
            #expect(read() == .link)
            return read
        }
        let read = try provider()
        #expect(read() == .button)
    }
}
