import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct WindowInventory: View {
    @Environment(Model.self) var model
    @EnvironmentObject var counter: LegacyModel
    @Environment(\.locale) var locale
    @AppStorage("copies") var copies = 1

    var body: some View {
        Text(verbatim: "\(model.name) \(counter.value) \(copies) \(locale.identifier)")
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct WindowSceneJourneyTests {
    @Test func identifiersAndTitlesSurviveImmediateAndDeferredWindowBuilders() throws {
        let text = Text("Notes")
        let key: LocalizedStringKey = "Notes"
        let resource = LocalizedStringResource("Notes")
        let immediate: [any Scene] = [
            WindowGroup(content: { Text("A") }),
            WindowGroup(text, content: { Text("B") }),
            WindowGroup(key, content: { Text("C") }),
            WindowGroup(id: "a", content: { Text("D") }),
            WindowGroup(text, id: "b", content: { Text("E") }),
            WindowGroup(key, id: "c", content: { Text("F") })
        ]
        let deferred: [any Scene] = [
            WindowGroup(makeContent: { Text("A") }),
            WindowGroup(text, makeContent: { Text("B") }),
            WindowGroup(key, makeContent: { Text("C") }),
            WindowGroup(id: "a", makeContent: { Text("D") }),
            WindowGroup(text, id: "b", makeContent: { Text("E") }),
            WindowGroup(resource, id: "c", makeContent: { Text("F") }),
            WindowGroup(resource, makeContent: { Text("G") })
        ]
        for group in [immediate, deferred] {
            let windows = group.flatMap { _SceneResolver.windows(of: $0) }
            #expect(windows.map(\.id).prefix(6).elementsEqual([nil, nil, nil, "a", "b", "c"]))
            #expect(windows.map(\.title).prefix(6).elementsEqual([nil, "Notes", "Notes", nil, "Notes", "Notes"]))
            for (window, letter) in zip(windows, "ABCDEFG") {
                #expect(Hosted(window.make()).texts == [String(letter)])
            }
        }
        let group = SceneBuilder.buildBlock(WindowGroup(id: "extra", makeContent: { Text("Preview") }))
        let limited = SceneBuilder.buildLimitedAvailability(group)
        #expect(_SceneResolver.windows(of: SceneBuilder.buildOptional(limited)).first?.id == "extra")
        #expect(_SceneResolver.windows(of: SceneBuilder.buildOptional(nil)).isEmpty)
    }

    @Test func sceneModelsStorageAndChangeHandlersReachTheHostedWindow() async throws {
        let name = "scene-" + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        store.set(4, forKey: "copies")
        let counter = LegacyModel()
        let model = Model()
        model.name = "Draft"
        var changes: [Int] = []
        var initial = 0
        let group = WindowGroup(id: "editor") { WindowInventory() }
            .environment(model)
            .environmentObject(counter)
            .defaultAppStorage(store)
            .transformEnvironment(\.locale) { $0 = Locale(identifier: "en_GB") }
            .onChange(of: 4, initial: true) { old, new in changes += [old, new] }
            .onChange(of: 4, initial: true) { initial += 1 }
            .onChange(of: 4, perform: { changes.append($0) })
        let window = try #require(_SceneResolver.windows(of: group).first)
        let host = Hosted(window.make())
        await host.settle()
        #expect(host.texts == ["Draft 1 4 en_GB"])
        #expect(changes == [4, 4] && initial == 1)
        counter.value = 2
        model.name = "Saved"
        await host.settle()
        #expect(host.texts == ["Saved 2 4 en_GB"])
        #expect(initial == 1)
    }

    @Test func documentOptionsPreserveTheSingleWindowAndItsSystemBarPolicy() throws {
        let resource = LocalizedStringResource("Reports")
        let key: LocalizedStringKey = "Recent"
        let title = "Reports"
        var resized = false
        let scene = WindowGroup(Text(title), id: "documents") {
            Text("File").statusBar(hidden: true).defersSystemGestures(on: [.leading, .trailing])
                .allowsWindowActivationEvents().allowsWindowActivationEvents(false)
                .onInteractiveResizeChange { resized = $0 }
                .windowToolbarFullScreenVisibility(.automatic)
        }
        .documentLaunchTitle(resource).documentLaunchSubtitle(resource)
        .documentLaunchTitle(key).documentLaunchSubtitle(key)
        .documentLaunchTitle(Text(title)).documentLaunchSubtitle(Text(title))
        .documentLaunchTitle(title).documentLaunchSubtitle(title)
        .documentBrowserContextMenu { _ in Text("Open") }
        .handlesExternalEvents(matching: ["reports"]).restorationBehavior(.automatic)
        .defaultSize(CGSize(width: 420, height: 480)).defaultSize(width: 320, height: 500)
        .windowResizability(.contentSize).windowManagerRole(.automatic)
        .windowToolbarLabelStyle(fixed: .automatic).windowToolbarLabelStyle(.constant(.automatic))
        .commands { ToolbarCommands() }.commandsReplaced { SidebarCommands() }.commandsRemoved()
        .persistentSystemOverlays(.hidden)
        let windows = _SceneResolver.windows(of: scene)
        #expect(windows.count == 1)
        let window = try #require(windows.first)
        #expect(window.id == "documents" && window.title == title)
        let host = Hosted(window.make())
        #expect(host.controller.prefersStatusBarHidden)
        #expect(host.controller.preferredScreenEdgesDeferringSystemGestures == [.left, .right])
        var environment = EnvironmentValues()
        environment.toolbarLabelStyle = .automatic
        #expect(environment.toolbarLabelStyle == .automatic)
        #expect(!environment.supportsMultipleWindows && !environment.supportsRemoteScenes)
        environment.openWindow(id: "reports")
        environment.openWindow(value: 1)
        environment.openWindow(id: "reports", value: 1)
        environment.dismissWindow(id: "reports", value: 1)
        environment.dismissWindow(value: 1)
        environment.dismissWindow(id: "reports")
        environment.dismissWindow()
        #expect(!resized && host.texts == ["File"])
    }

    @Test func commandGroupsPreserveTheirOrderAndPlacementAcrossBuilderArities() {
        let before = CommandGroup(before: .saveItem) { Text("Validate") }
        let replace = CommandGroup(replacing: .saveItem) { Text("Save") }
        let tools = CommandMenu(LocalizedStringResource("Tools")) { Text("Inspect") }
        let format = CommandMenu(Text("Styles")) { Text("Bold") }
        let sidebar = SidebarCommands(), toolbar = ToolbarCommands(), inspect = InspectorCommands()
        let edit = TextEditingCommands(), style = TextFormattingCommands()
        #expect(before.placement.name == "saveItem" && replace.placement.name == "saveItem")
        #expect(Hosted(HStack { before.content; replace.content; tools.content; format.content }).texts
                == ["Validate", "Save", "Inspect", "Bold"])
        let groups: [any Commands] = [
            CommandsBuilder.buildBlock(before, replace),
            CommandsBuilder.buildBlock(before, replace, tools),
            CommandsBuilder.buildBlock(before, replace, tools, format),
            CommandsBuilder.buildBlock(before, replace, tools, format, sidebar),
            CommandsBuilder.buildBlock(before, replace, tools, format, sidebar, toolbar),
            CommandsBuilder.buildBlock(before, replace, tools, format, sidebar, toolbar, inspect),
            CommandsBuilder.buildBlock(before, replace, tools, format, sidebar, toolbar, inspect, edit),
            CommandsBuilder.buildBlock(before, replace, tools, format, sidebar, toolbar, inspect, edit, style),
            CommandsBuilder.buildBlock(before, replace, tools, format, sidebar, toolbar, inspect, edit, style, EmptyCommands())
        ]
        for (count, group) in zip(2...10, groups) {
            let commands = (group as? _TupleCommands)?.commands
            #expect(commands?.count == count)
            #expect((commands?.first as? CommandGroup<Text>)?.content.plainString(in: EnvironmentValues()) == "Validate")
        }
        let fallback: [any Commands] = [before.body, tools.body, sidebar.body, toolbar.body, inspect.body, edit.body, style.body]
        #expect(fallback.allSatisfy { $0 is EmptyCommands })
        let limited = CommandsBuilder.buildLimitedAvailability(tools)
        #expect((limited as? _TupleCommands)?.commands.count == 1)
        #expect(CommandsBuilder.buildIf(Optional(sidebar)) != nil)
        #expect(CommandsBuilder.buildIf(Optional<ToolbarCommands>.none) == nil)
        let alternatives: [_ConditionalContent<SidebarCommands, ToolbarCommands>] = [
            CommandsBuilder.buildEither(first: sidebar), CommandsBuilder.buildEither(second: toolbar)
        ]
        if case .falseContent = alternatives[0].storage { Issue.record("Sidebar replaced by toolbar") }
        if case .trueContent = alternatives[1].storage { Issue.record("Toolbar replaced by sidebar") }
    }
}
}
