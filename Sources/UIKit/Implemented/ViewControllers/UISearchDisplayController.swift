import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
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

/// The deprecated search display controller (iOS 3–8), done the way `UISearchController` works here: editing
/// the search bar activates it (Cancel appears and the contents dim), typing shows `searchResultsTableView`
/// over the contents controller's view below the bar, reloaded when the delegate's
/// `searchDisplayController(_:shouldReloadTableForSearch:)` agrees (or doesn't say), and Cancel or
/// `setActive(false, animated:)` ends the search. The search bar's own delegate stays the app's.
@preconcurrency @MainActor open class UISearchDisplayController: NSObject {
    private let _searchBar: UISearchBar
    private weak var _contents: UIViewController?
    private var _table: UITableView?
    private var _dim: UIView?
    private var _active = false
    private var _tableShown = false

    open weak var delegate: (any UISearchDisplayDelegate)?
    open weak var searchResultsDataSource: (any UITableViewDataSource)? { didSet { _table?.dataSource = searchResultsDataSource } }
    open weak var searchResultsDelegate: (any UITableViewDelegate)? { didSet { _table?.delegate = searchResultsDelegate } }
    /// Kept: the results table here shows no "No Results" title of its own.
    open var searchResultsTitle: String?
    /// Puts the search bar in the contents controller's navigation bar, as its navigation item's title view.
    open var displaysSearchBarInNavigationBar = false {
        didSet {
            guard let item = _contents?.navigationItem else { return }
            if displaysSearchBarInNavigationBar { item.titleView = _searchBar } else if item.titleView === _searchBar { item.titleView = nil }
        }
    }

    public init(searchBar: UISearchBar, contentsController viewController: UIViewController) {
        _searchBar = searchBar
        _contents = viewController
        super.init()
        viewController._extras.searchDisplayController = self
        searchBar.searchTextField.addAction(UIAction { [weak self] _ in self?.setActive(true, animated: true) }, for: .editingDidBegin)
        searchBar.searchTextField.addAction(UIAction { [weak self] _ in self?._textChanged() }, for: .editingChanged)
        _hookCancelButton()
    }

    public override convenience init() { self.init(searchBar: UISearchBar(), contentsController: UIViewController()) }

    open var searchBar: UISearchBar { _searchBar }
    open var searchContentsController: UIViewController { _contents ?? UIViewController() }
    open var navigationItem: UINavigationItem? { displaysSearchBarInNavigationBar ? _contents?.navigationItem : nil }

    /// The results table, made on first use (when the delegate hears `didLoadSearchResultsTableView`).
    open var searchResultsTableView: UITableView {
        if let _table { return _table }
        let table = UITableView(frame: .zero, style: .plain)
        table.dataSource = searchResultsDataSource
        table.delegate = searchResultsDelegate
        table.isHidden = true
        _table = table
        delegate?.searchDisplayController(self, didLoadSearchResultsTableView: table)
        return table
    }

    open var isActive: Bool {
        get { _active }
        set { setActive(newValue, animated: false) }
    }

    open func setActive(_ visible: Bool, animated: Bool) {
        guard visible != _active else { return }
        if visible {
            delegate?.searchDisplayControllerWillBeginSearch(self)
            _active = true
            _searchBar.setShowsCancelButton(true, animated: animated)
            _showDim(animated: animated)
            if !_searchBar.searchTextField.isFirstResponder { _ = _searchBar.searchTextField.becomeFirstResponder() }
            delegate?.searchDisplayControllerDidBeginSearch(self)
            _textChanged()
        } else {
            delegate?.searchDisplayControllerWillEndSearch(self)
            _active = false
            _hideTable()
            _dim?.removeFromSuperview()
            _dim = nil
            _searchBar.text = ""
            _searchBar.setShowsCancelButton(false, animated: animated)
            if _searchBar.searchTextField.isFirstResponder { _ = _searchBar.searchTextField.resignFirstResponder() }
            delegate?.searchDisplayControllerDidEndSearch(self)
        }
    }

