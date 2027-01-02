import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct LocalizedActionJourneyTests {
    @Test func localizedPromptsKeepTheirPayloadAndDismissOnAcceptance() async throws {
        let row = Text("Record")
        let title = LocalizedStringResource("Archive")
        let binding = State(initialValue: false).projectedValue
        var archived: [String] = []
        let action = { Button("Accept") { archived.append("Current") } }
        let archive = { (name: String) in Button("Accept") { archived.append(name) } }
        let note = { Text("Final") }
        let describe = { (name: String) in Text(name) }
        let ordinary = [
            AnyView(row.alert(title, isPresented: binding, actions: action)),
            AnyView(row.alert(title, isPresented: binding, actions: action, message: note)),
            AnyView(row.alert(title, isPresented: binding, presenting: "Draft", actions: archive)),
            AnyView(row.alert(String("Archive"), isPresented: binding, presenting: "Draft", actions: archive)),
            AnyView(row.alert(title, isPresented: binding, presenting: "Draft", actions: archive, message: describe))
        ]
        let sheets = [
            AnyView(row.confirmationDialog(title, isPresented: binding, titleVisibility: .visible, actions: action)),
            AnyView(row.confirmationDialog(title, isPresented: binding, titleVisibility: .visible, actions: action, message: note)),
            AnyView(row.confirmationDialog(String("Archive"), isPresented: binding, titleVisibility: .visible, actions: action, message: note))
        ]
        let messages: [String?] = [nil, "Final", nil, nil, "Draft", nil, "Final", "Final"]
        for (index, view) in (ordinary + sheets).enumerated() {
            binding.wrappedValue = true
            let host = Hosted(view)
            await host.finishTransitions()
            let alert = try #require(host.controller.presentedViewController as? UIAlertController)
            #expect(alert.title == "Archive" && alert.message == messages[index])
            #expect(alert.preferredStyle == (index < ordinary.count ? .alert : .actionSheet))
            let accept = try #require(alert.actions.first { $0.title == "Accept" })
            alert._perform(accept)
            await host.finishTransitions()
            #expect(!binding.wrappedValue && host.controller.presentedViewController == nil)
        }
        #expect(archived == ["Current", "Current", "Draft", "Draft", "Draft", "Current", "Current", "Current"])
    }

    @Test func localizedLabelsContainNamedImagesAndPickersRetainTheirColorBindings() {
        let icon = SwiftUI.ImageResource(name: "archive", bundle: .main)
        let color = State(initialValue: Color.red)
        let native = State(initialValue: UIColor.blue.cgColor)
        let tint = ColorPicker(LocalizedStringResource("Tint"), selection: color.projectedValue, supportsOpacity: false)
        let fill = ColorPicker(LocalizedStringResource("Fill"), selection: native.projectedValue)
        let host = Hosted(VStack {
            Label(LocalizedStringResource("Records"), image: "archive")
            Label(LocalizedStringKey("Past"), image: icon)
            Label(LocalizedStringResource("Recent"), image: icon)
            tint
            fill
        })
        #expect(host.texts == ["Records", "Past", "Recent", "Tint", "Fill"])
        tint.selection.wrappedValue = .blue
        fill.selection.wrappedValue = .red
        #expect(color.wrappedValue.uiColor == UIColor.blue && native.wrappedValue == UIColor.red.cgColor)
        #expect(!tint.supportsOpacity && fill.supportsOpacity)
    }

    @Test func localizedNavigationPushesTheDestinationAndConveysItsMetadata() async throws {
        let archive = LocalizedStringResource("Archive")
        let status = LocalizedStringResource("Status")
        let first = AccessibilityCustomContentKey(status, id: "current")
        let second = AccessibilityCustomContentKey(status)
        #expect(first.id == "current" && second.id != first.id)
        #expect(AccessibilityActionCategory(status) == AccessibilityActionCategory(Text("Status")))
        let row = Text("Invoice").accessibilityLabel("Invoice").accessibilityValue(LocalizedStringResource("Paid"))
            .accessibilityCustomContent(status, Text("Paid"))
            .accessibilityCustomContent(LocalizedStringResource("Month"), LocalizedStringResource("May"))
            .accessibilityCustomContent(LocalizedStringResource("Total"), String("20"))
        let host = Hosted(NavigationStack {
            NavigationLink(archive) { row }
                .badge(LocalizedStringKey("New")).badge(LocalizedStringResource("One"))
                .navigationTitle(LocalizedStringResource("Library")).navigationSubtitle(LocalizedStringResource("Saved"))
        })
        let nav = try #require(host.controller.children.compactMap { $0 as? UINavigationController }.first)
        #expect(nav.viewControllers.count == 1)
        await host.tap(text: "Archive")
        await host.finishTransitions()
        #expect(nav.viewControllers.count == 2 && host.texts.contains("Invoice"))
        let accessible = try #require(host.all(_AccessibilityView.self).first { $0.accessibilityLabel == "Invoice" })
        #expect(accessible.accessibilityValue == "Paid")
    }

    @Test func primitiveStyleBodiesAndReconstructedButtonUseTheOriginalAction() async {
        var count = 0
        let configuration = PrimitiveButtonStyleConfiguration(role: .destructive, label: .init(view: Text("Remove"))) {
            count += 1
        }
        func render(_ style: some PrimitiveButtonStyle) -> AnyView {
            AnyView(style.makeBody(configuration: configuration))
        }
        let buttons = [
            AnyView(Button(configuration)), render(.automatic), render(.plain), render(.borderless),
            render(.bordered), render(.borderedProminent), render(.glass(.regular)), render(.glassProminent)
        ]
        for (index, button) in buttons.enumerated() {
            let host = Hosted(button.buttonBorderShape(.roundedRectangle(radius: 8)).buttonRepeatBehavior(.disabled))
            await host.tap(text: "Remove")
            #expect(count == index + 1)
        }
    }

    @Test func shortcutAndMenuVariantsLeaveThePrimaryTapIntact() async {
        let key = KeyEquivalent(Character("r"))
        let standard = KeyboardShortcut(key, modifiers: .command)
        let localized = KeyboardShortcut(key, modifiers: .command, localization: .withoutMirroring)
        let shifted = KeyboardShortcut(key, modifiers: [.command, .shift])
        #expect(Set([key, "r", KeyEquivalent.return]).count == 2)
        #expect(Set([standard, localized, shifted]).count == 2)
        var count = 0
        var states: [Bool] = []
        let menu: ContextMenu<Text>? = nil
        let row = Button("Read") { count += 1 }
            .keyboardShortcut(key, modifiers: .command).keyboardShortcut(shifted)
            .keyboardShortcut(key, modifiers: .command, localization: .automatic)
            .swipeActions(edge: .leading) { Button("Pin") { count += 10 } }
            .swipeActions(edge: .trailing, allowsFullSwipe: false, content: { Text("Delete") },
                          onPresentationChanged: { states.append($0) })
            .contextMenu(menuItems: { Text("Open") }, preview: { Text("Preview") })
            .contextMenu(menu)
        let host = Hosted(row)
        await host.tap(text: "Read")
        #expect(count == 1 && states.isEmpty && host.texts == ["Read"])
    }
}
}
