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

// Find and replace, as on iOS: `UIFindInteraction` shows the find navigator (a bar above the keyboard, or at
// the bottom of the screen, with a search field, the result count, previous and next, Done, and optionally a
// replace field), and asks its delegate for a `UIFindSession` to search with. `UITextSearchingFindSession`
// searches any `UITextSearching` object (UITextView is one, see UITextView.swift): it collects
// the found ranges through a `UITextSearchAggregator`, orders them, decorates them (`.found`, and
// `.highlighted` for the current one) and scrolls to the current one. Android's back gesture closes the
// navigator.

// MARK: - Search options

@preconcurrency @MainActor open class UITextSearchOptions: NSObject {
    private let _wordMatchMethod: UITextSearchOptions.WordMatchMethod
    private let _compareOptions: NSString.CompareOptions

    init(wordMatchMethod: UITextSearchOptions.WordMatchMethod = .contains, stringCompareOptions: NSString.CompareOptions = [.caseInsensitive]) {
        _wordMatchMethod = wordMatchMethod
        _compareOptions = stringCompareOptions
        super.init()
    }

    public override convenience init() { self.init(wordMatchMethod: .contains) }

    open var wordMatchMethod: UITextSearchOptions.WordMatchMethod { _wordMatchMethod }
    open var stringCompareOptions: NSString.CompareOptions { _compareOptions }

    /// Every range of `query` in `text` that the options match.
    func ranges(of query: String, in text: NSString) -> [NSRange] {
        guard !query.isEmpty, text.length > 0 else { return [] }
        var out: [NSRange] = []
        var from = 0
        let options = stringCompareOptions.subtracting([.backwards, .anchored])
        while from < text.length {
            let r = text.range(of: query, options: options, range: NSRange(location: from, length: text.length - from))
            guard r.location != NSNotFound, r.length > 0 else { break }
            if matchesWordMethod(r, in: text) { out.append(r) }
            from = r.location + max(1, r.length)
        }
        return out
    }

    private func matchesWordMethod(_ r: NSRange, in text: NSString) -> Bool {
        func isWordChar(at i: Int) -> Bool {
            guard i >= 0, i < text.length else { return false }
            let c = text.substring(with: text.rangeOfComposedCharacterSequence(at: i))
            return c.first.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false
        }
        switch wordMatchMethod {
        case .contains: return true
        case .startsWith: return !isWordChar(at: r.location - 1)
        case .fullWord: return !isWordChar(at: r.location - 1) && !isWordChar(at: r.location + r.length)
        }
    }

    // MARK: @generated stubs begin UITextSearchOptions
    // MARK: @generated stubs end
}

// MARK: - Aggregator

/// Where a search's results go. It holds them by reference, as iOS's does, so its copies share them.
public struct UITextSearchAggregator<DocumentIdentifier> where DocumentIdentifier: Hashable {
    let _box: _TextSearchResults

    init(_ box: _TextSearchResults) { _box = box }

    public var allFoundRanges: [UITextRange] { _box.results.map(\.range) }

    public func foundRange(_ range: UITextRange, searchString: String, document: DocumentIdentifier) {
        _box.add(range, document: document)
    }

    public func invalidateFoundRange(_ range: UITextRange, document: DocumentIdentifier) {
        _box.remove(range, document: document)
    }

    public func invalidate() { _box.clear() }

    public func finishedSearching() { _box.finish() }
}

/// The results an aggregator collects, and who to tell when they change.
final class _TextSearchResults: @unchecked Sendable {
    struct Result {
        let range: UITextRange
        let document: AnyHashable?
    }
    private(set) var results: [Result] = []
    private(set) var isFinished = false
    /// Set when this search was replaced by another: late results are dropped.
    var isCancelled = false
    var onChange: (() -> Void)?

    private func changed() {
        guard !isCancelled, let onChange else { return }
        if Thread.isMainThread { onChange() } else { DispatchQueue.main.async(execute: onChange) }
    }

    func add(_ range: UITextRange, document: some Hashable) {
        guard !isCancelled else { return }
        results.append(Result(range: range, document: AnyHashable(document)))
        changed()
    }

