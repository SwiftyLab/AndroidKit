import AppIntents
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var appIntents: [FrameworkDemo] {
        [
            FrameworkDemo(
                title: "Run an intent",
                subtitle: "callAsFunction, @Parameter ranges and @Dependency",
                make: { AppIntentsRunViewController() }
            ),
            FrameworkDemo(
                title: "Ask the user",
                subtitle: "requestValue, requestConfirmation, requestChoice and disambiguation",
                make: { AppIntentsPromptViewController() }
            ),
            FrameworkDemo(
                title: "Entities and URLs",
                subtitle: "EntityStringQuery, EntityCollection and URL representations",
                make: { AppIntentsEntitiesViewController() }
            ),
            FrameworkDemo(
                title: "Schemas and macros",
                subtitle: "@AppIntent(schema:), @AppEnum(schema:), @ComputedProperty and @UnionValue",
                make: { AppIntentsSchemasViewController() }
            ),
        ]
    }
}

// MARK: Model

/// The tally the demo's intent adds to, shared through `AppDependencyManager`.
final class AppIntentsTally: @unchecked Sendable {
    private let lock = NSLock()
    private var storedTotal = 0
    var total: Int { lock.withLock { storedTotal } }
    func add(_ amount: Int) { lock.withLock { storedTotal += amount } }
    func reset() { lock.withLock { storedTotal = 0 } }

    static let shared: AppIntentsTally = {
        let tally = AppIntentsTally()
        AppDependencyManager.shared.add(dependency: tally)
        return tally
    }()
}

struct AppIntentsAddToTallyIntent: AppIntent {
    static let title: LocalizedStringResource = "Add to Tally"
    static let description = IntentDescription("Adds an amount to the tally.")

    @Parameter(title: "Amount", default: 1, inclusiveRange: (1, 10))
    var amount: Int

    @Dependency
    var tally: AppIntentsTally

    init() {}
    init(amount: Int) { self.amount = amount }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        tally.add(amount)
        return .result(value: tally.total, dialog: "Added \(amount).")
    }
}

enum AppIntentsDrinkSize: String, AppEnum {
    case small, medium, large
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Size")
    static let caseDisplayRepresentations: [AppIntentsDrinkSize: DisplayRepresentation] = [
        .small: "Small", .medium: "Medium", .large: "Large",
    ]
}

struct AppIntentsOrderDrinkIntent: AppIntent {
    static let title: LocalizedStringResource = "Order a Drink"

    @Parameter(title: "Name")
    var name: String?

    @Parameter(title: "Size")
    var size: AppIntentsDrinkSize?

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let chosenName: String
        if let name { chosenName = name } else { chosenName = try await $name.requestValue("What's the order's name?") }
        let chosenSize: AppIntentsDrinkSize
        if let size { chosenSize = size } else { chosenSize = try await $size.requestValue("Which size?") }
        try await requestConfirmation(
            actionName: .order, dialog: "Order a \(chosenSize.rawValue) drink for \(chosenName)?"
        )
        return .result(value: "\(chosenSize.rawValue) drink for \(chosenName)")
    }
}

struct AppIntentsRoom: URLRepresentableEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Room")
    static let defaultQuery = AppIntentsRoomQuery()
    static var urlRepresentation: URLRepresentation { "https://example.org/rooms/\(.id)" }

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "Room \(id)")
    }

    static let all = [
        AppIntentsRoom(id: "a1", name: "Reading room"),
        AppIntentsRoom(id: "b2", name: "Map room"),
        AppIntentsRoom(id: "c3", name: "Music room"),
    ]
}

struct AppIntentsRoomQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [AppIntentsRoom] {
        AppIntentsRoom.all.filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [AppIntentsRoom] {
        AppIntentsRoom.all.filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [AppIntentsRoom] { AppIntentsRoom.all }
}

/// A note, written with the schema macros as an app writes it for iOS.
@AppEntity(schema: .journal.entry)
struct AppIntentsNote {
    static let defaultQuery = AppIntentsNoteQuery()
    let id: String
    var text: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(text)") }

    @ComputedProperty(title: "Words")
    var wordCount: Int { text.split(separator: " ").count }

    static let all = [AppIntentsNote(id: "n1", text: "Water the plants on Friday")]
}

struct AppIntentsNoteQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [AppIntentsNote] {
        AppIntentsNote.all.filter { identifiers.contains($0.id) }
    }
}

@AppIntent(schema: .journal.createEntry)
struct AppIntentsCreateNoteIntent {
    @Parameter(title: "Text")
    var text: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: text)
    }
}

@AppEnum(schema: .photos.assetType)
enum AppIntentsMediaKind: String {
    case photo, livePhoto, video
}

@UnionValue
enum AppIntentsNoteOrRoom {
    case note(AppIntentsNote)
    case room(AppIntentsRoom)
}

// MARK: Screens

/// A vertical stack of buttons over a result label, shared by the demos.
class AppIntentsDemoViewController: UIViewController {
    let stack = UIStackView()
    let resultLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        resultLabel.numberOfLines = 0
        resultLabel.textColor = .secondaryLabel
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])
    }

    func addButton(_ title: String, action: @escaping @MainActor () async -> Void) {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { _ in Task { @MainActor in await action() } }, for: .touchUpInside)
        stack.addArrangedSubview(button)
    }

    func show(_ text: String) { resultLabel.text = text }

    func show(_ error: any Error) {
        if let error = error as? AppIntentError {
            show("Stopped: \(error.localizedDescription)")
        } else {
            show("Stopped: \(error)")
        }
    }
}

