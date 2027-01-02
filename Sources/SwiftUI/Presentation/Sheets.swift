// sheet, fullScreenCover and popover: hosting controllers presented from the controller the view is in, with the
// binding reset when they're dismissed.
import UIKit

struct _PresentationModifier: ViewModifier, _PrimitiveModifier {
    enum Style { case sheet, fullScreen, popover }
    let isPresented: Binding<Bool>
    let style: Style
    let onDismiss: (() -> Void)?
    /// For `item:` presentations, the item's id: a new id replaces the presented content with new content.
    var itemID: AnyHashable? = nil
    let content: @MainActor () -> AnyView
    typealias Body = Never
    func makeNode() -> ViewNode { PresentationNode() }
}

/// The controller to present from: the one `node` is in, or what it already presents on top.
@MainActor func presentingController(for node: ViewNode) -> UIViewController? {
    var controller = node.viewController ?? node.host?.view?.window?.rootViewController
    while let presented = controller?.presentedViewController, !presented.isBeingDismissed { controller = presented }
    return controller
}

@MainActor final class PresentationNode: ModifierNode<_PresentationModifier> {
    override var isTransparent: Bool { true }
    private var presented: UIHostingController<AnyView>?
    private var presentedID: AnyHashable?

    private var presentedEnvironment: EnvironmentValues {
        var environment = environment
        environment.navigationContext = nil
        return environment
    }

    override func didUpdateContent() {
        let wanted = modifier.isPresented.wrappedValue
        if let presented, wanted, presentedID == modifier.itemID {
            presented.rootView = modifier.content()
            presented.setInheritedEnvironment(presentedEnvironment)
            return
        }
        host?.afterLayout { [weak self] in self?.apply() }
    }

    private func apply() {
        guard isMounted else { return }
        let wanted = modifier.isPresented.wrappedValue
        if wanted, let presented, presentedID != modifier.itemID {
            // Another item: dismiss the content for the last one, then present the new one, with new state.
            self.presented = nil
            presented.onRemoval = nil
            presented.dismiss(animated: true) { [weak self] in
                guard let self else { return }
                self.modifier.onDismiss?()
                self.apply()
            }
        } else if wanted, presented == nil {
            guard let presenter = presentingController(for: self) else { return }
            let controller = UIHostingController(rootView: modifier.content())
            controller.inheritedEnvironment = presentedEnvironment
            switch modifier.style {
            case .sheet: controller.modalPresentationStyle = .pageSheet
            case .fullScreen: controller.modalPresentationStyle = .fullScreen
            case .popover: controller.modalPresentationStyle = .formSheet
            }
            controller.onRemoval = { [weak self, weak controller] in
                guard let self, let controller, self.presented === controller else { return }
                self.presented = nil
                if self.modifier.isPresented.wrappedValue { self.modifier.isPresented.wrappedValue = false }
                self.modifier.onDismiss?()
            }
            presented = controller
            presentedID = modifier.itemID
            presenter.present(controller, animated: true)
        } else if !wanted, let presented {
            self.presented = nil
            presented.dismiss(animated: true) { [weak self] in self?.modifier.onDismiss?() }
        }
    }

    override func didUnmount() {
        if let presented, presented.presentingViewController != nil {
            self.presented = nil
            presented.dismiss(animated: false)
        }
    }
}

extension View {
    /// Presents `content` in a sheet while `isPresented` is true.
    public func sheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(_PresentationModifier(isPresented: isPresented, style: .sheet, onDismiss: onDismiss) { AnyView(content()) })
    }

    /// Presents `content` for the item in a sheet while the item isn't nil.
    public func sheet<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        modifier(_PresentationModifier(isPresented: _presence(item), style: .sheet, onDismiss: onDismiss, itemID: item.wrappedValue.map { AnyHashable($0.id) }) {
            item.wrappedValue.map { AnyView(content($0)) } ?? AnyView(EmptyView())
        })
    }

    /// Presents `content` over the whole screen while `isPresented` is true.
    public func fullScreenCover<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(_PresentationModifier(isPresented: isPresented, style: .fullScreen, onDismiss: onDismiss) { AnyView(content()) })
    }

    public func fullScreenCover<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        modifier(_PresentationModifier(isPresented: _presence(item), style: .fullScreen, onDismiss: onDismiss, itemID: item.wrappedValue.map { AnyHashable($0.id) }) {
            item.wrappedValue.map { AnyView(content($0)) } ?? AnyView(EmptyView())
        })
    }

    /// Presents `content` in a popover; on phones, and in AndroidKit, that's a sheet.
    public func popover<Content: View>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(_PresentationModifier(isPresented: isPresented, style: .popover, onDismiss: nil) { AnyView(content()) })
    }

    public func popover<Item: Identifiable, Content: View>(item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        modifier(_PresentationModifier(isPresented: _presence(item), style: .popover, onDismiss: nil, itemID: item.wrappedValue.map { AnyHashable($0.id) }) {
            item.wrappedValue.map { AnyView(content($0)) } ?? AnyView(EmptyView())
        })
    }
}