    func remove(_ range: UITextRange, document: some Hashable) {
        let doc = AnyHashable(document)
        results.removeAll { $0.range === range && $0.document == doc }
        changed()
    }

    func clear() {
        results = []
        changed()
    }

    func finish() {
        isFinished = true
        changed()
    }
}

// MARK: - UITextSearching defaults

extension UITextSearching {
    public func compare(document: Self.DocumentIdentifier, toDocument: Self.DocumentIdentifier) -> ComparisonResult { .orderedSame }
    public func replace(foundTextRange: UITextRange, document: Self.DocumentIdentifier?, withText: String) {}
    public func replaceAll(queryString: String, options: UITextSearchOptions, withText: String) {}
    public func scrollRangeToVisible(_ range: UITextRange, inDocument: Self.DocumentIdentifier?) {}
    public var selectedTextSearchDocument: Self.DocumentIdentifier? { nil }
    public func shouldReplace(foundTextRange: UITextRange, document: Self.DocumentIdentifier?, withText: String) -> Bool { true }
    /// False unless the searchable object says it replaces text.
    public var supportsTextReplacement: Bool { false }
    public func willHighlight(foundTextRange: UITextRange, document: Self.DocumentIdentifier?) {}
}

// MARK: - Find sessions

/// A search in progress, driven by the find navigator. The base class finds nothing; subclasses search.
@preconcurrency @MainActor open class UIFindSession: NSObject {
    public override init() { super.init() }

    open var resultCount: Int { 0 }
    open var highlightedResultIndex: Int { NSNotFound }
    open var searchResultDisplayStyle: UIFindSession.SearchResultDisplayStyle = .currentAndTotal
    open var supportsReplacement: Bool { false }
    open var allowsReplacement: Bool { supportsReplacement }
    open var allowsReplacementForCurrentlyHighlightedResult: Bool { allowsReplacement }

    open func performSearch(query: String, options: UITextSearchOptions?) {}
    open func highlightNextResult(in direction: UITextStorageDirection) {}
    open func invalidateFoundResults() {}
    open func performSingleReplacement(query searchQuery: String, replacementString: String, options: UITextSearchOptions?) {}
    open func replaceAll(searchQuery: String, replacementString: String, options: UITextSearchOptions?) {}

    /// The interaction showing this session, told when its results change.
    weak var _interaction: UIFindInteraction?

    // MARK: @generated stubs begin UIFindSession
    // MARK: @generated stubs end
}

/// A find session over a `UITextSearching` object.
@preconcurrency @MainActor open class UITextSearchingFindSession: UIFindSession {
    /// The searchable object's methods, with its document type erased.
    private struct Searchable {
        var exists: () -> Bool
        var search: (String, UITextSearchOptions, _TextSearchResults) -> Void
        var decorate: (UITextRange, AnyHashable?, UITextSearchFoundTextStyle) -> Void
        var clear: () -> Void
        var compare: (_TextSearchResults.Result, _TextSearchResults.Result) -> ComparisonResult
        var willHighlight: (UITextRange, AnyHashable?) -> Void
        var scroll: (UITextRange, AnyHashable?) -> Void
        var selection: () -> (UITextRange?, AnyHashable?)
        var supportsReplacement: () -> Bool
        var shouldReplace: (UITextRange, AnyHashable?, String) -> Bool
        var replace: (UITextRange, AnyHashable?, String) -> Void
        var replaceAll: (String, UITextSearchOptions, String) -> Void
    }

    private var searchable: Searchable?
    private var current: _TextSearchResults?
    private var ordered: [_TextSearchResults.Result] = []
    private var index = NSNotFound
    private var lastQuery = ""
    private var lastOptions = UITextSearchOptions()

    public override init() { super.init() }

