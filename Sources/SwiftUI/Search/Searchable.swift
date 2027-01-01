// searchable: a search field in the navigation bar of the screen the view is in (a `UISearchController` in its
// navigation item), or above the view when it isn't in a navigation stack; with tokens, suggestions and scopes.
import UIKit

// MARK: Configuration

/// What a `searchable` modifier asks for, with its tokens erased to their labels.
struct _SearchConfig {
    var text: Binding<String>
    var isPresented: Binding<Bool>?
    var prompt: Text?
    var placement: SearchFieldPlacement
    /// The tokens' labels, and how to remove the token at an index.
    var tokens: (@MainActor () -> [String], @MainActor (Int) -> Void)?
    /// The suggested tokens' labels, and how to pick the one at an index.
    var suggestedTokens: (@MainActor () -> [String], @MainActor (Int) -> Void)?
}

/// Shared by a searchable view and the views inside: the suggestions and scopes they set, and the search state.
@MainActor final class _SearchContext {
    var suggestions: [(title: String, completion: String?, image: UIImage?)] = []
    var suggestionsHidden = false
    var scopes: (titles: [String], selected: Int, select: (Int) -> Void)?
    weak var controller: UISearchController?
    weak var inlineBar: UISearchBar?
    var focus: ((Bool) -> Void)?
}

enum _SearchContextKey: EnvironmentKey { static var defaultValue: _SearchContext? { nil } }
enum _SearchSelectionKey: EnvironmentKey { static var defaultValue: Binding<TextSelection?>? { nil } }
enum _SearchPresentationToolbarKey: EnvironmentKey { static var defaultValue: SearchPresentationToolbarBehavior { .automatic } }

extension EnvironmentValues {
    /// The binding `searchSelection(_:)` gives the searchable view inside.
    var _searchSelection: Binding<TextSelection?>? {
        get { self[_SearchSelectionKey.self] }
        set { self[_SearchSelectionKey.self] = newValue }
    }

    var _searchPresentationToolbarBehavior: SearchPresentationToolbarBehavior {
        get { self[_SearchPresentationToolbarKey.self] }
        set { self[_SearchPresentationToolbarKey.self] = newValue }
    }

    var searchContext: _SearchContext? {
        get { self[_SearchContextKey.self] }
        set { self[_SearchContextKey.self] = newValue }
    }

    /// Ends the search of the searchable view this view is in: clears and dismisses its field.
    public var dismissSearch: DismissSearchAction { DismissSearchAction(context: searchContext) }

    /// Where the search suggestions of the searchable view this view is in show: in a menu under the field on
    /// Android, so suggestions views inside the content see `.menu`.
    public var searchSuggestionsPlacement: SearchSuggestionsPlacement { self[_SearchSuggestionsPlacementKey.self] }
}

enum _SearchSuggestionsPlacementKey: EnvironmentKey { static var defaultValue: SearchSuggestionsPlacement { .automatic } }

/// Ends a search: the environment's `dismissSearch`.
@MainActor @preconcurrency
public struct DismissSearchAction: Sendable {
    nonisolated(unsafe) weak var context: _SearchContext?

    nonisolated init(context: _SearchContext?) { self.context = context }

    @MainActor @preconcurrency public func callAsFunction() {
        guard let context else { return }
        if let controller = context.controller {
            controller.searchBar.text = ""
            controller.isActive = false
        }
        if let bar = context.inlineBar {
            bar.text = ""
            bar.searchTextField.resignFirstResponder()
        }
    }
}

struct _SearchableModifier: ViewModifier, _PrimitiveModifier {
    let config: _SearchConfig
    typealias Body = Never
    func makeNode() -> ViewNode { SearchableNode() }
}

/// Keeps a search controller in the navigation item of the hosting controller the view is in, in step with the
/// bindings; or, outside a navigation stack, shows a search bar above the view.
@MainActor final class SearchableNode: ModifierNode<_SearchableModifier> {
    let context = _SearchContext()
    private let coordinator = _SearchCoordinator()
    private var searchController: UISearchController?
    private var inlineBar: ViewNode?
    private var isSearching = false

    override var children: [ViewNode] { (inlineBar.map { [$0] } ?? []) + (child.map { [$0] } ?? []) }

    override func contentEnvironment() -> EnvironmentValues {
        var environment = environment
        environment.searchContext = context
        environment[_IsSearchingKey.self] = isSearching
        environment[_SearchSuggestionsPlacementKey.self] = .menu
        return environment
    }

    override func willUpdateContent() {
        coordinator.node = self
    }

