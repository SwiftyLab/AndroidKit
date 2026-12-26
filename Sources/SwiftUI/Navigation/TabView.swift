// TabView: a UITabBarController with a page for each view, or, in the page style, a paging scroll view. The
// `Tab` API is in TabContent.swift.
import UIKit

enum _TagKey: LayoutValueKey { static let defaultValue: AnyHashable? = nil }
enum _TabItemKey: LayoutValueKey { nonisolated(unsafe) static let defaultValue: (any View)? = nil }
enum _BadgeKey: LayoutValueKey { static let defaultValue: String? = nil }

extension View {
    /// The value that identifies this view in a picker or tab view's selection.
    public func tag<V: Hashable>(_ tag: V) -> some View {
        modifier(_LayoutValueModifier(key: ObjectIdentifier(_TagKey.self), value: AnyHashable(tag) as AnyHashable?))
    }

    /// The tag, which also matches an optional selection of the same type: `AnyHashable` compares an optional by the
    /// value it holds, so `includeOptional` makes no difference.
    public func tag<V: Hashable>(_ tag: V, includeOptional: Bool) -> some View { self.tag(tag) }

    /// The tab bar item for this view in a tab view: a label, or text and an image.
    public func tabItem<V: View>(@ViewBuilder _ label: () -> V) -> some View {
        modifier(_LayoutValueModifier(key: ObjectIdentifier(_TabItemKey.self), value: AnyView(label()) as (any View)?))
    }

    /// A badge on this view's tab bar item, or list row.
    public func badge(_ count: Int) -> some View {
        modifier(_LayoutValueModifier(key: ObjectIdentifier(_BadgeKey.self), value: (count == 0 ? nil : String(count)) as String?))
    }

    public func badge(_ label: Text?) -> some View {
        modifier(_LayoutValueModifier(key: ObjectIdentifier(_BadgeKey.self), value: label?.plainString(in: EnvironmentValues()) as String?))
    }

    @_disfavoredOverload
    public func badge<S: StringProtocol>(_ label: S?) -> some View {
        modifier(_LayoutValueModifier(key: ObjectIdentifier(_BadgeKey.self), value: label.map { String($0) } as String?))
    }

    /// The tab view style.
    public func tabViewStyle<S: TabViewStyle>(_ style: S) -> some View {
        environment(\.tabViewIsPaged, style is PageTabViewStyle)
    }

    /// The page indicator style: AndroidKit shows no page indicator.
    public func indexViewStyle<S: IndexViewStyle>(_ style: S) -> some View { self }
}

extension ViewNode {
    var tag: AnyHashable? { (layoutValue(ObjectIdentifier(_TagKey.self)) as? AnyHashable?) ?? nil }
}

public protocol TabViewStyle {}
public struct DefaultTabViewStyle: TabViewStyle { public init() {} }
public struct PageTabViewStyle: TabViewStyle {
    public struct IndexDisplayMode: Sendable {
        let raw: Int
        public static let automatic = IndexDisplayMode(raw: 0)
        public static let always = IndexDisplayMode(raw: 1)
        public static let never = IndexDisplayMode(raw: 2)
    }
    public init(indexDisplayMode: IndexDisplayMode = .automatic) {}
}
public struct SidebarAdaptableTabViewStyle: TabViewStyle { public init() {} }
extension TabViewStyle where Self == DefaultTabViewStyle { public static var automatic: DefaultTabViewStyle { .init() } }
extension TabViewStyle where Self == PageTabViewStyle {
    public static var page: PageTabViewStyle { .init() }
    public static func page(indexDisplayMode: PageTabViewStyle.IndexDisplayMode) -> PageTabViewStyle { .init(indexDisplayMode: indexDisplayMode) }
}
extension TabViewStyle where Self == SidebarAdaptableTabViewStyle { public static var sidebarAdaptable: SidebarAdaptableTabViewStyle { .init() } }

public protocol IndexViewStyle {}
public struct PageIndexViewStyle: IndexViewStyle {
    public enum BackgroundDisplayMode: Sendable { case automatic, interactive, always, never }
    public init(backgroundDisplayMode: BackgroundDisplayMode = .automatic) {}
}
extension IndexViewStyle where Self == PageIndexViewStyle {
    public static var page: PageIndexViewStyle { .init() }
    public static func page(backgroundDisplayMode: PageIndexViewStyle.BackgroundDisplayMode) -> PageIndexViewStyle { .init() }
}

enum _TabViewPagedKey: EnvironmentKey { static var defaultValue: Bool { false } }

extension EnvironmentValues {
    var tabViewIsPaged: Bool {
        get { self[_TabViewPagedKey.self] }
        set { self[_TabViewPagedKey.self] = newValue }
    }
}

/// Views shown one at a time, chosen with a tab bar or, in the page style, by swiping.
public struct TabView<SelectionValue: Hashable, Content: View>: View, _PrimitiveView {
    let selection: Binding<SelectionValue>?
    let content: Content
    public typealias Body = Never
    func _makeNode() -> ViewNode { TabViewNode() }