    @preconcurrency @MainActor public convenience init<SearchableObject>(searchableObject: SearchableObject) where SearchableObject: UITextSearching {
        self.init()
        weak let object = searchableObject
        func doc(_ d: AnyHashable?) -> SearchableObject.DocumentIdentifier? { d?.base as? SearchableObject.DocumentIdentifier }
        searchable = Searchable(
            exists: { object != nil },
            search: { query, options, box in
                object?.performTextSearch(queryString: query, options: options, resultAggregator: UITextSearchAggregator(box))
            },
            decorate: { range, d, style in object?.decorate(foundTextRange: range, document: doc(d), usingStyle: style) },
            clear: { object?.clearAllDecoratedFoundText() },
            compare: { a, b in
                guard let object else { return .orderedSame }
                if a.document != b.document, let da = doc(a.document), let db = doc(b.document) {
                    let r = object.compare(document: da, toDocument: db)
                    if r != .orderedSame { return r }
                }
                return object.compare(a.range, toRange: b.range, document: doc(a.document))
            },
            willHighlight: { range, d in object?.willHighlight(foundTextRange: range, document: doc(d)) },
            scroll: { range, d in object?.scrollRangeToVisible(range, inDocument: doc(d)) },
            selection: { (object?.selectedTextRange, object?.selectedTextSearchDocument.map { AnyHashable($0) }) },
            supportsReplacement: { object?.supportsTextReplacement ?? false },
            shouldReplace: { range, d, text in object?.shouldReplace(foundTextRange: range, document: doc(d), withText: text) ?? false },
            replace: { range, d, text in object?.replace(foundTextRange: range, document: doc(d), withText: text) },
            replaceAll: { query, options, text in object?.replaceAll(queryString: query, options: options, withText: text) }
        )
    }

    open override var resultCount: Int { ordered.count }
    open override var highlightedResultIndex: Int { index }
    open override var supportsReplacement: Bool { searchable?.supportsReplacement() ?? false }

    open override var allowsReplacementForCurrentlyHighlightedResult: Bool {
        guard allowsReplacement, let searchable, ordered.indices.contains(index) else { return false }
        let r = ordered[index]
        return searchable.shouldReplace(r.range, r.document, _interaction?.replacementText ?? "")
    }

    open override func performSearch(query: String, options: UITextSearchOptions?) {
        lastQuery = query
        lastOptions = options ?? UITextSearchOptions()
        current?.isCancelled = true
        searchable?.clear()
        ordered = []
        index = NSNotFound
        guard let searchable, !query.isEmpty else {
            _interaction?.updateResultCount()
            return
        }
        let box = _TextSearchResults()
        current = box
        box.onChange = { [weak self, weak box] in
            MainActor.assumeIsolated {
                guard let self, let box, box === self.current, !self.isSearching else { return }
                self.resultsChanged(box)
            }
        }
        // Results found while the search call runs are ordered once it returns; later ones as they come.
        isSearching = true
        searchable.search(query, lastOptions, box)
        isSearching = false
        resultsChanged(box)
    }

    private var isSearching = false

    /// Orders the results, decorates them and highlights the one at or after the selection.
    private func resultsChanged(_ box: _TextSearchResults) {
        guard let searchable else { return }
        let previous = ordered.indices.contains(index) ? ordered[index] : nil
        ordered = box.results.sorted { searchable.compare($0, $1) == .orderedAscending }
        searchable.clear()
        for r in ordered { searchable.decorate(r.range, r.document, .found) }
        if let previous, let i = ordered.firstIndex(where: { $0.range === previous.range }) {
            index = i
        } else if ordered.isEmpty {
            index = NSNotFound
        } else {
            let (selected, doc) = searchable.selection()
            if let selected {
                let probe = _TextSearchResults.Result(range: selected, document: doc)
                index = ordered.firstIndex { searchable.compare($0, probe) != .orderedAscending } ?? 0
            } else {
                index = 0
            }
        }
        if ordered.indices.contains(index) { highlight(index, scroll: box.isFinished) }
        _interaction?.updateResultCount()
    }

    private func highlight(_ i: Int, scroll: Bool) {
        guard let searchable, ordered.indices.contains(i) else { return }
        let r = ordered[i]
        searchable.willHighlight(r.range, r.document)
        searchable.decorate(r.range, r.document, .highlighted)
        if scroll { searchable.scroll(r.range, r.document) }
    }

