import CoreData
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var coreData: [FrameworkDemo] {
        [
            FrameworkDemo(title: "To-do list", subtitle: "A persistent container, fetched results and predicates") {
                CoreDataTasksViewController()
            },
            FrameworkDemo(title: "History and migration", subtitle: "Persistent history transactions, an inferred mapping model, NSMigrationManager") {
                CoreDataHistoryViewController()
            },
            FrameworkDemo(title: "SwiftUI fetch requests", subtitle: "@FetchRequest and @SectionedFetchRequest over the to-do list") {
                coreDataSwiftUIDemo()
            },
        ]
    }
}

/// A task in the to-do list, with accessors over its stored values.
final class CoreDataTaskItem: NSManagedObject {
    var title: String? {
        get { value(forKey: "title") as? String }
        set { setValue(newValue, forKey: "title") }
    }
    var done: Bool {
        get { value(forKey: "done") as? Bool ?? false }
        set { setValue(newValue, forKey: "done") }
    }
    var created: Date? {
        get { value(forKey: "created") as? Date }
        set { setValue(newValue, forKey: "created") }
    }
}

enum CoreDataDemoStore {
    /// The model, built in code: one entity with a title, a done flag and a creation date.
    static let model: NSManagedObjectModel = {
        func attribute(_ name: String, _ type: NSAttributeType, defaultValue: Any? = nil) -> NSAttributeDescription {
            let attribute = NSAttributeDescription()
            attribute.name = name
            attribute.attributeType = type
            attribute.isOptional = defaultValue == nil
            attribute.defaultValue = defaultValue
            return attribute
        }
        let task = NSEntityDescription()
        task.name = "Task"
        task.managedObjectClassName = NSStringFromClass(CoreDataTaskItem.self)
        task.properties = [
            attribute("title", .stringAttributeType),
            attribute("done", .booleanAttributeType, defaultValue: false),
            attribute("created", .dateAttributeType),
        ]
        let model = NSManagedObjectModel()
        model.entities = [task]
        return model
    }()

    /// One container for the app, so the list keeps its tasks between visits and launches.
    @MainActor static let container: NSPersistentContainer = {
        let container = NSPersistentContainer(name: "DemoTasks", managedObjectModel: model)
        container.loadPersistentStores { description, error in
            if let error { print("Couldn't load the store at \(description.url?.path ?? "?"): \(error)") }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        return container
    }()
}

/// A to-do list kept in Core Data: a fetched results controller feeds the table, a segmented control changes the
/// predicate, and the bar buttons add tasks on the main context or in a background context.
final class CoreDataTasksViewController: UITableViewController, NSFetchedResultsControllerDelegate {
    private let container = CoreDataDemoStore.container
    private var results: NSFetchedResultsController<CoreDataTaskItem>?
    private let filter = UISegmentedControl(items: ["All", "Open", "Done"])
    private let status = UILabel()
    private let names = ["Water the plants", "Call the bank", "Buy coffee", "Fix the bike", "Read a chapter",
                         "Sort the photos", "Answer email", "Go for a run", "Clean the desk", "Plan the trip"]

    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError("init(coder:) isn't used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "To-do list"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "task")

        filter.selectedSegmentIndex = 0
        filter.addAction(UIAction { [weak self] _ in self?.refetch() }, for: .valueChanged)
        status.font = .preferredFont(forTextStyle: .footnote)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        let header = UIStackView(arrangedSubviews: [filter, status])
        header.axis = .vertical
        header.spacing = 8
        header.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 96)
        header.isLayoutMarginsRelativeArrangement = true
        header.layoutMargins = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
        tableView.tableHeaderView = header

        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(systemItem: .add, primaryAction: UIAction { [weak self] _ in self?.addTask() }),
            UIBarButtonItem(title: "+5", primaryAction: UIAction { [weak self] _ in self?.addInBackground() }),
            UIBarButtonItem(title: "Clear done", primaryAction: UIAction { [weak self] _ in self?.clearDone() }),
        ]
        refetch()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        sizeHeader()
    }

    /// Makes the header as tall as its status text needs at the table's width.
    private func sizeHeader() {
        guard let header = tableView.tableHeaderView, tableView.bounds.width > 0 else { return }
        let size = header.systemLayoutSizeFitting(CGSize(width: tableView.bounds.width, height: 0),
                                                  withHorizontalFittingPriority: .required,
                                                  verticalFittingPriority: .fittingSizeLevel)
        guard abs(header.frame.height - size.height) > 0.5 || header.frame.width != tableView.bounds.width else { return }
        header.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: size.height)
        tableView.tableHeaderView = header
    }

    // MARK: Fetching

    private var predicate: NSPredicate? {
        switch filter.selectedSegmentIndex {
        case 1: return NSPredicate(format: "done == NO")
        case 2: return NSPredicate(format: "done == YES")
        default: return nil
        }
    }

    private func refetch() {
        let request = NSFetchRequest<CoreDataTaskItem>(entityName: "Task")
        request.predicate = predicate
        request.sortDescriptors = [NSSortDescriptor(key: "done", ascending: true),
                                   NSSortDescriptor(key: "created", ascending: false)]
        let results = NSFetchedResultsController(fetchRequest: request, managedObjectContext: container.viewContext,
                                                 sectionNameKeyPath: nil, cacheName: nil)
        results.delegate = self
        self.results = results
        do { try results.performFetch() } catch { status.text = "Fetch failed: \(error)" }
        tableView.reloadData()
        updateStatus()
    }

    private func updateStatus() {
        let context = container.viewContext
        let all = NSFetchRequest<NSFetchRequestResult>(entityName: "Task")
        let open = NSFetchRequest<NSFetchRequestResult>(entityName: "Task")
        open.predicate = NSPredicate(format: "done == NO")
        let total = (try? context.count(for: all)) ?? 0
        let remaining = (try? context.count(for: open)) ?? 0
        status.text = "\(total) tasks, \(remaining) open. Tap a task to mark it done, swipe to delete. "
            + "\"+5\" adds tasks in a background context. Tasks are kept in a store file between launches."
    }

    func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
        tableView.reloadData()
        updateStatus()
    }

    // MARK: Changes

    private func save() {
        do { try container.viewContext.save() } catch { status.text = "Save failed: \(error)" }
    }

    private func addTask() {
        let task = CoreDataTaskItem(context: container.viewContext)
        task.title = names.randomElement()
        task.created = Date()
        save()
    }

    private func addInBackground() {
        let names = self.names
        container.performBackgroundTask { context in
            for index in 0..<5 {
                let task = NSEntityDescription.insertNewObject(forEntityName: "Task", into: context)
                task.setValue("\(names.randomElement() ?? "Task") (background \(index + 1))", forKey: "title")
                task.setValue(Date().addingTimeInterval(Double(index)), forKey: "created")
            }
            try? context.save()
        }
    }

    private func clearDone() {
        let request = NSFetchRequest<CoreDataTaskItem>(entityName: "Task")
        request.predicate = NSPredicate(format: "done == YES")
        let context = container.viewContext
        for task in (try? context.fetch(request)) ?? [] { context.delete(task) }
        save()
    }

    // MARK: Table

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        results?.fetchedObjects?.count ?? 0
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "task", for: indexPath)
        guard let task = results?.object(at: indexPath) else { return cell }
        var content = cell.defaultContentConfiguration()
        content.text = task.title
        content.secondaryText = task.created.map { DateFormatter.localizedString(from: $0, dateStyle: .none, timeStyle: .medium) }
        content.textProperties.color = task.done ? .secondaryLabel : .label
        cell.contentConfiguration = content
        cell.accessoryType = task.done ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let task = results?.object(at: indexPath) else { return }
        task.done.toggle()
        save()
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle,
                            forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, let task = results?.object(at: indexPath) else { return }
        container.viewContext.delete(task)
        save()
    }
}

