import Combine
import Foundation
import Observation
import Testing
@testable import SwiftUI

/// Counts how often its body runs.
@MainActor final class BodyCounter {
    var counts: [String: Int] = [:]
    func hit(_ name: String) { counts[name, default: 0] += 1 }
}

/// Main-actor state a view's task uses without `await`, as iOS code does: `TaskModelView` compiles only because a
/// task's action takes on the main actor of the `body` it's written in.
@MainActor final class TaskModel {
    var loads = 0
    func load() { loads += 1 }
}

private struct TaskModelView: View {
    let model: TaskModel
    var body: some View {
        Text("model").task { model.load() }
    }
}

private struct CounterView: View {
    let counter: BodyCounter
    @State var count = 0
    var body: some View {
        let _ = counter.hit("counter")
        VStack {
            Text("Count \(count)")
            Stepper(value: $count)
        }
    }
}

/// A child that changes its parent's state through a binding.
private struct Stepper: View {
    @Binding var value: Int
    var body: some View {
        Color.red.frame(width: 40, height: 40).onTapGesture { value += 1 }
    }
}

@Observable final class Model {
    var name = "first"
    var unrelated = 0
}

private struct ObservingView: View {
    let model: Model
    let counter: BodyCounter
    var body: some View {
        let _ = counter.hit("observing")
        Text(model.name)
    }
}

final class LegacyModel: ObservableObject {
    @Published var value = 1
}

private struct LegacyView: View {
    @ObservedObject var model: LegacyModel
    var body: some View { Text("Value \(model.value)") }
}

private struct OwningView: View {
    @StateObject var model = LegacyModel()
    var body: some View {
        Text("Owned \(model.value)").onTapGesture { model.value += 1 }
    }
}

private struct EnvironmentObjectReader: View {
    @EnvironmentObject var model: LegacyModel
    var body: some View { Text("Env \(model.value)") }
}

private struct ObservableEnvironmentReader: View {
    @Environment(Model.self) private var model
    var body: some View { Text("Name \(model.name)") }
}

private struct BindableEditor: View {
    @Bindable var model: Model
    var body: some View {
        Stepper(value: $model.unrelated)
        Text("Unrelated \(model.unrelated)")
    }
}

extension EnvironmentValues {
    @Entry var greeting = "hello"
    @Entry var optionalNumber: Int?
}

private enum DepthKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    var depth: Int {
        get { self[DepthKey.self] }
        set { self[DepthKey.self] = newValue }
    }
}

private struct EnvironmentReader: View {
    @Environment(\.greeting) private var greeting
    @Environment(\.depth) private var depth
    @Environment(\.optionalNumber) private var number
    var body: some View { Text("\(greeting) \(depth) \(number ?? -1)") }
}

/// Keeps a value in state, so tests can see whether it survived.
private struct Sticky: View {
    let label: String
    @State private var taps = 0
    var body: some View {
        Text("\(label):\(taps)").onTapGesture { taps += 1 }
    }
}

@Observable final class PlacedModel {
    var point = CGPoint(x: 100, y: 100)
    var name = "first"
}

/// Reads the model only inside a geometry reader's content, as a floating control placed by an observed position does.
private struct PlacedInGeometry: View {
    let model: PlacedModel
    var body: some View {
        GeometryReader { _ in
            Text(model.name).position(model.point)
        }
    }
}

@MainActor final class Toggler {
    var flag = true
}

