import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ControlCustomizationJourneyTests {
        private let frame = CGRect(x: 0, y: 0, width: 240, height: 48)
        private func icon() -> UIImage {
            let size = CGSize(width: 10, height: 10)
            return UIGraphicsImageRenderer(size: size).image { $0.fill(CGRect(origin: .zero, size: size)) }
        }

        @Test func actionsCanBeInspectedReplacedAndRemovedByIdentity() throws {
            let image = icon()
            var calls: [String] = []
            let open = UIAction(title: "Open", subtitle: "Details", image: nil) { calls.append($0.title) }
            open.title = "Details"
            open.subtitle = "Show details"
            open.image = image
            let cancel = UIAction(title: "Dismiss", subtitle: "Cancel", image: image, selectedImage: image) {
                calls.append($0.title)
            }
            let button = UIButton(frame: frame, primaryAction: open)
            #expect(button.currentTitle == "Details" && button.currentImage === image)
            #expect(!button.isHeld && !button.isHovered && !button.isTouchInside)
            #expect(button.currentTitleShadowColor == nil && button.currentPreferredSymbolConfiguration == nil)
            #expect(open.presentationSourceItem == nil && open.subtitle == "Show details")
            button.addAction(cancel, for: .touchUpOutside)
            var registrations: [String] = []
            button.enumerateEventHandlers { action, _, _, _ in
                if let action { registrations.append(action.title) }
            }
            #expect(registrations == ["Details", "Dismiss"])
            button.performPrimaryAction()
            button.removeAction(open, for: .primaryActionTriggered)
            button.performPrimaryAction()
            button.removeAction(identifiedBy: cancel.identifier, for: .touchUpOutside)
            button.sendActions(for: .touchUpOutside)
            #expect(calls == ["Details"])
            let alternate = UIButton(type: .system, primaryAction: cancel)
            alternate.performPrimaryAction()
            #expect(calls == ["Details", "Dismiss"])
            let target = NSObject()
            let system = UIButton.systemButton(with: image, target: target, action: Selector("details:"))
            #expect(system.actions(forTarget: target, forControlEvent: .touchUpInside) == ["details:"])
            button.isContextMenuInteractionEnabled = true
            let interaction = try #require(button.contextMenuInteraction)
            let menu = UIContextMenuConfiguration()
            #expect(button.contextMenuInteraction(interaction, previewForHighlightingMenuWithConfiguration: menu) == nil)
            #expect(button.contextMenuInteraction(interaction, previewForDismissingMenuWithConfiguration: menu) == nil)
            #expect(button.menuAttachmentPoint(for: menu) == CGPoint(x: button.bounds.midX, y: button.bounds.maxY))
            button.isContextMenuInteractionEnabled = false
            let options: [UIButton.Configuration] = [.borderless(), .borderedTinted(), .clearGlass(), .prominentClearGlass()]
            #expect(Set(options + options).count == 4)
            for var option in options {
                let old = option
                option.imagePadding = old.imagePadding + 2
                #expect(option != old)
            }
        }

        @Test func segmentReplacementAndPageNavigationRetainImagesAndAccessibility() throws {
            let image = icon(), selected = icon()
            let segment = UISegmentedControl(frame: frame)
            segment.insertSegment(with: image, at: 0, animated: false)
            let preview = UIAction(title: "Preview") { _ in }
            segment.insertSegment(action: preview, at: 1, animated: false)
            segment.setImage(selected, forSegmentAt: 0)
            let offset = CGSize(width: 2, height: -1)
            segment.setContentOffset(offset, forSegmentAt: 1)
            let details = UIAction(title: "Details") { _ in }
            segment.setAction(details, forSegmentAt: 1)
            #expect(segment.actionForSegment(at: 1) === details && segment.imageForSegment(at: 0) === selected)
            #expect(segment.contentOffsetForSegment(at: 1) == offset)
            segment.cancelTracking(with: nil)
            let page = try #require(UIPageControl(coder: NSCoder()))
            page.numberOfPages = 3
            page.currentPage = 2
            page.setIndicatorImage(image, forPage: 1)
            page.setCurrentPageIndicatorImage(selected, forPage: 1)
            page.progress = UIPageControlTimerProgress()
            var changes = 0
            page.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
            page.accessibilityDecrement()
            page.cancelTracking(with: nil)
            #expect(page.currentPage == 1 && changes == 1)
            #expect(page.indicatorImage(forPage: 1) === image && page.currentPageIndicatorImage(forPage: 1) === selected)
            #expect(page.sizeThatFits(frame.size) == page.intrinsicContentSize)
            page.accessibilityTraits = [.adjustable, .selected]
            page.accessibilityValue = "Details"
            #expect(page.accessibilityValue == "Details" && page.accessibilityTraits.contains(.selected))
            segment.accessibilityElements = [page]
            #expect(segment.accessibilityElements?.count == 1)
        }

        @Test func adjustmentAndProgressControlsRestoreCustomAppearance() throws {
            let coder = NSCoder()
            let slider = try #require(UISlider(coder: coder))
            let low = icon(), high = icon()
            slider.setMinimumTrackImage(low, for: .normal)
            slider.setMaximumTrackImage(high, for: .highlighted)
            #expect(slider.minimumTrackImage(for: .normal) === low && slider.maximumTrackImage(for: .highlighted) === high)
            slider.value = 0.5
            slider.accessibilityDecrement()
            slider.cancelTracking(with: nil)
            #expect(abs(slider.value - 0.4) < 0.001)
            #expect(slider.sizeThatFits(frame.size).width == frame.width && slider.behavioralStyle == .pad)
            let tick = UISlider.TrackConfiguration.Tick(position: 0.5, title: "Medium")
            #expect(Set([tick, .init(position: 0.5, title: "Medium")]).count == 1 && tick.title == "Medium")
            let stepper = try #require(UIStepper(coder: coder))
            stepper.cancelTracking(with: nil)
            stepper.accessibilityElements = [slider]
            #expect(stepper.accessibilityElements?.count == 1 && stepper.sizeThatFits(.zero) == stepper.intrinsicContentSize)
            let toggle = UISwitch(frame: frame)
            toggle.cancelTracking(with: nil)
            #expect(!toggle.isOn)
            let refresh = try #require(UIRefreshControl(coder: coder))
            refresh.tintColor = .red
            #expect(refresh.tintColor == .red)
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.style = .large
            spinner.accessibilityLabel = "Updating"
            spinner.accessibilityTraits = .updatesFrequently
            #expect(spinner.sizeThatFits(.zero) == spinner.intrinsicContentSize)
            #expect(spinner.accessibilityLabel == "Updating" && spinner.accessibilityTraits == .updatesFrequently)
            let progress = try #require(UIProgressView(coder: coder))
            progress.progress = 0.5
            progress.accessibilityValue = "Halfway"
            progress.accessibilityTraits = .updatesFrequently
            progress.traitCollectionDidChange(nil)
            #expect(progress.sizeThatFits(frame.size).width == frame.width)
            #expect(progress.accessibilityValue == "Halfway" && progress.accessibilityTraits == .updatesFrequently)
            let color = try #require(UIColorWell(coder: coder))
            color.selectedColor = .blue
            color.accessibilityLabel = "Accent"
            color.accessibilityValue = "Blue"
            color.accessibilityTraits = .button
            color.traitCollectionDidChange(nil)
            #expect(color.accessibilityLabel == "Accent" && color.accessibilityValue == "Blue")
            #expect(color.accessibilityTraits == .button)
        }
    }
}
