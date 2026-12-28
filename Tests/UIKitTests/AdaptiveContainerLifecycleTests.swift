import Foundation
import Testing
@testable import UIKit

private final class UntintedSurface: UIView {
    override var tintColor: UIColor! {
        get { nil }
        set {}
    }
}

extension SharedStateTests {
    @MainActor @Suite struct AdaptiveContainerLifecycleTests {
        @Test func sheetReflowsFromACenteredCardToAnEdgeAttachedLandscapePanel() throws {
            let content = UIViewController()
            content.preferredContentSize = CGSize(width: 330, height: 260)
            let sheet = UISheetPresentationController(presentedViewController: content, presenting: nil)
            let container = UIView(frame: CGRect(x: 0, y: 0, width: 960, height: 820))
            container.traitOverrides.horizontalSizeClass = .regular
            container.traitOverrides.verticalSizeClass = .regular
            sheet.prefersPageSizing = true
            let page = try #require(sheet._geometry(in: container).card)
            #expect(page.width == 704)
            sheet.prefersPageSizing = false
            let card = try #require(sheet._geometry(in: container).card)
            #expect(card.size == content.preferredContentSize)
            #expect(card.midX == container.bounds.midX)

            container.frame.size = CGSize(width: 820, height: 360)
            container.traitOverrides.verticalSizeClass = .compact
            sheet.prefersEdgeAttachedInCompactHeight = true
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
            let compact = sheet._geometry(in: container)
            #expect(compact.card == nil && compact.usesDetents)
            #expect(compact.width == 330 && compact.x == 245)
            content.preferredContentSize = .zero
            #expect(sheet._geometry(in: container).width == 390)
            sheet.prefersEdgeAttachedInCompactHeight = false
            #expect(!sheet._geometry(in: container).usesDetents)
        }

        @Test func detachedPresenterUsesFullBoundsUntilItsContextIsAttached() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 620))
            let owner = UIViewController()
            owner.view = UIView(frame: CGRect(x: 12, y: 24, width: 360, height: 400))
            let presentation = _FullScreenPresentationController(presentedViewController: UIViewController(), presenting: owner)
            presentation._style = .overCurrentContext
            let container = presentation._installContainer(in: window)
            defer { presentation._tearDownContainer() }
            #expect(container.frame == window.bounds)
            #expect(container.accessibilityViewIsModal)
            window.insertSubview(owner.view, at: 0)
            #expect(presentation._contextFrame(in: window) == owner.view.frame)
            container.setNeedsLayout()
            container.layoutIfNeeded()
            #expect(container.frame == owner.view.frame)
            #expect(!container.accessibilityViewIsModal)
        }

        @Test func monthYearWheelsRetainSafeRowCountsAfterTheirGridDisappears() throws {
            useTestFonts()
            var grid: _CalendarGridView? = _CalendarGridView(frame: CGRect(x: 0, y: 0, width: 360, height: 420))
            let source = _MonthYearSource(grid: try #require(grid))
            let wheels = UIPickerView()
            grid = nil
            #expect(source.grid == nil)
            let counts = (0..<source.numberOfComponents(in: wheels)).map {
                source.pickerView(wheels, numberOfRowsInComponent: $0)
            }
            #expect(counts.sorted() == [12, 9999])
            #expect(source.pickerView(wheels, titleForRow: 0, forComponent: 0) == nil)
        }

        @Test func menuDragAndCancellationLeaveNoSelectionHighlight() throws {
            let target = UIPreviewTarget()
            #expect(target.container.bounds == .zero)
            #expect(target.transform == .identity)
            let recognizer = _MenuPrimaryActionRecognizer()
            let gate = _ContextMenuGestureDelegate()
            #expect(!gate.gestureRecognizerShouldBegin(recognizer))
            let event = UIEvent()
            let finger = UITouch()
            recognizer.touchesBegan([finger], with: event)
            #expect(recognizer.state == .began)
            recognizer.touchesMoved([finger], with: event)
            recognizer.touchesMoved([finger], with: event)
            #expect(recognizer.state == .changed)
            recognizer.touchesEnded([finger], with: event)
            #expect(recognizer.state == .ended)

            let view = UntintedSurface(frame: CGRect(x: 0, y: 0, width: 300, height: 240))
            let band = UIBandSelectionInteraction()
            view.addInteraction(band)
            let recognizers = view.gestureRecognizers ?? []
            let pan = try #require(recognizers.compactMap { $0 as? UIPanGestureRecognizer }.first)
            pan.state = .began
            pan.setTranslation(CGPoint(x: 45, y: -26), in: view)
            pan.state = .changed
            #expect(band.selectionRect?.size == CGSize(width: 45, height: 26))
            #expect(band.state == .selecting)
            #expect(view.subviews.first?.backgroundColor != nil)
            pan.state = .cancelled
            #expect(band.selectionRect == nil)
            #expect(view.subviews.isEmpty)
        }
    }
}

extension SharedStateTests.AdaptiveContainerLifecycleTests {
    private final class UnstyledInput: UITextField {
        override var font: UIFont? {
            get { nil }
            set {}
        }
    }