final class AppIntentsRunViewController: AppIntentsDemoViewController {
    private let amountStepper = UIStepper()
    private let amountLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Run an intent"
        _ = AppIntentsTally.shared
        amountStepper.minimumValue = 0
        amountStepper.maximumValue = 12
        amountStepper.value = 1
        amountStepper.addAction(UIAction { [weak self] _ in self?.updateAmount() }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [amountLabel, amountStepper])
        row.spacing = 12
        stack.addArrangedSubview(row)
        updateAmount()
        addButton("Run Add to Tally") { [weak self] in await self?.run() }
        addButton("Reset the tally") { [weak self] in
            AppIntentsTally.shared.reset()
            self?.show("Total: 0")
        }
        stack.addArrangedSubview(resultLabel)
        show("The amount parameter takes 1 to 10.")
    }

    private func updateAmount() { amountLabel.text = "Amount: \(Int(amountStepper.value))" }

    private func run() async {
        let amount = Int(amountStepper.value)
        guard (1...10).contains(amount) else {
            show("\(amount) is outside the parameter's range, 1 to 10.")
            return
        }
        do {
            let total = try await AppIntentsAddToTallyIntent(amount: amount)()
            show("Total: \(total)")
        } catch {
            show(error)
        }
    }
}

final class AppIntentsPromptViewController: AppIntentsDemoViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Ask the user"
        addButton("Order a drink: asks a name and size, then confirms") { [weak self] in
            do {
                let order = try await AppIntentsOrderDrinkIntent()()
                self?.show("Ordered: \(order)")
            } catch {
                self?.show(error)
            }
        }
        addButton("Choose how the order arrives") { [weak self] in
            let pickup = IntentChoiceOption(title: "Pick up")
            let deliver = IntentChoiceOption(title: "Deliver")
            do {
                let choice = try await AppIntentsOrderDrinkIntent().requestChoice(
                    between: [pickup, deliver, .cancel], dialog: "How should the order arrive?"
                )
                self?.show("Chose: \(String(localized: choice.title))")
            } catch {
                self?.show(error)
            }
        }
        addButton("Pick a room from several") { [weak self] in
            let parameter = IntentParameter<AppIntentsRoom>(title: "Room")
            do {
                let room = try await parameter.requestDisambiguation(among: AppIntentsRoom.all, dialog: "Which room?")
                self?.show("Picked: \(room.name)")
            } catch {
                self?.show(error)
            }
        }
        stack.addArrangedSubview(resultLabel)
    }
}

final class AppIntentsEntitiesViewController: AppIntentsDemoViewController {
    private let searchField = UITextField()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Entities and URLs"
        searchField.placeholder = "Search rooms"
        searchField.borderStyle = .roundedRect
        stack.addArrangedSubview(searchField)
        addButton("Search with the entity query") { [weak self] in await self?.search() }
        addButton("Resolve a collection by identifier") { [weak self] in
            var rooms = EntityCollection<AppIntentsRoom>(identifiers: ["c3"])
            rooms.append(AppIntentsRoom.all[0])
            do {
                let resolved = try await rooms.resolvedEntities()
                self?.show(resolved.map(\.name).joined(separator: ", "))
            } catch {
                self?.show(error)
            }
        }
        addButton("Show the rooms' URLs") { [weak self] in
            var lines: [String] = []
            for room in AppIntentsRoom.all {
                let url = await room.urlRepresentation
                lines.append("\(room.name): \(url?.absoluteString ?? "none")")
            }
            self?.show(lines.joined(separator: "\n"))
        }
        stack.addArrangedSubview(resultLabel)
    }

    private func search() async {
        let term = searchField.text ?? ""
        let query = AppIntentsRoomQuery()
        do {
            let rooms = term.isEmpty ? try await query.suggestedEntities() : try await query.entities(matching: term)
            show(rooms.isEmpty ? "No rooms match." : rooms.map { "\($0.name) (\($0.id))" }.joined(separator: "\n"))
        } catch {
            show(error)
        }
    }
}

final class AppIntentsSchemasViewController: AppIntentsDemoViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Schemas and macros"
        addButton("Show what the schemas give the types") { [weak self] in
            let kinds = AppIntentsMediaKind.allCases.map { kind in
                String(localized: AppIntentsMediaKind.caseDisplayRepresentations[kind]?.title ?? "")
            }
            let note = AppIntentsNote.all[0]
            self?.show(
                [
                    "Intent title: \(String(localized: AppIntentsCreateNoteIntent.title))",
                    "Entity type: \(String(localized: AppIntentsNote.typeDisplayRepresentation.name))",
                    "Enum: \(String(localized: AppIntentsMediaKind.typeDisplayRepresentation.name)), cases \(kinds.joined(separator: ", "))",
                    "\(String(localized: note.$wordCount.title)): \(note.$wordCount.wrappedValue)",
                    "Union cases: \(AppIntentsNoteOrRoom.Cases.allCases.map(\.rawValue).joined(separator: ", "))",
                ].joined(separator: "\n")
            )
        }
        addButton("Run the create-entry intent") { [weak self] in
            let intent = AppIntentsCreateNoteIntent()
            intent.text = "Call back about the order"
            do {
                let text = try await intent()
                self?.show("Created: \(text)")
            } catch {
                self?.show(error)
            }
        }
        stack.addArrangedSubview(resultLabel)
    }
}