    open override func highlightNextResult(in direction: UITextStorageDirection) {
        guard let searchable, !ordered.isEmpty else { return }
        if ordered.indices.contains(index) {
            let old = ordered[index]
            searchable.decorate(old.range, old.document, .found)
            index = direction == .forward ? (index + 1) % ordered.count : (index - 1 + ordered.count) % ordered.count
        } else {
            index = direction == .forward ? 0 : ordered.count - 1
        }
        highlight(index, scroll: true)
        _interaction?.updateResultCount()
    }

    open override func invalidateFoundResults() {
        current?.isCancelled = true
        current = nil
        searchable?.clear()
        ordered = []
        index = NSNotFound
        _interaction?.updateResultCount()
    }

    open override func performSingleReplacement(query searchQuery: String, replacementString: String, options: UITextSearchOptions?) {
        guard supportsReplacement, let searchable else { return }
        if lastQuery != searchQuery || ordered.isEmpty { performSearch(query: searchQuery, options: options) }
        guard ordered.indices.contains(index) else { return }
        let r = ordered[index]
        let at = index
        guard searchable.shouldReplace(r.range, r.document, replacementString) else { return }
        searchable.replace(r.range, r.document, replacementString)
        // Search again; the next result is the one that followed the replaced one.
        ordered = []
        index = NSNotFound
        performSearch(query: searchQuery, options: options)
        if !ordered.isEmpty {
            let old = ordered[index]
            searchable.decorate(old.range, old.document, .found)
            index = min(at, ordered.count - 1)
            highlight(index, scroll: true)
            _interaction?.updateResultCount()
        }
    }

    open override func replaceAll(searchQuery: String, replacementString: String, options: UITextSearchOptions?) {
        guard supportsReplacement, let searchable else { return }
        searchable.replaceAll(searchQuery, options ?? UITextSearchOptions(), replacementString)
        performSearch(query: searchQuery, options: options)
    }

    /// Searches again with the last query (the text changed).
    func searchAgain() {
        guard !lastQuery.isEmpty else { return }
        performSearch(query: lastQuery, options: lastOptions)
    }

    // MARK: @generated stubs begin UITextSearchingFindSession
    // MARK: @generated stubs end
}

// MARK: - Find interaction

@preconcurrency @MainActor open class UIFindInteraction: NSObject, UIInteraction {
    private weak var _delegate: (any UIFindInteractionDelegate)?
    private weak var _view: UIView?
    private var _session: UIFindSession?
    private var navigator: _FindNavigator?
    private var _searchText: String?
    private var _replacementText: String?
    var wordMatchMethod: UITextSearchOptions.WordMatchMethod = .contains
    var ignoresCase = true

    public init(sessionDelegate: any UIFindInteractionDelegate) {
        _delegate = sessionDelegate
        super.init()
    }

    public override init() { super.init() }

    open var delegate: (any UIFindInteractionDelegate)? { _delegate }
    open var view: UIView? { _view }
    open var activeFindSession: UIFindSession? { _session }
    open var isFindNavigatorVisible: Bool { navigator?.superview != nil }

    /// Builds the options menu from the default options (Ignore Case, and Contains / Starts With / Whole
    /// Words); nil shows the default menu.
    open var optionsMenuProvider: (([UIMenuElement]) -> UIMenu?)?

    open var searchText: String? {
        get { _searchText }
        set {
            _searchText = newValue
            navigator?.searchField.text = newValue
        }
    }

    open var replacementText: String? {
        get { _replacementText }
        set {
            _replacementText = newValue
            navigator?.replaceField.text = newValue
        }
    }

    open func willMove(to view: UIView?) {
        if view == nil { dismissFindNavigator() }
    }

    open func didMove(to view: UIView?) { _view = view }

    var searchOptions: UITextSearchOptions {
        UITextSearchOptions(wordMatchMethod: wordMatchMethod, stringCompareOptions: ignoresCase ? [.caseInsensitive] : [])
    }

