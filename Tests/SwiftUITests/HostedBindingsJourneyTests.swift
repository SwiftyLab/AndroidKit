import Foundation
import FoundationNetworking
import Testing
@testable import SwiftUI
@testable import UIKit

private struct SizeLabel: View {
    @Environment(\.controlSize) var size
    var body: some View { Text(size == .small ? "Small" : "Other") }
}

private struct ReadingList {
    var selected: String?
    var titles: [String]
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct HostedBindingsJourneyTests {
    @Test func propertyBindingsPreserveTransactionsAndSelectionThroughAnEdit() async throws {
        var model = ReadingList(selected: "April", titles: ["March", "April"])
        var last: Animation?
        let binding = Binding(get: { model }, set: { value, transaction in
            model = value
            last = transaction.animation
        })
        let selected = try #require(Binding<String>(binding.selected))
        let books = binding.titles
        let lastIndex = books.index(before: books.endIndex)
        #expect(Array(books.indices) == [0, 1] && lastIndex == 1)
        let hosted = Hosted(Button("Rename") {
            books[lastIndex].wrappedValue = "May"
            selected.animation(.linear).wrappedValue = "May"
        })
        await hosted.tap(text: "Rename")
        #expect(model.titles == ["March", "May"])
        #expect(model.selected == "May" && last == .linear)
        #expect(selected.wrappedValue == "May")
        binding.selected.wrappedValue = nil
        #expect(Binding<String>(binding.selected) == nil)
        #expect(selected.wrappedValue == "May")
    }

    @Test func storageBindingsWriteToTheirOwnDomains() async throws {
        let key = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: key))
        defer {
            defaults.removeObject(forKey: key)
            _SceneStorageStore.store.removeObject(forKey: "scene." + key)
        }
        var local = AppStorage(wrappedValue: "None", key, store: defaults)
        var scene = SceneStorage(wrappedValue: "None", key)
        let appValue = local.projectedValue
        let sceneValue = scene.projectedValue
        let hosted = Hosted(Button("Remember") {
            appValue.wrappedValue = "Shared"
            sceneValue.wrappedValue = "Window"
        })
        await hosted.tap(text: "Remember")
        local.update()
        scene.update()
        #expect(local.wrappedValue == "Shared")
        #expect(scene.wrappedValue == "Window")
        #expect(defaults.string(forKey: key) == "Shared")
        #expect(SceneStorage(wrappedValue: "Missing", key).wrappedValue == "Window")
    }

    @Test func controllerRetainsReplacedContentAcrossSizeChanges() throws {
        let coder = NSKeyedArchiver(requiringSecureCoding: false)
        let controller = try #require(UIHostingController(coder: coder, rootView: Text("Before")))
        coder.finishEncoding()
        #expect(controller.rootView.plainString(in: EnvironmentValues()) == "Before")
        controller.loadViewIfNeeded()
        controller.rootView = Text("After")
        let child = UIViewController()
        let transition = _TransitionContext(container: controller.view, from: controller, to: child,
                                            fromView: controller.view, toView: child.view, animated: false,
                                            style: .custom, animator: nil, interactor: nil)
        controller.viewWillTransition(to: CGSize(width: 480, height: 320), with: transition)
        controller.preferredContentSizeDidChange(forChildContentContainer: child)
        controller.view.layoutIfNeeded()
        #expect(controller.rootView.plainString(in: EnvironmentValues()) == "After")
        #expect(controller.preferredStatusBarUpdateAnimation == .fade)
        #expect(controller.keyCommands == nil)
        let action = Selector("openReadingList:")
        #expect(!controller.canPerformAction(action, withSender: nil))
        #expect(controller.target(forAction: action, withSender: nil) == nil)
    }

    @Test func presentationSizingRespectsThePreferredContentSize() async {
        let size = CGSize(width: 220, height: 96)
        let root = PresentationSizingRoot { _ in size }
        let context = PresentationSizingContext()
        func proposal<S: PresentationSizing>(_ sizing: S) -> ProposedViewSize {
            sizing.proposedSize(for: root, context: context)
        }
        #expect(proposal(.automatic) == .unspecified)
        #expect(proposal(.form) == .unspecified)
        #expect(proposal(.page) == .unspecified)
        #expect(proposal(FittedPresentationSizing().sticky(horizontal: true, vertical: true)) == ProposedViewSize(size))
        let hosted = Hosted(Text("Protected")
            .interactiveDismissDisabled()
            .presentationBackground(alignment: .top) { Color.green })
        await hosted.settle()
        #expect(hosted.controller.isModalInPresentation)
        #expect(hosted.texts.contains("Protected"))
    }

    @Test func keyboardAndSizeOptionsPreserveTheEnabledControl() async {
        let primary = KeyboardShortcut(.home, modifiers: .command)
        let alternate = KeyboardShortcut(.home, modifiers: .shift)
        #expect(Set([primary, primary, alternate]).count == 2)
        var selected = false
        let hosted = Hosted(VStack {
            SizeLabel().controlSize(ControlSize.small...ControlSize.regular).environment(\.controlSize, .mini)
            Button("Home") { selected = true }
                .buttonSizing(.fitted)
                .keyboardShortcut(Optional(primary))
                .listItemTint(ListItemTint.preferred(.blue))
                .listSectionSpacing(.custom(7))
                .asyncImageURLSession(.shared)
        })
        #expect(hosted.texts.contains("Small"))
        await hosted.tap(text: "Home")
        #expect(selected)
        #expect(ContentSizeCategory.small <= .medium)
        #expect(ContentSizeCategory.large > .small)
        #expect(EditActions<Int>.all.isEmpty)
        #expect(EditActions<String>.all == .delete)
        #expect(EditActions<UnsafeMutableBufferPointer<Int>>.all == .move)
    }
}
}
