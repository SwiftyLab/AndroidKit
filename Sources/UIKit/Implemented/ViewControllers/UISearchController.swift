import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// A search controller shows its search bar in a navigation item (or wherever the app puts it). Tapping the
// field activates it: the bar's title row slides away while the search bar takes its place, Cancel appears,
// and the content below dims, or shows the results controller once there's text. Unlike iOS, it isn't
// presented modally: its view sits in the navigation controller's view, just below the bar.

@preconcurrency @MainActor open class UISearchController: UIViewController, UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning {
    private let _searchResultsController: UIViewController?
    private var _searchBar: UISearchBar?
    private var _active = false
    private var _resultsShown = false
    private var _showsResultsSet = false
    private var _dimTap: UITapGestureRecognizer?
    /// The navigation item showing the search bar, which `UINavigationItem.searchController` sets.
    weak var _navigationItem: UINavigationItem?

    public init(searchResultsController: UIViewController?) {
        _searchResultsController = searchResultsController
        super.init(nibName: nil, bundle: nil)
        _searchSetup()
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        _searchResultsController = nil
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _searchSetup()
    }

    public required init?(coder: NSCoder) {
        _searchResultsController = nil
        super.init(coder: coder)
        _searchSetup()
    }

    private func _searchSetup() {
        if let results = _searchResultsController { addChild(results); results.didMove(toParent: self) }
    }

    open var searchResultsController: UIViewController? { _searchResultsController }
    open weak var searchResultsUpdater: (any UISearchResultsUpdating)?
    open weak var delegate: (any UISearchControllerDelegate)?

