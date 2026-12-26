import CoreData
import SwiftUI
import UIKit

/// The to-do list's tasks shown by SwiftUI: open and done tasks in sections, a search field that changes the
/// predicate, and buttons that add tasks and flip their state.
@MainActor func coreDataSwiftUIDemo() -> UIViewController {
    let context = CoreDataDemoStore.container.viewContext
    return UIHostingController(rootView: CoreDataSwiftUITasks().environment(\.managedObjectContext, context))
}

private struct CoreDataSwiftUITasks: View {
    @Environment(\.managedObjectContext) private var context
    @SectionedFetchRequest(sectionIdentifier: \CoreDataTaskItem.done,
                           sortDescriptors: [NSSortDescriptor(key: "done", ascending: true), NSSortDescriptor(key: "created", ascending: false)])
    private var sections: SectionedFetchResults<Bool, CoreDataTaskItem>
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "created", ascending: false)]) private var all: FetchedResults<CoreDataTaskItem>
    @State private var search = ""

    var body: some View {
        List {
            Section {
                TextField("Search titles", text: $search)
                    .onChange(of: search) { _, text in
                        sections.nsPredicate = text.isEmpty ? nil : NSPredicate(format: "title CONTAINS[cd] %@", text)
                    }
                HStack {
                    Button("Add a task") { add() }
                    Spacer()
                    Text("\(all.count) in all").foregroundStyle(.secondary)
                }
            }
            ForEach(sections) { section in
                Section(section.id ? "Done" : "Open") {
                    ForEach(section, id: \.objectID) { task in
                        Button {
                            task.done.toggle()
                            try? context.save()
                        } label: {
                            Label(task.title ?? "Untitled", systemImage: task.done ? "checkmark.circle.fill" : "circle")
                        }
                    }
                }
            }
        }
    }

    private func add() {
        let task = CoreDataTaskItem(context: context)
        task.title = ["Water the plants", "Call the bank", "Buy coffee", "Read a chapter"].randomElement()
        task.created = Date()
        try? context.save()
    }
}