    override func didUpdateContent() {
        let navigationController = viewController?.navigationController
        if navigationController == nil, viewController != nil || host == nil {
            inlineBar = reconcile(inlineBar, with: _InlineSearchBar(node: self))
        } else if inlineBar != nil {
            inlineBar?.unmount()
            inlineBar = nil
        }
        let decided = viewController != nil
        host?.afterLayout { [weak self] in
            guard let self, self.isMounted else { return }
            // Not in a controller yet on the first update: once it is, update again to add the inline bar if needed.
            if !decided, let controller = self.viewController, controller.navigationController == nil, self.inlineBar == nil {
                self.invalidate()
            }
            self.syncController()
        }
    }

    /// Updates the search controller (or the inline bar) from the bindings.
    func syncController() {
        guard isMounted else { return }
        if let controller = viewController, controller.navigationController != nil {
            let search = searchController ?? makeController()
            if controller.navigationItem.searchController !== search { controller.navigationItem.searchController = search }
            search.hidesNavigationBarDuringPresentation = modifier.config.placement != .navigationBarDrawer(displayMode: .always)
                && environment._searchPresentationToolbarBehavior.raw != SearchPresentationToolbarBehavior.avoidHidingContent.raw
            configure(search.searchBar)
            context.controller = search
            if let isPresented = modifier.config.isPresented, isPresented.wrappedValue != search.isActive {
                search.isActive = isPresented.wrappedValue
                if isPresented.wrappedValue { search.searchBar.searchTextField.becomeFirstResponder() }
            }
            applySuggestions(to: search.searchBar.searchTextField)
        } else if let bar = context.inlineBar {
            configure(bar)
            applySuggestions(to: bar.searchTextField)
        }
    }

    private func makeController() -> UISearchController {
        let search = UISearchController(searchResultsController: nil)
        search.obscuresBackgroundDuringPresentation = false
        search.hidesNavigationBarDuringPresentation = modifier.config.placement != .navigationBarDrawer(displayMode: .always)
        search.searchResultsUpdater = coordinator
        search.delegate = coordinator
        search.searchBar.delegate = coordinator
        searchController = search
        context.focus = { [weak search] focused in
            guard let search else { return }
            if focused { search.isActive = true; search.searchBar.searchTextField.becomeFirstResponder() } else { search.searchBar.searchTextField.resignFirstResponder() }
        }
        return search
    }

    /// The bar's text, placeholder, tokens and scopes, from the configuration.
    func configure(_ bar: UISearchBar) {
        let config = modifier.config
        let text = config.text.wrappedValue
        if bar.text != text { bar.text = text }
        let placeholder = config.prompt?.plainString(in: environment) ?? "Search"
        if bar.placeholder != placeholder { bar.placeholder = placeholder }
        syncSelection(bar, text: text)
        if let tokens = config.tokens {
            let labels = tokens.0()
            if bar.searchTextField.tokens.map({ $0.representedObject as? String }) != labels {
                bar.searchTextField.tokens = labels.map { label in
                    let token = UISearchToken(icon: nil, text: label)
                    token.representedObject = label
                    return token
                }
            }
        }
        if let scopes = context.scopes {
            if bar.scopeButtonTitles ?? [] != scopes.titles { bar.scopeButtonTitles = scopes.titles }
            if bar.selectedScopeButtonIndex != scopes.selected { bar.selectedScopeButtonIndex = scopes.selected }
            bar.showsScopeBar = true
        } else if bar.showsScopeBar {
            bar.showsScopeBar = false
            bar.scopeButtonTitles = nil
        }
    }

    /// Keeps the field's selection and `searchSelection`'s binding in step: the field reports its selection while
    /// it's edited, and a selection set in the binding is shown.
    private func syncSelection(_ bar: UISearchBar, text: String) {
        guard let binding = environment._searchSelection else {
            bar._selectionDidChange = nil
            return
        }
        bar._selectionDidChange = { [weak self, weak bar] in
            guard let self, let bar, let binding = self.environment._searchSelection else { return }
            let field = bar.searchTextField
            guard let range = field.selectedTextRange else { return }
            let start = field.offset(from: field.beginningOfDocument, to: range.start)
            let end = field.offset(from: field.beginningOfDocument, to: range.end)
            let selection = TextSelection(_utf16Range: NSRange(location: start, length: end - start), in: field.text ?? "")
            if binding.wrappedValue != selection { binding.wrappedValue = selection }
        }
        let field = bar.searchTextField
        if let wanted = binding.wrappedValue?._utf16Range(in: text), let current = field.selectedTextRange,
           field.offset(from: field.beginningOfDocument, to: current.start) != wanted.location
            || field.offset(from: current.start, to: current.end) != wanted.length,
           let start = field.position(from: field.beginningOfDocument, offset: wanted.location),
           let end = field.position(from: start, offset: wanted.length) {
            field.selectedTextRange = field.textRange(from: start, to: end)
        }
    }

