// Drag and drop inside the app, through UIKit's drag and drop interactions on the view's wrapper.
import UIKit
import UniformTypeIdentifiers

/// What a drop does with the dragged data.
public enum DropOperation: Sendable, Hashable {
    case cancel, forbidden, copy, move

    /// A set of drop operations.
    public struct Set: OptionSet, Sendable, Hashable, CustomStringConvertible {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let cancel = Set(rawValue: 1 << 0)
        public static let forbidden = Set(rawValue: 1 << 1)
        public static let copy = Set(rawValue: 1 << 2)
        public static let move = Set(rawValue: 1 << 3)

        public var description: String {
            let names = [(Set.cancel, "cancel"), (.forbidden, "forbidden"), (.copy, "copy"), (.move, "move")]
            return "[" + names.filter { contains($0.0) }.map(\.1).joined(separator: ", ") + "]"
        }
    }

    var uiOperation: UIDropOperation {
        switch self {
        case .cancel: .cancel
        case .forbidden: .forbidden
        case .copy: .copy
        case .move: .move
        }
    }
}

/// How a drop target would handle the drop where it is now.
public struct DropProposal: Sendable, CustomDebugStringConvertible {
    public let operation: DropOperation
    public let operationOutsideApplication: DropOperation?

    public init(operation: DropOperation) {
        self.operation = operation
        operationOutsideApplication = nil
    }

    public init(withinApplication: DropOperation, outsideApplication: DropOperation) {
        operation = withinApplication
        operationOutsideApplication = outsideApplication
    }

    public var debugDescription: String { "DropProposal(operation: \(operation))" }
}

/// The state of a drop over a view.
@MainActor public struct DropInfo {
    /// Where the drop is, in the view's coordinates.
    public let location: CGPoint
    let providers: [NSItemProvider]

    init(location: CGPoint, providers: [NSItemProvider]) {
        self.location = location
        self.providers = providers
    }

    /// Whether some item has data of one of `contentTypes`.
    public func hasItemsConforming(to contentTypes: [UTType]) -> Bool { !itemProviders(for: contentTypes).isEmpty }

    @available(*, deprecated, message: "Provide `UTType`s as the `types` instead.")
    public func hasItemsConforming(to types: [String]) -> Bool { hasItemsConforming(to: types.compactMap { UTType($0) }) }

    /// The items with data of one of `contentTypes`.
    public func itemProviders(for contentTypes: [UTType]) -> [NSItemProvider] {
        providers.filter { provider in contentTypes.contains { type in provider.registeredContentTypes.contains { $0.conforms(to: type) } } }
    }

    @available(*, deprecated, message: "Provide `UTType`s as the `types` instead.")
    public func itemProviders(for types: [String]) -> [NSItemProvider] { itemProviders(for: types.compactMap { UTType($0) }) }
}

/// Handles drops on a view.
@MainActor @preconcurrency
public protocol DropDelegate {
    func validateDrop(info: DropInfo) -> Bool
    func performDrop(info: DropInfo) -> Bool
    func dropEntered(info: DropInfo)
    func dropUpdated(info: DropInfo) -> DropProposal?
    func dropExited(info: DropInfo)
}

extension DropDelegate {
    public func validateDrop(info: DropInfo) -> Bool { true }
    public func dropEntered(info: DropInfo) {}
    public func dropUpdated(info: DropInfo) -> DropProposal? { nil }
    public func dropExited(info: DropInfo) {}
}

// MARK: - Drop

struct _DropModifier: ViewModifier, _PrimitiveModifier {
    let types: [UTType]
    let delegate: any DropDelegate
    typealias Body = Never
    func makeNode() -> ViewNode { DropNode() }
}

/// A drop delegate made from closures, for `onDrop(of:isTargeted:perform:)` and `dropDestination`.
struct _ClosureDropDelegate: DropDelegate {
    let isTargeted: Binding<Bool>?
    let targeted: ((Bool) -> Void)?
    let perform: @MainActor (DropInfo) -> Bool

