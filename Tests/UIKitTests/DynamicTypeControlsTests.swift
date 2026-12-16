import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

private final class ScaleService: AccessibilityService {
    var settings = AccessibilitySettings()
    func currentSettings() -> AccessibilitySettings { settings }
    func announce(_ text: String) {}
}

/// Records `traitCollectionDidChange(_:)`.
private final class TraitView: UIView {
    var previous: [UIContentSizeCategory] = []
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        previous.append(previousTraitCollection?.preferredContentSizeCategory ?? .unspecified)
    }
}

private final class TraitController: UIViewController {
    var calls = 0
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        calls += 1
    }
}

extension SharedStateTests {
/// Text fields, text views and list cells follow the content size category like labels, and trait changes
/// reach views and view controllers.
@MainActor @Suite(.serialized) struct DynamicTypeControlsTests {
    /// Runs `body` with a font scale service installed and an app whose windows hear trait changes; `scale`
    /// changes the font scale and posts the change.
    private func withFontScale(_ body: (_ scale: (Float) -> Void) -> Void) {
        let platform = HeadlessPlatform(), service = ScaleService()
        platform.accessibility = service
        Platforms.current = platform
        let savedApp = UIApplication._shared
        UIApplication._shared = UIApplication()
        _AccessibilityState.refresh(posting: false)
        defer {
            service.settings = AccessibilitySettings()
            _AccessibilityState.refresh(posting: true)
            UIApplication._shared = savedApp
        }
        body { value in
            service.settings = AccessibilitySettings(fontScale: value)
            _AccessibilityState.refresh(posting: true)
        }
    }

    @Test func textFieldsAndTextViewsAdjust() {
        withFontScale { scale in
            let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
            field.font = .preferredFont(forTextStyle: .body)
            field.attributedPlaceholder = NSAttributedString(string: "Name", attributes: [
                .font: UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 14)),
            ])
            field.text = "Ada"
            field.adjustsFontForContentSizeCategory = true
            let fixed = UITextField()
            fixed.font = .preferredFont(forTextStyle: .body)
            let view = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
            view.font = .preferredFont(forTextStyle: .body)
            view.text = "Notes"
            view.adjustsFontForContentSizeCategory = true

            scale(1.5)
            #expect(field.font?.pointSize == 23)
            #expect((field.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize == 23)
            let placeholderFont = field.attributedPlaceholder?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
            #expect(abs((placeholderFont?.pointSize ?? 0) - 14 * 23 / 17) < 0.001)
            #expect(fixed.font?.pointSize == 17)
            #expect(view.font?.pointSize == 23)
            #expect((view.attributedText.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize == 23)
            // Typing after the change uses the new size.
            #expect((field._editorTypingAttributes[.font] as? UIFont)?.pointSize == 23)
            scale(1)
            #expect(field.font?.pointSize == 17 && view.font?.pointSize == 17)
        }
    }

    @Test func tableCellsAndContentConfigurationsAdjust() {
        withFontScale { scale in
            let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            cell.textLabel?.text = "Title"
            cell.detailTextLabel?.text = "Detail"
            let configured = UITableViewCell(style: .default, reuseIdentifier: nil)
            var content = configured.defaultContentConfiguration()
            content.text = "Configured"
            configured.contentConfiguration = content
            configured.layoutIfNeeded()
            let configuredLabel = configured.contentView.subviews.compactMap { $0 as? UILabel }.first
                ?? configured.contentView.subviews.flatMap(\.subviews).compactMap { $0 as? UILabel }.first

            scale(1.5)
            #expect(cell.textLabel?.font.pointSize == 23)
            #expect(abs((cell.detailTextLabel?.font.pointSize ?? 0) - 15 * 23 / 17) < 0.5)
            #expect(configuredLabel?.font.pointSize == 23)
        }
    }

    @Test func tablesRemeasureSelfSizingRowsForANewCategory() {
        withFontScale { scale in
            useTestFonts()
            final class Model: NSObject, UITableViewDataSource {
                func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
                func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                    let cell = tableView.dequeueReusableCell(withIdentifier: "cell") ?? UITableViewCell(style: .default, reuseIdentifier: "cell")
                    cell.textLabel?.text = "Row"
                    return cell
                }
            }
            let model = Model()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
            window.isHidden = false
            let table = UITableView(frame: window.bounds, style: .plain)
            table.dataSource = model
            window.addSubview(table)
            window.layoutIfNeeded()
            let before = table.rectForRow(at: IndexPath(row: 0, section: 0)).height
            scale(2)
            window.layoutIfNeeded()
            let after = table.rectForRow(at: IndexPath(row: 0, section: 0)).height
            if hasTestFonts() { #expect(after > before) } else { #expect(after >= before) }
        }
    }

    @Test func traitChangesReachViewsAndViewControllers() {
        withFontScale { scale in
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
            window.isHidden = false
            let controller = TraitController()
            window.rootViewController = controller
            let view = TraitView()
            controller.view.addSubview(view)
            scale(1.5)
            #expect(view.previous == [.large])
            #expect(controller.calls == 1)
            // Nothing changed: no call.
            scale(1.5)
            #expect(view.previous.count == 1)
            scale(1)
            #expect(view.previous == [.large, .extraExtraExtraLarge])
        }
    }
}
}

