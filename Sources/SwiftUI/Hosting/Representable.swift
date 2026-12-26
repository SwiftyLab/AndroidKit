// UIViewRepresentable and UIViewControllerRepresentable: UIKit views and view controllers inside SwiftUI.
import UIKit

/// A UIKit view shown in SwiftUI: you make it, update it when the view changes, and optionally coordinate it.
@MainActor @preconcurrency
public protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = UIViewRepresentableContext<Self>

    func makeUIView(context: Self.Context) -> Self.UIViewType
    func updateUIView(_ uiView: Self.UIViewType, context: Self.Context)
    static func dismantleUIView(_ uiView: Self.UIViewType, coordinator: Self.Coordinator)
    func makeCoordinator() -> Self.Coordinator
    /// The view's size for `proposal`, or nil for one from its intrinsic content size.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Self.UIViewType, context: Self.Context) -> CGSize?
}

extension UIViewRepresentable {
    public static func dismantleUIView(_ uiView: Self.UIViewType, coordinator: Self.Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: Self.UIViewType, context: Self.Context) -> CGSize? { nil }
}

extension UIViewRepresentable where Coordinator == Void {
    public func makeCoordinator() -> Coordinator { () }
}

/// What a representable gets when it's made and updated.
@preconcurrency @MainActor public struct UIViewRepresentableContext<Representable: UIViewRepresentable> {
    public let coordinator: Representable.Coordinator
    public var transaction: Transaction
    public var environment: EnvironmentValues
}

/// A UIKit view controller shown in SwiftUI, as a child of the hosting controller.
@MainActor @preconcurrency
public protocol UIViewControllerRepresentable: View where Body == Never {
    associatedtype UIViewControllerType: UIViewController
    associatedtype Coordinator = Void
    typealias Context = UIViewControllerRepresentableContext<Self>

    func makeUIViewController(context: Self.Context) -> Self.UIViewControllerType
    func updateUIViewController(_ uiViewController: Self.UIViewControllerType, context: Self.Context)
    static func dismantleUIViewController(_ uiViewController: Self.UIViewControllerType, coordinator: Self.Coordinator)
    func makeCoordinator() -> Self.Coordinator
    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: Self.UIViewControllerType, context: Self.Context) -> CGSize?
}

extension UIViewControllerRepresentable {
    public static func dismantleUIViewController(_ uiViewController: Self.UIViewControllerType, coordinator: Self.Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: Self.UIViewControllerType, context: Self.Context) -> CGSize? { nil }
}

extension UIViewControllerRepresentable where Coordinator == Void {
    public func makeCoordinator() -> Coordinator { () }
}

/// What a view controller representable gets when it's made and updated.
@preconcurrency @MainActor public struct UIViewControllerRepresentableContext<Representable: UIViewControllerRepresentable> {
    public let coordinator: Representable.Coordinator
    public var transaction: Transaction
    public var environment: EnvironmentValues
}

extension UIViewRepresentable {
    func _makeRepresentableNode() -> ViewNode { UIViewRepresentableNode<Self>() }
}

extension UIViewControllerRepresentable {
    func _makeRepresentableNode() -> ViewNode { UIViewControllerRepresentableNode<Self>() }
}

/// A size from a UIKit view's intrinsic content size, taking the proposal where it has none.
@MainActor func intrinsicSize(of view: UIView, _ proposal: ProposedViewSize) -> CGSize {
    let intrinsic = view.intrinsicContentSize
    func dimension(_ value: CGFloat, _ proposed: CGFloat?) -> CGFloat {
        if value >= 0 { return value }
        guard let proposed, proposed.isFinite else { return 10 }
        return proposed
    }
    return CGSize(width: dimension(intrinsic.width, proposal.width), height: dimension(intrinsic.height, proposal.height))
}

@MainActor final class UIViewRepresentableNode<R: UIViewRepresentable>: ViewNode {
    private var representable: R?
    private var uiView: R.UIViewType?
    private var coordinator: R.Coordinator?

    private var context: R.Context {
        UIViewRepresentableContext(coordinator: coordinator!, transaction: Transaction(), environment: environment)
    }

    override func update(_ view: any View) {
        let representable = view as! R
        self.representable = representable
        DynamicProperties.install(representable, in: self)
        if coordinator == nil { coordinator = representable.makeCoordinator() }
        if uiView == nil { uiView = representable.makeUIView(context: context) }
        representable.updateUIView(uiView!, context: context)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        guard let representable, let uiView else { return .zero }
        return representable.sizeThatFits(proposal, uiView: uiView, context: context) ?? intrinsicSize(of: uiView, proposal)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let uiView else { return }
        attach(uiView, to: container, rect: rect)
    }

    override func removeViews() { uiView?.removeFromSuperview() }

    override func didUnmount() {
        if let uiView, let coordinator { R.dismantleUIView(uiView, coordinator: coordinator) }
    }
}

@MainActor final class UIViewControllerRepresentableNode<R: UIViewControllerRepresentable>: ViewNode {
    private var representable: R?
    private var controller: R.UIViewControllerType?
    private var coordinator: R.Coordinator?

    private var context: R.Context {
        UIViewControllerRepresentableContext(coordinator: coordinator!, transaction: Transaction(), environment: environment)
    }

    override func update(_ view: any View) {
        let representable = view as! R
        self.representable = representable
        DynamicProperties.install(representable, in: self)
        if coordinator == nil { coordinator = representable.makeCoordinator() }
        if controller == nil { controller = representable.makeUIViewController(context: context) }
        representable.updateUIViewController(controller!, context: context)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        guard let representable, let controller else { return .zero }
        if let size = representable.sizeThatFits(proposal, uiViewController: controller, context: context) { return size }
        let preferred = controller.preferredContentSize
        if preferred.width > 0 || preferred.height > 0 {
            return CGSize(width: preferred.width > 0 ? preferred.width : proposal.width ?? 10,
                          height: preferred.height > 0 ? preferred.height : proposal.height ?? 10)
        }
        return proposal.replacingUnspecifiedDimensions()
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        guard let controller else { return }
        if controller.parent == nil, let parent = viewController {
            parent.addChild(controller)
            attach(controller.view, to: container, rect: rect)
            controller.didMove(toParent: parent)
        } else {
            attach(controller.view, to: container, rect: rect)
        }
    }

    override func removeViews() {
        guard let controller else { return }
        controller.willMove(toParent: nil)
        controller.view.removeFromSuperview()
        controller.removeFromParent()
    }

    override func didUnmount() {
        if let controller, let coordinator { R.dismantleUIViewController(controller, coordinator: coordinator) }
    }
}
