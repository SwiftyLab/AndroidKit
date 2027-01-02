import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ControlStateFlowJourneyTests {
        private func square(_ side: CGFloat, color: UIColor) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { renderer in
                color.setFill()
                renderer.fill(CGRect(x: 0, y: 0, width: side, height: side))
            }
        }

        @Test func reversePageScrubbingPublishesOnlyActualChanges() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 260, height: 260))
            let page = UIPageControl(frame: window.bounds)
            window.addSubview(page)
            page.numberOfPages = 4
            page.preferredIndicatorImage = square(6, color: .gray)
            page.preferredCurrentPageIndicatorImage = square(10, color: .blue)
            page.defersCurrentPageDisplay = true
            page.allowsContinuousInteraction = true
            page.hidesForSinglePage = true
            var updates: [Int] = []
            let action = UIAction { [weak page] _ in updates.append(page?.currentPage ?? -1) }
            page.addAction(action, for: .valueChanged)
            defer { page.removeAction(action, for: .valueChanged) }
            let touch = UITouch()
            touch.window = window
            touch.view = page
            for direction in [UIPageControl.Direction.rightToLeft, .bottomToTop] {
                updates.removeAll()
                page.currentPage = 0
                page.direction = direction
                page.layoutIfNeeded()
                touch._location = CGPoint(x: 250, y: 250)
                #expect(page.beginTracking(touch, with: nil))
                touch._location = CGPoint(x: 10, y: 10)
                #expect(page.continueTracking(touch, with: nil))
                #expect(page.interactionState == .continuous && page.currentPage == 3)
                #expect(page.continueTracking(touch, with: nil))
                page.endTracking(touch, with: nil)
                page.updateCurrentPageDisplay()
                #expect(page.interactionState == .none && updates == [3])
                #expect(page.accessibilityValue == "page 4 of 4")
                page.accessibilityDecrement()
                #expect(updates == [3, 2])
            }
        }

        @Test func segmentedActionsAndSliderTicksDriveAnObservedProgressBar() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
            let frame = CGRect(x: 0, y: 0, width: 300, height: 42)
            let selector = UISegmentedControl(items: ["Start", "Half", "End"])
            selector.frame = frame
            window.addSubview(selector)
            let slider = UISlider(frame: frame.offsetBy(dx: 0, dy: 60))
            slider.minimumValueImage = square(8, color: .gray)
            slider.maximumValueImage = square(8, color: .green)
            slider.sliderStyle = .thumbless
            let tick = UISlider.TrackConfiguration.Tick(position: 0.5, title: "Half", image: square(6, color: .red))
            let ticks: [UISlider.TrackConfiguration.Tick] = [.init(position: 1), tick, .init(position: 0)]
            slider.trackConfiguration = .init(ticks: ticks)
            #expect(Set(ticks + [tick]).count == 3 && slider.trackConfiguration?.ticks[1] == tick)
            window.addSubview(slider)
            let status = UIProgressView(progressViewStyle: .default)
            status.frame = frame.offsetBy(dx: 0, dy: 120)
            window.addSubview(status)
            let task = Progress(totalUnitCount: 10)
            task.completedUnitCount = 2
            status.observedProgress = task
            #expect(abs(status.progress - 0.2) < 0.001)
            status.observedProgress = nil
            let step = UIAction(title: "Half") { _ in
                slider.setValue(0.5, animated: false)
                status.setProgress(slider.value, animated: true)
            }
            selector.setAction(step, forSegmentAt: 1)
            selector.selectedSegmentTintColor = .blue
            selector.isSpringLoaded = true
            selector.apportionsSegmentWidthsByContent = false
            selector.layoutIfNeeded()
            let touch = UITouch()
            touch.window = window
            touch.view = selector
            touch._location = selector.center
            selector.setEnabled(false, forSegmentAt: 1)
            #expect(!selector.beginTracking(touch, with: nil))
            selector.setEnabled(true, forSegmentAt: 1)
            #expect(selector.beginTracking(touch, with: nil))
            selector.endTracking(touch, with: nil)
            #expect(selector.selectedSegmentIndex == selector.segmentIndex(identifiedBy: step.identifier))
            #expect(slider._currentTick == tick && status.progress == 0.5)
            slider.layoutIfNeeded()
            #expect(slider.subviews.compactMap { $0 as? _UISliderTickView }.count == 3)
            status.layer.removeAllAnimations()
        }

        @Test func buttonStateChangesKeepCustomBackgroundAndClassicTitle() throws {
            useTestFonts()
            let custom = UIView()
            let icon = square(12, color: .blue)
            var config = UIButton.Configuration.plain()
            config.title = "Select"
            config.subtitle = "Available routes"
            config.titleLineBreakMode = .byWordWrapping
            config.subtitleLineBreakMode = .byCharWrapping
            config.indicator = .popup
            config.image = icon
            config.imageReservation = 24
            config.imagePlacement = .trailing
            config.background.image = icon
            config.background.customView = custom
            config.background.imageContentMode = .scaleAspectFit
            config.automaticallyUpdateForSelection = true
            let button = UIButton(configuration: config)
            button.frame = CGRect(x: 0, y: 0, width: 260, height: 90)
            let text = NSAttributedString(string: "Train", attributes: [.kern: 1])
            button.setAttributedTitle(text, for: .normal)
            button.layoutIfNeeded()
            #expect(button.titleLabel?.attributedText?.string == text.string)
            #expect(button.subtitleLabel?.attributedText?.string == config.subtitle)
            #expect(custom.isDescendant(of: button))
            button.isSelected = true
            button.tintAdjustmentMode = .dimmed
            button.layoutIfNeeded()
            let rendered = try #require(button.titleLabel?.attributedText)
            #expect(rendered.attribute(.kern, at: 0, effectiveRange: nil) as? Int == 1)
            #expect(rendered.attribute(.font, at: 0, effectiveRange: nil) is UIFont)
            config.background.customView = nil
            config.background.image = nil
            config.showsActivityIndicator = true
            button.configuration = config
            button.layoutIfNeeded()
            #expect(custom.superview == nil)
            let spinner = UIActivityIndicatorView(style: .medium)
            #expect(spinner.accessibilityTraits.contains(.updatesFrequently))
            let color = UIColorWell()
            color.title = "Train color"
            #expect(color.accessibilityLabel == color.title)
        }

        @Test func fittingATextFieldPreservesTheSourceFontAndSecureText() throws {
            useTestFonts()
            let field = UITextField(frame: CGRect(x: 0, y: 0, width: 100, height: 44))
            field.background = square(4, color: .white)
            field.disabledBackground = square(4, color: .gray)
            field.allowsEditingTextAttributes = true
            field.adjustsFontSizeToFitWidth = true
            field.minimumFontSize = 9
            let font = UIFont.systemFont(ofSize: 21)
            let text = "A long destination name"
            field.attributedText = NSAttributedString(string: text, attributes: [.font: font])
            field.layoutIfNeeded()
            let source = try #require(field.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
            #expect(source.pointSize == font.pointSize && field.text == text)
            field.isEnabled = false
            field.isSecureTextEntry = true
            field.layoutIfNeeded()
            let snapshot = UIGraphicsImageRenderer(size: field.bounds.size).image { _ in field.draw(field.bounds) }
            #expect(snapshot.cgImage != nil && field.text == text)
            #expect(!field.isTextDragActive && !field.isTextDropActive)
            field.attributedText = nil
            field.font = nil
            field.textColor = nil
            #expect(field.text == "" && field.font != nil && field.textColor != nil)
        }
    }
}
