import CoreGraphics
import Dispatch
import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

private final class ReaderService: AccessibilityService {
    var settings = AccessibilitySettings()
    var announced: [String] = []
    func currentSettings() -> AccessibilitySettings { settings }
    func announce(_ text: String) { announced.append(text) }
}

@MainActor private final class ViewerItems: NSObject, UILargeContentViewerInteractionDelegate {
    var item = UIView()
    var endedOn: (any UILargeContentViewerItem)?
    func largeContentViewerInteraction(_ interaction: UILargeContentViewerInteraction,
                                       itemAt point: CGPoint) -> (any UILargeContentViewerItem)? { item }
    func largeContentViewerInteraction(_ interaction: UILargeContentViewerInteraction,
                                       didEndOn item: (any UILargeContentViewerItem)?, at point: CGPoint) {
        endedOn = item
    }
}

extension SharedStateTests {
    @MainActor @Suite struct AccessibilityServicesBehaviorTests {
        @Test func replacingTheSpokenMessageInvalidatesOnlyItsOwnCompletion() throws {
            let previous = Platforms.current
            let platform = HeadlessPlatform()
            let reader = ReaderService()
            reader.settings.isScreenReaderRunning = true
            platform.accessibility = reader
            Platforms.current = platform
            _AccessibilityState.refresh(posting: false)
            defer {
                _Announcements.finishCurrent()
                Platforms.current = previous
                _AccessibilityState.refresh(posting: false)
            }
            var messages: [UIAccessibility.AnnouncementDidFinishMessage] = []
            let token = NotificationCenter.default.addObserver(of: UIAccessibility.self, for: .announcementDidFinish) {
                messages.append($0)
            }
            defer { NotificationCenter.default.removeObserver(token) }
            UIAccessibility.post(notification: .announcement, argument: "Waiting")
            let first = try #require(_Announcements.current)
            UIAccessibility.post(notification: .announcement, argument: "Ready")
            let second = try #require(_Announcements.current)
            #expect(first.timer.isCancelled)
            _Announcements.finishCurrent(id: first.id)
            #expect(_Announcements.current?.text == "Ready")
            second.timer.perform()
            #expect(_Announcements.current == nil)
            #expect(reader.announced == ["Waiting", "Ready"])
            #expect(messages.map(\.announcement) == reader.announced)
            #expect(messages.map(\.wasSuccessful) == [false, true])
        }

        @Test func movingThePressUpdatesTheSameLargeContentPanelAndEndsOnTheNewItem() throws {
            let previous = Platforms.current
            let platform = HeadlessPlatform()
            let reader = ReaderService()
            reader.settings.fontScale = 2
            platform.accessibility = reader
            Platforms.current = platform
            _AccessibilityState.refresh(posting: false)
            defer {
                Platforms.current = previous
                _AccessibilityState.refresh(posting: false)
            }
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 700))
            window.isHidden = false
            defer { window.isHidden = true }
            let bar = UIView(frame: window.bounds)
            window.addSubview(bar)
            let items = ViewerItems()
            let interaction = UILargeContentViewerInteraction(delegate: items)
            bar.addInteraction(interaction)
            let press = interaction.gestureRecognizerForExclusionRelationship
            let gate = try #require(press.delegate)
            #expect(gate.gestureRecognizer(press, shouldRecognizeSimultaneouslyWith: UIPanGestureRecognizer()))
            #expect(gate.gestureRecognizerShouldBegin(press))
            press.state = .began
            let panel = try #require(window.subviews.compactMap { $0 as? _LargeContentHUD }.first)
            let title = try #require(panel.subviews.compactMap { $0 as? UILabel }.first)
            #expect(title.isHidden)
            press.state = .changed
            #expect(panel.superview === window)
            items.item = UIView()
            items.item.largeContentTitle = "Library"
            press.state = .changed
            #expect(!title.isHidden)
            #expect(title.text == "Library")
            press.state = .ended
            #expect(panel.superview == nil)
            #expect(items.endedOn === items.item)
        }

        @Test func incompleteLegacyNotificationsPreserveTheFieldAndAnnouncement() throws {
            useTestFonts()
            let field = UITextField()
            let editing = Notification(name: UITextField.textDidEndEditingNotification, object: field,
                userInfo: [UITextField.didEndEditingReasonUserInfoKey: NSNumber(value: 999)])
            let ended = try #require(UITextField.TextDidEndEditingMessage.makeMessage(editing))
            #expect(ended.textField === field)
            #expect(ended.reason == nil)
            let note = Notification(name: UIAccessibility.announcementDidFinishNotification,
                userInfo: [UIAccessibility.announcementStringValueUserInfoKey: "Saved"])
            let message = try #require(UIAccessibility.AnnouncementDidFinishMessage.makeMessage(note))
            #expect(message.announcement == "Saved")
            #expect(!message.wasSuccessful)
        }

        @Test func sceneInteractionHasNoDefaultActivationAndMovesBetweenContentHosts() {
            useTestFonts()
            let interaction = UIWindowScene.ActivationInteraction()
            let header = UITableViewHeaderFooterView(reuseIdentifier: nil)
            let effect = UIVisualEffectView(effect: nil)
            let hosts: [UIView] = [header, effect]
            for host in hosts {
                #expect(host.responds(to: Selector("contentView")))
                #expect(!host.responds(to: Selector("contentOffset")))
                host.addInteraction(interaction)
                #expect(interaction.view === host)
                #expect(interaction._provider(interaction, .zero) == nil)
                interaction._errorHandler(NSError(domain: "Example", code: 4))
                host.removeInteraction(interaction)
                #expect(interaction.view == nil)
            }
        }
    }
}