    private final class DynamicAlert: UIAlertController {
        var fields: [UITextField]?
        override var textFields: [UITextField]? { fields }
    }

    @Test func removingTheOnlyInputShrinksAnAlertAndDetachesItsAccessibilityAction() throws {
        useTestFonts()
        let style = UITheme.current
        UITheme.current = .iOSCompatible
        defer { UITheme.current = style }
        let controller = DynamicAlert(nibName: nil, bundle: nil)
        controller.title = "Choose a title"
        let field = UnstyledInput(frame: .zero)
        controller.fields = [field]
        let panel = _AlertView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        panel._controller = controller
        panel._reload()
        let full = panel.sizeThatFits(panel.bounds.size)
        panel.layoutSubviews()
        #expect(field.isDescendant(of: panel))
        #expect(field.frame.height == 30)
        controller.fields = nil
        panel._reload()
        #expect(field.superview == nil)
        #expect(panel.sizeThatFits(panel.bounds.size).height < full.height)
        panel._controller = nil
        #expect(!panel.accessibilityPerformEscape())
    }

    @Test func aDetachedPopoverAndAlertCanBeMeasuredBeforeEitherHasAWindow() throws {
        useTestFonts()
        let content = UIViewController()
        content.preferredContentSize = CGSize(width: 144, height: 90)
        let popover = UIPopoverPresentationController(presentedViewController: content, presenting: nil)
        let container = _PresentationContainerView(frame: CGRect(x: 0, y: 0, width: 760, height: 660))
        let anchor = UIView(frame: CGRect(x: 308, y: 232, width: 48, height: 36))
        container.addSubview(anchor)
        popover.sourceView = anchor
        popover.sourceRect = anchor.bounds
        popover.permittedArrowDirections = .left
        let placement = popover._layout(in: container)
        #expect(placement.arrow == .left)
        #expect(placement.frame.minX == anchor.frame.maxX)
        #expect(placement.bubble.size == content.preferredContentSize)
        #expect(container.bounds.contains(placement.frame))
        let alert = UIAlertController(title: "New entry", message: "Keep changes?", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Save", style: .default))
        let presentation = _AlertPresentationController(presentedViewController: alert, presenting: nil)
        presentation._container = container
        let rect = presentation.frameOfPresentedViewInContainerView
        #expect(!rect.isEmpty && container.bounds.contains(rect))
        #expect(alert.view.superview == nil)
        presentation._sizePresentedView()
        #expect(alert.view.frame == rect)
        container.addSubview(alert.view)
        alert.view.frame = .zero
        presentation._sizePresentedView()
        #expect(alert.view.frame == rect)
    }

    @Test func retainedOverflowAndZoomContextsDegradeWhenTheirOwnerIsRemoved() throws {
        useTestFonts()
        let overflow = _MoreListViewController(nibName: nil, bundle: nil)
        let table = try #require(overflow.view as? UITableView)
        #expect(overflow.tableView(table, numberOfRowsInSection: 0) == 0)
        let tabs = UITabBarController()
        tabs.traitOverrides.horizontalSizeClass = .compact
        let children = (0..<7).map { index -> UIViewController in
            let pane = UIViewController()
            pane.title = "Section \(index)"
            return pane
        }
        tabs.viewControllers = children
        tabs.loadViewIfNeeded()
        overflow._owner = tabs
        table.reloadData()
        #expect(overflow.tableView(table, numberOfRowsInSection: 0) == 3)
        overflow._owner = nil
        table.reloadData()
        #expect(overflow.tableView(table, numberOfRowsInSection: 0) == 0)

        let detail = UIViewController()
        var source: UIViewController? = UIViewController()
        let context = UIViewController.Transition.ZoomSourceViewProviderContext(source: source, zoomed: detail)
        #expect(context.sourceViewController === source)
        source = nil
        #expect(context.sourceViewController === detail)
        #expect(context.zoomedViewController === detail)
    }
}

extension SharedStateTests.AdaptiveContainerLifecycleTests {
    private final class PreviewOwner: NSObject, UIViewControllerPreviewingDelegate {
        let target = UIViewController()
        func previewingContext(_ previewingContext: any UIViewControllerPreviewing,
                               viewControllerForLocation location: CGPoint) -> UIViewController? { target }
        func previewingContext(_ previewingContext: any UIViewControllerPreviewing,
                               commit viewControllerToCommit: UIViewController) { viewControllerToCommit.title = "Opened" }
    }