    open var searchBar: UISearchBar {
        if let bar = _searchBar { return bar }
        let bar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 320, height: 56))
        _searchBar = bar
        bar.searchTextField._suggestions?.searchController = self
        _hookCancelButton(of: bar)
        bar.searchTextField.addAction(UIAction { [weak self] _ in
            self?.isActive = true
        }, for: .editingDidBegin)
        bar.searchTextField.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if !self._active { self.isActive = true }
            self._updateResults()
        }, for: .editingChanged)
        return bar
    }

    /// The bar's Cancel button ends the search. A search bar only tells its delegate (the app's) about the
    /// button, so the controller listens to the button itself, which it finds by its title; it runs after
    /// the bar's own action, so the delegate's `searchBarCancelButtonClicked(_:)` comes first, as on iOS.
    private func _hookCancelButton(of bar: UISearchBar) {
        func find(in view: UIView) -> UIButton? {
            for v in view.subviews where !(v is UITextField) {
                if let button = v as? UIButton, button.title(for: .normal) == "Cancel" { return button }
                if let found = find(in: v) { return found }
            }
            return nil
        }
        find(in: bar)?.addAction(UIAction { [weak self] _ in self?._cancel() }, for: .touchUpInside)
    }

    open var isActive: Bool {
        get { _active }
        set {
            guard newValue != _active else { return }
            newValue ? _activate() : _deactivate()
        }
    }

    open var obscuresBackgroundDuringPresentation = true
    open var dimsBackgroundDuringPresentation: Bool {
        get { obscuresBackgroundDuringPresentation }
        set { obscuresBackgroundDuringPresentation = newValue }
    }
    open var hidesNavigationBarDuringPresentation = true
    open var automaticallyShowsCancelButton = true
    open var automaticallyShowsSearchResultsController = true
    open var automaticallyShowsScopeBar = true
    open var scopeBarActivation: UISearchController.ScopeBarActivation = .automatic
    /// The search field's suggestions; choosing one calls the results updater's
    /// `updateSearchResults(for:selecting:)`.
    open var searchSuggestions: [any UISearchSuggestion]? {
        get { searchBar.searchTextField.searchSuggestions }
        set { searchBar.searchTextField.searchSuggestions = newValue }
    }
    open var ignoresSearchSuggestionsForSearchBarPlacementStacked = false

    /// Shown when the bar has text (with `automaticallyShowsSearchResultsController`), or as set.
    open var showsSearchResultsController: Bool {
        get { _resultsShown }
        set { _showsResultsSet = true; _setResultsShown(newValue) }
    }

    /// The search bar always sits stacked below the navigation bar's title row here.
    open var searchBarPlacement: UINavigationItem.SearchBarPlacement { .stacked }

    // MARK: Activation

    /// The navigation controller whose bar shows the search bar.
    private var _navigationController: UINavigationController? {
        if let item = _navigationItem {
            var v: UIView? = searchBar
            while let view = v {
                if let nav = (view.next as? UINavigationController) ?? (view as? UINavigationBar)?._controller,
                   nav.viewControllers.contains(where: { $0.navigationItem === item }) { return nav }
                v = view.superview
            }
        }
        return nil
    }

    private func _activate() {
        _active = true
        delegate?.willPresentSearchController(self)
        let nav = _navigationController
        if automaticallyShowsCancelButton { searchBar.setShowsCancelButton(true, animated: true) }
        _showOverlay(in: nav)
        UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction]) {
            if self.hidesNavigationBarDuringPresentation { nav?._activeSearch = self }
            nav?.view.layoutIfNeeded()
            self.viewIfLoaded?.alpha = 1
        } completion: { _ in
            guard self._active else { return }
            self.delegate?.didPresentSearchController(self)
        }
        if !searchBar.isFirstResponder && !searchBar.searchTextField.isFirstResponder {
            _ = searchBar.becomeFirstResponder()
        }
        if automaticallyShowsSearchResultsController && !_showsResultsSet { _setResultsShown(!(searchBar.text ?? "").isEmpty) }
        _updateContentAccessibility()
        _updateResults()
        // The suggestions go over the overlay that just went in.
        searchBar.searchTextField._suggestions?.update()
    }

    private func _deactivate() {
        _active = false
        delegate?.willDismissSearchController(self)
        let nav = _navigationController
        _ = searchBar.searchTextField.resignFirstResponder()
        if automaticallyShowsCancelButton { searchBar.setShowsCancelButton(false, animated: true) }
        _setResultsShown(false)
        _showsResultsSet = false
        _updateContentAccessibility()
        UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction]) {
            if nav?._activeSearch === self { nav?._activeSearch = nil }
            nav?.view.layoutIfNeeded()
            self.viewIfLoaded?.alpha = 0
        } completion: { _ in
            if !self._active { self.viewIfLoaded?.removeFromSuperview() }
            self.delegate?.didDismissSearchController(self)
        }
        _updateResults()
    }

    /// Android's back while searching acts as the Cancel button: the search bar's delegate hears about the
    /// button first (as for a tap), then the text clears and the search ends.
    func _cancelFromSystemBack() {
        let bar = searchBar
        bar.delegate?.searchBarCancelButtonClicked(bar)
        _cancel()
    }

    /// The bar's Cancel button: clears the text and ends the search.
    func _cancel() {
        searchBar.text = ""
        if _active { isActive = false } else { _updateResults() }
    }

    private func _updateResults() {
        if _active && automaticallyShowsSearchResultsController && !_showsResultsSet {
            _setResultsShown(!(searchBar.text ?? "").isEmpty)
        }
        searchResultsUpdater?.updateSearchResults(for: self)
    }

    // MARK: Overlay

    open override func loadView() {
        let overlay = UIView()
        overlay.clipsToBounds = true
        overlay.alpha = 0
        let tap = UITapGestureRecognizer { [weak self] r in
            if r.state == .ended { self?._dimTapped() }
        }
        // Only a tap on the dimmed background itself ends the search: the results are inside the overlay,
        // and a tap on them must reach them uncancelled.
        tap.delegate = _OverlayOnlyTouches.shared
        overlay.addGestureRecognizer(tap)
        _dimTap = tap
        view = overlay
    }

    private func _dimTapped() {
        guard _active, !_resultsShown else { return }
        isActive = false
    }

    private func _showOverlay(in nav: UINavigationController?) {
        let overlay = view!
        overlay.backgroundColor = obscuresBackgroundDuringPresentation ? UIColor(white: 0, alpha: 0.2) : .clear
        // Without dimming, touches reach the content below until results show.
        overlay.isUserInteractionEnabled = obscuresBackgroundDuringPresentation || _resultsShown
        if let nav, let container = nav.viewIfLoaded {
            if overlay.superview !== container { container.insertSubview(overlay, belowSubview: nav.navigationBar) }
            _layoutOverlay(in: container, below: nav.navigationBar)
        } else if let window = searchBar.window {
            if overlay.superview !== window { window.addSubview(overlay) }
            let top = searchBar.convert(searchBar.bounds, to: window).maxY
            overlay.frame = CGRect(x: 0, y: top, width: window.bounds.width, height: max(0, window.bounds.height - top))
        }
    }

    /// Places the overlay under `bar` in `container`; the navigation controller calls this as it lays out.
    func _layoutOverlay(in container: UIView, below bar: UIView) {
        guard let overlay = viewIfLoaded, overlay.superview === container else { return }
        let top = bar.frame.maxY
        overlay.frame = CGRect(x: 0, y: top, width: container.bounds.width, height: max(0, container.bounds.height - top))
        _searchResultsController?.viewIfLoaded?.frame = overlay.bounds
    }

    private func _setResultsShown(_ shown: Bool) {
        guard let results = _searchResultsController else { _resultsShown = shown; return }
        guard shown != _resultsShown else { return }
        _resultsShown = shown
        let overlay = view!
        overlay.isUserInteractionEnabled = obscuresBackgroundDuringPresentation || shown
        if shown {
            results._beginAppearance(true)
            results.view.frame = overlay.bounds
            results.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            overlay.addSubview(results.view)
            results._endAppearance()
        } else if results.viewIfLoaded?.superview != nil {
            results._beginAppearance(false)
            results.view.removeFromSuperview()
            results._endAppearance()
        }
        _updateContentAccessibility()
    }

    /// The screen showing the search bar, whose content the overlay covers.
    private weak var _coveredContent: UIView?
    private var _coveredContentWasHidden = false

    /// While the overlay dims the screen's content or covers it with results, TalkBack skips that content,
    /// as VoiceOver does under iOS's presented search.
    private func _updateContentAccessibility() {
        let covers = _active && (obscuresBackgroundDuringPresentation || (_resultsShown && _searchResultsController != nil))
        if covers, _coveredContent == nil, let content = _navigationItem?._owner?.viewIfLoaded {
            _coveredContent = content
            _coveredContentWasHidden = content.accessibilityElementsHidden
            content.accessibilityElementsHidden = true
        } else if !covers, let content = _coveredContent {
            content.accessibilityElementsHidden = _coveredContentWasHidden
            _coveredContent = nil
        }
    }

    // MARK: Transitioning

    open func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0.25 }

    /// Fades the search in or out; this controller isn't presented modally itself.
    open func animateTransition(using transitionContext: any UIViewControllerContextTransitioning) {
        let container = transitionContext.containerView
        let to = transitionContext.view(forKey: .to)
        let from = transitionContext.view(forKey: .from)
        if let to { to.alpha = 0; container.addSubview(to) }
        UIView.animate(withDuration: transitionDuration(using: transitionContext)) {
            to?.alpha = 1
            from?.alpha = 0
        } completion: { _ in
            transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
        }
    }

    // MARK: @generated stubs begin UISearchController
    // MARK: @generated stubs end
}

/// Lets a gesture recognizer take only the touches that land on its own view, not on its subviews.
@MainActor private final class _OverlayOnlyTouches: NSObject, UIGestureRecognizerDelegate {
    /// One for every search controller: it keeps no state, and a recognizer holds its delegate weakly.
    static let shared = _OverlayOnlyTouches()

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.view === gestureRecognizer.view
    }
}
