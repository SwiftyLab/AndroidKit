import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct ActionsContentRecoveryTests {
        init() { useTestFonts() }

        @Test func attributedActionsRestoreTheConfiguredImageAndVoiceLabelAfterOverrides() throws {
            var title = AttributedString("Platform 8")
            title.foregroundColor = UIColor.red
            var config = UIButton.Configuration.tinted()
            config.attributedTitle = title
            config.attributedSubtitle = AttributedString("Eastbound")
            let pin = UIImage.add
            config.image = pin
            let button = UIButton(configuration: config)
            button.frame = CGRect(x: 0, y: 0, width: 240, height: 68)
            button.layoutIfNeeded()
            #expect(button.currentTitle == "Platform 8")
            #expect(button.accessibilityLabel == "Platform 8, Eastbound")
            let rendered = try #require(button.currentAttributedTitle)
            #expect(rendered.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .red)
            #expect(button.currentImage === pin)
            let check = UIImage.checkmark
            button.setTitle("Reserved", for: .selected)
            button.setImage(check, for: .selected)
            button.isSelected = true
            button.layoutIfNeeded()
            #expect(button.currentImage === check)
            #expect(button.accessibilityLabel == "Reserved, Eastbound")
            button.isSelected = false
            button.changesSelectionAsPrimaryAction = true
            button.touchesEnded([], with: nil)
            #expect(!button.isSelected && button.currentImage === pin)
        }

        private final class UnstyledButton: UIButton {
            override func titleColor(for state: UIControl.State) -> UIColor? { nil }
        }

        @Test func missingTitleColorAndHighlightingHaveIndependentFallbacks() throws {
            let button = UnstyledButton(frame: CGRect(x: 0, y: 0, width: 180, height: 52))
            button.setTitle("Details", for: .normal)
            button.setImage(.add, for: .normal)
            button.layoutIfNeeded()
            #expect(button.currentTitleColor == .white)
            let titleColor = try #require(button.titleLabel?.textColor)
            for style in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: style)
                #expect(titleColor.resolvedColor(with: traits) == UIColor.label.resolvedColor(with: traits))
            }
            let image = try #require(button.imageView)
            button.isHighlighted = true
            button.layoutIfNeeded()
            #expect(abs(image.alpha - 0.6) < 0.001)
            button.isHighlighted = false
            button.layoutIfNeeded()
            #expect(image.alpha == 1)
        }

        @Test func detachedScreenReaderElementsCannotSendActionsAfterControlRemoval() throws {
            func retainElements() throws -> (UIAccessibilityElement, UIAccessibilityElement) {
                let stepper = UIStepper(frame: CGRect(x: 0, y: 0, width: 100, height: 44))
                let increase = try #require(stepper.accessibilityElements?.last as? UIAccessibilityElement)
                #expect(increase.accessibilityActivate())
                #expect(stepper.value == 1)
                let segment = UISegmentedControl(items: ["Road", "Rail"])
                segment.setWidth(70, forSegmentAt: 0)
                segment.setWidth(90, forSegmentAt: 1)
                #expect(segment.intrinsicContentSize.width == 160)
                let rail = try #require(segment.accessibilityElements?.last as? UIAccessibilityElement)
                #expect(rail.accessibilityLabel == "Rail")
                #expect(rail.accessibilityActivate())
                #expect(rail.accessibilityTraits.contains(.selected))
                return (increase, rail)
            }
            let (increase, rail) = try retainElements()
            #expect(increase.accessibilityContainer == nil && rail.accessibilityContainer == nil)
            #expect(!increase.accessibilityActivate() && !rail.accessibilityActivate())
            #expect(!rail.accessibilityTraits.contains(.selected))
        }

        private final class RenameLog: NSObject, UINavigationItemRenameDelegate {
            var titles: [String] = []
            func navigationItem(_ navigationItem: UINavigationItem, didEndRenamingWith title: String) {
                titles.append(title)
            }
        }

        @Test func cancelledRenameAndResetLeaveAnUntitledBarEmpty() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
            window.isHidden = false
            defer { window.isHidden = true }
            let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 390, height: 52))
            window.addSubview(bar)
            let item = UINavigationItem()
            item.title = nil
            let renamer = RenameLog()
            item.renameDelegate = renamer
            bar.setItems([item], animated: false)
            bar.titleTextAttributes = [.foregroundColor: UIColor.blue]
            bar.largeTitleTextAttributes = [.foregroundColor: UIColor.red]
            let background = UIImage.checkmark
            bar.setBackgroundImage(background, for: .top, barMetrics: .defaultPrompt)
            #expect(bar.standardAppearance.backgroundImage === background)
            window.layoutIfNeeded()
            let title = UILabel(frame: CGRect(x: 100, y: 4, width: 190, height: 38))
            bar.addSubview(title)
            _NavigationItemRename.begin(item, over: title)
            let editor = try #require(bar.subviews.compactMap { $0 as? _RenameField }.first)
            #expect(editor.text == "" && title.isHidden)
            editor.text = "Discard"
            editor.textFieldDidEndEditing(editor)
            #expect(renamer.titles == [""] && item.title == nil)
            #expect(editor.superview == nil && !title.isHidden)
            bar.titleTextAttributes = nil
            bar.largeTitleTextAttributes = nil
            bar.setBackgroundImage(nil, for: .top, barMetrics: .defaultPrompt)
            bar.setItems(nil, animated: false)
            #expect(bar.standardAppearance.titleTextAttributes.isEmpty)
            #expect(bar.standardAppearance.largeTitleTextAttributes.isEmpty)
            #expect(bar.standardAppearance.backgroundImage == nil && bar.topItem == nil)
        }

        @Test func blankToolbarItemAcquiresTitleThenDetachesWhenCleared() throws {
            let item = UIBarButtonItem()
            #expect(item.accessibilityTraits == .none)
            #expect(item.titlePositionAdjustment(for: .default) == .zero)
            #expect(item.backButtonTitlePositionAdjustment(for: .compact) == .zero)
            let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
            bar.setItems([item], animated: false)
            bar.layoutIfNeeded()
            let button = try #require(item._view as? UIButton)
            #expect(button.attributedTitle(for: .normal)?.string == "")
            item.title = "Done"
            bar.layoutIfNeeded()
            #expect((item._view as? UIButton)?.currentTitle == "Done")
            bar.setItems(nil, animated: false)
            #expect(item._host == nil)
            #expect(button.superview == nil)
        }
    }
}