    @Test func previewContextReleasesItsSourceAndRejectsCommitsAfterUnregistration() throws {
        var owner: PreviewOwner? = PreviewOwner()
        var source: UIView? = UIView(frame: CGRect(x: 0, y: 0, width: 80, height: 40))
        let context = _PreviewingContext(delegate: try #require(owner), sourceView: try #require(source))
        let detail = try #require(owner?.target)
        #expect(context.delegate.previewingContext(context, viewControllerForLocation: .zero) === detail)
        context.delegate.previewingContext(context, commit: detail)
        #expect(detail.title == "Opened")
        context.unregister()
        #expect(source?.interactions.isEmpty == true)
        owner = nil
        source = nil
        #expect(context.sourceView.bounds == .zero)
        #expect(context.delegate.previewingContext(context, viewControllerForLocation: .zero) == nil)
        detail.title = "Archived"
        context.delegate.previewingContext(context, commit: detail)
        #expect(detail.title == "Archived")
        let empty = _EmptyActivityItemSource()
        let sheet = UIActivityViewController(activityItems: [empty], applicationActivities: nil)
        #expect(empty.activityViewControllerPlaceholderItem(sheet) as? String == "")
        #expect(empty.activityViewController(sheet, itemForActivityType: .copyToPasteboard) == nil)
    }

    private final class EmptyQueryBar: UISearchBar {
        var query: String?
        override var text: String? {
            get { query }
            set { query = newValue }
        }
    }

    @Test func clearingANilQueryHidesResultsAndReleasingTheSearchHostRetainsOnlyTheBar() throws {
        useTestFonts()
        let bar = EmptyQueryBar(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
        var host: UIViewController? = UIViewController()
        let controller = UISearchDisplayController(searchBar: bar, contentsController: try #require(host))
        controller.displaysSearchBarInNavigationBar = true
        #expect(controller.navigationItem?.titleView === bar)
        bar.text = "Reading"
        controller.setActive(true, animated: false)
        #expect(!controller.searchResultsTableView.isHidden)
        bar.text = nil
        bar.searchTextField.sendActions(for: .editingChanged)
        #expect(controller.searchResultsTableView.isHidden)
        controller.setActive(false, animated: false)
        controller.displaysSearchBarInNavigationBar = false
        host = nil
        #expect(controller.searchBar === bar)
        #expect(!controller.searchContentsController.isViewLoaded)
    }

    private final class FrozenStack: UINavigationController {
        override func popToViewController(_ viewController: UIViewController, animated: Bool) -> [UIViewController]? { nil }
    }

    @Test func unavailableStackPopsLeaveTheStackIntactAndUnownedEdgePansFailEarly() throws {
        useTestFonts()
        let root = UIViewController()
        let detail = UIViewController()
        let stack = FrozenStack()
        stack.setViewControllers([root, detail], animated: false)
        let removed = try #require(stack.popToRootViewController(animated: false))
        #expect(removed.isEmpty)
        #expect(stack.viewControllers == [root, detail])
        let edge = _InteractivePopGestureRecognizer(target: nil, action: nil)
        let surface = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
        surface.addGestureRecognizer(edge)
        #expect(edge._canBegin(translation: .zero))
        #expect(!edge._canBegin(translation: CGPoint(x: -12, y: 0)))
        edge.touchesBegan([UITouch()], with: UIEvent())
        #expect(edge.state == .failed)
    }

    @Test func aPickerPanelRetainedAfterDismissalReturnsToTheDefaultOpacityLayout() throws {
        useTestFonts()
        var owner: UIColorPickerViewController? = UIColorPickerViewController()
        owner?.supportsAlpha = false
        let panel = try #require(owner?.view as? _ColorPickerView)
        panel.frame = CGRect(x: 0, y: 0, width: 340, height: 640)
        panel.layoutSubviews()
        #expect(panel.opacity.isHidden)
        owner?.viewDidDisappear(false)
        owner?.view = nil
        owner = nil
        panel.layoutSubviews()
        #expect(!panel.opacity.isHidden)
        #expect(panel.opacity.frame.width > 0)
        let archive = NSKeyedArchiver(requiringSecureCoding: true)
        archive.finishEncoding()
        let reader = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
        defer { reader.finishDecoding() }
        let sliders = try #require(_ColorSlidersView(coder: reader))
        #expect(sliders.bounds == .zero && sliders.subviews.isEmpty)
    }
}

private struct PartialPanelArrangement: UIArrangementViewController.Arrangement, _ArrangementLayout {
    var defaultViewProperties: Int { 0 }
    mutating func setViewProperties(_ properties: Int, for placement: UIArrangementViewController.ViewPlacement) {}
    @MainActor func _layout(_ items: [_ArrangedItem], in bounds: CGRect)
        -> [UIArrangementViewController.ViewPlacement: (CGRect, UIArrangementViewController.ViewState)] {
        [:]
    }
}

extension SharedStateTests.AdaptiveContainerLifecycleTests {
    @Test func panelsKeepTheirFramesWhenAReplacementArrangementOmitsBothPlacements() {
        let panes = UIArrangementViewController()
        let first = UIViewController()
        let second = UIViewController()
        panes.setViewController(first, for: .primary)
        panes.setViewController(second, for: .secondary)
        panes.view.frame = CGRect(x: 0, y: 0, width: 800, height: 500)
        panes.viewDidLayoutSubviews()
        let left = first.view.frame
        let right = second.view.frame
        panes.updateArrangement(PartialPanelArrangement())
        panes.viewDidLayoutSubviews()
        #expect(panes.state(for: .primary) == nil && panes.state(for: .secondary) == nil)
        #expect(first.view.frame == left && second.view.frame == right)
        #expect(first.view.superview === panes.view && second.view.superview === panes.view)
    }
}