    func dropEntered(info: DropInfo) {
        isTargeted?.wrappedValue = true
        targeted?(true)
    }

    func dropExited(info: DropInfo) {
        isTargeted?.wrappedValue = false
        targeted?(false)
    }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted?.wrappedValue = false
        targeted?(false)
        return perform(info)
    }
}

@MainActor final class DropNode: EffectNode<_DropModifier> {
    private var interaction: UIDropInteraction?
    private lazy var coordinator = _DropCoordinator(node: self)

    override func didUpdateContent() {
        if interaction == nil {
            let interaction = UIDropInteraction(delegate: coordinator)
            // A drag finds its target by hit testing, which a wrapper without gestures lets through.
            wrapper.catchesTouches = true
            wrapper.addInteraction(interaction)
            self.interaction = interaction
        }
    }
}

@MainActor final class _DropCoordinator: NSObject, UIDropInteractionDelegate {
    unowned let node: DropNode
    init(node: DropNode) { self.node = node }

    private var modifier: _DropModifier { node.modifier }

    private func info(_ session: any UIDropSession) -> DropInfo {
        DropInfo(location: session.location(in: node.wrapper), providers: session.items.map(\.itemProvider))
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
        let info = info(session)
        return info.hasItemsConforming(to: modifier.types) && modifier.delegate.validateDrop(info: info)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: any UIDropSession) {
        modifier.delegate.dropEntered(info: info(session))
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
        let proposal = modifier.delegate.dropUpdated(info: info(session))
        return UIDropProposal(operation: proposal?.operation.uiOperation ?? .copy)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: any UIDropSession) {
        modifier.delegate.dropExited(info: info(session))
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
        _ = modifier.delegate.performDrop(info: info(session))
    }
}

extension View {
    /// Accepts drops of `supportedContentTypes`, handled by `delegate`.
    public func onDrop(of supportedContentTypes: [UTType], delegate: any DropDelegate) -> some View {
        modifier(_DropModifier(types: supportedContentTypes, delegate: delegate))
    }

    @available(*, deprecated, message: "Provide `UTType`s as the `supportedContentTypes` instead.")
    public func onDrop(of supportedTypes: [String], delegate: any DropDelegate) -> some View {
        onDrop(of: supportedTypes.compactMap { UTType($0) }, delegate: delegate)
    }

    /// Accepts drops of `supportedContentTypes`; `action` gets their item providers and returns whether it took them.
    public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider]) -> Bool) -> some View {
        onDrop(of: supportedContentTypes, delegate: _ClosureDropDelegate(isTargeted: isTargeted, targeted: nil) {
            action($0.itemProviders(for: supportedContentTypes))
        })
    }

    /// Accepts drops of `supportedContentTypes`; `action` also gets where the drop landed.
    public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?,
                       perform action: @escaping ([NSItemProvider], CGPoint) -> Bool) -> some View {
        onDrop(of: supportedContentTypes, delegate: _ClosureDropDelegate(isTargeted: isTargeted, targeted: nil) {
            action($0.itemProviders(for: supportedContentTypes), $0.location)
        })
    }

    @available(*, deprecated, message: "Provide `UTType`s as the `supportedContentTypes` instead.")
    public func onDrop(of supportedTypes: [String], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider]) -> Bool) -> some View {
        onDrop(of: supportedTypes.compactMap { UTType($0) }, isTargeted: isTargeted, perform: action)
    }

    @available(*, deprecated, message: "Provide `UTType`s as the `supportedContentTypes` instead.")
    public func onDrop(of supportedTypes: [String], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider], CGPoint) -> Bool) -> some View {
        onDrop(of: supportedTypes.compactMap { UTType($0) }, isTargeted: isTargeted, perform: action)
    }

    /// Accepts drops of `T` values; `action` gets them and where they landed.
    @available(*, deprecated, message: "Use dropDestination(for:isEnabled:action:) instead.")
    public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T], CGPoint) -> Bool,
                                                 isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View {
        let types = T.importedContentTypes()
        return onDrop(of: types, delegate: _ClosureDropDelegate(isTargeted: nil, targeted: isTargeted) { info in
            let providers = info.itemProviders(for: types)
            let location = info.location
            Task { @MainActor in
                var values: [T] = []
                for provider in providers {
                    if let value: T = await _TransferLoading.load(T.self, from: provider, types: types) { values.append(value) }
                }
                _ = action(values, location)
            }
            return !providers.isEmpty
        })
    }
}

