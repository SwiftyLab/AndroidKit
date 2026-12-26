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

// UIDocument's Core Data subclass (Core Data isn't on Android) and document
// properties for the document view controller's title menu.

/// A document backed by a Core Data store. Core Data isn't available on Android: the context and model are
/// empty placeholders, and opening or saving fails with `CocoaError.featureUnsupported` (passed to
/// `handleError(_:userInteractionPermitted:)`, the open or save completion getting false).
@preconcurrency @MainActor open class UIManagedDocument: UIDocument {
    private let _context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
    private let _model = NSManagedObjectModel()

    open class var persistentStoreName: String { "persistentStore" }
    open var managedObjectContext: NSManagedObjectContext { _context }
    open var managedObjectModel: NSManagedObjectModel { _model }
    open var modelConfiguration: String?
    open var persistentStoreOptions: [AnyHashable: Any]?

    /// `NSSQLiteStoreType`, as on iOS.
    @discardableResult open func persistentStoreType(forFileType fileType: String) -> String { "SQLite" }

    open func configurePersistentStoreCoordinator(for storeURL: URL, ofType fileType: String, modelConfiguration configuration: String?,
                                                  storeOptions: [AnyHashable: Any]? = nil) throws {
        throw CocoaError(.featureUnsupported)
    }

    @discardableResult open func additionalContent(for absoluteURL: URL) throws -> Any { throw CocoaError(.featureUnsupported) }
    open func readAdditionalContent(from absoluteURL: URL) throws { throw CocoaError(.featureUnsupported) }
    open func writeAdditionalContent(_ content: Any, to absoluteURL: URL, originalContentsURL absoluteOriginalContentsURL: URL?) throws {
        throw CocoaError(.featureUnsupported)
    }

    nonisolated open override func read(from url: URL) throws { throw CocoaError(.featureUnsupported) }
    @discardableResult nonisolated open override func contents(forType typeName: String) throws -> Any { throw CocoaError(.featureUnsupported) }

    // MARK: @generated stubs begin UIManagedDocument
    // MARK: @generated stubs end
}

/// What a document view controller's title menu shows about the document.
@preconcurrency @MainActor open class UIDocumentProperties: NSObject {
    open var metadata: LPLinkMetadata
    let _url: URL?
    open var dragItemsProvider: ((any UIDragSession) -> [UIDragItem])?
    open var activityViewControllerProvider: (() -> UIActivityViewController)?
    open var wantsIconRepresentation = false

    public init(metadata: LPLinkMetadata) {
        self.metadata = metadata
        _url = nil
        super.init()
    }

    public init(url: URL) {
        metadata = LPLinkMetadata()
        _url = url
        super.init()
    }

    public override init() {
        metadata = LPLinkMetadata()
        _url = nil
        super.init()
    }

    // MARK: @generated stubs begin UIDocumentProperties
    // MARK: @generated stubs end
}