private final class DetachedDisplay: UIScreen {
    override var currentMode: UIScreenMode? {
        get { nil }
        set {}
    }
}

extension SharedStateTests {
    @MainActor @Suite struct DisplaySnapshotTests {
        @Test func hidingTheOnlyVisibleWindowClearsTheScreenSnapshotAndAlertPresenter() throws {
            useTestFonts()
            let previous = UIApplication._shared
            let application = UIApplication()
            UIApplication._shared = application
            defer { UIApplication._shared = previous }
            let screen = DetachedDisplay()
            screen._update(DisplayInfo(width: 144, height: 96, scale: 2))
            #expect(screen.availableModes.isEmpty)
            let window = UIWindow(frame: screen.bounds)
            let root = UIViewController()
            root.view.backgroundColor = .green
            window.rootViewController = root
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            let hidden = UIWindow(frame: screen.bounds)
            hidden.isHidden = true
            application._windows = [hidden, window]
            #expect(_topPresentingController() === root)
            let snapshot = screen.snapshotView(afterScreenUpdates: true)
            let image = try #require(snapshot.layer.contents as? CGImage)
            #expect(image.width == 144 && image.height == 96)
            #expect(snapshot.layer.contentsScale == 2)
            window.isHidden = true
            #expect(_topPresentingController() == nil)
            let blank = screen.snapshotView(afterScreenUpdates: false)
            #expect(blank.layer.contents == nil)
            #expect(blank.frame == snapshot.frame)
        }

        @Test func addingAnUntitledButtonToADisplayOnlyAlertKeepsInputAbsent() {
            useTestFonts()
            let alert = UIAlertView(title: "Complete", message: nil, delegate: nil, cancelButtonTitle: "Close")
            #expect(alert.textField(at: 0) == nil)
            let extra = alert.addButton(withTitle: nil)
            #expect(alert.firstOtherButtonIndex == extra)
            #expect(alert.buttonTitle(at: extra) == "")
            #expect(alert.buttonTitle(at: extra + 1) == nil)
            #expect(alert.textField(at: -1) == nil)
        }

        @Test func aBackgroundAnnouncementArrivesBeforeTheNextMainQueueTurn() async {
            var messages: [String] = []
            let center = NotificationCenter.default
            let token = center.addObserver(of: UIAccessibility.self, for: .announcementDidFinish) {
                messages.append($0.announcement)
            }
            defer { center.removeObserver(token) }
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                DispatchQueue.global().async {
                    NotificationCenter.default.post(name: UIAccessibility.announcementDidFinishNotification, object: nil,
                        userInfo: [UIAccessibility.announcementStringValueUserInfoKey: "Synced"])
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
            #expect(messages == ["Synced"])
        }

        @Test func readerOnlyPlatformRejectsGuidedAccess() async {
            let previous = Platforms.current
            let platform = HeadlessPlatform()
            let reader = ReaderService()
            platform.accessibility = reader
            Platforms.current = platform
            defer {
                Platforms.current = previous
                _AccessibilityState.refresh(posting: false)
            }
            reader.settings.fontScale = 2
            _AccessibilityTree.shared.accessibilityStateDidChange()
            #expect(UILargeContentViewerInteraction.isEnabled)
            let accepted: Bool = await withCheckedContinuation { continuation in
                UIAccessibility.requestGuidedAccessSession(enabled: true) { continuation.resume(returning: $0) }
            }
            #expect(!accepted)
            #expect(!UIAccessibility.isGuidedAccessEnabled)
        }
    }
}
