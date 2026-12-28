import Foundation
import Testing
@testable import UserNotifications
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct BarInteractionJourneyTests {
        @Test func navigationAndToolbarUseIndependentCopies() throws {
            let item = UIBarButtonItemAppearance()
            item.normal.titleTextAttributes = [.foregroundColor: UIColor.red]
            let copy: UIBarButtonItemAppearance = item.copy()
            let second = try #require(item.copy(with: nil) as? UIBarButtonItemAppearance)
            item.configureWithDefault(for: .plain)
            #expect(item.normal.titleTextAttributes.isEmpty)
            let nav = UINavigationBarAppearance(idiom: .phone)
            let toolbar = UIToolbarAppearance()
            nav.doneButtonAppearance = copy
            toolbar.doneButtonAppearance = second
            #expect(nav.idiom == .phone)
            #expect(nav.doneButtonAppearance.normal.titleTextAttributes[.foregroundColor] != nil)
            #expect(toolbar.doneButtonAppearance.normal.titleTextAttributes[.foregroundColor] != nil)
            #expect(nav.backIndicatorTransitionMaskImage.size.width > 0)
            let bar = UINavigationBar()
            let decoded = try #require(UINavigationItem(coder: NSCoder()))
            bar.pushItem(decoded, animated: false)
            #expect(bar.topItem?.overflowPresentationSource == nil)
            #expect(bar.behavioralStyle == .pad)
            #expect(bar.currentNSToolbarSection == .none)
            #expect(UIToolbar().intrinsicContentSize.height > 0)
        }

        @Test func replacePointerAndSelectionInteractions() {
            let parent = UIView()
            let child = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
            parent.addSubview(child)
            let environment: any UIFocusEnvironment = parent
            #expect(environment.contains(child))
            #expect(child.contextMenuInteraction?.view === child)
            let pointer = UIPointerInteraction()
            let band = UIBandSelectionInteraction()
            child.interactions = [pointer, band]
            pointer.invalidate()
            #expect(child.contextMenuInteraction == nil)
            #expect(pointer.view === child && band.initialModifierFlags.isEmpty)
            child.interactions = [band]
            #expect(pointer.view == nil && band.view === child)
            child.interactions = []
            #expect(band.view == nil)
        }

        @Test func menuAndKeyboardCommands() {
            let vc = UIViewController()
            let key = UIKeyCommand(input: "s", modifierFlags: .command, action: "save:")
            vc.addKeyCommand(key)
            #expect(_KeyCommandRouter.commands(of: vc).contains { $0 === key })
            vc.removeKeyCommand(key)
            #expect(!_KeyCommandRouter.commands(of: vc).contains { $0 === key })
            let system = UIMainMenuSystem()
            let root = UIMenu(title: "File", children: [key])
            let builder: any UIMenuBuilder = _MenuBuilder(system: system, root: root)
            let extra = UIKeyCommand(input: "r", modifierFlags: .command, action: "revert:")
            builder.insertElements([extra], afterCommand: "save:", propertyList: nil)
            #expect((builder as? _MenuBuilder)?.root.children.last === extra)
            var builds = 0
            system.setBuildConfiguration(.init()) { _ in builds += 1 }
            _ = system._builtMenu()
            system.setNeedsRevalidate()
            _ = system._builtMenu()
            #expect(builds == 1)
        }

        @Test func responseUsesAConnectedSceneIfPresent() {
            let request = UNNotificationRequest(identifier: "preview", content: UNMutableNotificationContent(), trigger: nil)
            let notification = UNNotification(date: Date(), request: request)
            let response = UNNotificationResponse(notification: notification, actionIdentifier: UNNotificationDefaultActionIdentifier)
            let scenes = UIApplication._shared?.connectedScenes ?? []
            if let scene = response.targetScene {
                #expect(scenes.contains(scene))
            } else {
                #expect(scenes.isEmpty)
            }
        }

        private final class Picker: NSObject, UIImagePickerControllerDelegate {}
        @Test func placementAndOptionalPickerCallback() {
            let regular: any UIWindowScenePlacement = .standard()
            let prominent: any UIWindowScenePlacement = .prominent()
            #expect(regular is UIWindowSceneStandardPlacement)
            #expect(prominent is UIWindowSceneProminentPlacement)
            let picker = UIImagePickerController()
            let delegate = Picker()
            delegate.imagePickerController(picker, didFinishPickingMediaWithInfo: [:])
            #expect(picker.presentingViewController == nil)
        }
    }
}
