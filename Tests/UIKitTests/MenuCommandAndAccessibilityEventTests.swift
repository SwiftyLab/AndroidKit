import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct MenuCommandAndAccessibilityEventTests {
        @Test func menuExtensionSplicesCommandsWithoutMutatingTheOriginalTree() throws {
            var commands: [String] = []
            func command(_ name: String) -> UIAction {
                UIAction(title: name) { _ in commands.append(name) }
            }
            let save = command("Save")
            let group = UIMenu(title: "Changes", children: [save])
            let root = UIMenu(title: "Document", children: [group])
            let builder = _MenuBuilder(system: UIMenuSystem(), root: root)
            #expect(builder.system._builtMenu().children.isEmpty)
            let open = command("Open"), close = command("Close")
            let revert = command("Revert"), duplicate = command("Duplicate")
            builder.insertElements([open], atStartOfMenu: group.identifier)
            builder.insertElements([close], atEndOfMenu: group.identifier)
            builder.insertElements([revert], beforeAction: save.identifier)
            builder.insertElements([duplicate], afterAction: save.identifier)
            #expect(builder.menu(for: group.identifier)?.children.map(\.title) == ["Open", "Revert", "Save", "Duplicate", "Close"])
            let export = command("Export")
            builder.replace(action: duplicate.identifier, with: [export])
            builder.remove(action: revert.identifier)
            let nested = try #require(builder.menu(for: group.identifier))
            #expect(nested.children.map(\.title) == ["Open", "Save", "Export", "Close"])
            #expect(builder.action(for: duplicate.identifier) == nil)
            builder.action(for: export.identifier)?._perform(sender: nested)
            #expect(commands == ["Export"])
            let recent = UIMenu(title: "Recent", children: [command("Resume")])
            let tools = UIMenu(title: "Tools", children: [command("Format")])
            builder.insertSibling(recent, beforeMenu: group.identifier)
            builder.insertSibling(tools, afterMenu: group.identifier)
            builder.insertElements([command("New")], beforeMenu: recent.identifier)
            builder.insertElements([command("Help")], afterMenu: tools.identifier)
            #expect(builder.root.children.map(\.title) == ["New", "Recent", "Changes", "Tools", "Help"])
            builder.replace(menu: recent.identifier, with: recent.children)
            builder.replace(menu: tools.identifier, with: UIMenu(title: "Share", children: [export]))
            #expect(builder.root.children.map(\.title) == ["New", "Resume", "Changes", "Share", "Help"])
            #expect(root.children.count == 1 && group.children.count == 1 && group.children.first === save)
        }

        private func verifyDelivery<M: NotificationCenter.MainActorMessage & _UIKitMessage>(
            _ identifier: NotificationCenter.BaseMessageIdentifier<M>, _ message: M
        ) {
            let center = NotificationCenter.default
            var count = 0
            let token = center.addObserver(of: M.Subject.self, for: identifier) { _ in count += 1 }
            M._post(message, subject: NSObject())
            #expect(count == 1)
            center.removeObserver(token)
            M._post(message, subject: NSObject())
            #expect(count == 1)
        }

        @Test func accessibilityEventsReachTypeObserversWithoutMatchingSubjects() {
            verifyDelivery(.assistiveTouchStatusDidChange, UIAccessibility.AssistiveTouchStatusDidChangeMessage())
            verifyDelivery(.boldTextStatusDidChange, UIAccessibility.BoldTextStatusDidChangeMessage())
            verifyDelivery(.buttonShapesEnabledStatusDidChange, UIAccessibility.ButtonShapesEnabledStatusDidChangeMessage())
            verifyDelivery(.closedCaptioningStatusDidChange, UIAccessibility.ClosedCaptioningStatusDidChangeMessage())
            verifyDelivery(.darkerSystemColorsStatusDidChange, UIAccessibility.DarkerSystemColorsStatusDidChangeMessage())
            verifyDelivery(.grayscaleStatusDidChange, UIAccessibility.GrayscaleStatusDidChangeMessage())
            verifyDelivery(.guidedAccessStatusDidChange, UIAccessibility.GuidedAccessStatusDidChangeMessage())
            verifyDelivery(.hearingDevicePairedEarDidChange, UIAccessibility.HearingDevicePairedEarDidChangeMessage())
            verifyDelivery(.invertColorsStatusDidChange, UIAccessibility.InvertColorsStatusDidChangeMessage())
            verifyDelivery(.monoAudioStatusDidChange, UIAccessibility.MonoAudioStatusDidChangeMessage())
            verifyDelivery(.reduceMotionStatusDidChange, UIAccessibility.ReduceMotionStatusDidChangeMessage())
            verifyDelivery(.reduceTransparencyStatusDidChange, UIAccessibility.ReduceTransparencyStatusDidChangeMessage())
            verifyDelivery(.shakeToUndoDidChange, UIAccessibility.ShakeToUndoDidChangeMessage())
            verifyDelivery(.speakScreenStatusDidChange, UIAccessibility.SpeakScreenStatusDidChangeMessage())
            verifyDelivery(.speakSelectionStatusDidChange, UIAccessibility.SpeakSelectionStatusDidChangeMessage())
            verifyDelivery(.switchControlStatusDidChange, UIAccessibility.SwitchControlStatusDidChangeMessage())
            verifyDelivery(.voiceOverStatusDidChange, UIAccessibility.VoiceOverStatusDidChangeMessage())
            verifyDelivery(.announcementDidFinish, UIAccessibility.AnnouncementDidFinishMessage(announcement: "Train arriving", wasSuccessful: false))
            verifyDelivery(.elementFocused, UIAccessibility.ElementFocusedMessage(element: UILabel()))
            verifyDelivery(.currentInputModeDidChange, UITextInputMode.CurrentInputModeDidChangeMessage())
        }
    }
}