    public init(selection: Binding<SelectionValue>?, @ViewBuilder content: () -> Content) {
        self.selection = selection
        self.content = content()
    }

    public init(@ViewBuilder content: () -> Content) where SelectionValue == Int {
        selection = nil
        self.content = content()
    }
}

protocol _TabViewProtocol {
    var anyContent: any View { get }
    var selectedTag: AnyHashable? { get }
    func select(_ tag: AnyHashable?)
}

extension TabView: _TabViewProtocol {
    var anyContent: any View { content }
    var selectedTag: AnyHashable? { selection.map { AnyHashable($0.wrappedValue) } }
    func select(_ tag: AnyHashable?) {
        guard let selection, let value = tag?.base as? SelectionValue, value != selection.wrappedValue else { return }
        selection.wrappedValue = value
    }
}

@MainActor final class _TabPageController: UIViewController {
    override func loadView() { view = _SwiftUIContainerView() }
}

/// The pages of a paged tab view, in a scroll view that pages.
@MainActor final class _PagingScrollView: UIScrollView, UIScrollViewDelegate {
    var onPageChange: ((Int) -> Void)?
    private(set) var page = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isPagingEnabled = true
        showsHorizontalScrollIndicator = false
        delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(page: Int) {
        self.page = page
        let x = CGFloat(page) * bounds.width
        if contentOffset.x != x { contentOffset = CGPoint(x: x, y: 0) }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard bounds.width > 0 else { return }
        let page = Int((contentOffset.x / bounds.width).rounded())
        if page != self.page {
            self.page = page
            onPageChange?(page)
        }
    }
}

@MainActor final class TabViewNode: SingleChildNode {
    private var tabView: (any _TabViewProtocol)?
    private var tabController: UITabBarController?
    private var pages: [_TabPageController] = []
    private var pagingView: _PagingScrollView?
    private var selectedIndex = 0

    private let delegate = _TabDelegate()
    /// The `tabViewBottomAccessory` content, shown in the tab bar controller's bottom accessory.
    private var accessory: ViewNode?
    private var accessoryView: _SwiftUIContainerView?
    private var lastContentEnvironment: EnvironmentValues?

    private var items: [ViewNode] { child?.layoutItems ?? [] }

    override var children: [ViewNode] { (child.map { [$0] } ?? []) + (accessory.map { [$0] } ?? []) }

    override func update(_ view: any View) {
        let tabView = view as! any _TabViewProtocol
        self.tabView = tabView
        // The accessory is this tab view's, not the ones inside.
        var contentEnvironment = environment
        let accessoryContent = environment._tabViewBottomAccessory
        if accessoryContent != nil { contentEnvironment._tabViewBottomAccessory = nil }
        if let last = lastContentEnvironment, last.hasSameValues(as: contentEnvironment) { contentEnvironment = last }
        lastContentEnvironment = contentEnvironment
        child = reconcile(child, with: tabView.anyContent, environment: contentEnvironment)
        if let accessoryContent, accessoryContent.isEnabled, !environment.tabViewIsPaged {
            var accessoryEnvironment = contentEnvironment
            accessoryEnvironment[_TabViewBottomAccessoryPlacementKey.self] = .expanded
            accessory = reconcile(accessory, with: accessoryContent.content, environment: accessoryEnvironment)
        } else if let accessory {
            accessory.unmount()
            self.accessory = nil
        }
        let items = self.items
        if let tag = tabView.selectedTag, let index = items.firstIndex(where: { $0.tag == tag }) {
            selectedIndex = index
        }
        selectedIndex = min(selectedIndex, max(0, items.count - 1))
        if environment.tabViewIsPaged {
            updatePaging(items)
        } else {
            updateTabs(items)
        }
    }

    private func updatePaging(_ items: [ViewNode]) {
        if pagingView == nil {
            let view = _PagingScrollView()
            view.onPageChange = { [weak self] page in
                guard let self, page < self.items.count else { return }
                self.selectedIndex = page
                self.tabView?.select(self.items[page].tag)
            }
            pagingView = view
        }
    }