/// True while `item` isn't nil; setting false sets it to nil.
func _presence<T>(_ item: Binding<T?>) -> Binding<Bool> {
    Binding<Bool>(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
}

public enum PopoverAttachmentAnchor {
    case rect(Anchor<CGRect>.Source)
    case point(UnitPoint)
}

// MARK: Sheet settings

/// A height a sheet rests at.
public struct PresentationDetent: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case medium, large, fraction(CGFloat), height(CGFloat), custom(_CustomDetentBox) }
    let kind: Kind
    public static let medium = PresentationDetent(kind: .medium)
    public static let large = PresentationDetent(kind: .large)
    public static func fraction(_ fraction: CGFloat) -> PresentationDetent { PresentationDetent(kind: .fraction(fraction)) }
    public static func height(_ height: CGFloat) -> PresentationDetent { PresentationDetent(kind: .height(height)) }

    @MainActor var uiDetent: UISheetPresentationController.Detent {
        switch kind {
        case .medium: return .medium()
        case .large: return .large()
        case .fraction(let fraction):
            return .custom(identifier: .init(rawValue: "fraction.\(fraction)")) { $0.maximumDetentValue * fraction }
        case .height(let height):
            return .custom(identifier: .init(rawValue: "height.\(height)")) { _ in height }
        case .custom(let box):
            return .custom(identifier: .init(rawValue: "custom.\(box.name)")) { box.height($0.maximumDetentValue) }
        }
    }
}

public enum PresentationAdaptation: Sendable { case automatic, none, popover, sheet, fullScreenCover }

public struct PresentationBackgroundInteraction: Sendable {
    let raw: Int
    /// For `enabled(upThrough:)`: the largest detent at which what's behind the sheet takes touches.
    var detent: PresentationDetent? = nil
    public static let automatic = PresentationBackgroundInteraction(raw: 0)
    public static let enabled = PresentationBackgroundInteraction(raw: 1)
    public static let disabled = PresentationBackgroundInteraction(raw: 2)
    public static func enabled(upThrough detent: PresentationDetent) -> PresentationBackgroundInteraction {
        PresentationBackgroundInteraction(raw: 1, detent: detent)
    }
}

public struct PresentationContentInteraction: Sendable {
    let raw: Int
    public static let automatic = PresentationContentInteraction(raw: 0)
    public static let resizes = PresentationContentInteraction(raw: 1)
    public static let scrolls = PresentationContentInteraction(raw: 2)
}

extension View {
    /// The heights the sheet this view is in rests at.
    public func presentationDetents(_ detents: Set<PresentationDetent>) -> some View {
        let ordered = detents.sorted { $0.order < $1.order }
        return _navigationItem { controller in
            guard let sheet = controller.sheetPresentationController else { return }
            sheet.detents = ordered.map(\.uiDetent)
        }
    }

    public func presentationDetents(_ detents: Set<PresentationDetent>, selection: Binding<PresentationDetent>) -> some View {
        let selected = selection.wrappedValue
        return presentationDetents(detents)._navigationItem { controller in
            controller.sheetPresentationController?.selectedDetentIdentifier = selected.uiDetent.identifier
        }
    }

    /// Whether the sheet this view is in shows a grabber.
    public func presentationDragIndicator(_ visibility: Visibility) -> some View {
        _navigationItem { $0.sheetPresentationController?.prefersGrabberVisible = visibility == .visible }
    }

    public func presentationCornerRadius(_ cornerRadius: CGFloat?) -> some View {
        _navigationItem { $0.sheetPresentationController?.preferredCornerRadius = cornerRadius }
    }

    /// Stops the sheet this view is in from being swiped away.
    public func interactiveDismissDisabled(_ isDisabled: Bool = true) -> some View {
        _navigationItem { $0.isModalInPresentation = isDisabled }
    }

    /// The background of the sheet this view is in: a color, or any other style (a material, a gradient) filling it.
    public func presentationBackground<S: ShapeStyle>(_ style: S) -> some View {
        environmentReader { environment in
            if let color = (style as? Color)?.resolved(in: environment) {
                _navigationItem { controller in
                    _PresentationBackgroundView.remove(from: controller)
                    controller.view.backgroundColor = color
                }
            } else {
                presentationBackground { Rectangle().fill(AnyShapeStyle(style)) }
            }
        }
    }

