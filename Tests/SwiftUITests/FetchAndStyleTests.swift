import CoreData
import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

/// A managed object with accessors over its values.
final class FetchedNote: NSManagedObject {
    var title: String {
        get { value(forKey: "title") as? String ?? "" }
        set { setValue(newValue, forKey: "title") }
    }
    var group: String {
        get { value(forKey: "group") as? String ?? "" }
        set { setValue(newValue, forKey: "group") }
    }
}

@MainActor private enum NoteStore {
    static let model: NSManagedObjectModel = {
        let note = NSEntityDescription()
        note.name = "Note"
        note.managedObjectClassName = "SwiftUITests.FetchedNote"
        func attribute(_ name: String) -> NSAttributeDescription {
            let attribute = NSAttributeDescription()
            attribute.name = name
            attribute.attributeType = .stringAttributeType
            return attribute
        }
        note.properties = [attribute("title"), attribute("group")]
        let model = NSManagedObjectModel()
        model.entities = [note]
        return model
    }()

    /// A main-queue context over an in-memory store, with `notes` (title, group) in it.
    static func context(_ notes: [(String, String)]) throws -> NSManagedObjectContext {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        for (title, group) in notes { add(title, group, to: context) }
        try context.save()
        return context
    }

    @discardableResult
    static func add(_ title: String, _ group: String, to context: NSManagedObjectContext) -> FetchedNote {
        let note = FetchedNote(entity: model.entitiesByName["Note"]!, insertInto: context)
        note.title = title
        note.group = group
        return note
    }
}

private struct NoteList: View {
    @FetchRequest(sortDescriptors: [SortDescriptor(\FetchedNote.title)]) private var notes: FetchedResults<FetchedNote>
    var body: some View {
        VStack {
            ForEach(notes, id: \.objectID) { Text($0.title) }
            Button("Only b") { notes.nsPredicate = NSPredicate(format: "title BEGINSWITH %@", "b") }
            Button("Reverse") { notes.sortDescriptors = [SortDescriptor(\FetchedNote.title, order: .reverse)] }
        }
    }
}

private struct BindingNoteList: View {
    @FetchRequest(fetchRequest: {
        let request = NSFetchRequest<FetchedNote>(entityName: "Note")
        request.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
        return request
    }()) private var notes: FetchedResults<FetchedNote>
    var body: some View {
        VStack {
            ForEach(notes, id: \.objectID) { Text($0.title) }
            Button("Descending") { $notes.wrappedValue.nsSortDescriptors = [NSSortDescriptor(key: "title", ascending: false)] }
        }
    }
}

