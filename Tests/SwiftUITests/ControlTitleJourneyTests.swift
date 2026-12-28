import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private final class Choice {
    var selected = 1
    var enabled = false
    var index: Binding<Int> { Binding(get: { self.selected }, set: { self.selected = $0 }) }
    var flag: Binding<Bool> { Binding(get: { self.enabled }, set: { self.enabled = $0 }) }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ControlTitleJourneyTests {
    private let key: LocalizedStringKey = "Option"
    private let resource = LocalizedStringResource("Option")
    private let title = "Option"
    private let icon = SwiftUI.ImageResource(name: "option", bundle: .main)

    @ViewBuilder private func options() -> some View {
        Text("Day").tag(1)
        Text("Night").tag(2)
    }

    @Test func pickerLabelsAndCurrentValueLabelsKeepTheirSelectionBindings() async throws {
        let choices = [Choice(), Choice()]
        let value = choices[0].index
        let bindings = choices.map(\.index)
        let current = { Text("Day") }
        let single = [
            AnyView(Picker(selection: value, content: options, label: { Text("Option") }, currentValueLabel: current)),
            AnyView(Picker(key, selection: value, content: options)),
            AnyView(Picker(resource, selection: value, content: options)),
            AnyView(Picker(title, selection: value, content: options)),
            AnyView(Picker(key, selection: value, content: options, currentValueLabel: current)),
            AnyView(Picker(resource, selection: value, content: options, currentValueLabel: current)),
            AnyView(Picker(title, selection: value, content: options, currentValueLabel: current)),
            AnyView(Picker(key, systemImage: "sun.max", selection: value, content: options)),
            AnyView(Picker(resource, systemImage: "sun.max", selection: value, content: options)),
            AnyView(Picker(title, systemImage: "sun.max", selection: value, content: options)),
            AnyView(Picker(key, systemImage: "sun.max", selection: value, content: options, currentValueLabel: current)),
            AnyView(Picker(resource, systemImage: "sun.max", selection: value, content: options, currentValueLabel: current)),
            AnyView(Picker(title, systemImage: "sun.max", selection: value, content: options, currentValueLabel: current)),
            AnyView(Picker(key, image: icon, selection: value, content: options)),
            AnyView(Picker(resource, image: icon, selection: value, content: options)),
            AnyView(Picker(title, image: icon, selection: value, content: options)),
            AnyView(Picker(key, image: icon, selection: value, content: options, currentValueLabel: current)),
            AnyView(Picker(resource, image: icon, selection: value, content: options, currentValueLabel: current)),
            AnyView(Picker(title, image: icon, selection: value, content: options, currentValueLabel: current)),
        ]
        let combined = [
            AnyView(Picker(sources: choices, selection: \.index, content: options, label: { Text("Option") }, currentValueLabel: current)),
            AnyView(Picker(key, sources: choices, selection: \.index, content: options)),
            AnyView(Picker(resource, sources: choices, selection: \.index, content: options)),
            AnyView(Picker(title, sources: choices, selection: \.index, content: options)),
            AnyView(Picker(key, sources: choices, selection: \.index, content: options, currentValueLabel: current)),
            AnyView(Picker(resource, sources: choices, selection: \.index, content: options, currentValueLabel: current)),
            AnyView(Picker(title, sources: choices, selection: \.index, content: options, currentValueLabel: current)),
            AnyView(Picker(key, systemImage: "sun.max", sources: bindings, selection: \.self, content: options)),
            AnyView(Picker(resource, systemImage: "sun.max", sources: bindings, selection: \.self, content: options)),
            AnyView(Picker(title, systemImage: "sun.max", sources: bindings, selection: \.self, content: options)),
            AnyView(Picker(key, systemImage: "sun.max", sources: bindings, selection: \.self, content: options, currentValueLabel: current)),
            AnyView(Picker(resource, systemImage: "sun.max", sources: bindings, selection: \.self, content: options, currentValueLabel: current)),
            AnyView(Picker(title, systemImage: "sun.max", sources: bindings, selection: \.self, content: options, currentValueLabel: current)),
            AnyView(Picker(key, image: icon, sources: bindings, selection: \.self, content: options)),
            AnyView(Picker(resource, image: icon, sources: bindings, selection: \.self, content: options)),
            AnyView(Picker(title, image: icon, sources: bindings, selection: \.self, content: options)),
            AnyView(Picker(key, image: icon, sources: bindings, selection: \.self, content: options, currentValueLabel: current)),
            AnyView(Picker(resource, image: icon, sources: bindings, selection: \.self, content: options, currentValueLabel: current)),
            AnyView(Picker(title, image: icon, sources: bindings, selection: \.self, content: options, currentValueLabel: current)),
        ]
        for (views, expected) in [(single, [2, 1]), (combined, [2, 2])] {
            for view in views {
                choices.forEach { $0.selected = 1 }
                let hosted = Hosted(view.pickerStyle(.segmented))
                await hosted.settle()
                let segments = try #require(hosted.all(UISegmentedControl.self).first)
                #expect(segments.numberOfSegments == 2 && segments.selectedSegmentIndex == 0)
                #expect(segments.titleForSegment(at: 1) == "Night")
                segments.selectedSegmentIndex = 1
                segments.sendActions(for: .valueChanged)
                #expect(choices.map(\.selected) == expected)
            }
        }
    }

    @Test func togglingAMixedGroupSetsEverySource() async throws {
        let choices = [Choice(), Choice()]
        let toggles = [
            AnyView(Toggle(sources: choices, isOn: \.flag) { Text("Option") }),
            AnyView(Toggle(key, sources: choices, isOn: \.flag)),
            AnyView(Toggle(resource, sources: choices, isOn: \.flag)),
            AnyView(Toggle(title, sources: choices, isOn: \.flag)),
            AnyView(Toggle(key, systemImage: "sun.max", sources: choices, isOn: \.flag)),
            AnyView(Toggle(resource, systemImage: "sun.max", sources: choices, isOn: \.flag)),
            AnyView(Toggle(title, systemImage: "sun.max", sources: choices, isOn: \.flag)),
            AnyView(Toggle(key, image: icon, sources: choices, isOn: \.flag)),
            AnyView(Toggle(resource, image: icon, sources: choices, isOn: \.flag)),
            AnyView(Toggle(title, image: icon, sources: choices, isOn: \.flag)),
        ]
        for toggle in toggles {
            choices[0].enabled = true
            choices[1].enabled = false
            let hosted = Hosted(toggle)
            await hosted.settle()
            #expect(hosted.texts.contains(title))
            let control = try #require(hosted.all(UISwitch.self).first)
            #expect(!control.isOn)
            for enabled in [true, false] {
                control.setOn(enabled, animated: false)
                control.sendActions(for: .valueChanged)
                #expect(choices.allSatisfy { $0.enabled == enabled })
            }
        }
    }

    @Test func titledAndIllustratedButtonsInvokeTheActionOnce() async {
        var taps = 0
        let action = { taps += 1 }
        let buttons = [
            AnyView(Button(resource, action: action)),
            AnyView(Button(resource, role: .cancel, action: action)),
            AnyView(Button(key, systemImage: "sun.max", action: action)),
            AnyView(Button(resource, systemImage: "sun.max", action: action)),
            AnyView(Button(title, systemImage: "sun.max", action: action)),
            AnyView(Button(key, systemImage: "sun.max", role: .destructive, action: action)),
            AnyView(Button(resource, systemImage: "sun.max", role: .destructive, action: action)),
            AnyView(Button(title, systemImage: "sun.max", role: .destructive, action: action)),
            AnyView(Button(key, image: icon, action: action)),
            AnyView(Button(resource, image: icon, action: action)),
            AnyView(Button(title, image: icon, action: action)),
            AnyView(Button(key, image: icon, role: .destructive, action: action)),
            AnyView(Button(resource, image: icon, role: .destructive, action: action)),
            AnyView(Button(title, image: icon, role: .destructive, action: action)),
        ]
        for button in buttons {
            let hosted = Hosted(button)
            await hosted.settle()
            let before = taps
            await hosted.tap(text: title)
            #expect(taps == before + 1)
        }
    }

    @Test func menuPrimaryActionsAreIndependentOfTheirCommands() async throws {
        var selected = 0
        let primary = { selected += 1 }
        let commands = { Button("Close") { selected += 10 } }
        let plain = [
            AnyView(Menu(key, content: commands)),
            AnyView(Menu(resource, content: commands)),
            AnyView(Menu(title, content: commands)),
            AnyView(Menu(key, systemImage: "sun.max", content: commands)),
            AnyView(Menu(resource, systemImage: "sun.max", content: commands)),
            AnyView(Menu(title, systemImage: "sun.max", content: commands)),
            AnyView(Menu(key, image: icon, content: commands)),
            AnyView(Menu(resource, image: icon, content: commands)),
            AnyView(Menu(title, image: icon, content: commands)),
        ]
        let withAction = [
            AnyView(Menu(key, content: commands, primaryAction: primary)),
            AnyView(Menu(resource, content: commands, primaryAction: primary)),
            AnyView(Menu(title, content: commands, primaryAction: primary)),
            AnyView(Menu(key, systemImage: "sun.max", content: commands, primaryAction: primary)),
            AnyView(Menu(resource, systemImage: "sun.max", content: commands, primaryAction: primary)),
            AnyView(Menu(key, image: icon, content: commands, primaryAction: primary)),
            AnyView(Menu(resource, image: icon, content: commands, primaryAction: primary)),
        ]
        for (menus, hasAction) in [(plain, false), (withAction, true)] {
            for menu in menus {
                let hosted = Hosted(menu.menuStyle(.button).menuOrder(.fixed).menuIndicator(.visible))
                await hosted.settle()
                let button = try #require(hosted.all(_MenuButton.self).first)
                #expect(button.showsMenuAsPrimaryAction == !hasAction)
                #expect(button.menu?.children.count == 1 && button.menu?.children.first?.title == "Close")
                #expect(hosted.texts.contains(title))
                if hasAction {
                    let before = selected
                    button.sendActions(for: .touchUpInside)
                    #expect(selected == before + 1)
                }
            }
        }
    }

    @Test func emptyStateLabelsShowTheirDescription() async {
        let detail = Text("Try again")
        let states = [
            AnyView(ContentUnavailableView(key, image: "empty", description: detail)),
            AnyView(ContentUnavailableView(resource, image: "empty", description: detail)),
            AnyView(ContentUnavailableView(title, image: "empty", description: detail)),
            AnyView(ContentUnavailableView(key, systemImage: "folder", description: detail)),
            AnyView(ContentUnavailableView(resource, systemImage: "folder", description: detail)),
            AnyView(ContentUnavailableView(title, systemImage: "folder", description: detail)),
        ]
        for state in states {
            let hosted = Hosted(state)
            await hosted.settle()
            #expect(hosted.texts.contains(title) && hosted.texts.contains("Try again"))
        }
    }
}
}