    /// The suggestion views inside, and the suggested tokens, as the field's suggestions.
    private func applySuggestions(to field: UISearchTextField) {
        var items: [UISearchSuggestionItem] = []
        if !context.suggestionsHidden {
            for suggestion in context.suggestions {
                let item = UISearchSuggestionItem(localizedSuggestion: suggestion.title, localizedDescription: nil, iconImage: suggestion.image)
                item.representedObject = suggestion.completion.map { _SuggestionPick.completion($0) } ?? _SuggestionPick.none
                items.append(item)
            }
            if let suggested = modifier.config.suggestedTokens {
                for (index, title) in suggested.0().enumerated() {
                    let item = UISearchSuggestionItem(localizedSuggestion: title)
                    item.representedObject = _SuggestionPick.token(index)
                    items.append(item)
                }
            }
        }
        let current = (field.searchSuggestions ?? []).compactMap { ($0 as? UISearchSuggestionItem)?.localizedSuggestion }
        if current != items.map(\.localizedSuggestion) { field.searchSuggestions = items.isEmpty ? nil : items }
    }

    // MARK: Events from the field

    func textChanged(_ text: String) {
        let binding = modifier.config.text
        if binding.wrappedValue != text { binding.wrappedValue = text }
        syncTokens(from: searchController?.searchBar.searchTextField ?? context.inlineBar?.searchTextField)
    }

    func picked(_ suggestion: any UISearchSuggestion) {
        guard let item = suggestion as? UISearchSuggestionItem, let pick = item.representedObject as? _SuggestionPick else { return }
        switch pick {
        case .completion(let completion):
            modifier.config.text.wrappedValue = completion
            searchController?.searchBar.text = completion
            context.inlineBar?.text = completion
        case .token(let index):
            modifier.config.suggestedTokens?.1(index)
            modifier.config.text.wrappedValue = ""
        case .none:
            break
        }
    }

    func scopeChanged(_ index: Int) { context.scopes?.select(index) }

    func activeChanged(_ active: Bool) {
        if let isPresented = modifier.config.isPresented, isPresented.wrappedValue != active { isPresented.wrappedValue = active }
        guard isSearching != active else { return }
        isSearching = active
        invalidate()
    }

    /// Tokens the person removed from the field come out of the binding.
    private func syncTokens(from field: UISearchTextField?) {
        guard let field, let tokens = modifier.config.tokens else { return }
        var labels = tokens.0()
        let shown = field.tokens.map { $0.representedObject as? String ?? "" }
        guard shown.count < labels.count else { return }
        var index = 0
        while index < labels.count {
            if index >= shown.count || labels[index] != shown[index] {
                tokens.1(index)
                labels.remove(at: index)
                if labels.count == shown.count { break }
            } else {
                index += 1
            }
        }
    }

    override func rerender() {
        needsUpdate = false
        guard let modified = lastView else { return }
        update(modified)
    }

    private var lastView: (any View)?

    override func update(_ view: any View) {
        lastView = view
        super.update(view)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        guard let inlineBar else { return super.measure(proposal) }
        let bar = inlineBar.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let rest = ProposedViewSize(width: proposal.width, height: proposal.height.map { max(0, $0 - bar.height) })
        let content = child?.sizeThatFits(rest) ?? .zero
        return CGSize(width: max(bar.width, content.width), height: bar.height + content.height)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let inlineBar else { return super.placeContent(in: rect, proposal: proposal, container: container) }
        let barHeight = inlineBar.sizeThatFits(ProposedViewSize(width: rect.width, height: nil)).height
        inlineBar.place(in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: barHeight),
                        proposal: ProposedViewSize(width: rect.width, height: barHeight), container: container)
        let rest = CGRect(x: rect.minX, y: rect.minY + barHeight, width: rect.width, height: max(0, rect.height - barHeight))
        child?.place(in: rest, proposal: ProposedViewSize(rest.size), container: container)
    }

    func attachInline(_ bar: UISearchBar) {
        context.inlineBar = bar
        bar.delegate = coordinator
        configure(bar)
        context.focus = { [weak bar] focused in
            if focused { bar?.searchTextField.becomeFirstResponder() } else { bar?.searchTextField.resignFirstResponder() }
        }
    }

    override func didUnmount() {
        if let search = searchController, let controller = viewController, controller.navigationItem.searchController === search {
            controller.navigationItem.searchController = nil
        }
    }
}

enum _SuggestionPick { case completion(String), token(Int), none }

/// Forwards the search controller's and bar's events to the node.
@MainActor final class _SearchCoordinator: NSObject, UISearchResultsUpdating, UISearchControllerDelegate, UISearchBarDelegate {
    weak var node: SearchableNode?

    func updateSearchResults(for searchController: UISearchController) {
        node?.textChanged(searchController.searchBar.text ?? "")
    }

    func updateSearchResults(for searchController: UISearchController, selecting searchSuggestion: any UISearchSuggestion) {
        node?.picked(searchSuggestion)
    }