    /// The background of the sheet this view is in: `content`, filling the sheet behind this view, placed by
    /// `alignment`.
    public func presentationBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
        let background = AnyView(content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment))
        return environmentReader { environment in
            _navigationItem { controller in
                _PresentationBackgroundView.install(AnyView(background.environment(\.self, environment)), in: controller)
            }
        }
    }

    /// Whether what's behind the sheet this view is in takes touches: `.enabled` leaves it undimmed and usable at
    /// every detent, `.enabled(upThrough:)` up to that detent, as on iOS.
    public func presentationBackgroundInteraction(_ interaction: PresentationBackgroundInteraction) -> some View {
        _navigationItem { controller in
            guard let sheet = controller.sheetPresentationController else { return }
            switch interaction.raw {
            case 1: sheet.largestUndimmedDetentIdentifier = (interaction.detent?.uiDetent ?? sheet.detents.last)?.identifier
            case 2: sheet.largestUndimmedDetentIdentifier = nil
            default: break
            }
        }
    }

    /// How big the sheet this view is in is on a wide screen. Android's sheets always span the width of a phone, as
    /// sheets in a compact width do on iOS, and AndroidKit's span it on tablets too: their height comes from
    /// `presentationDetents`.
    public func presentationSizing(_ sizing: some PresentationSizing) -> some View { self }
    /// Whether scrolling the sheet's content first resizes the sheet (`.resizes`, the default) or scrolls it.
    public func presentationContentInteraction(_ behavior: PresentationContentInteraction) -> some View {
        _navigationItem { $0.sheetPresentationController?.prefersScrollingExpandsWhenScrolledToEdge = behavior.raw != 2 }
    }
    public func presentationCompactAdaptation(_ adaptation: PresentationAdaptation) -> some View { self }
    public func presentationCompactAdaptation(horizontal: PresentationAdaptation, vertical: PresentationAdaptation) -> some View { self }

    /// Applies `transform` with the environment this view gets.
    nonisolated func environmentReader<V: View>(@ViewBuilder _ transform: @escaping (EnvironmentValues) -> V) -> some View {
        _EnvironmentReader(transform: transform)
    }
}

struct _EnvironmentReader<Content: View>: View {
    let transform: (EnvironmentValues) -> Content
    @Environment(\.self) private var environment
    var body: some View { transform(environment) }
}

extension PresentationDetent {
    var order: CGFloat {
        switch kind {
        case .medium: 0.5
        case .large: 1
        case .fraction(let fraction): fraction
        case .height(let height): height / 10_000
        case .custom: 0.75
        }
    }
}

// MARK: Presentation sizing

/// Decides the size of a presented sheet from its content's.
public protocol PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize
}

/// The content of a presentation, for measuring it.
public struct PresentationSizingRoot {
    let measure: (ProposedViewSize) -> CGSize
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { measure(proposal) }
}

/// Where a presentation is shown.
public struct PresentationSizingContext {}

/// The system's choice: a form sheet's size.
public struct AutomaticPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { .unspecified }
}

/// A form-sized sheet.
public struct FormPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { .unspecified }
}

/// A page-sized sheet.
public struct PagePresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { .unspecified }
}

/// A sheet the size of its content.
public struct FittedPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(root.sizeThatFits(.unspecified))
    }
}

/// A sizing that fits its content or keeps a size it grew to: AndroidKit uses the sizing it's made from.
public struct _ModifiedPresentationSizing<Base: PresentationSizing>: PresentationSizing {
    let base: Base
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        base.proposedSize(for: root, context: context)
    }
}

extension PresentationSizing {
    /// The sizing, never shrinking along the axes given.
    public func sticky(horizontal: Bool = false, vertical: Bool = false) -> some PresentationSizing { _ModifiedPresentationSizing(base: self) }

    /// The sizing, fitting the content along the axes given.
    public func fitted(horizontal: Bool, vertical: Bool) -> some PresentationSizing { _ModifiedPresentationSizing(base: self) }
}

extension PresentationSizing where Self == AutomaticPresentationSizing {
    public static var automatic: AutomaticPresentationSizing { .init() }
}

extension PresentationSizing where Self == FormPresentationSizing {
    public static var form: FormPresentationSizing { .init() }
}

extension PresentationSizing where Self == PagePresentationSizing {
    public static var page: PagePresentationSizing { .init() }
}

extension PresentationSizing where Self == FittedPresentationSizing {
    public static var fitted: FittedPresentationSizing { .init() }
}

/// The view behind a sheet's content that `presentationBackground` shows.
@MainActor final class _PresentationBackgroundView: UIView {
    let hosting: _UIHostingView<AnyView>

    init(_ content: AnyView) {
        hosting = _UIHostingView(rootView: content)
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        hosting.backgroundColor = .clear
        hosting.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(hosting)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    static func install(_ content: AnyView, in controller: UIViewController) {
        guard let view = controller.viewIfLoaded else { return }
        let background = view.subviews.compactMap { $0 as? _PresentationBackgroundView }.first ?? {
            let made = _PresentationBackgroundView(content)
            made.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.insertSubview(made, at: 0)
            return made
        }()
        if view.subviews.first !== background { view.insertSubview(background, at: 0) }
        background.frame = view.bounds
        background.hosting.frame = background.bounds
        background.hosting.rootView = content
        view.backgroundColor = .clear
    }

    static func remove(from controller: UIViewController) {
        controller.viewIfLoaded?.subviews.compactMap { $0 as? _PresentationBackgroundView }.forEach { $0.removeFromSuperview() }
    }
}