private struct GroupedNotes: View {
    @SectionedFetchRequest(sectionIdentifier: \FetchedNote.group, sortDescriptors: [SortDescriptor(\FetchedNote.group), SortDescriptor(\FetchedNote.title)])
    private var sections: SectionedFetchResults<String, FetchedNote>
    var body: some View {
        VStack {
            ForEach(sections) { section in
                Text("[\(section.id)]")
                ForEach(section, id: \.objectID) { Text($0.title) }
            }
        }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct FetchRequestTests {
        @Test func fetchRequestShowsTheContextsObjectsAndFollowsItsChanges() async throws {
            let context = try NoteStore.context([("b2", "x"), ("a1", "y"), ("b1", "x")])
            let hosted = Hosted(NoteList().environment(\.managedObjectContext, context))
            #expect(hosted.texts.prefix(3) == ["a1", "b1", "b2"])
            NoteStore.add("c1", "y", to: context)
            context.processPendingChanges()
            await hosted.settle()
            #expect(hosted.texts.prefix(4) == ["a1", "b1", "b2", "c1"])
            await hosted.tap(text: "Only b")
            #expect(hosted.texts.prefix(2) == ["b1", "b2"])
            await hosted.tap(text: "Reverse")
            #expect(hosted.texts.prefix(2) == ["b2", "b1"])
        }

        @Test func projectedConfigurationChangesTheFetch() async throws {
            let context = try NoteStore.context([("b", "x"), ("a", "x"), ("c", "x")])
            let hosted = Hosted(BindingNoteList().environment(\.managedObjectContext, context))
            #expect(hosted.texts.prefix(3) == ["a", "b", "c"])
            await hosted.tap(text: "Descending")
            #expect(hosted.texts.prefix(3) == ["c", "b", "a"])
        }

        @Test func sectionedFetchRequestGroupsNeighbouringObjects() async throws {
            let context = try NoteStore.context([("n2", "work"), ("n1", "home"), ("n3", "work"), ("n0", "home")])
            let hosted = Hosted(GroupedNotes().environment(\.managedObjectContext, context))
            #expect(hosted.texts == ["[home]", "n0", "n1", "[work]", "n2", "n3"])
            let first = try context.fetch(NSFetchRequest<FetchedNote>(entityName: "Note")).first { $0.title == "n0" }
            context.delete(try #require(first))
            context.processPendingChanges()
            await hosted.settle()
            #expect(hosted.texts == ["[home]", "n1", "[work]", "n2", "n3"])
        }

        @Test func aViewWithoutAContextFetchesNothing() {
            let hosted = Hosted(GroupedNotes())
            #expect(hosted.texts.isEmpty)
        }

        @Test func requestsMadeTheSameWayAreTheSame() {
            func spec(_ format: String, _ key: String) -> _FetchSpec<FetchedNote> {
                let request = NSFetchRequest<FetchedNote>(entityName: "Note")
                request.predicate = NSPredicate(format: format, "x")
                request.sortDescriptors = [NSSortDescriptor(key: key, ascending: true)]
                return _FetchSpec(request: request)
            }
            #expect(spec("title == %@", "title").isSame(as: spec("title == %@", "title")))
            #expect(!spec("title == %@", "title").isSame(as: spec("group == %@", "title")))
            #expect(!spec("title == %@", "title").isSame(as: spec("title == %@", "group")))
        }
    }

    @MainActor @Suite struct MenuAndControlGroupStyleTests {
        private struct BadgeMenuStyle: MenuStyle {
            func makeBody(configuration: Configuration) -> some View {
                VStack {
                    Text("styled")
                    Menu(configuration)
                }
            }
        }

        @Test func customMenuStyleWrapsTheDefaultMenu() {
            let hosted = Hosted(Menu("Actions") { Button("One") {} }.menuStyle(BadgeMenuStyle()))
            #expect(hosted.texts == ["styled", "Actions"])
            #expect(hosted.all(_MenuButton.self).count == 1)
            #expect(hosted.all(_MenuButton.self).first?.menu?.children.map(\.title) == ["One"])
        }

        @Test func builtInMenuStylesShowTheMenu() {
            func check(_ hosted: Hosted<some View>) {
                #expect(hosted.texts == ["Go"])
                #expect(hosted.all(_MenuButton.self).first?.menu?.children.map(\.title) == ["A", "B"])
            }
            let menu = Menu("Go") {
                Button("A") {}
                Button("B") {}
            }
            check(Hosted(menu.menuStyle(.automatic)))
            check(Hosted(menu.menuStyle(.button)))
            check(Hosted(menu.menuStyle(.borderlessButton)))
        }

        @Test func menuControlGroupStyleShowsAMenu() {
            let group = ControlGroup {
                Button("Cut") {}
                Button("Copy") {}
            } label: {
                Text("Edit")
            }
            let menu = Hosted(group.controlGroupStyle(.menu))
            #expect(menu.texts == ["Edit"])
            #expect(menu.all(_MenuButton.self).first?.menu?.children.map(\.title) == ["Cut", "Copy"])
            let compact = Hosted(group.controlGroupStyle(.compactMenu))
            #expect(compact.all(_MenuButton.self).first?.menu?.children.map(\.title) == ["Cut", "Copy"])
            let navigation = Hosted(group.controlGroupStyle(.navigation))
            #expect(navigation.all(_MenuButton.self).isEmpty)
            #expect(navigation.texts.contains("Cut"))
        }
    }
}

@Suite struct SystemFormatStyleTests {
    let start = Date(timeIntervalSinceReferenceDate: 1_000_000)

    @Test func timersCountDownAndUp() {
        let interval = start..<start.addingTimeInterval(3_725)
        let down = SystemFormatStyle.Timer(countingDownIn: interval)
        #expect(String(down.format(start).characters) == "1:02:05")
        #expect(String(down.format(start.addingTimeInterval(3_000.5)).characters) == "12:05")
        #expect(String(down.format(start.addingTimeInterval(9_999)).characters) == "0:00")
        let up: SystemFormatStyle.Timer = .timer(countingUpIn: interval, showsHours: false)
        #expect(String(up.format(start.addingTimeInterval(3_700)).characters) == "61:40")
        #expect(down.discreteInput(after: start.addingTimeInterval(10.25)) == start.addingTimeInterval(11))
        #expect(down.discreteInput(after: start.addingTimeInterval(9_999)) == nil)
    }

    @Test func stopwatchShowsHundredths() {
        let watch = SystemFormatStyle.Stopwatch(startingAt: start)
        #expect(String(watch.format(start.addingTimeInterval(65.326)).characters) == "1:05.32")
        #expect(watch.discreteInput(after: start.addingTimeInterval(1.004))! .timeIntervalSince(start) - 1.01 < 1e-6)
    }

    @Test func offsetsHaveASign() {
        let offset = SystemFormatStyle.DateOffset(to: start, allowedFields: [.hour, .minute], sign: .always()).locale(Locale(identifier: "en_US"))
        #expect(String(offset.format(start.addingTimeInterval(7_500)).characters) == "+2 hours, 5 minutes")
        #expect(String(offset.format(start.addingTimeInterval(-60)).characters) == "-1 minute")
    }

    @Test func referencesAreRelative() {
        let reference = SystemFormatStyle.DateReference(to: start.addingTimeInterval(7_200)).locale(Locale(identifier: "en_US"))
        #expect(String(reference.format(start).characters) == "in 2 hours")
    }
}

@Suite struct VisualEffectTransformTests {
    /// The transform the chain's steps make, as `ScrollTrackingNode.apply` composes them, for a view of `size`.
    func compose(_ steps: [_VisualEffectChain.Step], size: CGSize) -> CGAffineTransform {
        var transform = CGAffineTransform.identity
        func about(_ anchor: UnitPoint, _ t: CGAffineTransform) -> CGAffineTransform {
            let dx = (anchor.x - 0.5) * size.width, dy = (anchor.y - 0.5) * size.height
            return CGAffineTransform(translationX: -dx, y: -dy).concatenating(t).concatenating(CGAffineTransform(translationX: dx, y: dy))
        }
        for step in steps {
            switch step {
            case .offset(let offset): transform = transform.concatenating(CGAffineTransform(translationX: offset.width, y: offset.height))
            case let .scale(scale, anchor): transform = transform.concatenating(about(anchor, CGAffineTransform(scaleX: scale.width, y: scale.height)))
            case let .rotation(angle, anchor): transform = transform.concatenating(about(anchor, CGAffineTransform(rotationAngle: CGFloat(angle.radians))))
            case .opacity, .filter: break
            }
        }
        return transform
    }

    @Test func transformEffectDecomposesAnyAffineTransform() {
        let size = CGSize(width: 100, height: 40)
        // About the view's top-leading corner, which UIKit's transforms (about the center) are offset from.
        let toCorner = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
        for target in [
            CGAffineTransform(a: 1, b: 0.5, c: 0, d: 1, tx: 3, ty: 4),
            CGAffineTransform(rotationAngle: 0.7).scaledBy(x: 2, y: 0.5),
            CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 0, ty: 0),
        ] {
            let composed = compose(EmptyVisualEffect().transformEffect(target)._steps, size: size)
            let expected = toCorner.concatenating(target).concatenating(toCorner.inverted())
            for (x, y) in [(composed.a, expected.a), (composed.b, expected.b), (composed.c, expected.c), (composed.d, expected.d),
                           (composed.tx, expected.tx), (composed.ty, expected.ty)] {
                #expect(abs(x - y) < 1e-6)
            }
        }
    }
}

@Suite struct CustomizationValueTests {
    @Test func columnBehaviorSetAlgebra() {
        var behavior: TableColumnCustomizationBehavior = [.resize, .reorder]
        #expect(behavior.contains(.resize))
        #expect(!behavior.contains(.visibility))
        #expect(!behavior.contains(.all))
        behavior.insert(.visibility)
        #expect(behavior == .all)
        #expect(behavior.remove(.reorder) == .reorder)
        #expect(behavior.remove(.reorder) == nil)
        #expect(TableColumnCustomizationBehavior.all.subtracting(.resize) == [.reorder, .visibility])
    }

    @Test func tabCustomizationRoundTrip() throws {
        var value = TabViewCustomization()
        #expect(value[sidebarVisibility: "a"] == .automatic)
        value[sidebarVisibility: "a"] = .hidden
        value[section: "s"] = TabViewCustomization()[section: "s"]
        #expect(value[sectionID: "s"] == nil)
        let data = try JSONEncoder().encode(value)
        let decoded = try JSONDecoder().decode(TabViewCustomization.self, from: data)
        #expect(decoded == value)
        #expect(decoded[tab: "a"].sidebarVisibility == .hidden)
        var reset = decoded
        reset.resetVisibility()
        #expect(reset == TabViewCustomization())
    }
}
