import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct StateRestorationIdentifierTests {
        private final class Delegate: UIResponder, UIApplicationDelegate {
            var shouldSave = true
            var shouldRestore = true
            var restoredVersion: Int?
            func application(_ application: UIApplication, shouldSaveSecureApplicationState coder: NSCoder) -> Bool { shouldSave }
            func application(_ application: UIApplication, shouldRestoreSecureApplicationState coder: NSCoder) -> Bool { shouldRestore }
            func application(_ application: UIApplication, willEncodeRestorableStateWith coder: NSCoder) {
                coder.encode(7, forKey: "version")
            }
            func application(_ application: UIApplication, didDecodeRestorableStateWith coder: NSCoder) {
                restoredVersion = coder.containsValue(forKey: "version") ? coder.decodeInteger(forKey: "version") : 0
            }
        }

        private final class Pane: UIViewController {
            var page = 0
            var restored: [Int] = []
            override func encodeRestorableState(with coder: NSCoder) { coder.encode(page, forKey: "page") }
            override func decodeRestorableState(with coder: NSCoder) { page = coder.decodeInteger(forKey: "page") }
            override func applicationFinishedRestoringState() { restored.append(page) }
        }

        @Test func rebuildingTheHierarchyMatchesOnlyContinuousIdentifierPaths() throws {
            let previous = UIApplication._shared
            let service = SystemPlatforms.override
            let system = HeadlessSystem()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            system.filesDirectory = folder.path
            SystemPlatforms.override = system
            let app = UIApplication()
            UIApplication._shared = app
            let delegate = Delegate()
            app.delegate = delegate
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 670))
            defer {
                window.isHidden = true
                window.rootViewController = nil
                SystemPlatforms.override = service
                UIApplication._shared = previous
                try? FileManager.default.removeItem(at: folder)
            }
            try #require(_StateRestoration.directory.path.hasPrefix(folder.path))
            let root = Pane()
            root.restorationIdentifier = "Library"
            root.page = 2
            let list = Pane()
            list.restorationIdentifier = "List"
            list.page = 11
            root.addChild(list)
            let transient = Pane()
            root.addChild(transient)
            let orphan = Pane()
            orphan.restorationIdentifier = "Orphan"
            orphan.page = 27
            transient.addChild(orphan)
            window.rootViewController = root
            window.makeKeyAndVisible()
            let detail = Pane()
            detail.restorationIdentifier = "Detail"
            detail.page = 32
            root.present(detail, animated: false)
            _StateRestoration.save(app)
            let archive = try Data(contentsOf: _StateRestoration.applicationFile)
            let values = try PropertyListSerialization.propertyList(from: archive, format: nil)
            var saved = try #require(values as? [String: Data])
            #expect(Set(saved.keys) == ["#application", "Library", "Library/List", "Library/Detail"])
            root.dismiss(animated: false)

            let replacement = Pane()
            replacement.restorationIdentifier = "Library"
            let newList = Pane()
            newList.restorationIdentifier = "List"
            replacement.addChild(newList)
            let additional = Pane()
            additional.restorationIdentifier = "New"
            replacement.addChild(additional)
            window.rootViewController = replacement
            let newDetail = Pane()
            newDetail.restorationIdentifier = "Detail"
            replacement.present(newDetail, animated: false)
            delegate.shouldRestore = false
            _StateRestoration.restoreApplication(app)
            #expect(delegate.restoredVersion == nil && newList.restored.isEmpty)
            delegate.shouldRestore = true
            _StateRestoration.restoreApplication(app)
            #expect(delegate.restoredVersion == 7)
            #expect(replacement.restored == [2] && newList.restored == [11])
            #expect(newDetail.restored == [32] && additional.restored.isEmpty)
            saved.removeValue(forKey: "#application")
            let oldFormat = try PropertyListSerialization.data(fromPropertyList: saved, format: .binary, options: 0)
            try oldFormat.write(to: _StateRestoration.applicationFile)
            _StateRestoration.restoreApplication(app)
            #expect(delegate.restoredVersion == 0 && newDetail.restored == [32, 32])
            replacement.dismiss(animated: false)
            delegate.shouldSave = false
            _StateRestoration.save(app)
            #expect(!FileManager.default.fileExists(atPath: _StateRestoration.applicationFile.path))
        }
    }
}