    func didPresentSearchController(_ searchController: UISearchController) { node?.activeChanged(true) }
    func willPresentSearchController(_ searchController: UISearchController) { node?.activeChanged(true) }
    func didDismissSearchController(_ searchController: UISearchController) { node?.activeChanged(false) }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        if node?.searchControllerBar !== searchBar { node?.textChanged(searchText) }
    }

    func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) {
        node?.scopeChanged(selectedScope)
    }

    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) {
        if node?.searchControllerBar !== searchBar { node?.activeChanged(true) }
    }

    func searchBarTextDidEndEditing(_ searchBar: UISearchBar) {
        if node?.searchControllerBar !== searchBar, searchBar.text?.isEmpty ?? true { node?.activeChanged(false) }
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        _SubmitActions.submitSearch(from: node)
    }
}

extension SearchableNode {
    var searchControllerBar: UISearchBar? { searchControllerIfMade?.searchBar }
    var searchControllerIfMade: UISearchController? { context.controller }
}

/// A search bar above a searchable view that isn't in a navigation stack.
struct _InlineSearchBar: UIViewRepresentable {
    weak var node: SearchableNode?

    func makeUIView(context: Context) -> UISearchBar {
        let bar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 320, height: 56))
        bar.searchBarStyle = .minimal
        node?.attachInline(bar)
        return bar
    }

    func updateUIView(_ bar: UISearchBar, context: Context) { node?.configure(bar) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISearchBar, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: uiView.sizeThatFits(CGSize(width: proposal.width ?? 320, height: 0)).height)
    }
}

/// Runs the `onSubmit` actions around a searchable view when the search is submitted.
@MainActor enum _SubmitActions {
    static func submitSearch(from node: ViewNode?) {
        guard let node else { return }
        for action in node.environment.onSubmit { action() }
    }
}

// MARK: searchable

extension View {
    func _searchable(_ config: _SearchConfig) -> some View { modifier(_SearchableModifier(config: config)) }

