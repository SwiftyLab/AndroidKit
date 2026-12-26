import Foundation
import Testing
@testable import SwiftUI

// The tab bar's bottom accessory, the find navigator of text editors and the actions of a section.

private struct AccessoryHost: View {
    @State var enabled = true
    var body: some View {
        TabView {
            Text("Home page").tabItem { Label("Home", systemImage: "house") }
            Text("Other page").tabItem { Label("Other", systemImage: "star") }
        }
        .tabViewBottomAccessory(isEnabled: enabled) {
            AccessoryContent(toggle: $enabled)
        }
    }
}

private struct AccessoryContent: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Binding var toggle: Bool
    var body: some View {
        Button(placement == .expanded ? "Now playing, expanded" : "Now playing") { toggle = false }
    }
}

private struct FindHost: View {
    @State var text = "one two one"
    @State var finding = false
    var replace = true
    var body: some View {
        VStack {
            TextEditor(text: $text)
                .findNavigator(isPresented: $finding)
                .replaceDisabled(!replace)
            Text(finding ? "Finding" : "Not finding")
            Button("Find") { finding = true }
        }
    }
}

private struct SectionHost: View {
    @State var added = 0
    var body: some View {
        List {
            Section("Favorites") {
                Text("Added \(added)")
            }
            .sectionActions {
                Button("Add") { added += 1 }
            }
            Section("Others") {
                Text("Row")
            }
        }
    }
}

private struct SelectionHost: View {
    @State var text = "hello world"
    @State var selection: TextSelection?
    var body: some View {
        VStack {
            TextEditor(text: $text, selection: $selection)
            TextField("Field", text: $text, selection: $selection)
            Text("Selected: \(selected)")
            Button("Select world") {
                selection = TextSelection(range: text.range(of: "world")!)
            }
        }
    }

    var selected: String {
        guard case .selection(let range)? = selection?.indices, range.upperBound <= text.endIndex else { return "none" }
        return String(text[range])
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct AccessoryFindSectionTests {
    @Test func bottomAccessoryShowsAboveTheTabBar() async throws {
        let hosted = Hosted(AccessoryHost())
        await hosted.settle()
        let tabs = try #require(hosted.controller.children.compactMap { $0 as? UITabBarController }.first)
        let accessory = try #require(tabs.bottomAccessory)
        #expect(accessory.contentView.traitCollection.tabAccessoryEnvironment == .regular)
        // The content reads the placement, and sits above the bar.
        #expect(hosted.texts.contains("Now playing, expanded"))
        let frame = try #require(hosted.frame(of: "Now playing, expanded"))
        let bar = tabs.tabBar.convert(tabs.tabBar.bounds, to: hosted.view)
        #expect(frame.maxY <= bar.minY)
        #expect(frame.minY >= bar.minY - 60)
        // The pages' safe area ends above it.
        let page = try #require(tabs.selectedViewController)
        #expect(page.view.safeAreaInsets.bottom >= 48)
        // Turned off, it's gone.
        await hosted.tap(text: "Now playing, expanded")
        await hosted.settle()
        #expect(tabs.bottomAccessory == nil)
        #expect(!hosted.texts.contains("Now playing, expanded"))
    }

    @Test func pagesDontSeeThePlacement() async throws {
        struct Reader: View {
            @Environment(\.tabViewBottomAccessoryPlacement) private var placement
            var body: some View { Text(placement == nil ? "No placement" : "Placement") }
        }
        let hosted = Hosted(TabView { Reader().tabItem { Text("One") } }.tabViewBottomAccessory { Text("Accessory") })
        await hosted.settle()
        #expect(hosted.texts.contains("No placement"))
        #expect(hosted.texts.contains("Accessory"))
    }

    @Test func findNavigatorFollowsTheBinding() async throws {
        let hosted = Hosted(FindHost())
        await hosted.settle()
        let textView = try #require(hosted.all(UITextView.self).first)
        let interaction = try #require(textView.findInteraction)
        #expect(!interaction.isFindNavigatorVisible)
        await hosted.tap(text: "Find")
        await hosted.settle()
        #expect(interaction.isFindNavigatorVisible)
        #expect(interaction.activeFindSession?.allowsReplacement == true)
        // Closing the navigator sets the binding false.
        interaction.dismissFindNavigator()
        await hosted.settle()
        #expect(hosted.texts.contains("Not finding"))
    }

    @Test func findAndReplaceCanBeTurnedOff() async throws {
        let noReplace = Hosted(FindHost(replace: false))
        await noReplace.settle()
        let textView = try #require(noReplace.all(UITextView.self).first)
        #expect(!textView.supportsTextReplacement)
        let disabled = Hosted(TextEditor(text: .constant("text")).findDisabled())
        await disabled.settle()
        #expect(try #require(disabled.all(UITextView.self).first).findInteraction == nil)
        let enabled = Hosted(TextEditor(text: .constant("text")))
        await enabled.settle()
        #expect(try #require(enabled.all(UITextView.self).first).isFindInteractionEnabled)
    }

    @Test func sectionActionsShowInTheHeader() async throws {
        let hosted = Hosted(SectionHost())
        await hosted.settle()
        let header = try #require(hosted.frame(of: "Favorites"))
        let add = try #require(hosted.frame(of: "Add"))
        // At the trailing end of the header's line, and only in that section's.
        #expect(abs(add.midY - header.midY) < 12)
        #expect(add.minX > header.maxX)
        #expect(hosted.frames(of: "Add").count == 1)
        await hosted.tap(text: "Add")
        await hosted.settle()
        #expect(hosted.texts.contains("Added 1"))
    }

    @Test func selectionBindingsFollowAndMoveTheSelection() async throws {
        let hosted = Hosted(SelectionHost())
        await hosted.settle()
        #expect(hosted.texts.contains("Selected: none"))
        let textView = try #require(hosted.all(UITextView.self).first)
        let field = try #require(hosted.all(UITextField.self).first)
        // Setting the binding moves both selections.
        await hosted.tap(text: "Select world")
        await hosted.settle()
        #expect(hosted.texts.contains("Selected: world"))
        #expect(textView.selectedRange == NSRange(location: 6, length: 5))
        let range = try #require(field.selectedTextRange)
        #expect(field.offset(from: field.beginningOfDocument, to: range.start) == 6)
        #expect(field.offset(from: range.start, to: range.end) == 5)
        // Selecting in the editor while editing sets the binding.
        #expect(textView.becomeFirstResponder())
        textView.selectedRange = NSRange(location: 0, length: 5)
        await hosted.settle()
        #expect(hosted.texts.contains("Selected: hello"))
    }
}
}