extension SharedStateTests {
/// A scroll view's content and frame layout guides.
@MainActor @Suite struct ScrollViewLayoutGuideTests {
    @Test func contentPinnedToTheContentGuideSetsTheContentSize() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        window.addSubview(scroll)
        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 10),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -10),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(equalToConstant: 1500),
        ])
        window.layoutIfNeeded()
        #expect(content.frame == CGRect(x: 0, y: 10, width: 400, height: 1500))
        #expect(scroll.contentSize == CGSize(width: 400, height: 1520))
        #expect(scroll.contentLayoutGuide.layoutFrame == CGRect(x: 0, y: 0, width: 400, height: 1520))

        // Scrolling leaves the content where it is; the frame guide follows the bounds.
        scroll.contentOffset = CGPoint(x: 0, y: 300)
        window.layoutIfNeeded()
        #expect(content.frame.minY == 10)
        #expect(scroll.frameLayoutGuide.layoutFrame == CGRect(x: 0, y: 300, width: 400, height: 600))

        // A new width re-flows the content.
        scroll.frame = CGRect(x: 0, y: 0, width: 700, height: 300)
        window.layoutIfNeeded()
        #expect(scroll.contentSize == CGSize(width: 700, height: 1520))
    }

    @Test func anUnconstrainedContentGuideKeepsTheContentSize() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        scroll.contentSize = CGSize(width: 400, height: 2000)
        window.addSubview(scroll)
        let badge = UIView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(badge)
        NSLayoutConstraint.activate([
            badge.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            badge.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            badge.widthAnchor.constraint(equalToConstant: 50),
            badge.heightAnchor.constraint(equalToConstant: 50),
        ])
        window.layoutIfNeeded()
        #expect(scroll.contentSize == CGSize(width: 400, height: 2000))
        #expect(badge.frame == CGRect(x: 20, y: 20, width: 50, height: 50))
    }

    @Test func viewsPinnedToACellsMarginsLineUpWithItsLabel() {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.frame = CGRect(x: 0, y: 0, width: 390, height: 44)
        cell.textLabel?.text = "Name"
        let field = UIView()
        field.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.leadingAnchor),
            field.trailingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.trailingAnchor),
            field.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
            field.heightAnchor.constraint(equalToConstant: 20),
        ])
        cell.layoutIfNeeded()
        #expect(field.frame.minX == cell.textLabel?.frame.minX)
        #expect(field.frame.maxX == cell.contentView.bounds.width - 16, "\(field.frame) in \(cell.contentView.frame)")
    }
}
}

extension SharedStateTests {
/// Text inputs show themselves in the scroll views around them when they start editing.
@MainActor @Suite(.serialized) struct TextInputScrollingTests {
    @Test func aFieldThatStartsEditingScrollsIntoView() {
        Platforms.current = HeadlessPlatform()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.makeKeyAndVisible()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 500))
        scroll.contentSize = CGSize(width: 400, height: 2000)
        window.addSubview(scroll)
        let field = UITextField(frame: CGRect(x: 20, y: 1200, width: 300, height: 40))
        scroll.addSubview(field)
        #expect(field.becomeFirstResponder())
        // Animated: let the animation finish.
        _ = ScrollTouchDriver(window: window).runFrames(scroll)
        let visible = CGRect(origin: scroll.contentOffset, size: scroll.bounds.size)
        #expect(visible.minY <= field.frame.minY && visible.maxY >= field.frame.maxY)
        field.resignFirstResponder()
    }

    @Test func aTableKeepsTheRowBeingEditedWhileItIsOffScreen() {
        Platforms.current = HeadlessPlatform()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.makeKeyAndVisible()
        let source = FieldRows()
        let table = UITableView(frame: window.bounds, style: .plain)
        table.dataSource = source
        window.addSubview(table)
        window.layoutIfNeeded()
        let cell = table.cellForRow(at: IndexPath(row: 1, section: 0))
        let field = cell?.contentView.subviews.first as? UITextField
        #expect(field?.becomeFirstResponder() == true)
        // Scrolled far away, and squeezed as when a keyboard comes up in landscape.
        table.contentOffset = CGPoint(x: 0, y: 2000)
        table.layoutIfNeeded()
        table.frame.size.height = 100
        table.layoutIfNeeded()
        #expect(field?.isFirstResponder == true)
        #expect(cell?.superview === table)
        #expect(table.indexPath(for: cell!) == IndexPath(row: 1, section: 0))
        field?.resignFirstResponder()
        table.layoutIfNeeded()
        #expect(cell?.superview == nil)
    }
}
}

/// A plain table whose rows each hold a text field.
private final class FieldRows: NSObject, UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 100 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "field") ?? UITableViewCell(style: .default, reuseIdentifier: "field")
        if cell.contentView.subviews.isEmpty {
            cell.contentView.addSubview(UITextField(frame: CGRect(x: 16, y: 4, width: 300, height: 36)))
        }
        return cell
    }
}
