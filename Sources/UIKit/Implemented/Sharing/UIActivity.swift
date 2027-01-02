import Foundation
import UIKitFoundationShims
import FoundationNetworking
import CoreGraphics
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// Custom share sheet activities, item providers for the share sheet, and activity items configurations.

/// An activity the app adds to the share sheet (`applicationActivities`). Subclasses override the title,
/// image, `canPerform(withActivityItems:)` and `prepare`/`perform` (or `activityViewController`), and
/// call `activityDidFinish(_:)` when done. The share sheet lists them above Android's chooser.
open class UIActivity: NSObject {
    /// The share sheet performing the activity.
    weak var _owner: UIActivityViewController?

    open class var activityCategory: UIActivity.Category { .action }
    open var activityType: UIActivity.ActivityType? { nil }
    open var activityTitle: String? { nil }
    open var activityImage: UIImage? { nil }
    open var activityViewController: UIViewController? { nil }

    @discardableResult open func canPerform(withActivityItems activityItems: [Any]) -> Bool { false }
    open func prepare(withActivityItems activityItems: [Any]) {}
    open func perform() {}

    /// Tells the share sheet the activity is done; it dismisses the activity's view controller and itself, and
    /// calls its completion handlers with the activity's type.
    open func activityDidFinish(_ completed: Bool) {
        let finish: @Sendable () -> Void = { [self] in
            MainActor.assumeIsolated { _ = _owner?._activityDidFinish(self, completed: completed) }
        }
        if Thread.isMainThread { finish() } else { DispatchQueue.main.async(execute: finish) }
    }

    // MARK: @generated stubs begin UIActivity
    // MARK: @generated stubs end
}

/// An operation that makes a share sheet item when an activity is chosen; until then the share sheet uses the
/// placeholder. Here the item is made on the spot, on the main thread, when the share sheet asks for it.
open class UIActivityItemProvider: Operation, UIActivityItemSource, @unchecked Sendable {
    private let _placeholder: Any?
    private var _activityType: UIActivity.ActivityType?
    private var _item: Any?

    public init(placeholderItem: Any) {
        _placeholder = placeholderItem
        super.init()
    }

    /// The activity the item is being made for.
    open var activityType: UIActivity.ActivityType? { _activityType }
    open var placeholderItem: Any? { _placeholder }

    /// Override to make the item; returns the placeholder by default.
    open var item: Any { _placeholder ?? NSNull() }

    open override func main() {
        _item = item
    }

    open func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        _placeholder ?? NSNull()
    }

    open func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        _activityType = activityType
        let made = item
        _item = made
        return made is NSNull ? nil : made
    }

    /// The subject for activities that have one (mail's subject line); empty by default. Subclasses override it.
    open func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String { "" }

    /// The share sheet's link preview for the item; nil by default. Subclasses override it.
    open func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? { nil }

    // MARK: @generated stubs begin UIActivityItemProvider
    // MARK: @generated stubs end
}

/// Items to share, as item providers, with metadata, previews and application activities from closures.
@preconcurrency @MainActor open class UIActivityItemsConfiguration: NSObject, UIActivityItemsConfigurationReading {
    private let _providers: [NSItemProvider]

    public init(itemProviders: [NSItemProvider]) {
        _providers = itemProviders
        super.init()
    }

    public init(objects: [any NSItemProviderWriting]) {
        _providers = objects.map { NSItemProvider(object: $0) }
        super.init()
    }

    public override init() {
        _providers = []
        super.init()
    }

    open var localObject: Any?
    open var supportedInteractions: [UIActivityItemsConfigurationInteraction] = [.share]
    open var metadataProvider: ((UIActivityItemsConfigurationMetadataKey) -> Any?)?
    open var perItemMetadataProvider: ((Int, UIActivityItemsConfigurationMetadataKey) -> Any?)?
    open var previewProvider: ((Int, UIActivityItemsConfigurationPreviewIntent, CGSize) -> NSItemProvider?)?
    open var applicationActivitiesProvider: (() -> [UIActivity])?

    open var itemProvidersForActivityItemsConfiguration: [NSItemProvider] { _providers }

    open func activityItemsConfigurationSupports(interaction: UIActivityItemsConfigurationInteraction) -> Bool {
        supportedInteractions.contains(interaction)
    }

    open func activityItemsConfigurationMetadata(key: UIActivityItemsConfigurationMetadataKey) -> Any? { metadataProvider?(key) }

    open func activityItemsConfigurationMetadataForItem(at index: Int, key: UIActivityItemsConfigurationMetadataKey) -> Any? {
        perItemMetadataProvider?(index, key)
    }

    open func activityItemsConfigurationPreviewForItem(at index: Int, intent: UIActivityItemsConfigurationPreviewIntent,
                                                       suggestedSize: CGSize) -> NSItemProvider? {
        previewProvider?(index, intent, suggestedSize)
    }

    open var applicationActivitiesForActivityItemsConfiguration: [UIActivity]? { applicationActivitiesProvider?() }

    // MARK: @generated stubs begin UIActivityItemsConfiguration
    // MARK: @generated stubs end
}
