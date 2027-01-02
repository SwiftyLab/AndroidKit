import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SceneLifecycleJourneyTests {
        private final class Observer: SelectorPerforming {
            var events: [Selector] = []
            func perform(_ selector: Selector, with object: Any?) { events.append(selector) }
        }

        @Test func activationRestoresTheSessionAndItsConnectionInfo() throws {
            let savedApp = UIApplication._shared
            UIApplication._shared = UIApplication()
            defer { UIApplication._shared = savedApp }
            let session = UISceneSession()
            let activity = NSUserActivity(activityType: "example.editor")
            session.stateRestorationActivity = activity
            let shortcut = UIMutableApplicationShortcutItem()
            shortcut.type = "new"
            shortcut.localizedTitle = "New"
            shortcut.localizedSubtitle = "Open draft"
            shortcut.userInfo = ["item": "42" as NSString]
            shortcut.icon = nil
            shortcut.targetContentIdentifier = "draft"
            #expect(shortcut.type == "new" && shortcut.localizedTitle == "New")
            #expect(shortcut.localizedSubtitle == "Open draft" && shortcut.icon == nil)
            #expect(shortcut.targetContentIdentifier as? String == "draft")
            #expect(shortcut.userInfo?["item"] as? String == "42")
            let first = UIApplicationShortcutItem(type: "new", localizedTitle: "New")
            #expect(Set([first, shortcut, UIApplicationShortcutItem(type: "new", localizedTitle: "New")]).count == 2)
            #expect(first.targetContentIdentifier == nil && first.userInfo == nil)
            #expect(UIApplicationShortcutItem().type.isEmpty)
            let options = UIScene.ConnectionOptions()
            options._sourceApplication = "example.sender"
            options._userActivities = [activity]
            options._shortcutItem = shortcut
            let scene = UIWindowScene(session: session, connectionOptions: options)
            scene.extendStateRestoration()
            #expect(session.scene === scene && scene.next === UIApplication.shared)
            #expect(options.sourceApplication == "example.sender" && options.shortcutItem === shortcut)
            #expect(options.userActivities.first === scene.session.stateRestorationActivity)
            #expect(options.notificationResponse == nil && options.handoffUserActivityType == nil)
            #expect(options.sceneAccessoryUserInfo == nil)
            let opening = UIScene.OpenURLOptions(_sourceApplication: options.sourceApplication)
            #expect(!opening.openInPlace && opening.eventAttribution == nil && opening.annotation == nil)
            scene.completeStateRestoration()
            let request = UISceneSessionActivationRequest(session: session, userActivity: activity)
            #expect(request.role == session.role && request.session === session)
            #expect(Set([request, request]).count == 1)
            let activation = UIScene.ActivationRequestOptions()
            activation.requestingScene = scene
            #expect(activation.requestingScene === session.scene)
        }

        @Test func geometryRequestReportsUnsupportedWindowingAndEmptyMasks() throws {
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let snapshot = scene.effectiveGeometry
            #expect(scene.coordinateSpace.bounds == snapshot.coordinateSpace.bounds)
            #expect(scene.isFullScreen && !snapshot.isInteractivelyResizing)
            #expect(snapshot.interfaceOrientation == scene.interfaceOrientation)
            #expect(snapshot.isInterfaceOrientationLocked == scene.effectiveGeometry.isInterfaceOrientationLocked)
            #expect((scene.sizeRestrictions != nil) == (scene.traitCollection.userInterfaceIdiom == .pad))
            #expect(scene.windowingBehaviors == nil && scene.screenshotService == nil)
            #expect(UIScreenshotService().windowScene == nil)
            #expect(scene.pointerLockState == nil && scene.systemProtectionManager == nil)
            #expect(!UIScene.SystemProtectionManager().isUserAuthenticationEnabled)
            #expect(scene.focusSystem === _FocusEngine.system)
            let status = try #require(scene.statusBarManager)
            #expect(status.isStatusBarHidden || status.statusBarFrame.height > 0)
            let size = CGRect(x: 0, y: 0, width: 280, height: 480)
            let desktop = UIWindowScene.GeometryPreferences.Mac(systemFrame: size)
            #expect(desktop.systemFrame == size)
            var failures: [UISceneError.Code] = []
            let failed: (any Error) -> Void = { if let error = $0 as? UISceneError { failures.append(error.code) } }
            scene.requestGeometryUpdate(desktop, errorHandler: failed)
            scene.requestGeometryUpdate(UIWindowScene.GeometryPreferences.iOS(), errorHandler: failed)
            scene.requestGeometryUpdate(UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: []), errorHandler: failed)
            #expect(failures == [.geometryRequestUnsupported, .geometryRequestDenied])
            #expect(scene.effectiveGeometry.interfaceOrientation == snapshot.interfaceOrientation)
        }

        @Test func traitCallbacksStopAfterUnregistering() throws {
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let observer = Observer()
            let initial = scene.traitCollection
            scene._checkTraits(fallback: nil)
            var oldStyle: UIUserInterfaceStyle?
            let style = UITraitUserInterfaceStyle.self
            let callback = scene.registerForTraitChanges([style]) { (current: UIWindowScene, before: UITraitCollection) in
                #expect(current === scene)
                oldStyle = before.userInterfaceStyle
            }
            let selector = scene.registerForTraitChanges([style], target: observer, action: "changed:")
            let local = scene.registerForTraitChanges([style], action: "update:")
            scene.traitOverrides.userInterfaceStyle = initial.userInterfaceStyle == .dark ? .light : .dark
            scene._checkTraits(fallback: nil)
            #expect(oldStyle == initial.userInterfaceStyle && observer.events == ["changed:"])
            scene.unregisterForTraitChanges(callback)
            scene.unregisterForTraitChanges(selector)
            scene.unregisterForTraitChanges(local)
            scene.traitOverrides.remove(style)
            scene._checkTraits(fallback: nil)
            #expect(scene.traitCollection.userInterfaceStyle == initial.userInterfaceStyle)
            #expect(observer.events.count == 1)
            let direct = try #require(scene.displayLink(action: { _ in }))
            let targeted = try #require(scene.displayLink(target: observer, selector: "tick:"))
            direct.invalidate()
            targeted.invalidate()
        }

        @Test func activationAndDragInteractionsFollowTheHostView() {
            let activity = NSUserActivity(activityType: "example.preview")
            let options = UIWindowScene.ActivationRequestOptions()
            options.placement = UIWindowSceneProminentPlacement.prominent()
            #expect(options.placement is UIWindowSceneProminentPlacement)
            options.placement = UIWindowSceneStandardPlacement.standard()
            let preview = UIWindowScene.ActivationConfiguration(userActivity: activity, options: options, preview: nil)
            #expect(preview.userActivity === activity && preview.options === options)
            let action = UIWindowScene.ActivationAction(title: "Preview", subtitle: "Draft") { _ in preview }
            #expect(action.title == "Preview" && action.subtitle == "Draft")
            let interaction = UIWindowScene.ActivationInteraction({ _, _ in preview }, errorHandler: { _ in
                Issue.record("Attaching an interaction must not launch a scene")
            })
            let drag = UIWindowSceneDragInteraction()
            let host = UIView()
            #expect(UIWindowScene.ActivationInteraction().view == nil)
            host.addInteraction(interaction)
            host.addInteraction(drag)
            #expect(interaction.view === host && drag.view === host)
            #expect(!drag.gestureForFailureRelationships.isEnabled)
            host.removeInteraction(drag)
            host.removeInteraction(interaction)
            #expect(interaction.view == nil && drag.view == nil)
            typealias Style = UIWindowScene.WindowingControlStyle
            #expect(Set([Style(), Style.automatic, Style.minimal, Style.unified]).count == 3)
        }

        @Test func restoringSceneObjectsAndCreatingAccessories() throws {
            let decoder = NSCoder()
            let configuration = try #require(UISceneConfiguration(coder: decoder))
            #expect(configuration.role == .windowApplication && UISceneConfiguration().name == nil)
            #expect(UISceneSession(coder: decoder)?.role == .windowApplication)
            #expect(UIScene(coder: decoder)?.activationState == .unattached)
            #expect(UIScene().session.role == .windowApplication)
            let scene = try #require(UIWindowScene(coder: decoder))
            #expect(UISceneActivationConditions(coder: decoder) != nil)
            #expect(UISceneClosureConfirmation(coder: decoder) != nil)
            let leave = UIAlertAction(title: "Leave", style: .destructive)
            scene.closureConfirmation = UISceneClosureConfirmation(title: "Close?", message: "Unsaved draft", actions: [leave])
            #expect(scene.closureConfirmation?._actions.first === leave)
            let config = UISceneConfiguration(name: "capture")
            let camera = UISceneAccessory.cameraCapture(sceneConfiguration: config, userInfo: "front")
            #expect(camera._configuration === config && camera._userInfo as? String == "front")
            #expect(UISceneAccessory.cameraCapture(sceneConfiguration: config)._kind == camera._kind)
            let display = UISceneAccessory.externalNonInteractive(sceneConfiguration: config, userInfo: "mirror")
            #expect(display._configuration === config && display._userInfo as? String == "mirror")
            #expect(UISceneAccessory.externalNonInteractive(sceneConfiguration: config)._kind == display._kind)
            #expect(camera._kind != display._kind)
        }
    }
}