    private func updateTabs(_ items: [ViewNode]) {
        if tabController == nil {
            let controller = UITabBarController()
            delegate.node = self
            controller.delegate = delegate
            tabController = controller
        }
        guard let tabController else { return }
        while pages.count < items.count { pages.append(_TabPageController()) }
        if pages.count > items.count { pages.removeLast(pages.count - items.count) }
        for (page, item) in zip(pages, items) {
            let label = item.layoutValue(ObjectIdentifier(_TabItemKey.self)) as? (any View)
            let title = label.flatMap { ViewInspection.text(in: $0, environment: environment) }
            let image = label.flatMap { ViewInspection.image(in: $0, environment: environment) }
            if page.tabBarItem.title != title { page.tabBarItem.title = title }
            if page.tabBarItem.image !== image { page.tabBarItem.image = image }
            let badge = (item.layoutValue(ObjectIdentifier(_BadgeKey.self)) as? String?) ?? nil
            if page.tabBarItem.badgeValue != badge { page.tabBarItem.badgeValue = badge }
            let metadata = item.tabMetadata ?? _TabMetadata()
            if page.tabBarItem.isEnabled == metadata.isDisabled { page.tabBarItem.isEnabled = !metadata.isDisabled }
            if page.tabBarItem.accessibilityLabel != metadata.accessibilityLabel { page.tabBarItem.accessibilityLabel = metadata.accessibilityLabel }
            if page.tabBarItem.accessibilityIdentifier != metadata.accessibilityIdentifier {
                page.tabBarItem.accessibilityIdentifier = metadata.accessibilityIdentifier
            }
            if page.tabBarItem.accessibilityHint != metadata.accessibilityHint { page.tabBarItem.accessibilityHint = metadata.accessibilityHint }
            if page.tabBarItem.accessibilityValue != metadata.accessibilityValue { page.tabBarItem.accessibilityValue = metadata.accessibilityValue }
        }
        let current = tabController.viewControllers ?? []
        if current.count != pages.count || zip(current, pages).contains(where: { $0 !== $1 }) {
            tabController.setViewControllers(pages, animated: false)
        }
        if tabController.selectedIndex != selectedIndex, selectedIndex < pages.count { tabController.selectedIndex = selectedIndex }
        if accessory != nil {
            let view = accessoryView ?? _SwiftUIContainerView()
            accessoryView = view
            if tabController.bottomAccessory?.contentView !== view { tabController.bottomAccessory = UITabAccessory(contentView: view) }
        } else if tabController.bottomAccessory != nil, tabController.bottomAccessory?.contentView === accessoryView {
            tabController.bottomAccessory = nil
        }
    }

    func didSelect(_ viewController: UIViewController) {
        guard let index = pages.firstIndex(where: { $0 === viewController }) else { return }
        selectedIndex = index
        let items = self.items
        if index < items.count { tabView?.select(items[index].tag) }
        host?.view?.setNeedsLayout()
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        if environment.tabViewIsPaged, proposal.height == nil {
            // A paged tab view in a scroll view is as tall as its tallest page.
            let width = proposal.width ?? 320
            let height = items.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
            return CGSize(width: width, height: height)
        }
        return proposal.replacingUnspecifiedDimensions()
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        let items = self.items
        if environment.tabViewIsPaged, let pagingView {
            attach(pagingView, to: container, rect: rect)
            let size = rect.size
            pagingView.contentSize = CGSize(width: size.width * CGFloat(items.count), height: size.height)
            host?.resetCursor(for: pagingView)
            for (index, item) in items.enumerated() {
                let page = ProposedViewSize(size)
                let fitted = item.sizeThatFits(page)
                let origin = CGPoint(x: CGFloat(index) * size.width + (size.width - fitted.width) / 2, y: (size.height - fitted.height) / 2)
                item.place(in: CGRect(origin: origin, size: fitted), proposal: page, container: pagingView)
            }
            if !pagingView.isDragging, !pagingView.isDecelerating { pagingView.show(page: selectedIndex) }
            return
        }
        guard let tabController else { return }
        if tabController.parent == nil, let parent = viewController {
            parent.addChild(tabController)
            attach(tabController.view, to: container, rect: rect)
            tabController.didMove(toParent: parent)
        } else {
            attach(tabController.view, to: container, rect: rect)
        }
        tabController.view.layoutIfNeeded()
        let barTop = tabController.tabBar.isHidden ? rect.height : tabController.tabBar.frame.minY
        let content = CGRect(x: 0, y: 0, width: rect.width, height: max(0, barTop))
        for (page, item) in zip(pages, items) {
            host?.resetCursor(for: page.view)
            let proposal = ProposedViewSize(content.size)
            let fitted = item.sizeThatFits(proposal)
            let origin = CGPoint(x: (content.width - fitted.width) / 2, y: (content.height - fitted.height) / 2)
            item.place(in: CGRect(origin: origin, size: fitted), proposal: proposal, container: page.view)
        }
        if let accessory, let accessoryView {
            host?.resetCursor(for: accessoryView)
            let size = accessoryView.bounds.size
            let proposal = ProposedViewSize(size)
            let fitted = accessory.sizeThatFits(proposal)
            let origin = CGPoint(x: (size.width - fitted.width) / 2, y: (size.height - fitted.height) / 2)
            accessory.place(in: CGRect(origin: origin, size: fitted), proposal: proposal, container: accessoryView)
        }
    }

    override func removeViews() {
        pagingView?.removeFromSuperview()
        if let tabController {
            tabController.willMove(toParent: nil)
            tabController.view.removeFromSuperview()
            tabController.removeFromParent()
        }
    }

    override func appendLayoutItems(to items: inout [ViewNode]) { items.append(self) }
}

@MainActor final class _TabDelegate: NSObject, UITabBarControllerDelegate {
    weak var node: TabViewNode?
    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        node?.didSelect(viewController)
    }
}