enum _TransferLoading {
    /// Loads a `T` from the first of `types` the provider has.
    @MainActor static func load<T: Transferable>(_ type: T.Type, from provider: NSItemProvider, types: [UTType]) async -> T? {
        for contentType in types where provider.registeredContentTypes.contains(where: { $0.conforms(to: contentType) }) {
            let data: Data? = await withCheckedContinuation { continuation in
                _ = provider.loadDataRepresentation(for: contentType) { data, _ in continuation.resume(returning: data) }
            }
            if let data, let value = try? await T(importing: data, contentType: contentType) { return value }
        }
        return nil
    }

    /// An item provider with each content type `value` exports.
    static func provider<T: Transferable>(for value: T) -> NSItemProvider {
        let provider = NSItemProvider()
        for contentType in value.exportedContentTypes() {
            provider.registerDataRepresentation(for: contentType) { completion in
                Task {
                    do { completion(try await value.exported(as: contentType), nil) } catch { completion(nil, error) }
                }
                return nil
            }
        }
        provider.suggestedName = value.suggestedFilename
        return provider
    }
}

// MARK: - Drag

struct _DragModifier: ViewModifier, _PrimitiveModifier {
    let provider: @MainActor () -> NSItemProvider
    let preview: AnyView?
    typealias Body = Never
    func makeNode() -> ViewNode { DragNode() }
}

@MainActor final class DragNode: EffectNode<_DragModifier> {
    private var interaction: UIDragInteraction?
    private lazy var coordinator = _DragCoordinator(node: self)

    override func didUpdateContent() {
        if interaction == nil {
            let interaction = UIDragInteraction(delegate: coordinator)
            interaction.isEnabled = true
            wrapper.addInteraction(interaction)
            self.interaction = interaction
        }
    }
}

@MainActor final class _DragCoordinator: NSObject, UIDragInteractionDelegate {
    unowned let node: DragNode
    init(node: DragNode) { self.node = node }
    private var modifier: _DragModifier { node.modifier }
    private var environment: EnvironmentValues { node.environment }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
        let item = UIDragItem(itemProvider: modifier.provider())
        if let preview = modifier.preview {
            let environment = environment
            item.previewProvider = {
                let view = _UIHostingView(rootView: preview)
                view.inheritedEnvironment = environment
                view.environmentDidChange()
                view.bounds.size = view.sizeThatFits(.zero)
                return UIDragPreview(view: view, parameters: UIDragPreviewParameters())
            }
        }
        return [item]
    }
}

extension View {
    /// Lets people drag the view; `data` makes the item provider of what they drag.
    public func onDrag(_ data: @escaping () -> NSItemProvider) -> some View {
        modifier(_DragModifier(provider: data, preview: nil))
    }

    /// Lets people drag the view, showing `preview` under their finger.
    public func onDrag<V: View>(_ data: @escaping () -> NSItemProvider, @ViewBuilder preview: () -> V) -> some View {
        modifier(_DragModifier(provider: data, preview: AnyView(preview())))
    }

    /// Lets people drag the view, carrying `payload`.
    public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some View {
        modifier(_DragModifier(provider: { _TransferLoading.provider(for: payload()) }, preview: nil))
    }

    /// Lets people drag the view, carrying `payload` and showing `preview`.
    public func draggable<V: View, T: Transferable>(_ payload: @autoclosure @escaping () -> T, @ViewBuilder preview: () -> V) -> some View {
        modifier(_DragModifier(provider: { _TransferLoading.provider(for: payload()) }, preview: AnyView(preview())))
    }
}
