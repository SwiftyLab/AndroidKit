import Foundation
import Testing
import TextEngine
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct TransientContentInteractionTests {
        init() { useTestFonts() }

        @Test func collapsedMenuHeaderWithoutAnElementKeepsItsDisclosureAndClearsItsTitle() {
            let entry = _MenuEntry(element: nil, kind: .collapse, parent: nil)
            let row = _MenuRowView(entry: entry, indented: false, maximumTitleLines: 1)
            row.frame = CGRect(x: 0, y: 0, width: 180, height: row.height(for: 180))
            row.layoutIfNeeded()
            #expect(row.titleLabel.text == "" && row.accessibilityLabel == "")
            #expect(row.accessibilityTraits.contains(.button))
            #expect(row.bounds.height > 0 && row.trailingGlyph?.superview === row)
        }

        @Test func popupIndicatorCanBeLaidOutAgainAfterASubpixelTheme() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
            var small = UITheme.material
            small.controls.button.medium.title = .init(size: 0.1)
            window.traitOverrides.theme = small
            window.isHidden = false
            defer { window.isHidden = true }
            var configuration = UIButton.Configuration.plain()
            configuration.buttonSize = .medium
            configuration.indicator = .popup
            let button = UIButton(configuration: configuration)
            button.frame = CGRect(x: 20, y: 30, width: 140, height: 44)
            window.addSubview(button)
            _TraitChanges.updateAll(fallback: nil)
            window.layoutIfNeeded()
            let indicator = try #require(button._configIndicator)
            #expect(indicator.image == nil)
            #expect(button.intrinsicContentSize.width.isFinite)
            window.traitOverrides.theme = .material
            _TraitChanges.updateAll(fallback: nil)
            button.setNeedsLayout()
            button.layoutIfNeeded()
            #expect(indicator.image != nil && indicator.bounds.width > 0)
        }

        private final class EmptyField: UITextField {
            override var text: String? {
                get { super.text?.isEmpty == true ? nil : super.text }
                set { super.text = newValue }
            }
        }

        private final class TitleValidation: NSObject, UINavigationItemRenameDelegate {
            var proposed: [String] = []
            var committed: [String] = []
            func navigationItem(_ item: UINavigationItem, shouldEndRenamingWith title: String) -> Bool {
                proposed.append(title)
                return !title.isEmpty
            }
            func navigationItem(_ item: UINavigationItem, didEndRenamingWith title: String) {
                committed.append(title)
            }
        }

        @Test func renameValidationCanRejectANilTitleThenCommitItsReplacement() {
            let item = UINavigationItem(title: "Board")
            let validator = TitleValidation()
            item.renameDelegate = validator
            let label = UILabel()
            label.isHidden = true
            let rename = _RenameField(item: item, label: label)
            let field = EmptyField(frame: CGRect(x: 0, y: 0, width: 180, height: 30))
            field.delegate = rename
            field.text = nil
            #expect(field.delegate?.textFieldShouldReturn(field) == false)
            #expect(item.title == "Board" && label.isHidden)
            #expect(validator.proposed == [""] && validator.committed.isEmpty)
            field.text = "Departures"
            #expect(field.delegate?.textFieldShouldReturn(field) == false)
            #expect(validator.proposed == ["", "Departures"])
            #expect(item.title == "Departures" && !label.isHidden)
            #expect(validator.committed == ["Departures"])
        }

        @Test func provisionalLineWithoutCaretStopsUsesItsOriginUntilShapingCompletes() {
            let editor = _TextEditor()
            editor.setText(NSAttributedString(string: "AB"))
            editor.origin = CGPoint(x: 8, y: 5)
            var line = TextLine(runs: [], scalarRange: 0..<2, utf16Range: 0..<2, origin: SIMD2(0, 12),
                                width: 20, ascent: 13, descent: 3, height: 16)
            editor.block = _TextBlock(layout: TextLayout(lines: [line], size: SIMD2(20, 28)), styles: [])
            let initial = editor.caretRect(at: 1)
            #expect(initial == CGRect(x: 7, y: 17, width: 2, height: 16))
            line.carets = [CaretStop(utf16Offset: 0, x: 0), CaretStop(utf16Offset: 1, x: 9), CaretStop(utf16Offset: 2, x: 20)]
            editor.block = _TextBlock(layout: TextLayout(lines: [line], size: SIMD2(20, 28)), styles: [])
            #expect(editor.caretRect(at: 1) == initial.offsetBy(dx: 9, dy: 0))
            #expect(editor.caretRect(at: 2) == initial.offsetBy(dx: 20, dy: 0))
        }

        private final class FadingView: UIView {
            var didFade: (() -> Void)?
            override var alpha: CGFloat {
                didSet { if alpha == 0 { didFade?() } }
            }
        }

        private final class DetachingPresenter: UIViewController {
            var isDetached = false
            override var view: UIView! {
                get { isDetached ? nil : super.view }
                set { super.view = newValue }
            }
        }

        @Test func alertDismissalCanFinishWhenContentDetachesDuringTheFade() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 520))
            let presented = DetachingPresenter()
            let content = FadingView(frame: CGRect(x: 0, y: 0, width: 140, height: 64))
            presented.view = content
            let controller = _AlertPresentationController(presentedViewController: presented, presenting: nil)
            let container = controller._installContainer(in: window)
            defer { controller._tearDownContainer() }
            container.addSubview(content)
            content.didFade = { [weak presented, weak content] in
                content?.removeFromSuperview()
                presented?.isDetached = true
            }
            controller._transitionAnimations(presenting: false, context: _TransitionContext(sizeTransitionIn: window))
            #expect(content.superview == nil && content.alpha == 0)
            #expect(content.transform.a.isFinite && content.transform.d.isFinite)
            presented.isDetached = false
            #expect(controller.presentedView === content)
        }
    }
}