private struct Item: Identifiable {
    let id: Int
    var name: String
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct StateTests {
    @Test func stateChangeRerendersThroughBinding() async {
        let counter = BodyCounter()
        let hosted = Hosted(CounterView(counter: counter))
        #expect(hosted.texts.contains("Count 0"))
        let before = counter.counts["counter"] ?? 0
        let tapTarget = hosted.shapeFrames()[0]
        await hosted.tap(CGPoint(x: tapTarget.midX, y: tapTarget.midY))
        #expect(hosted.texts.contains("Count 1"))
        #expect((counter.counts["counter"] ?? 0) == before + 1)
    }

    @Test func observationTracksWhatTheBodyReads() async {
        let model = Model()
        let counter = BodyCounter()
        let hosted = Hosted(ObservingView(model: model, counter: counter))
        #expect(hosted.texts == ["first"])
        let renders = counter.counts["observing"] ?? 0
        model.unrelated += 1
        hosted.layout()
        #expect(counter.counts["observing"] == renders, "a property the body didn't read shouldn't update it")
        model.name = "second"
        await hosted.settle()
        #expect(hosted.texts == ["second"])
        #expect(counter.counts["observing"] == renders + 1)
    }

    /// In SwiftUI a geometry reader's content is a body of its own: a change to what it reads updates it, though the
    /// enclosing body read nothing.
    @Test func observationTracksWhatAGeometryReadersContentReads() async {
        let model = PlacedModel()
        let hosted = Hosted(PlacedInGeometry(model: model))
        let before = try? #require(hosted.frame(of: "first"))
        model.point = CGPoint(x: 200, y: 300)
        await hosted.settle()
        let after = hosted.frame(of: "first")
        #expect(before.map { $0.midX } == 100 && before.map { $0.midY } == 100)
        #expect(after.map { $0.midX } == 200 && after.map { $0.midY } == 300)
        model.name = "second"
        await hosted.settle()
        #expect(hosted.texts == ["second"])
    }

    @Test func observableObjectsUpdateTheirViews() async {
        let model = LegacyModel()
        let hosted = Hosted(LegacyView(model: model))
        #expect(hosted.texts == ["Value 1"])
        model.value = 5
        await hosted.settle()
        #expect(hosted.texts == ["Value 5"])
    }

    @Test func stateObjectIsMadeOnceAndKept() async {
        let hosted = Hosted(OwningView())
        await hosted.tap(text: "Owned 1")
        await hosted.tap(text: "Owned 2")
        #expect(hosted.texts == ["Owned 3"])
        // A new description of the same view keeps the object.
        hosted.controller.rootView = OwningView()
        hosted.layout()
        #expect(hosted.texts == ["Owned 3"])
    }

    @Test func environmentObjectsAndObservableEnvironment() async {
        let legacy = LegacyModel()
        let model = Model()
        let hosted = Hosted(VStack {
            EnvironmentObjectReader()
            ObservableEnvironmentReader()
        }.environmentObject(legacy).environment(model))
        #expect(hosted.texts == ["Env 1", "Name first"])
        legacy.value = 2
        model.name = "changed"
        await hosted.settle()
        #expect(hosted.texts == ["Env 2", "Name changed"])
    }

    @Test func bindableMakesBindingsToObservableProperties() async {
        let model = Model()
        let hosted = Hosted(VStack { BindableEditor(model: model) })
        let frame = hosted.shapeFrames()[0]
        await hosted.tap(CGPoint(x: frame.midX, y: frame.midY))
        await hosted.settle()
        #expect(model.unrelated == 1)
        #expect(hosted.texts.contains("Unrelated 1"))
    }

    @Test func environmentValuesFlowDownAndCanBeOverridden() {
        let hosted = Hosted(VStack {
            EnvironmentReader()
            EnvironmentReader().environment(\.greeting, "hi").environment(\.depth, 2)
            VStack { EnvironmentReader() }.environment(\.optionalNumber, 7).transformEnvironment(\.depth) { $0 += 5 }
        })
        #expect(hosted.texts == ["hello 0 -1", "hi 2 -1", "hello 5 7"])
    }

    @Test func forEachKeepsStateByID() async {
        var items = [Item(id: 1, name: "a"), Item(id: 2, name: "b")]
        let hosted = Hosted(VStack { ForEach(items) { Sticky(label: $0.name) } })
        await hosted.tap(text: "b:0")
        #expect(hosted.texts == ["a:0", "b:1"])
        items.insert(Item(id: 3, name: "c"), at: 0)
        hosted.controller.rootView = VStack { ForEach(items) { Sticky(label: $0.name) } }
        hosted.layout()
        #expect(hosted.texts == ["c:0", "a:0", "b:1"])
        items.removeAll { $0.id == 2 }
        hosted.controller.rootView = VStack { ForEach(items) { Sticky(label: $0.name) } }
        hosted.layout()
        #expect(hosted.texts == ["c:0", "a:0"])
    }

    @Test func ifBranchesAreDifferentViews() async {
        func make(_ flag: Bool) -> some View {
            VStack {
                if flag { Sticky(label: "x") } else { Sticky(label: "x") }
            }
        }
        let hosted = Hosted(make(true))
        await hosted.tap(text: "x:0")
        #expect(hosted.texts == ["x:1"])
        hosted.controller.rootView = make(true)
        hosted.layout()
        #expect(hosted.texts == ["x:1"])
        hosted.controller.rootView = make(false)
        hosted.layout()
        #expect(hosted.texts == ["x:0"])
    }

    @Test func idModifierResetsState() async {
        let hosted = Hosted(Sticky(label: "s").id(1))
        await hosted.tap(text: "s:0")
        #expect(hosted.texts == ["s:1"])
        hosted.controller.rootView = Sticky(label: "s").id(2)
        hosted.layout()
        #expect(hosted.texts == ["s:0"])
    }

    @Test func appearDisappearAndChange() {
        var log: [String] = []
        func make(_ show: Bool, _ value: Int) -> some View {
            VStack {
                if show {
                    Text("shown").onAppear { log.append("appear") }.onDisappear { log.append("disappear") }
                }
                Text("value").onChange(of: value) { old, new in log.append("change \(old)->\(new)") }
            }
        }
        let hosted = Hosted(make(true, 0))
        #expect(log == ["appear"])
        hosted.controller.rootView = make(true, 1)
        hosted.layout()
        #expect(log == ["appear", "change 0->1"])
        hosted.controller.rootView = make(false, 1)
        hosted.layout()
        #expect(log == ["appear", "change 0->1", "disappear"])
    }

    @Test func taskRunsAndIsCancelled() async {
        final class Flags: @unchecked Sendable {
            var started = false
            var cancelled = false
        }
        let flags = Flags()
        func make(_ show: Bool) -> some View {
            VStack {
                if show {
                    Text("t").task {
                        flags.started = true
                        while !Task.isCancelled { try? await Task.sleep(nanoseconds: 1_000_000) }
                        flags.cancelled = true
                    }
                }
            }
        }
        let hosted = Hosted(make(true))
        await hosted.settle { flags.started }
        #expect(flags.started)
        hosted.controller.rootView = make(false)
        hosted.layout()
        await hosted.settle { flags.cancelled }
        #expect(flags.cancelled)
    }

    @Test func tasksStartedInABodyRunOnTheMainActor() async {
        let model = TaskModel()
        let hosted = Hosted(TaskModelView(model: model))
        await hosted.settle { model.loads > 0 }
        #expect(model.loads == 1)
    }

    @Test func unchangedEquatableViewsArentRecomputed() async {
        struct Leaf: View, Equatable {
            let value: Int
            let counter: BodyCounter
            var body: some View {
                let _ = counter.hit("leaf")
                Text("leaf \(value)")
            }
            static func == (a: Leaf, b: Leaf) -> Bool { a.value == b.value }
        }
        struct Parent: View {
            let counter: BodyCounter
            @State var taps = 0
            var body: some View {
                VStack {
                    Text("taps \(taps)").onTapGesture { taps += 1 }
                    Leaf(value: 1, counter: counter)
                }
            }
        }
        let counter = BodyCounter()
        let hosted = Hosted(Parent(counter: counter))
        #expect(counter.counts["leaf"] == 1)
        await hosted.tap(text: "taps 0")
        #expect(hosted.texts.contains("taps 1"))
        #expect(counter.counts["leaf"] == 1)
    }

    @Test func forEachOverBindings() async {
        struct Editor: View {
            @State var items = [Item(id: 1, name: "a"), Item(id: 2, name: "b")]
            var body: some View {
                VStack {
                    ForEach($items) { $item in
                        Text(item.name).onTapGesture { item.name += "!" }
                    }
                }
            }
        }
        let hosted = Hosted(Editor())
        await hosted.tap(text: "b")
        #expect(hosted.texts == ["a", "b!"])
    }

    @Test func customModifiersKeepState() async {
        struct Highlight: ViewModifier {
            @State var on = false
            func body(content: Content) -> some View {
                VStack {
                    content
                    Text(on ? "on" : "off").onTapGesture { on.toggle() }
                }
            }
        }
        let hosted = Hosted(Text("content").modifier(Highlight()))
        await hosted.tap(text: "off")
        #expect(hosted.texts == ["content", "on"])
    }
}
}
