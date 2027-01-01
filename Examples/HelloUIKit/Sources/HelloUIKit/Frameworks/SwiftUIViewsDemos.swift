import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var swiftUIViews: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Split view and search", subtitle: "NavigationSplitView, searchable, scopes and suggestions") {
                UIHostingController(rootView: SplitSearchDemo())
            },
            FrameworkDemo(title: "Alerts and dialogs", subtitle: "alert(item:), alert(error:), confirmationDialog, inspector") {
                UIHostingController(rootView: DialogsDemo())
            },
            FrameworkDemo(title: "Storage, focus and toolbars", subtitle: "@AppStorage, @SceneStorage, focused values, title and overflow menus") {
                UIHostingController(rootView: NavigationStack { StorageToolbarDemo() })
            },
            FrameworkDemo(title: "Drag, drop and files", subtitle: "onDrag, onDrop and fileImporter") {
                UIHostingController(rootView: DragDropFilesDemo())
            },
            FrameworkDemo(title: "Tabs", subtitle: "TabView of Tab values, a tab section, badges, a search tab and a bottom accessory") {
                UIHostingController(rootView: TabsDemo())
            },
            FrameworkDemo(title: "Find and section actions", subtitle: "A TextEditor's find navigator, selection binding, replaceDisabled and sectionActions") {
                UIHostingController(rootView: NavigationStack { FindSectionDemo() })
            },
            FrameworkDemo(title: "Table", subtitle: "Sortable columns, selection, sections and disclosure rows; a list on a phone") {
                UIHostingController(rootView: NavigationStack { TableDemo() })
            },
            FrameworkDemo(title: "ShareLink", subtitle: "Share text, a link and a file through the share sheet") {
                UIHostingController(rootView: ShareLinkDemo())
            },
            FrameworkDemo(title: "Swipe actions and context menus", subtitle: "swipeActions, onDelete, refreshable and contextMenu on list rows") {
                UIHostingController(rootView: NavigationStack { SwipeActionsDemo() })
            },
            FrameworkDemo(title: "Keyboard shortcuts", subtitle: "keyboardShortcut on buttons and CommandMenu, with a hardware keyboard") {
                KeyboardShortcutsDemo.controller()
            },
            FrameworkDemo(title: "Search selection", subtitle: "searchSelection follows and moves the search field's selection") {
                UIHostingController(rootView: NavigationStack { SearchSelectionDemo() })
            },
        ]
    }
}

// MARK: - Split view and search

private struct Fruit: Identifiable, Hashable {
    let id: String
    let color: String
    var name: String { id }
}

private let fruits = [
    Fruit(id: "Apple", color: "Red"), Fruit(id: "Banana", color: "Yellow"), Fruit(id: "Cherry", color: "Red"),
    Fruit(id: "Grape", color: "Purple"), Fruit(id: "Lemon", color: "Yellow"), Fruit(id: "Lime", color: "Green"),
    Fruit(id: "Pear", color: "Green"), Fruit(id: "Plum", color: "Purple"),
]

private enum ColorScope: String, CaseIterable, Hashable {
    case all = "All", red = "Red", yellow = "Yellow", green = "Green"
}

private struct SplitSearchDemo: View {
    @State private var query = ""
    @State private var scope = ColorScope.all
    @State private var visibility = NavigationSplitViewVisibility.all