    /// Shows the find navigator for a new session, searching for `searchText` if there is one.
    open func presentFindNavigator(showingReplace: Bool) {
        guard let view = _view, let window = view.window else { return }
        if _session == nil {
            guard let session = _delegate?.findInteraction(self, sessionFor: view) else { return }
            _session = session
            session._interaction = self
            _delegate?.findInteraction(self, didBegin: session)
        }
        let nav = navigator ?? _FindNavigator(interaction: self)
        navigator = nav
        nav.showsReplace = showingReplace && (_session?.allowsReplacement ?? false)
        nav.searchField.text = _searchText
        nav.replaceField.text = _replacementText
        nav.present(in: window)
        if let text = _searchText, !text.isEmpty { search(text) }
        updateResultCount()
    }

    /// Hides the navigator and ends the session (its decorations are cleared).
    open func dismissFindNavigator() {
        navigator?.dismiss()
        navigator = nil
        guard let session = _session else { return }
        session.invalidateFoundResults()
        _session = nil
        _delegate?.findInteraction(self, didEnd: session)
    }

    open func findNext() { step(.forward) }
    open func findPrevious() { step(.backward) }

    private func step(_ direction: UITextStorageDirection) {
        if _session == nil { presentFindNavigator(showingReplace: false) }
        guard let session = _session else { return }
        if session.resultCount == 0, let text = _searchText, !text.isEmpty { search(text) }
        session.highlightNextResult(in: direction)
    }

    func search(_ text: String) {
        _searchText = text
        _session?.performSearch(query: text, options: searchOptions)
    }

    func replaceCurrent() {
        guard let session = _session, let query = _searchText, !query.isEmpty else { return }
        session.performSingleReplacement(query: query, replacementString: _replacementText ?? "", options: searchOptions)
    }

    func replaceAllResults() {
        guard let session = _session, let query = _searchText, !query.isEmpty else { return }
        session.replaceAll(searchQuery: query, replacementString: _replacementText ?? "", options: searchOptions)
    }

    func setReplacementTextFromField(_ text: String?) { _replacementText = text }

    /// Updates the navigator's count ("2 of 5").
    open func updateResultCount() {
        navigator?.update(session: _session)
    }

    /// The options menu: the provider's, or the defaults.
    func optionsMenu() -> UIMenu {
        let ignore = UIAction(title: "Ignore Case", state: ignoresCase ? .on : .off) { [weak self] _ in
            guard let self else { return }
            self.ignoresCase.toggle()
            self.researchAfterOptionChange()
        }
        let methods: [(String, UITextSearchOptions.WordMatchMethod)] = [("Contains", .contains), ("Starts With", .startsWith), ("Whole Words", .fullWord)]
        let match = UIMenu(title: "", options: .displayInline, children: methods.map { title, method in
            UIAction(title: title, state: wordMatchMethod == method ? .on : .off) { [weak self] _ in
                self?.wordMatchMethod = method
                self?.researchAfterOptionChange()
            }
        })
        let defaults: [UIMenuElement] = [ignore, match]
        return optionsMenuProvider?(defaults) ?? UIMenu(title: "", children: defaults)
    }

    private func researchAfterOptionChange() {
        if let text = _searchText, !text.isEmpty { search(text) }
        navigator?.refreshOptionsMenu()
    }

    // MARK: @generated stubs begin UIFindInteraction
    // MARK: @generated stubs end
}

// MARK: - The navigator

/// The find bar: a search field with the result count, previous and next buttons and Done, and a replace row.
final class _FindNavigator: UIView, UITextFieldDelegate {
    static weak var current: _FindNavigator?
    private weak var interaction: UIFindInteraction?
    let searchField = UITextField()
    let replaceField = UITextField()
    private let countLabel = UILabel()
    private let previousButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let doneButton = UIButton(type: .system)
    private let optionsButton = UIButton(type: .system)
    private let replaceButton = UIButton(type: .system)
    private let replaceAllButton = UIButton(type: .system)
    private let separator = UIView()
    private var keyboardObserver: NSObjectProtocol?
    static let rowHeight: CGFloat = 52

    var showsReplace = false { didSet { setNeedsLayout(); superview?.setNeedsLayout(); place(animated: false) } }

