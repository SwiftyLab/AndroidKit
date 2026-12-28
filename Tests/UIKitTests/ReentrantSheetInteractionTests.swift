import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct ReentrantSheetInteractionTests {
        private final class MeasuringController: UIViewController {
            var onMeasure: (() -> Void)?
            override var preferredContentSize: CGSize {
                get {
                    let callback = onMeasure
                    onMeasure = nil
                    callback?()
                    return super.preferredContentSize
                }
                set { super.preferredContentSize = newValue }
            }
        }

        private final class InterruptingPan: UIPanGestureRecognizer {
            var onTranslation: (() -> Void)?
            override func translation(in view: UIView?) -> CGPoint {
                let callback = onTranslation
                onTranslation = nil
                callback?()
                return CGPoint(x: 0, y: 12)
            }
        }

        private func install(_ sheet: UISheetPresentationController, in window: UIWindow) throws
            -> (_PresentationContainerView, _SheetWrapperView) {
            let container = try #require(sheet._installContainer(in: window) as? _PresentationContainerView)
            let wrapper = try #require(sheet.presentedView as? _SheetWrapperView)
            container.addSubview(wrapper)
            _TraitChanges.updateAll(fallback: nil)
            sheet._layoutContainer(container)
            return (container, wrapper)
        }

        @Test func dismissalDuringCardMeasurementDoesNotReattachTheOldWrapper() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 900, height: 760))
            window.traitOverrides.horizontalSizeClass = .regular
            window.traitOverrides.verticalSizeClass = .regular
            window.isHidden = false
            defer { window.isHidden = true }

            let content = MeasuringController()
            content.preferredContentSize = CGSize(width: 340, height: 240)
            let sheet = UISheetPresentationController(presentedViewController: content, presenting: nil)
            sheet.prefersPageSizing = false
            defer { sheet._tearDownContainer() }
            let (container, original) = try install(sheet, in: window)
            try #require(original.frame.size == content.preferredContentSize)
            content.onMeasure = { [weak sheet] in sheet?._tearDownContainer() }
            sheet._layoutContainer(container)
            #expect(sheet.containerView == nil && container.superview == nil)
            #expect(original.superview == nil && original._radius.isFinite)
            #expect(sheet.presentedView === content.view)

            content.preferredContentSize = CGSize(width: 420, height: 300)
            let (_, replacement) = try install(sheet, in: window)
            #expect(replacement !== original && replacement.frame.size == content.preferredContentSize)
            #expect(content.view.superview === replacement.clip)
        }

        @Test func closingTheSheetDuringTheFirstPanSampleLeavesTheDetentSelectionIntact() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 790))
            window.traitOverrides.horizontalSizeClass = .compact
            window.traitOverrides.verticalSizeClass = .regular
            window.isHidden = false
            defer { window.isHidden = true }

            let content = UIViewController()
            let sheet = UISheetPresentationController(presentedViewController: content, presenting: nil)
            sheet.detents = [.medium(), .large()]
            sheet.selectedDetentIdentifier = .medium
            defer { sheet._tearDownContainer() }
            let (container, original) = try install(sheet, in: window)
            let rest = original.frame
            let drag = InterruptingPan(target: nil, action: nil)
            drag.state = .began
            drag.onTranslation = { [weak sheet] in sheet?._tearDownContainer() }
            sheet._handlePan(drag)
            #expect(sheet.containerView == nil && container.superview == nil)
            #expect(original.superview == nil && sheet.selectedDetentIdentifier == .medium)
            drag.state = .cancelled
            sheet._handlePan(drag)
            #expect(sheet.presentedView === content.view)
            let (_, replacement) = try install(sheet, in: window)
            #expect(replacement !== original && replacement.frame == rest)
            #expect(content.view.superview === replacement.clip)
        }
    }
}