    private var shown: [Fruit] {
        fruits.filter { fruit in
            (query.isEmpty || fruit.name.localizedCaseInsensitiveContains(query))
                && (scope == .all || fruit.color == scope.rawValue)
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            // A link, not a button that sets the selection: a collapsed split view (a phone) only shows the
            // detail through navigation.
            List(shown) { fruit in
                NavigationLink(fruit.name) { FruitDetail(fruit: fruit) }
            }
            .navigationTitle("Fruit")
            .searchable(text: $query, prompt: "Search fruit")
            .searchScopes($scope) {
                ForEach(ColorScope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .searchSuggestions {
                ForEach(fruits.prefix(3)) { Text($0.name).searchCompletion($0.name) }
            }
            // A VoiceOver rotor to jump between red fruit. TalkBack has no rotors: on Android the list is unchanged.
            .accessibilityRotor("Red fruit") {
                ForEach(shown.filter { $0.color == "Red" }) { fruit in
                    AccessibilityRotorEntry(fruit.name, id: fruit.id)
                }
            }
        } detail: {
            Text("Pick a fruit")
        }
        .navigationSplitViewStyle(.balanced)
    }
}

private struct FruitDetail: View {
    let fruit: Fruit

    var body: some View {
        VStack(spacing: 12) {
            Text(fruit.name).font(.largeTitle)
            Text("Color: \(fruit.color)")
        }
        .navigationTitle(fruit.name)
    }
}

// MARK: - Dialogs

private struct Order: Identifiable {
    let id = UUID()
    let dish: String
}

private struct SampleError: LocalizedError {
    var errorDescription: String? { "The kitchen is closed" }
    var recoverySuggestion: String? { "Try again tomorrow." }
}

private struct DialogsDemo: View {
    @State private var order: Order?
    @State private var error: SampleError?
    @State private var showError = false
    @State private var askToDelete = false
    @State private var deleting: String?
    @State private var showInspector = false
    @State private var log = "Nothing chosen yet"

    var body: some View {
        VStack(spacing: 16) {
            Text(log).font(.headline)
            Button("Order soup") { order = Order(dish: "Soup") }
            Button("Show an error") {
                error = SampleError()
                showError = true
            }
            Button("Delete a draft") {
                deleting = "Draft 1"
                askToDelete = true
            }
            Button("Show inspector") { showInspector = true }
        }
        .padding()
        .alert("Confirm order", item: $order) { order in
            Button("Order \(order.dish)") { log = "Ordered \(order.dish)" }
            Button("Cancel", role: .cancel) {}
        } message: { order in
            Text("Send the \(order.dish.lowercased()) order to the kitchen?")
        }
        .alert(isPresented: $showError, error: error) {
            Button("OK") { log = "Saw the error" }
        }
        .confirmationDialog("Delete this draft?", isPresented: $askToDelete, titleVisibility: .visible, presenting: deleting) { name in
            Button("Delete \(name)", role: .destructive) { log = "Deleted \(name)" }
        } message: { _ in
            Text("This can't be undone.")
        }
        .inspector(isPresented: $showInspector) {
            VStack {
                Text("Inspector").font(.title2)
                Button("Close") { showInspector = false }
            }
            .padding()
        }
    }
}

// MARK: - Storage, focus and toolbars

private struct DraftTitleKey: FocusedValueKey {
    typealias Value = String
}

extension FocusedValues {
    fileprivate var draftTitle: String? {
        get { self[DraftTitleKey.self] }
        set { self[DraftTitleKey.self] = newValue }
    }
}

private struct FocusedTitleLabel: View {
    @FocusedValue(\.draftTitle) private var title

    var body: some View {
        Text("Published title: \(title ?? "none")").foregroundStyle(.secondary)
    }
}

private struct StorageToolbarDemo: View {
    @AppStorage("demo.launchCount") private var count = 0
    @AppStorage("demo.name") private var name = "Guest"
    @SceneStorage("demo.note") private var note = ""
    @State private var sort = "Name"

    var body: some View {
        Form {
            Section("App storage") {
                Stepper("Taps: \(count)", value: $count, in: 0...99)
                TextField("Name", text: $name)
                Text("Hello, \(name)")
            }
            Section("Scene storage") {
                TextField("Note for this session", text: $note)
            }
            Section("Focused value") {
                FocusedTitleLabel()
                Text("Sorted by \(sort)")
            }
        }
        .focusedSceneValue(\.draftTitle, name)
        .navigationTitle("Settings")
        .toolbarTitleMenu {
            Button("Sort by name") { sort = "Name" }
            Button("Sort by date") { sort = "Date" }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Reset") { count = 0 }
            }
        }
        .toolbarOverflowMenu {
            Button("Clear name") { name = "Guest" }
        }
    }
}

// MARK: - Drag, drop and files

private struct DragDropFilesDemo: View {
    @State private var dropped = "Drop a word here"
    @State private var isTargeted = false
    @State private var importing = false
    @State private var picked = "No file picked"

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                ForEach(["Coffee", "Tea", "Juice"], id: \.self) { word in
                    Text(word)
                        .padding(10)
                        .background(Color.orange.opacity(0.3))
                        .onDrag { NSItemProvider(object: word as NSString) }
                }
            }
            Text(dropped)
                .frame(maxWidth: .infinity, minHeight: 80)
                .background(isTargeted ? Color.green.opacity(0.3) : Color.gray.opacity(0.2))
                .onDrop(of: [.plainText], isTargeted: $isTargeted) { providers in
                    guard let provider = providers.first else { return false }
                    _ = provider.loadDataRepresentation(for: .plainText) { data, _ in
                        let text = data.map { String(decoding: $0, as: UTF8.self) } ?? "?"
                        DispatchQueue.main.async { dropped = "Dropped: \(text)" }
                    }
                    return true
                }
            Button("Pick a text file") { importing = true }
            Text(picked).font(.footnote)
        }
        .padding()
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .pdf]) { result in
            switch result {
            case .success(let url): picked = "Picked \(url.lastPathComponent)"
            case .failure(let error): picked = "Failed: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Tabs

private enum DemoTab: Hashable { case home, alerts, settings, search }

private struct TabsDemo: View {
    @State private var selection = DemoTab.home
    @State private var unread = 3
    @State private var showsAccessory = true
    @State private var playing = false

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house", value: .home) {
                VStack(spacing: 12) {
                    Text("Home").font(.title)
                    Button("Open Alerts") { selection = .alerts }
                    Toggle("Bottom accessory", isOn: $showsAccessory).fixedSize()
                }
            }
            Tab("Alerts", systemImage: "bell", value: DemoTab.alerts) {
                VStack(spacing: 12) {
                    Text("\(unread) unread")
                    Button("Mark all read") { unread = 0 }
                }
            }
            .badge(unread)
            TabSection("More") {
                Tab("Settings", systemImage: "gear", value: DemoTab.settings) { Text("Settings") }
                Tab(value: DemoTab.search, role: .search) { Text("Search") }
            }
        }
        .tabViewBottomAccessory(isEnabled: showsAccessory) {
            NowPlayingAccessory(playing: $playing)
        }
    }
}

