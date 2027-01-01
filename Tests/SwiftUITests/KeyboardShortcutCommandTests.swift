import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

/// What the buttons and commands below ran, for scenes that can't capture the test's locals.
@MainActor private enum ShortcutLog {
    static var entries: [String] = []
}

private struct EditorCommands: Commands {
    var body: some Commands {
        CommandMenu("Story") {
            Button("Publish") { ShortcutLog.entries.append("publish") }.keyboardShortcut("p")
            Button("Preview") { ShortcutLog.entries.append("preview") }
        }
    }
}

private struct EditorApp: App {
    var body: some Scene {
        WindowGroup { Text("Editor") }
            .commands {
                EditorCommands()
                CommandGroup(after: .newItem) {
                    Button("Duplicate") { ShortcutLog.entries.append("duplicate") }.keyboardShortcut("d", modifiers: [.command, .shift])
                }
            }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite(.serialized) struct KeyboardShortcutCommandTests {
    /// Android key codes of the keys pressed below.
    static let s: Int32 = 47, p: Int32 = 44, d: Int32 = 32, enter: Int32 = 66, escape: Int32 = 111

    /// Runs `body` with an app of its own, as the app's key window needs.
    private func withApp(_ body: () async throws -> Void) async rethrows {
        let saved = UIApplication._shared
        UIApplication._shared = UIApplication()
        defer { UIApplication._shared = saved }
        try await body()
    }

    /// Presses and releases a key with Ctrl (Android keyboards' Command) and `extra` modifiers held; whether it did something.
    @discardableResult
    private func press(_ code: Int32, _ characters: String, shift: Bool = false, ctrl: Bool = true) -> Bool {
        var modifiers: UInt32 = ctrl ? KeyCodes.ctrlOn : 0
        if shift { modifiers |= KeyCodes.shiftOn }
        let handled = _KeyRouter.handle(PlatformKey(code: code, isDown: true, characters: characters, modifiers: modifiers, timestamp: 1), app: UIApplication._shared!)
        _ = _KeyRouter.handle(PlatformKey(code: code, isDown: false, characters: characters, modifiers: modifiers, timestamp: 1), app: UIApplication._shared!)
        return handled
    }

    private func titles(_ commands: [UIKeyCommand]) -> [String] { commands.map { $0.discoverabilityTitle ?? $0.title } }

    @Test func aButtonsShortcutPressesItFromAHardwareKeyboard() async {
        await withApp {
            var saves = 0, sends = 0
            let hosted = Hosted(VStack {
                Button("Save") { saves += 1 }.keyboardShortcut("s")
                Button("Send") { sends += 1 }.keyboardShortcut("s", modifiers: [.command, .shift]).disabled(true)
            })
            hosted.window.makeKey()
            await hosted.settle()
            #expect(press(Self.s, "s"))
            #expect(saves == 1)
            // Without Ctrl the key types; the disabled button's shortcut does nothing.
            #expect(!press(Self.s, "s", ctrl: false))
            press(Self.s, "S", shift: true)
            #expect(saves == 1 && sends == 0)
            let commands = hosted.controller.keyCommands ?? []
            let save = commands.first { $0.discoverabilityTitle == "Save" }
            #expect(save?.input == "s" && save?.modifierFlags == .command)
            #expect(titles(commands).contains("Send"))
        }
    }

    @Test func defaultAndCancelActionsAnswerReturnAndEscape() async {
        await withApp {
            var log: [String] = []
            let hosted = Hosted(HStack {
                Button("Cancel") { log.append("cancel") }.keyboardShortcut(.cancelAction)
                Button("Done") { log.append("done") }.keyboardShortcut(.defaultAction)
            })
            hosted.window.makeKey()
            await hosted.settle()
            press(Self.enter, "\r", ctrl: false)
            press(Self.escape, "\u{1B}", ctrl: false)
            #expect(log == ["done", "cancel"])
        }
    }

    @Test func aShortcutGoesWithItsButton() async {
        await withApp {
            var count = 0
            struct Toggled: View {
                @State var shown = true
                let run: () -> Void
                var body: some View {
                    VStack {
                        if shown { Button("Refresh", action: run).keyboardShortcut("r") }
                        Button("Hide") { shown = false }
                    }
                }
            }
            let hosted = Hosted(Toggled { count += 1 })
            hosted.window.makeKey()
            await hosted.settle()
            #expect(titles(hosted.controller.keyCommands ?? []) == ["Refresh"])
            await hosted.tap(text: "Hide")
            #expect(!hosted.texts.contains("Refresh"))
            #expect(hosted.controller.keyCommands?.isEmpty ?? true)
            #expect(!press(46, "r"))
            #expect(count == 0)
        }
    }

    @Test func sceneCommandsWorkFromTheKeyboardAndListTheirShortcuts() async {
        await withApp {
            ShortcutLog.entries = []
            let controller = _SwiftUIAppRunner.makeRootController(for: EditorApp())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
            Platforms.current = HeadlessPlatform()
            window.rootViewController = controller
            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()
            #expect(press(Self.p, "p"))
            #expect(press(Self.d, "D", shift: true))
            #expect(ShortcutLog.entries == ["publish", "duplicate"])
            let listed = titles(_ShortcutsOverlay.commands())
            #expect(listed.contains("Publish") && listed.contains("Duplicate"))
            // A command without a shortcut is in the menu but not in the shortcuts list.
            #expect(!listed.contains("Preview"))
            window.rootViewController = nil
            window.isHidden = true
            UIMainMenuSystem.shared._additionalBuilders.removeAll()
        }
    }
}
}