    static func _tokenAccess<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        _ tokens: Binding<C>, _ token: @escaping (C.Element) -> T
    ) -> (@MainActor () -> [String], @MainActor (Int) -> Void) where C.Element: Identifiable {
        ({ tokens.wrappedValue.map { ViewInspection.text(in: token($0)) ?? "" } }, { index in
            var value = tokens.wrappedValue
            value.remove(at: value.index(value.startIndex, offsetBy: index))
            tokens.wrappedValue = value
        })
    }

    static func _editableTokenAccess<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        _ tokens: Binding<C>, _ token: @escaping (Binding<C.Element>) -> T
    ) -> (@MainActor () -> [String], @MainActor (Int) -> Void) where C.Element: Identifiable {
        ({
            tokens.wrappedValue.indices.map { index in
                let element = Binding<C.Element>(get: { tokens.wrappedValue[index] }, set: { value in
                    var all = tokens.wrappedValue
                    all.replaceSubrange(index...index, with: [value])
                    tokens.wrappedValue = all
                })
                return ViewInspection.text(in: token(element)) ?? ""
            }
        }, { index in
            var value = tokens.wrappedValue
            value.remove(at: value.index(value.startIndex, offsetBy: index))
            tokens.wrappedValue = value
        })
    }

    static func _suggestedTokenAccess<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        _ suggested: Binding<C>, tokens: Binding<C>, _ token: @escaping (C.Element) -> T
    ) -> (@MainActor () -> [String], @MainActor (Int) -> Void) where C.Element: Identifiable {
        ({ suggested.wrappedValue.map { ViewInspection.text(in: token($0)) ?? "" } }, { index in
            let element = suggested.wrappedValue[suggested.wrappedValue.index(suggested.wrappedValue.startIndex, offsetBy: index)]
            var all = tokens.wrappedValue
            all.append(element)
            tokens.wrappedValue = all
        })
    }

    // Text and placement.

    public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View {
        _searchable(_SearchConfig(text: text, prompt: prompt, placement: placement))
    }

    public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View {
        searchable(text: text, placement: placement, prompt: Text(prompt))
    }

    @_disfavoredOverload
    public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource) -> some View {
        searchable(text: text, placement: placement, prompt: Text(prompt))
    }

    @_disfavoredOverload
    public func searchable<S>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S) -> some View where S: StringProtocol {
        searchable(text: text, placement: placement, prompt: Text(prompt))
    }

    // Presented.

    public func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View {
        _searchable(_SearchConfig(text: text, isPresented: isPresented, prompt: prompt, placement: placement))
    }

    public func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: Text(prompt))
    }

    @_disfavoredOverload
    public func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource) -> some View {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: Text(prompt))
    }

    @_disfavoredOverload
    public func searchable<S>(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: S) -> some View where S: StringProtocol {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: Text(prompt))
    }

    // Suggestions given with the field (deprecated on iOS).

    @available(*, deprecated, message: "Use the searchable modifier with the searchSuggestions modifier")
    public func searchable<S>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
                                          @ViewBuilder suggestions: () -> S) -> some View where S: View {
        searchable(text: text, placement: placement, prompt: prompt).searchSuggestions(suggestions)
    }

    @available(*, deprecated, message: "Use the searchable modifier with the searchSuggestions modifier")
    public func searchable<S>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
                                          @ViewBuilder suggestions: () -> S) -> some View where S: View {
        searchable(text: text, placement: placement, prompt: Text(prompt)).searchSuggestions(suggestions)
    }

    @available(*, deprecated, message: "Use the searchable modifier with the searchSuggestions modifier")
    @_disfavoredOverload
    public func searchable<V, S>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S,
                                             @ViewBuilder suggestions: () -> V) -> some View where V: View, S: StringProtocol {
        searchable(text: text, placement: placement, prompt: Text(prompt)).searchSuggestions(suggestions)
    }

    // Tokens.

    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
                                             @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        _searchable(_SearchConfig(text: text, prompt: prompt, placement: placement, tokens: Self._tokenAccess(tokens, token)))
    }

    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
                                             @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
                                             @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C, T, S>(text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: S,
                                                @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, S: StringProtocol, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, placement: placement, prompt: Text(prompt), token: token)
    }

    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
                                             prompt: Text? = nil, @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        _searchable(_SearchConfig(text: text, isPresented: isPresented, prompt: prompt, placement: placement, tokens: Self._tokenAccess(tokens, token)))
    }

    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
                                             prompt: LocalizedStringKey, @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
                                             prompt: LocalizedStringResource, @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C, T, S>(text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
                                                prompt: S, @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, S: StringProtocol, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }

    // Editable tokens.

    public func searchable<C>(text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
                                          @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, C.Element: Identifiable {
        _searchable(_SearchConfig(text: text, prompt: prompt, placement: placement, tokens: Self._editableTokenAccess(editableTokens, token)))
    }

    public func searchable<C>(text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
                                          @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, C.Element: Identifiable {
        searchable(text: text, editableTokens: editableTokens, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C>(text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
                                          @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, C.Element: Identifiable {
        searchable(text: text, editableTokens: editableTokens, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C>(text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: some StringProtocol,
                                          @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, C.Element: Identifiable {
        searchable(text: text, editableTokens: editableTokens, placement: placement, prompt: Text(prompt), token: token)
    }

    public func searchable<C>(text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
                                          prompt: Text? = nil, @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, C.Element: Identifiable {
        _searchable(_SearchConfig(text: text, isPresented: isPresented, prompt: prompt, placement: placement,
                                  tokens: Self._editableTokenAccess(editableTokens, token)))
    }

    public func searchable<C>(text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
                                          prompt: LocalizedStringKey, @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, C.Element: Identifiable {
        searchable(text: text, editableTokens: editableTokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C>(text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
                                          prompt: LocalizedStringResource, @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, C.Element: Identifiable {
        searchable(text: text, editableTokens: editableTokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C>(text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
                                          prompt: some StringProtocol, @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, C.Element: Identifiable {
        searchable(text: text, editableTokens: editableTokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }

    // Suggested tokens.

    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
                                             prompt: Text? = nil, @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: MutableCollection, C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        _searchable(_SearchConfig(text: text, prompt: prompt, placement: placement, tokens: Self._tokenAccess(tokens, token),
                                  suggestedTokens: Self._suggestedTokenAccess(suggestedTokens, tokens: tokens, token)))
    }

    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
                                             prompt: LocalizedStringKey, @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: MutableCollection, C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, suggestedTokens: suggestedTokens, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
                                             prompt: LocalizedStringResource, @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: MutableCollection, C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, suggestedTokens: suggestedTokens, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C, T, S>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
                                                prompt: S, @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: MutableCollection, C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, S: StringProtocol, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, suggestedTokens: suggestedTokens, placement: placement, prompt: Text(prompt), token: token)
    }

    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>,
                                             placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
                                             @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        _searchable(_SearchConfig(text: text, isPresented: isPresented, prompt: prompt, placement: placement, tokens: Self._tokenAccess(tokens, token),
                                  suggestedTokens: Self._suggestedTokenAccess(suggestedTokens, tokens: tokens, token)))
    }

    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>,
                                             placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
                                             @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, suggestedTokens: suggestedTokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C, T>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>,
                                             placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
                                             @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, suggestedTokens: suggestedTokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }

    @_disfavoredOverload
    public func searchable<C, T, S>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>,
                                                placement: SearchFieldPlacement = .automatic, prompt: S,
                                                @ViewBuilder token: @escaping (C.Element) -> T) -> some View
    where C: MutableCollection, C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, S: StringProtocol, C.Element: Identifiable {
        searchable(text: text, tokens: tokens, suggestedTokens: suggestedTokens, isPresented: isPresented, placement: placement, prompt: Text(prompt), token: token)
    }
}

// MARK: Suggestions, completions and scopes

/// Marks a suggestion view with the text it completes the search with.
struct _SearchCompletionModifier: ViewModifier {
    let completion: String
    func body(content: Content) -> some View { content }
}

struct _SearchSuggestionsModifier: ViewModifier, _PrimitiveModifier {
    let suggestions: (any View)?
    let hidden: Bool?
    typealias Body = Never
    func makeNode() -> ViewNode { SearchSuggestionsNode() }
}

/// Gives the suggestion views to the searchable view around this one, or inside it.
@MainActor final class SearchSuggestionsNode: ModifierNode<_SearchSuggestionsModifier> {
    override var isTransparent: Bool { true }
    private let ownContext = _SearchContext()

    override func contentEnvironment() -> EnvironmentValues {
        var environment = environment
        // A searchable view inside reads the suggestions through this context.
        if environment.searchContext == nil { environment.searchContext = ownContext }
        return environment
    }

    override func didUpdateContent() {
        // The searchable view this modifies comes first: the context in the environment can be the stand-in of
        // another modifier outside it, such as more suggestions.
        let target = searchableBelow()?.contextForSuggestions ?? environment.searchContext ?? ownContext
        if let suggestions = modifier.suggestions {
            target.suggestions = ViewInspection.flatten(suggestions).map { view in
                (ViewInspection.text(in: view, environment: environment) ?? "", Self.completion(in: view), ViewInspection.image(in: view, environment: environment))
            }
        }
        if let hidden = modifier.hidden { target.suggestionsHidden = hidden }
        host?.afterLayout { [weak self] in self?.searchableBelow()?.syncController() ?? self?.searchableAbove()?.syncController() }
    }

    private func searchableBelow() -> SearchableNode? {
        var node: ViewNode? = child
        while let current = node {
            if let searchable = current as? SearchableNode { return searchable }
            node = current.children.first
        }
        return nil
    }

    private func searchableAbove() -> SearchableNode? {
        var node = parent
        while let current = node {
            if let searchable = current as? SearchableNode { return searchable }
            node = current.parent
        }
        return nil
    }

    /// The completion a `searchCompletion` modifier gives `view`, if any.
    static func completion(in view: any View) -> String? {
        var current: Any = view
        while let modified = current as? any _AnyModifiedContent {
            if let completion = modified._anyModifier as? _SearchCompletionModifier { return completion.completion }
            current = modified._anyContent
        }
        return nil
    }
}

extension SearchableNode {
    /// The context suggestions outside this view give their views to.
    var contextForSuggestions: _SearchContext { context }
}

extension View {
    /// Suggestions shown under the search field of the searchable view around or inside this one, as a menu.
    /// Each is a view's text (and image); tapping one with `searchCompletion(_:)` puts its completion in the field.
    public func searchSuggestions<S>(@ViewBuilder _ suggestions: () -> S) -> some View where S: View {
        let suggestions = suggestions()
        return modifier(_SearchSuggestionsModifier(suggestions: suggestions, hidden: nil))
    }

    /// Shows or hides the search suggestions in `placements`: Android shows them in a menu.
    public func searchSuggestions(_ visibility: Visibility, for placements: SearchSuggestionsPlacement.Set) -> some View {
        modifier(_SearchSuggestionsModifier(suggestions: nil, hidden: placements.contains(.menu) ? visibility == .hidden : nil))
    }

    /// The text that choosing this suggestion puts in the search field.
    public func searchCompletion(_ completion: String) -> some View {
        modifier(_SearchCompletionModifier(completion: completion))
    }

    /// The token that choosing this suggestion adds: AndroidKit puts the token's description in the field.
    public func searchCompletion<T>(_ token: T) -> some View where T: Identifiable {
        modifier(_SearchCompletionModifier(completion: String(describing: token.id)))
    }

    /// The scopes of the search: the views inside, each with a `.tag(_:)`, as the search bar's scope buttons.
    public func searchScopes<V, S>(_ scope: Binding<V>, @ViewBuilder scopes: () -> S) -> some View where V: Hashable, S: View {
        searchScopes(scope, activation: .automatic, scopes)
    }

    /// The scopes of the search, shown while the search is active (or always, on Android).
    public func searchScopes<V, S>(_ scope: Binding<V>, activation: SearchScopeActivation, @ViewBuilder _ scopes: () -> S) -> some View
    where V: Hashable, S: View {
        let scopes = scopes()
        return modifier(_SearchScopesModifier(scopes: scopes, selection: _SearchScopeSelection(scope)))
    }

    /// Focuses the search field while `binding` is true.
    public func searchFocused(_ binding: FocusState<Bool>.Binding) -> some View {
        modifier(_SearchFocusModifier(isFocused: { binding.wrappedValue }, setFocused: { binding.wrappedValue = $0 }))
    }

    /// Focuses the search field while `binding` is `value`.
    public func searchFocused<V>(_ binding: FocusState<V>.Binding, equals value: V) -> some View where V: Hashable {
        modifier(_SearchFocusModifier(isFocused: { binding.wrappedValue == value }, setFocused: { _ in }))
    }

    /// How the toolbar shows the search field: Android keeps it under the navigation bar.
    public func searchToolbarBehavior(_ behavior: SearchToolbarBehavior) -> some View { self }

    /// Whether the navigation bar hides while searching: `.avoidHidingContent` keeps it, with the search field
    /// under it, as on iOS.
    public func searchPresentationToolbarBehavior(_ behavior: SearchPresentationToolbarBehavior) -> some View {
        transformEnvironment(\._searchPresentationToolbarBehavior) { $0 = behavior }
    }

    /// Binds the selection in the search field of the searchable view this modifies: the field reports where the
    /// caret and selection are while it's edited, and setting the binding moves them.
    public func searchSelection(_ selection: Binding<TextSelection?>) -> some View {
        transformEnvironment(\._searchSelection) { $0 = selection }
    }

    /// How a tab view's search tab starts searching: Android has no search tab role.
    public func tabViewSearchActivation(_ activation: TabSearchActivation) -> some View { self }
}

/// The selected scope, by index into the scopes' tags.
struct _SearchScopeSelection {
    let get: () -> AnyHashable
    let set: (AnyHashable) -> Void

    init<V: Hashable>(_ binding: Binding<V>) {
        get = { AnyHashable(binding.wrappedValue) }
        set = { if let value = $0.base as? V { binding.wrappedValue = value } }
    }
}

struct _SearchScopesModifier: ViewModifier, _PrimitiveModifier {
    let scopes: any View
    let selection: _SearchScopeSelection
    typealias Body = Never
    func makeNode() -> ViewNode { SearchScopesNode() }
}

@MainActor final class SearchScopesNode: ModifierNode<_SearchScopesModifier> {
    override var isTransparent: Bool { true }

    override func didUpdateContent() {
        let views = ViewInspection.flatten(modifier.scopes)
        let titles = views.map { ViewInspection.text(in: $0, environment: environment) ?? "" }
        let tags = views.map { _TagReader.tag(of: $0) }
        let selected = modifier.selection.get()
        let index = tags.firstIndex { $0 == selected } ?? 0
        let selection = modifier.selection
        let scopes: (titles: [String], selected: Int, select: (Int) -> Void) = (titles, index, { index in
            if index < tags.count, let tag = tags[index] { selection.set(tag) }
        })
        // The searchable view this modifies comes first: the context in the environment can be the stand-in that
        // a suggestions modifier outside it gives the views inside.
        let below = searchableBelow()
        (below?.contextForSuggestions ?? environment.searchContext ?? searchableAbove()?.contextForSuggestions)?.scopes = scopes
        host?.afterLayout { [weak self] in (self?.searchableBelow() ?? self?.searchableAbove())?.syncController() }
    }

    private func searchableAbove() -> SearchableNode? {
        var node = parent
        while let current = node {
            if let searchable = current as? SearchableNode { return searchable }
            node = current.parent
        }
        return nil
    }

    private func searchableBelow() -> SearchableNode? {
        var node = child
        while let current = node {
            if let searchable = current as? SearchableNode { return searchable }
            node = current.children.first
        }
        return nil
    }
}

/// Reads the `.tag(_:)` of a view.
@MainActor enum _TagReader {
    static func tag(of view: any View) -> AnyHashable? {
        var current: Any = view
        while let modified = current as? any _AnyModifiedContent {
            if let tag = modified._anyModifier as? _LayoutValueModifier, tag.key == ObjectIdentifier(_TagKey.self) {
                return (tag.value as? AnyHashable?) ?? nil
            }
            current = modified._anyContent
        }
        return nil
    }
}

struct _SearchFocusModifier: ViewModifier, _PrimitiveModifier {
    let isFocused: @MainActor () -> Bool
    let setFocused: @MainActor (Bool) -> Void
    typealias Body = Never
    func makeNode() -> ViewNode { SearchFocusNode() }
}

@MainActor final class SearchFocusNode: ModifierNode<_SearchFocusModifier> {
    override var isTransparent: Bool { true }
    private var last: Bool?

    override func didUpdateContent() {
        let focused = modifier.isFocused()
        guard focused != last else { return }
        last = focused
        host?.afterLayout { [weak self] in
            guard let self else { return }
            var node: ViewNode? = self.parent
            while let current = node, !(current is SearchableNode) { node = current.parent }
            if node == nil {
                node = self.child
                while let current = node, !(current is SearchableNode) { node = current.children.first }
            }
            (node as? SearchableNode)?.contextForSuggestions.focus?(focused)
        }
    }
}

// MARK: Search types

/// Where search suggestions show.
public struct SearchSuggestionsPlacement: Equatable, Sendable {
    let raw: Int
    public static var automatic: SearchSuggestionsPlacement { SearchSuggestionsPlacement(raw: 0) }
    public static var menu: SearchSuggestionsPlacement { SearchSuggestionsPlacement(raw: 1) }
    public static var content: SearchSuggestionsPlacement { SearchSuggestionsPlacement(raw: 2) }

    public static func == (a: SearchSuggestionsPlacement, b: SearchSuggestionsPlacement) -> Bool { a.raw == b.raw }

    /// A set of placements.
    public struct Set: OptionSet, Sendable {
        public var rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public typealias Element = SearchSuggestionsPlacement.Set
        public typealias ArrayLiteralElement = SearchSuggestionsPlacement.Set.Element
        public typealias RawValue = Int
        public static var menu: SearchSuggestionsPlacement.Set { Set(rawValue: 1) }
        public static var content: SearchSuggestionsPlacement.Set { Set(rawValue: 2) }
    }
}

/// How a toolbar shows a search field.
public struct SearchToolbarBehavior: Hashable, Sendable {
    let raw: Int
    public static var automatic: SearchToolbarBehavior { SearchToolbarBehavior(raw: 0) }
    public static var minimize: SearchToolbarBehavior { SearchToolbarBehavior(raw: 1) }
    public static func == (a: SearchToolbarBehavior, b: SearchToolbarBehavior) -> Bool { a.raw == b.raw }
    public func hash(into hasher: inout Hasher) { hasher.combine(raw) }
}

/// When search scopes show.
public struct SearchScopeActivation {
    let raw: Int
    public static var automatic: SearchScopeActivation { SearchScopeActivation(raw: 0) }
    public static var onTextEntry: SearchScopeActivation { SearchScopeActivation(raw: 1) }
    public static var onSearchPresentation: SearchScopeActivation { SearchScopeActivation(raw: 2) }
}

/// Whether the toolbar hides while searching.
public struct SearchPresentationToolbarBehavior {
    let raw: Int
    public static var automatic: SearchPresentationToolbarBehavior { SearchPresentationToolbarBehavior(raw: 0) }
    public static var avoidHidingContent: SearchPresentationToolbarBehavior { SearchPresentationToolbarBehavior(raw: 1) }
}

/// How a tab view's search tab starts searching.
public struct TabSearchActivation: Hashable, Sendable {
    let raw: Int
    public static var automatic: TabSearchActivation { TabSearchActivation(raw: 0) }
    public static var searchTabSelection: TabSearchActivation { TabSearchActivation(raw: 1) }
    public static func == (a: TabSearchActivation, b: TabSearchActivation) -> Bool { a.raw == b.raw }
    public func hash(into hasher: inout Hasher) { hasher.combine(raw) }
}

extension SearchFieldPlacement {
    /// Whether a navigation bar drawer's field stays shown as the content scrolls.
    public struct NavigationBarDrawerDisplayMode: Sendable {
        let raw: Int
        public static let automatic = NavigationBarDrawerDisplayMode(raw: 0)
        public static let always = NavigationBarDrawerDisplayMode(raw: 1)
    }

    /// The field in a drawer under the navigation bar.
    public static func navigationBarDrawer(displayMode: SearchFieldPlacement.NavigationBarDrawerDisplayMode) -> SearchFieldPlacement {
        SearchFieldPlacement(raw: displayMode.raw == 1 ? 10 : 3)
    }

    /// The field in the principal place of the toolbar.
    public static var toolbarPrincipal: SearchFieldPlacement { SearchFieldPlacement(raw: 4) }
}

extension SearchFieldPlacement: Equatable {
    public static func == (a: SearchFieldPlacement, b: SearchFieldPlacement) -> Bool { a.raw == b.raw }
}

/// The parts of the view a search with no results shows.
public struct SearchUnavailableContent {
    /// "No Results", or "No Results for" the search text.
    nonisolated public struct Label: View {
        let text: String?
        nonisolated init(text: String?) { self.text = text }
        nonisolated public var body: some View {
            MainActor.assumeIsolated {
                SwiftUI.Label(text.map { "No Results for \u{201C}\($0)\u{201D}" } ?? "No Results", systemImage: "magnifyingglass")
            }
        }
    }

    /// A hint to check the spelling or search again.
    nonisolated public struct Description: View {
        nonisolated init() {}
        nonisolated public var body: some View {
            MainActor.assumeIsolated { Text("Check the spelling or try a new search.") }
        }
    }

    /// No actions.
    nonisolated public struct Actions: View {
        nonisolated init() {}
        nonisolated public var body: some View { EmptyView() }
    }
}