    init(interaction: UIFindInteraction) {
        self.interaction = interaction
        super.init(frame: .zero)
        backgroundColor = .secondarySystemBackground
        separator.backgroundColor = .separator
        addSubview(separator)
        for (field, placeholder) in [(searchField, "Search"), (replaceField, "Replace")] {
            field.placeholder = placeholder
            field.borderStyle = .roundedRect
            field.backgroundColor = .tertiarySystemFill
            field.clearButtonMode = .whileEditing
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
            field.delegate = self
            addSubview(field)
        }
        searchField.returnKeyType = .search
        replaceField.returnKeyType = .done
        searchField.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.interaction?.search(self.searchField.text ?? "")
        }, for: .editingChanged)
        replaceField.addAction(UIAction { [weak self] _ in
            self?.interaction?.setReplacementTextFromField(self?.replaceField.text)
            self?.update(session: self?.interaction?.activeFindSession)
        }, for: .editingChanged)
        countLabel.font = .systemFont(ofSize: 13)
        countLabel.textColor = .secondaryLabel
        countLabel.textAlignment = .right
        addSubview(countLabel)
        previousButton.setImage(UIImage(systemName: "chevron.up"), for: .normal)
        nextButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
        previousButton.accessibilityLabel = "Previous"
        nextButton.accessibilityLabel = "Next"
        previousButton.addAction(UIAction { [weak self] _ in self?.interaction?.findPrevious() }, for: .touchUpInside)
        nextButton.addAction(UIAction { [weak self] _ in self?.interaction?.findNext() }, for: .touchUpInside)
        doneButton.setTitle("Done", for: .normal)
        doneButton.titleLabel?.font = .boldSystemFont(ofSize: 17)
        doneButton.addAction(UIAction { [weak self] _ in self?.interaction?.dismissFindNavigator() }, for: .touchUpInside)
        optionsButton.setImage(UIImage(systemName: "magnifyingglass"), for: .normal)
        optionsButton.accessibilityLabel = "Search Options"
        optionsButton.showsMenuAsPrimaryAction = true
        replaceButton.setTitle("Replace", for: .normal)
        replaceAllButton.setTitle("All", for: .normal)
        replaceButton.addAction(UIAction { [weak self] _ in self?.interaction?.replaceCurrent() }, for: .touchUpInside)
        replaceAllButton.addAction(UIAction { [weak self] _ in self?.interaction?.replaceAllResults() }, for: .touchUpInside)
        for b in [previousButton, nextButton, doneButton, optionsButton, replaceButton, replaceAllButton] { addSubview(b) }
        refreshOptionsMenu()
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    func refreshOptionsMenu() {
        optionsButton.menu = interaction?.optionsMenu()
    }

    var barHeight: CGFloat { Self.rowHeight * (showsReplace ? 2 : 1) }

    func present(in window: UIWindow) {
        if superview !== window {
            Self.current?.interaction?.dismissFindNavigator()
            window.addSubview(self)
            Self.current = self
            keyboardObserver = NotificationCenter.default.addObserver(forName: UIResponder.keyboardDidChangeFrameNotification, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.place(animated: true) }
            }
            place(animated: false)
            transform = CGAffineTransform(translationX: 0, y: barHeight)
            UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { self.transform = .identity }
        } else {
            window.bringSubviewToFront(self)
            place(animated: false)
        }
        _ = searchField.becomeFirstResponder()
    }

    func dismiss() {
        if let keyboardObserver { NotificationCenter.default.removeObserver(keyboardObserver) }
        keyboardObserver = nil
        if searchField.isFirstResponder || replaceField.isFirstResponder { _ = _resignEditing(force: true) }
        if Self.current === self { Self.current = nil }
        UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction], animations: {
            self.transform = CGAffineTransform(translationX: 0, y: self.barHeight)
            self.alpha = 0
        }, completion: { _ in self.removeFromSuperview() })
    }

    /// Above the keyboard, or at the bottom of the window above the home indicator.
    func place(animated: Bool) {
        guard let window = superview else { return }
        let bottom = max(_KeyboardFrames.height, window.safeAreaInsets.bottom)
        let h = barHeight
        let frame = CGRect(x: 0, y: window.bounds.height - bottom - h, width: window.bounds.width, height: h)
        if animated {
            UIView.animate(withDuration: _KeyboardFrames.animationDuration, delay: 0, options: [.allowUserInteraction]) { self.frame = frame }
        } else {
            self.frame = frame
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds, inset = safeAreaInsets
        let left = max(8, inset.left + 8), right = b.width - max(8, inset.right + 8)
        separator.frame = CGRect(x: 0, y: 0, width: b.width, height: 0.5)
        let rowH = Self.rowHeight, fieldH: CGFloat = 36
        doneButton.sizeToFit()
        let doneW = doneButton.bounds.width + 8
        doneButton.frame = CGRect(x: right - doneW, y: 0, width: doneW, height: rowH)
        let arrowW: CGFloat = 36
        nextButton.frame = CGRect(x: doneButton.frame.minX - arrowW - 4, y: 0, width: arrowW, height: rowH)
        previousButton.frame = CGRect(x: nextButton.frame.minX - arrowW, y: 0, width: arrowW, height: rowH)
        optionsButton.frame = CGRect(x: left, y: 0, width: 32, height: rowH)
        let fieldX = optionsButton.frame.maxX + 4
        searchField.frame = CGRect(x: fieldX, y: (rowH - fieldH) / 2, width: max(60, previousButton.frame.minX - 8 - fieldX), height: fieldH)
        countLabel.sizeToFit()
        let countW = min(countLabel.bounds.width, 90)
        countLabel.frame = CGRect(x: searchField.frame.maxX - countW - 30, y: 0, width: countW, height: rowH)
        replaceField.isHidden = !showsReplace
        replaceButton.isHidden = !showsReplace
        replaceAllButton.isHidden = !showsReplace
        if showsReplace {
            replaceAllButton.sizeToFit()
            replaceButton.sizeToFit()
            let allW = replaceAllButton.bounds.width + 12, repW = replaceButton.bounds.width + 12
            replaceAllButton.frame = CGRect(x: right - allW, y: rowH, width: allW, height: rowH)
            replaceButton.frame = CGRect(x: replaceAllButton.frame.minX - repW, y: rowH, width: repW, height: rowH)
            replaceField.frame = CGRect(x: fieldX, y: rowH + (rowH - fieldH) / 2, width: max(60, replaceButton.frame.minX - 8 - fieldX), height: fieldH)
        }
    }

    /// Shows the session's count and enables the buttons.
    func update(session: UIFindSession?) {
        let count = session?.resultCount ?? 0
        let query = searchField.text ?? ""
        switch session?.searchResultDisplayStyle ?? .currentAndTotal {
        case _ where query.isEmpty: countLabel.text = nil
        case .none: countLabel.text = nil
        case .total: countLabel.text = count == 0 ? "Not found" : "\(count) found"
        case .currentAndTotal:
            let i = session?.highlightedResultIndex ?? NSNotFound
            countLabel.text = count == 0 ? "Not found" : i == NSNotFound ? "\(count) found" : "\(i + 1) of \(count)"
        }
        previousButton.isEnabled = count > 0
        nextButton.isEnabled = count > 0
        let canReplace = session?.allowsReplacementForCurrentlyHighlightedResult ?? false
        replaceButton.isEnabled = canReplace
        replaceAllButton.isEnabled = (session?.allowsReplacement ?? false) && count > 0
        setNeedsLayout()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === searchField { interaction?.findNext() } else { interaction?.replaceCurrent() }
        return false
    }

    static func handleBack() -> Bool {
        guard let current, current.superview != nil, let interaction = current.interaction else { return false }
        // Back goes to what's presented over the find bar first.
        if let top = current.window?.rootViewController?._topmostPresentedInHierarchy, let view = top.viewIfLoaded,
           let text = interaction.view, !text.isDescendant(of: view) { return false }
        interaction.dismissFindNavigator()
        return true
    }
}
