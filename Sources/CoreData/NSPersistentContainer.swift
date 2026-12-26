import Foundation

/// A model, a coordinator and a main-queue context set up together, with the store in the app's Application
/// Support folder by default.
open class NSPersistentContainer: NSObject, @unchecked Sendable {
    private let _name: String
    private let _model: NSManagedObjectModel
    private let _coordinator: NSPersistentStoreCoordinator
    private lazy var _viewContext: NSManagedObjectContext = {
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = _coordinator
        return context
    }()

    /// The container for the data model named `name` in the main bundle (`name.xcdatamodeld`), else for every
    /// model in the bundle merged.
    public convenience init(name: String) {
        let model = _CDModelReader.modelURL(named: name, in: .main).flatMap(NSManagedObjectModel.init(contentsOf:))
            ?? NSManagedObjectModel.mergedModel(from: nil)
            ?? NSManagedObjectModel()
        self.init(name: name, managedObjectModel: model)
    }

    public init(name: String, managedObjectModel model: NSManagedObjectModel) {
        _name = name
        _model = model
        _coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        super.init()
        persistentStoreDescriptions = [
            NSPersistentStoreDescription(url: Self.defaultDirectoryURL().appendingPathComponent(name + ".sqlite")),
        ]
    }

    /// Where containers keep their stores: Application Support.
    open class func defaultDirectoryURL() -> URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    open var name: String { _name }
    open var managedObjectModel: NSManagedObjectModel { _model }
    open var persistentStoreCoordinator: NSPersistentStoreCoordinator { _coordinator }
    open var viewContext: NSManagedObjectContext { _viewContext }
    open var persistentStoreDescriptions: [NSPersistentStoreDescription] = []

    /// Adds the stores `persistentStoreDescriptions` describes, calling `block` once for each.
    open func loadPersistentStores(completionHandler block: @escaping (NSPersistentStoreDescription, (any Error)?) -> Void) {
        for description in persistentStoreDescriptions {
            _coordinator.addPersistentStore(with: description, completionHandler: block)
        }
        _ = viewContext
    }

    /// A new private-queue context on the container's coordinator.
    open func newBackgroundContext() -> NSManagedObjectContext {
        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = _coordinator
        return context
    }

    /// Runs `block` with a new background context, on its queue.
    open func performBackgroundTask(_ block: @escaping @Sendable (NSManagedObjectContext) -> Void) {
        let context = newBackgroundContext()
        context.perform { block(context) }
    }

    /// Runs `block` with a new background context and returns what it returns. The calling task waits on the
    /// context's queue.
    open func performBackgroundTask<T>(_ block: @escaping (NSManagedObjectContext) throws -> T) async rethrows -> T {
        let context = newBackgroundContext()
        return try context.performAndWait { try block(context) }
    }
}

/// A container whose stores would mirror to iCloud on iOS. Android has no iCloud, so it's a local container:
/// everything stays on the device.
open class NSPersistentCloudKitContainer: NSPersistentContainer, @unchecked Sendable {}
