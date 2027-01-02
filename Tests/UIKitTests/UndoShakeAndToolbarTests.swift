import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct UndoShakeAndToolbarTests {
        private final class Counter: @unchecked Sendable {
            var value = 0

            private func change(by delta: Int, using manager: UndoManager) {
                value += delta
                manager.registerUndo(withTarget: self) { [weak manager] target in
                    if let manager { target.change(by: -delta, using: manager) }
                }
            }

            func increment(_ manager: UndoManager) {
                manager.beginUndoGrouping()
                change(by: 1, using: manager)
                manager.setActionName("Increment")
                manager.endUndoGrouping()
            }
        }

        @Test func shakeRoutesToTheWindowAndDistinguishesRedoOnlyFromMixedHistory() throws {
            useTestFonts()
            _ = UIResponder._firstResponder?.resignFirstResponder()
            let previous = UIApplication._shared
            let app = UIApplication()
            UIApplication._shared = app
            let root = UIViewController()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 640))
            window.rootViewController = root
            window.makeKeyAndVisible()
            defer {
                root.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
                UIApplication._shared = previous
            }
            let manager = try #require(window.undoManager)
            manager.groupsByEvent = false
            let counter = Counter()
            counter.increment(manager)
            counter.increment(manager)
            app.applicationSupportsShakeToEdit = false
            _ShakeToEdit.chainEnded(.motionShake)
            #expect(root.presentedViewController == nil)
            app.applicationSupportsShakeToEdit = true
            for (title, nextValue) in [("Undo", 1), ("Redo", 2), ("Undo", 1), ("Undo", 0), ("Redo", 1)] {
                _ShakeToEdit.chainEnded(.motionShake)
                let alert = try #require(root.presentedViewController as? UIAlertController)
                alert._transitionCoordinator?.completeTransition(true)
                _ShakeToEdit.chainEnded(.motionShake)
                #expect(alert.presentedViewController == nil)
                let action = try #require(alert.actions.first { $0.title == title })
                alert._perform(action)
                alert._transitionCoordinator?.completeTransition(true)
                #expect(counter.value == nextValue)
            }
        }

        @Test func documentToolbarReplaysUndoneGroupsAndUpdatesItsButtons() throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("counter.txt")
            let document = UIDocument(fileURL: url)
            let manager = try #require(document.undoManager)
            manager.groupsByEvent = false
            let counter = Counter()
            counter.increment(manager)
            let controller = UIDocumentViewController(document: document)
            let items = controller.undoRedoItemGroup.barButtonItems
            try #require(items.count == 2)
            items[0]._fire()
            #expect(counter.value == 0 && items[1].isEnabled)
            items[1]._fire()
            #expect(counter.value == 1 && !items[1].isEnabled)
        }
    }
}