/// Records persistent history in a scratch store, reads the transactions back, then migrates the store to a model
/// with a renamed attribute through an inferred mapping model.
final class CoreDataHistoryViewController: UIViewController {
    private let output = UITextView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "History and migration"
        view.backgroundColor = .systemBackground
        output.isEditable = false
        output.font = .preferredFont(forTextStyle: .callout)
        output.frame = view.bounds
        output.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(output)
        output.text = (try? run()) ?? "The demo store couldn't be made."
    }

    private static func model(titleKey: String, renamedFrom: String?) -> NSManagedObjectModel {
        let title = NSAttributeDescription()
        title.name = titleKey
        title.attributeType = .stringAttributeType
        title.renamingIdentifier = renamedFrom
        title.preservesValueInHistoryOnDeletion = true
        let note = NSEntityDescription()
        note.name = "Note"
        note.properties = [title]
        let model = NSManagedObjectModel()
        model.entities = [note]
        return model
    }

    private func run() throws -> String {
        var lines: [String] = []
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("history-demo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Notes.sqlite")
        let v1 = Self.model(titleKey: "title", renamedFrom: nil)
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: v1)
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url,
                                           options: [NSPersistentHistoryTrackingKey: true])
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        context.transactionAuthor = "demo"
        let notes = ["Buy milk", "Call back", "Water plants"].map { text -> NSManagedObject in
            let note = NSEntityDescription.insertNewObject(forEntityName: "Note", into: context)
            note.setValue(text, forKey: "title")
            return note
        }
        try context.save()
        notes[0].setValue("Buy oat milk", forKey: "title")
        try context.save()
        context.delete(notes[1])
        try context.save()

        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: .distantPast)
        let result = try context.execute(request) as? NSPersistentHistoryResult
        for transaction in result?.result as? [NSPersistentHistoryTransaction] ?? [] {
            let changes = (transaction.changes ?? []).map { change -> String in
                switch change.changeType {
                case .insert: return "insert"
                case .update: return "update " + (change.updatedProperties ?? []).map(\.name).sorted().joined(separator: ", ")
                case .delete: return "delete (was \(change.tombstone?["title"] as? String ?? "?"))"
                }
            }
            lines.append("Transaction \(transaction.transactionNumber) by \(transaction.author ?? "nobody"): " + changes.joined(separator: "; "))
        }

        // Version 2 renames "title" to "heading": the mapping is inferred from the renaming identifier.
        let v2 = Self.model(titleKey: "heading", renamedFrom: "title")
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: v1, destinationModel: v2)
        let manager = NSMigrationManager(sourceModel: v1, destinationModel: v2)
        let migrated = folder.appendingPathComponent("Notes-v2.sqlite")
        try manager.migrateStore(from: url, sourceType: NSSQLiteStoreType, options: nil, with: mapping,
                                 toDestinationURL: migrated, destinationType: NSSQLiteStoreType, destinationOptions: nil)
        let after = NSPersistentStoreCoordinator(managedObjectModel: v2)
        try after.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: migrated, options: nil)
        let reader = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        reader.persistentStoreCoordinator = after
        let fetch = NSFetchRequest<NSManagedObject>(entityName: "Note")
        let headings = try reader.fetch(fetch).compactMap { $0.value(forKey: "heading") as? String }.sorted()
        lines.append("")
        lines.append("Mapping: " + mapping.entityMappings.map { "\($0.name ?? "?") (\($0.mappingType.rawValue))" }.joined(separator: ", "))
        lines.append("After migration, headings: " + headings.joined(separator: ", "))
        return lines.joined(separator: "\n")
    }
}