/// A bottom accessory that says where it's shown.
private struct NowPlayingAccessory: View {
    @Binding var playing: Bool
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        HStack {
            Image(systemName: "music.note")
            Text(playing ? "Playing" : "Paused")
            Spacer()
            Text(placement == .expanded ? "expanded" : "inline").font(.caption).foregroundStyle(.secondary)
            Button { playing.toggle() } label: { Image(systemName: playing ? "pause.fill" : "play.fill") }
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - Find and replace, section actions

private struct FindSectionDemo: View {
    @State private var notes = "Pack the tent. Pack the stove. Check the weather, then pack the food."
    @State private var finding = false
    @State private var allowsReplace = true
    @State private var items = ["Tent", "Stove"]
    @State private var selection: TextSelection?

    var body: some View {
        List {
            Section("Notes") {
                TextEditor(text: $notes, selection: $selection)
                    .frame(height: 140)
                    .findNavigator(isPresented: $finding)
                    .replaceDisabled(!allowsReplace)
                Toggle("Allow replacing", isOn: $allowsReplace)
                Button(finding ? "Close find" : "Find in notes") { finding.toggle() }
                Text("Selected: \(selectedText)")
                Button("Select the first \"pack\"") {
                    if let range = notes.range(of: "pack", options: .caseInsensitive) { selection = TextSelection(range: range) }
                }
            }
            Section("Packing list") {
                ForEach(items, id: \.self) { Text($0) }
            }
            .sectionActions {
                Button("Add") { items.append("Item \(items.count + 1)") }
            }
        }
        .navigationTitle("Find and sections")
    }

    private var selectedText: String {
        guard case .selection(let range)? = selection?.indices, range.upperBound <= notes.endIndex, !range.isEmpty else { return "nothing" }
        return String(notes[range])
    }
}

// MARK: - Table

private struct Planet: Identifiable, Hashable {
    let id: Int
    let name: String
    let moons: Int
    let radius: Double
}

private let planets = [
    Planet(id: 1, name: "Mercury", moons: 0, radius: 2_440), Planet(id: 2, name: "Venus", moons: 0, radius: 6_052),
    Planet(id: 3, name: "Earth", moons: 1, radius: 6_371), Planet(id: 4, name: "Mars", moons: 2, radius: 3_390),
    Planet(id: 5, name: "Jupiter", moons: 95, radius: 69_911), Planet(id: 6, name: "Saturn", moons: 146, radius: 58_232),
]

private struct TableDemo: View {
    @State private var order = [KeyPathComparator(\Planet.name)]
    @State private var selection: Planet.ID?
    @State private var regular = false

    var body: some View {
        VStack(spacing: 0) {
            Toggle("Show every column (regular width)", isOn: $regular).padding()
            Table(planets.sorted(using: order), selection: $selection, sortOrder: $order) {
                TableColumn("Planet", value: \.name)
                TableColumn("Moons", value: \.moons) { Text("\($0.moons)") }
                    .width(80)
                TableColumn("Radius", value: \.radius) { Text("\(Int($0.radius)) km") }
                    .alignment(.trailing)
            }
            .environment(\.horizontalSizeClass, regular ? .regular : .compact)
            Text("Selected: \(planets.first { $0.id == selection }?.name ?? "none")").padding()
        }
        .navigationTitle("Planets")
    }
}

// MARK: - ShareLink

/// A note that shares as a text file of its own name.
private struct DemoNote: Transferable {
    var text: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data($0.text.utf8) }.suggestedFileName("Note.txt")
    }
}

private struct ShareLinkDemo: View {
    var body: some View {
        VStack(spacing: 20) {
            ShareLink(item: "Hello from AndroidKit", subject: Text("Greetings"))
            ShareLink("Share a link", item: URL(string: "https://www.swift.org")!, message: Text("Swift's site"))
            ShareLink(item: Data("Some bytes, shared as a file".utf8), preview: SharePreview("A file")) {
                Label("Share a file", systemImage: "doc")
            }
            ShareLink(item: DemoNote(text: "Buy bread and milk"), preview: SharePreview("Shopping list")) {
                Label("Share a note", systemImage: "note.text")
            }
        }
        .padding()
    }
}
