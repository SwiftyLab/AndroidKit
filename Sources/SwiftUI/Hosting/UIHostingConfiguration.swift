// UIHostingConfiguration: SwiftUI content in collection and table view cells.
import UIKit

/// A cell content configuration that shows SwiftUI content, with margins and an optional background.
public struct UIHostingConfiguration<Content: View, Background: View>: UIContentConfiguration {
    let content: Content
    let background: Background
    var margins = EdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16)
    var minWidth: CGFloat?
    var minHeight: CGFloat?

    public init(@ViewBuilder content: () -> Content) where Background == EmptyView {
        self.content = content()
        background = EmptyView()
    }

    init(content: Content, background: Background, margins: EdgeInsets, minWidth: CGFloat?, minHeight: CGFloat?) {
        self.content = content
        self.background = background
        self.margins = margins
        self.minWidth = minWidth
        self.minHeight = minHeight
    }

    /// The same content with `background` behind it, filling the cell.
    public func background<B: View>(@ViewBuilder content: () -> B) -> UIHostingConfiguration<Content, B> {
        UIHostingConfiguration<Content, B>(content: self.content, background: content(), margins: margins, minWidth: minWidth, minHeight: minHeight)
    }

    public func background<S: ShapeStyle>(_ style: S) -> UIHostingConfiguration<Content, _ShapeView<Rectangle, S>> {
        UIHostingConfiguration<Content, _ShapeView<Rectangle, S>>(content: content, background: Rectangle().fill(style), margins: margins,
                                                                 minWidth: minWidth, minHeight: minHeight)
    }

    /// The space between the cell's edges and the content.
    public func margins(_ edges: Edge.Set = .all, _ length: CGFloat) -> Self {
        margins(edges, EdgeInsets(top: length, leading: length, bottom: length, trailing: length))
    }

    public func margins(_ edges: Edge.Set = .all, _ insets: EdgeInsets) -> Self {
        var copy = self
        if edges.contains(.top) { copy.margins.top = insets.top }
        if edges.contains(.leading) { copy.margins.leading = insets.leading }
        if edges.contains(.bottom) { copy.margins.bottom = insets.bottom }
        if edges.contains(.trailing) { copy.margins.trailing = insets.trailing }
        return copy
    }

    /// The smallest size the cell is.
    public func minSize(width: CGFloat? = nil, height: CGFloat? = nil) -> Self {
        var copy = self
        copy.minWidth = width
        copy.minHeight = height
        return copy
    }

    public func makeContentView() -> any UIView & UIContentView { _UIHostingContentView(configuration: self) }

    public func updated(for state: any UIConfigurationState) -> Self { self }

    var rootView: AnyView {
        AnyView(content
            .padding(margins)
            .frame(minWidth: minWidth, maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .background(background))
    }
}

/// A cell's content view showing a hosting configuration.
@MainActor final class _UIHostingContentView: UIView, UIContentView {
    private let hostingView: _UIHostingView<AnyView>
    private var current: any UIContentConfiguration

    init<C: View, B: View>(configuration: UIHostingConfiguration<C, B>) {
        current = configuration
        hostingView = _UIHostingView(rootView: configuration.rootView)
        super.init(frame: .zero)
        addSubview(hostingView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var configuration: any UIContentConfiguration {
        get { current }
        set {
            current = newValue
            if let root = (newValue as? any _HostingConfigurationProtocol)?.anyRootView {
                hostingView.rootView = root
                setNeedsLayout()
            }
        }
    }

    func supports(_ configuration: any UIContentConfiguration) -> Bool { configuration is any _HostingConfigurationProtocol }

    override func layoutSubviews() {
        super.layoutSubviews()
        hostingView.frame = bounds
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize { hostingView.sizeThatFits(size) }

    override var intrinsicContentSize: CGSize { hostingView.sizeThatFits(.zero) }

    override func systemLayoutSizeFitting(_ targetSize: CGSize) -> CGSize { hostingView.sizeThatFits(targetSize) }
}

protocol _HostingConfigurationProtocol {
    @MainActor var anyRootView: AnyView { get }
}

extension UIHostingConfiguration: _HostingConfigurationProtocol {
    var anyRootView: AnyView { rootView }
}