    /// The area below the search bar in the contents controller's view.
    private var _contentArea: CGRect {
        guard let host = _contents?.view else { return .zero }
        var top = host.safeAreaInsets.top
        if _searchBar.window != nil, _searchBar.window === host.window, !displaysSearchBarInNavigationBar {
            top = max(top, host.convert(_searchBar.bounds, from: _searchBar).maxY)
        }
        return CGRect(x: 0, y: top, width: host.bounds.width, height: max(0, host.bounds.height - top))
    }

    private func _showDim(animated: Bool) {
        guard let host = _contents?.view, _dim == nil else { return }
        let dim = UIView(frame: _contentArea)
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        dim.addGestureRecognizer(UITapGestureRecognizer(handler: { [weak self] _ in self?.setActive(false, animated: true) }))
        host.addSubview(dim)
        _dim = dim
        if animated {
            dim.alpha = 0
            UIView.animate(withDuration: 0.25) { dim.alpha = 1 }
        }
    }

    private func _textChanged() {
        guard _active else { return }
        let text = _searchBar.text ?? ""
        if text.isEmpty { _hideTable(); return }
        let table = searchResultsTableView
        let reload = delegate.flatMap { d in _OptionalRequirement.probe { d.searchDisplayController(self, shouldReloadTableForSearch: text) } } ?? true
        _showTable()
        if reload { table.reloadData() }
    }

    private func _showTable() {
        guard let host = _contents?.view else { return }
        let table = searchResultsTableView
        table.frame = _contentArea
        if table.superview !== host { host.addSubview(table) } else { host.bringSubviewToFront(table) }
        guard !_tableShown else { return }
        delegate?.searchDisplayController(self, willShowSearchResultsTableView: table)
        table.isHidden = false
        _tableShown = true
        delegate?.searchDisplayController(self, didShowSearchResultsTableView: table)
    }

    private func _hideTable() {
        guard _tableShown, let table = _table else { return }
        delegate?.searchDisplayController(self, willHideSearchResultsTableView: table)
        table.isHidden = true
        table.removeFromSuperview()
        _tableShown = false
        delegate?.searchDisplayController(self, didHideSearchResultsTableView: table)
    }

    /// The bar's Cancel button ends the search (after the bar's delegate hears about it).
    private func _hookCancelButton() {
        func find(in view: UIView) -> UIButton? {
            for v in view.subviews where !(v is UITextField) {
                if let button = v as? UIButton, button.title(for: .normal) == "Cancel" { return button }
                if let found = find(in: v) { return found }
            }
            return nil
        }
        find(in: _searchBar)?.addAction(UIAction { [weak self] _ in self?.setActive(false, animated: true) }, for: .touchUpInside)
    }
}

/// A container for a search controller (tvOS's search screen; on iOS it embeds one anywhere): the search bar
/// across the top and the results controller below it, with the search active while it shows.
@preconcurrency @MainActor open class UISearchContainerViewController: UIViewController {
    private let _searchController: UISearchController

    public init(searchController: UISearchController) {
        _searchController = searchController
        super.init(nibName: nil, bundle: nil)
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        _searchController = UISearchController(searchResultsController: nil)
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    public required init?(coder: NSCoder) {
        _searchController = UISearchController(searchResultsController: nil)
        super.init(coder: coder)
    }

    open var searchController: UISearchController { _searchController }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        view.addSubview(_searchController.searchBar)
        if let results = _searchController.searchResultsController {
            addChild(results)
            view.addSubview(results.view)
            results.didMove(toParent: self)
        }
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaInsets
        let bar = _searchController.searchBar
        let height = max(bar.sizeThatFits(CGSize(width: view.bounds.width, height: 0)).height, 56)
        bar.frame = CGRect(x: 0, y: safe.top, width: view.bounds.width, height: height)
        _searchController.searchResultsController?.viewIfLoaded?.frame =
            CGRect(x: 0, y: bar.frame.maxY, width: view.bounds.width, height: max(0, view.bounds.height - bar.frame.maxY))
    }
}
