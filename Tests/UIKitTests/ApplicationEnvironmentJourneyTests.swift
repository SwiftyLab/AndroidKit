import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ApplicationEnvironmentJourneyTests {
        @Test func backgroundTasksAndAppCapabilities() async throws {
            let app = UIApplication()
            #expect(app.backgroundRefreshStatus == .restricted)
            app.setMinimumBackgroundFetchInterval(UIApplication.backgroundFetchIntervalNever)
            #expect(UIApplication.backgroundFetchIntervalMinimum == 0)
            let first = app.beginBackgroundTask(expirationHandler: nil)
            let second = app.beginBackgroundTask(withName: "Save draft", expirationHandler: nil)
            #expect(first != second && first != .invalid && second != .invalid)
            #expect(app.backgroundTimeRemaining >= 0)
            app.endBackgroundTask(first)
            app.endBackgroundTask(second)
            #expect(!app.setKeepAliveTimeout(60))
            app.clearKeepAliveTimeout()
            app.ignoreSnapshotOnNextApplicationLaunch()
            #expect(app.isProtectedDataAvailable && !app.systemPrefersReducedResourceUsage)
            #expect(try !app.isDefault(.webBrowser))
            let code: Int? = await withCheckedContinuation { continuation in
                app.setAlternateIconName("blue") { error in
                    continuation.resume(returning: (error as NSError?)?.code)
                }
            }
            #expect(code == 3328 && app.alternateIconName == nil)
            app.setNewsstandIconImage(nil)
            app.registerForRemoteNotifications(matching: [.alert])
            #expect(app.enabledRemoteNotificationTypes().isEmpty)
        }

        @Test func statusBarChangesPreserveScreenGeometry() throws {
            let app = UIApplication()
            let screen = UIScreen.main
            let original = app.statusBarOrientation
            app.statusBarOrientation = .landscapeLeft
            app.setStatusBarOrientation(.portrait, animated: false)
            #expect(app.statusBarOrientation == original && app.statusBarOrientationAnimationDuration > 0)
            app.isNetworkActivityIndicatorVisible = true
            app.applicationSupportsShakeToEdit = false
            app.setStatusBarHidden(true, with: .fade)
            app.setStatusBarStyle(.lightContent, animated: false)
            #expect(app.isNetworkActivityIndicatorVisible && !app.applicationSupportsShakeToEdit)
            #expect(app.isStatusBarHidden && app.statusBarStyle == .lightContent)
            #expect(app.statusBarFrame.width == screen.bounds.width)
            screen.traitCollectionDidChange(nil)
            #expect(screen.coordinateSpace.bounds == screen.bounds && screen.nativeScale == screen.scale)
            #expect(screen.fixedCoordinateSpace.bounds.origin == .zero)
            let mode = try #require(screen.preferredMode)
            #expect(mode.size == screen.nativeBounds.size && mode.pixelAspectRatio == 1)
            screen.currentMode = UIScreenMode()
            #expect(screen.availableModes.count == 1 && screen.currentMode?.size == mode.size)
            #expect(screen.applicationFrame.width == screen.bounds.width && screen.overscanCompensationInsets == .zero)
            #expect(screen.calibratedLatency == 0 && screen.currentEDRHeadroom == screen.potentialEDRHeadroom)
            #expect(screen.referenceDisplayModeStatus == .notSupported && !screen.supportsFocus)
            #expect(screen.focusedItem === _FocusEngine.focusedItem)
            #expect(screen.snapshotView(afterScreenUpdates: false).frame == screen.bounds)
            screen.displayLink(withTarget: app, selector: "refresh:")?.invalidate()
        }

        @Test func foreignSessionsCannotCloseTheApplication() {
            let app = UIApplication()
            let session = UISceneSession()
            app.extendStateRestoration()
            UIApplication.registerObject(forStateRestoration: UIViewController(), restorationIdentifier: "editor")
            app.requestSceneSessionRefresh(session)
            app.completeStateRestoration()
            var failures: [UISceneError.Code] = []
            let capture: (any Error) -> Void = { if let error = $0 as? UISceneError { failures.append(error.code) } }
            app.requestSceneSessionActivation(session, userActivity: nil, options: nil, errorHandler: capture)
            app.requestSceneSessionDestruction(session, options: nil, errorHandler: capture)
            #expect(failures == [.multipleScenesNotSupported, .requestDenied])
        }

        @Test func notificationActionSettingsSurviveReadOnlyAccess() throws {
            let mutable = UIMutableUserNotificationAction()
            mutable.identifier = "reply"
            mutable.title = "Reply"
            mutable.behavior = .textInput
            mutable.parameters = [UIUserNotificationTextInputActionButtonTitleKey: "Send"]
            mutable.activationMode = .background
            mutable.isAuthenticationRequired = true
            mutable.isDestructive = false
            #expect(mutable.identifier == "reply" && mutable.title == "Reply" && mutable.behavior == .textInput)
            #expect(mutable.activationMode == .background && mutable.parameters.count == 1)
            #expect(mutable.isAuthenticationRequired && !mutable.isDestructive)
            let category = UIMutableUserNotificationCategory()
            category.identifier = "inbox"
            category.setActions([mutable], for: .default)
            #expect(category.identifier == "inbox" && category.actions(for: .default)?.first === mutable)
            let archive = NSKeyedArchiver(requiringSecureCoding: false)
            archive.encode("reply", forKey: "identifier")
            archive.encode("Reply", forKey: "title")
            archive.encode("Message", forKey: "alertTitle")
            archive.encode("New message", forKey: "alertBody")
            archive.encode("inbox", forKey: "category")
            archive.encode(3, forKey: "applicationIconBadgeNumber")
            archive.encode(0, forKey: "repeatInterval")
            archive.encode(nil, forKey: "fireDate")
            archive.encode(nil, forKey: "soundName")
            archive.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            defer { decoder.finishDecoding() }
            let action = try #require(UIUserNotificationAction(coder: decoder))
            #expect(action.identifier == "reply" && action.title == "Reply" && action.parameters.isEmpty)
            #expect(action.activationMode == .foreground && action.behavior == .default)
            #expect(!action.isDestructive && !action.isAuthenticationRequired)
            #expect(UIUserNotificationCategory(coder: decoder)?.identifier == "reply")
            let note = try #require(UILocalNotification(coder: decoder))
            note.userInfo = ["key": "first"]
            let copy = try #require(note.copy(with: nil) as? UILocalNotification)
            note.alertBody = "Updated"
            #expect(copy.alertBody == "New message" && copy.alertTitle == "Message")
            #expect(copy.applicationIconBadgeNumber == 3 && copy.category == category.identifier)
            #expect(copy.userInfo?["key"] as? String == "first")
        }
    }
}
