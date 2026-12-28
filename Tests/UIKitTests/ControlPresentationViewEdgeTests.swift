import Foundation
import QuartzCore
import Testing
@testable import UIKit

@MainActor private final class ChangeReceiver: NSObject, @preconcurrency SelectorPerforming {
    var events: [String] = []
    func perform(_ selector: Selector, with object: Any?) { events.append(selector.name) }
}

extension SharedStateTests {
    @MainActor @Suite struct ControlPresentationViewEdgeTests {
        @Test func partialTargetRemovalLeavesIndependentActionsAndEventsIntact() {
            let previous = UIApplication._shared
            UIApplication._shared = UIApplication()
            defer { UIApplication._shared = previous }
            let control = UIControl()
            let receiver = ChangeReceiver()
            let other = ChangeReceiver()
            var actionCount = 0
            let action = UIAction { _ in actionCount += 1 }
            control.addTarget(receiver, action: "save:", for: [.valueChanged, .touchUpInside])
            control.addTarget(receiver, action: "begin:", for: .touchDown)
            control.addTarget(other, action: "save:", for: .valueChanged)
            control.addAction(action, for: [.touchDown, .editingDidEnd])
            #expect(control.allControlEvents == [.valueChanged, .touchUpInside, .touchDown, .editingDidEnd])
            control.removeTarget(receiver, action: "save:", for: .valueChanged)
            control.sendActions(for: .valueChanged)
            control.sendActions(for: .touchDown)
            #expect(receiver.events == ["begin:"] && other.events == ["save:"])
            #expect(actionCount == 1)
            control.removeTarget(nil, action: "save:", for: .allEvents)
            #expect(control.allControlEvents == [.touchDown, .editingDidEnd])
            control.removeTarget(receiver, action: nil, for: .allEvents)
            control.removeAction(action, for: .touchDown)
            control.sendActions(for: .touchDown)
            #expect(actionCount == 1)
            #expect(control.allControlEvents == .editingDidEnd && control.allTargets.isEmpty)
            control.sendActions(for: .editingDidEnd)
            #expect(actionCount == 2)
        }

        @Test func attributedRunsOverrideTheButtonDefaultsAndSurviveWrapping() throws {
            useTestFonts()
            var title = AttributedString("Details")
            title.foregroundColor = UIColor.red
            var subtitle = AttributedString("Available for pickup at the front desk")
            subtitle.foregroundColor = UIColor.blue
            var config = UIButton.Configuration.filled()
            config.attributedTitle = title
            config.attributedSubtitle = subtitle
            config.titleLineBreakMode = .byTruncatingTail
            config.subtitleLineBreakMode = .byWordWrapping
            let button = UIButton(configuration: config)
            let plain = try #require(button.currentAttributedTitle)
            #expect(plain.string == "Details")
            #expect((plain.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)?.isEqual(UIColor.red) == true)
            #expect(button.accessibilityLabel == "Details, Available for pickup at the front desk")
            #expect(button._configurationWraps)
            let narrow = button._configurationContentSize(fitting: 120)
            let wide = button._configurationContentSize(fitting: 500)
            #expect(narrow.height > wide.height)
            button.frame = CGRect(origin: .zero, size: narrow)
            button.layoutIfNeeded()
            let rendered = try #require(button.titleLabel?.attributedText)
            #expect((rendered.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)?.isEqual(UIColor.red) == true)
            #expect(rendered.attribute(.font, at: 0, effectiveRange: nil) is UIFont)
            config.subtitle = nil
            config.title = "Ready"
            button.configuration = config
            #expect(button.currentAttributedTitle == nil && button.currentTitle == "Ready")
            #expect(!button._configurationWraps)
            #expect(button.accessibilityLabel == "Ready")
        }

        @Test func segmentInsertionPreservesSelectionAndKeepsImageAccessibilityAfterRemoval() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 760))
            window.isHidden = false
            defer { window.isHidden = true }
            let icon = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { _ in }
            icon.accessibilityIdentifier = "Flagged"
            let segments = UISegmentedControl(items: [42, icon])
            segments.selectedSegmentIndex = 1
            segments.frame = CGRect(x: 20, y: 45, width: 330, height: 44)
            window.addSubview(segments)
            var count = 0
            let action = UIAction(title: "Newest", identifier: UIAction.Identifier("sort.new")) { _ in count += 1 }
            segments.insertSegment(action: action, at: 0, animated: true)
            segments.layoutIfNeeded()
            CALayer._advanceAnimations(to: CACurrentMediaTime() + 1)
            CATransaction._runCompletions()
            #expect(segments.titleForSegment(at: 1) == "42")
            #expect(segments.selectedSegmentIndex == 2)
            #expect(segments.contentPositionAdjustment(forSegmentType: .center, barMetrics: .default) == .zero)
            #expect(segments.segmentIndex(identifiedBy: action.identifier) == 0)
            let entries = try #require(segments.accessibilityElements as? [UIAccessibilityElement])
            try #require(entries.count == 3)
            #expect(entries[2].accessibilityLabel == "Flagged")
            #expect(entries[2].accessibilityTraits.contains(.selected))
            #expect(entries[0].accessibilityActivate())
            #expect(count == 1 && segments.selectedSegmentIndex == 0)
            segments.removeSegment(at: 0, animated: false)
            #expect(segments.segmentIndex(identifiedBy: action.identifier) == UISegmentedControl.noSegment)
            #expect(segments._axLabel(ofSegment: 1) == "Flagged")
            #expect(UISegmentedControl(items: nil).numberOfSegments == 0)
        }

        @Test func defaultControlLabelsAndExplicitOverridesAreIndependent() {
            let well = UIColorWell()
            #expect(well._defaultActionIsSingleTap && well.accessibilityLabel == "Color")
            well.title = "Ink"
            #expect(well.accessibilityLabel == "Ink")
            well.accessibilityLabel = "Annotation"
            #expect(well.accessibilityLabel == "Annotation")
            let progress = UIProgressView(progressViewStyle: .default)
            #expect(progress.accessibilityTraits == .updatesFrequently)
            let timer = UIPageControlTimerProgress(preferredDuration: 5)
            timer.currentProgress = 1
            timer._tick()
            #expect(timer.currentProgress == 1 && !timer.isRunning)
            #expect(timer.isProgressVisible)
            let pages = UIPageControl()
            pages.numberOfPages = 3
            pages.progress = timer
            #expect(timer.currentProgress == 0)
            timer.currentProgress = 1
            timer._tick()
            #expect(pages.currentPage == 1 && timer.currentProgress == 0)
        }

        @Test func removingPerStateOverridesRevealsTheNearestFallbackColor() throws {
            var swatches = _PerState<UIColor>()
            #expect(swatches.isEmpty)
            swatches[exactly: .normal] = .black
            swatches[exactly: .selected] = .red
            swatches[exactly: [.selected, .highlighted]] = .blue
            #expect(swatches.value(for: [.selected, .highlighted])?.isEqual(UIColor.blue) == true)
            swatches[exactly: [.selected, .highlighted]] = nil
            #expect(swatches.value(for: [.selected, .highlighted])?.isEqual(UIColor.red) == true)
            let color = try #require(swatches.value(for: .focused))
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            #expect(color._resolved(for: dark).isEqual(UIColor.black))
            swatches[exactly: .selected] = nil
            swatches[exactly: .normal] = nil
            #expect(swatches.isEmpty)
        }
    }
}
