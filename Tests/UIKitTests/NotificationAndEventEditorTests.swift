@testable import EventKitUI
import EventKit
import Dispatch
import Foundation
import Testing
import UIKitPlatform
@testable import UIKit
@testable import UserNotifications

@MainActor private final class ReminderDelegate: UIResponder, UIApplicationDelegate {
    var registrations: [UIUserNotificationSettings] = []
    var fetches: [[AnyHashable: Any]] = []
    var finish: ((UIBackgroundFetchResult) -> Void)?

    func application(_ application: UIApplication, didRegister settings: UIUserNotificationSettings) {
        registrations.append(settings)
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        fetches.append(userInfo)
        finish = completionHandler
    }
}

/// A legacy subclass whose copying methods produce an archive dictionary.
private final class ArchivedReminderContent: UNMutableNotificationContent, @unchecked Sendable {
    override func copy(with zone: NSZone? = nil) -> Any { ["title": title] as NSDictionary }
    override func mutableCopy(with zone: NSZone? = nil) -> Any { NSMutableDictionary(dictionary: ["title": title]) }
}

extension SharedStateTests {
    @MainActor @Suite struct NotificationAndEventEditorTests {
        @Test func restoringOldRemindersPrunesBrokenAndExpiredEntriesButPreservesWallTime() throws {
            let defaults = UserDefaults.standard
            let key = _LocalNotifications.storeKey
            let saved = defaults.object(forKey: key)
            defer { defaults.set(saved, forKey: key) }
            defaults.set([
                "expired": #"{"id":"expired","fire":1}"#,
                "missing-fields": #"{"body":"Study group","fire":4102444800,"timeZone":"Asia/Tokyo"}"#,
                "broken": "[",
                "recurring": #"{"id":"recurring","fire":60,"repeat":\#(NSCalendar.Unit.day.rawValue),"timeZone":"Unknown/Zone"}"#
            ], forKey: key)
            let notes = try #require(UIApplication().scheduledLocalNotifications)
            #expect(notes.map(\.alertBody) == [nil, "Study group"])
            let repeating = try #require(notes.first)
            #expect(repeating.timeZone == nil && repeating.repeatInterval == .day)
            let reminder = try #require(notes.last)
            #expect(UUID(uuidString: reminder._identifier) != nil)
            #expect(reminder.hasAction && reminder.regionTriggersOnce && reminder.repeatInterval.isEmpty)
            #expect(reminder.applicationIconBadgeNumber == 0)
            #expect(reminder.timeZone?.identifier == "Asia/Tokyo")
            let kept = try #require(defaults.dictionary(forKey: key))
            #expect(Set(kept.keys) == ["missing-fields", "recurring"])
            let restored = try #require(UILocalNotification._make(from: #"{"id":"signed","repeat":0}"#))
            restored._apply(["repeat": Int(NSCalendar.Unit.weekday.rawValue)])
            #expect(restored._identifier == "signed" && restored.repeatInterval == .weekday)
        }

        @Test func immediatePresentationRecoversFromAnInvalidScheduledDateWithoutPersistingIt() throws {
            let original = DocumentServicesOverride.notifications
            let fake = FakeNotifications()
            DocumentServicesOverride.notifications = fake
            defer { DocumentServicesOverride.notifications = original }
            let before = UserDefaults.standard.dictionary(forKey: _LocalNotifications.storeKey) as? [String: String]
            let reminder = UILocalNotification()
            reminder.alertTitle = "Open library"
            reminder.fireDate = Date(timeIntervalSince1970: .nan)
            reminder.repeatInterval = .day
            UIApplication().presentLocalNotificationNow(reminder)
            let request = try #require(fake.scheduled.first)
            #expect(request.title == "Open library" && request.fireDate.isFinite)
            #expect(request.repeatInterval == 0 && request.payload == "{}")
            let after = UserDefaults.standard.dictionary(forKey: _LocalNotifications.storeKey) as? [String: String]
            #expect(before == after)
        }

        @Test func unavailableRegistrationPreservesCategoryActionsOnDenial() async throws {
            let previousApp = UIApplication._shared
            let previousPlatform = Platforms.current
            let previousService = DocumentServicesOverride.notifications
            let previousSettings = _LocalNotifications.settings
            defer {
                _LocalNotifications.settings = previousSettings
                DocumentServicesOverride.notifications = previousService
                Platforms.current = previousPlatform
                UIApplication._shared = previousApp
            }
            let app = UIApplication()
            let log = ReminderDelegate()
            app.delegate = log
            UIApplication._shared = app
            Platforms.current = HeadlessPlatform()
            DocumentServicesOverride.notifications = FakeNotifications()
            _LocalNotifications.settings = nil
            #expect(app.currentUserNotificationSettings?.types == [.alert, .sound])
            let category = UIMutableUserNotificationCategory()
            category.identifier = "reading"
            let actions = ["reserve", "postpone", "cancel"].map { name in
                let action = UIMutableUserNotificationAction()
                action.identifier = name
                action.title = name.capitalized
                return action
            }
            category.setActions(actions, for: .default)
            category.setActions([actions[2]], for: .minimal)
            #expect(category.actions(for: .minimal)?.first?.identifier == "cancel")
            category.setActions(nil, for: .minimal)
            DocumentServicesOverride.notifications = nil
            app.registerUserNotificationSettings(UIUserNotificationSettings(types: [.alert, .sound], categories: [category]))
            #expect(log.registrations.isEmpty)
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                DispatchQueue.main.async { done.resume() }
            }
            let result = try #require(log.registrations.first)
            #expect(log.registrations.count == 1 && result.types.isEmpty)
            #expect(app.currentUserNotificationSettings === result)
            let registered = try #require(result.categories?.first)
            #expect(registered.identifier == "reading")
            #expect(registered.actions(for: .minimal)?.compactMap(\.identifier) == ["reserve", "postpone"])
            #expect(registered.actions(for: .default)?.count == 3)
        }

        @Test func notificationResponseFollowsForegroundSceneAndFallsBackToTheRemainingScene() {
            let previous = UIApplication._shared
            let app = UIApplication()
            UIApplication._shared = app
            defer { UIApplication._shared = previous }
            let request = UNNotificationRequest(identifier: "reading", content: UNNotificationContent(), trigger: nil)
            let note = UNNotification(date: Date(timeIntervalSince1970: 20), request: request)
            let response = UNTextInputNotificationResponse(notification: note, actionIdentifier: "reply", userText: "Yes")
            #expect(response.targetScene == nil)
            let background = UIScene()
            background.activationState = .background
            let active = UIScene()
            active.activationState = .foregroundActive
            app._scenes = [background, active]
            #expect(response.targetScene === active)
            app._scenes = [background]
            #expect(response.targetScene === background)
            #expect(response.notification.request.identifier == "reading" && response.userText == "Yes")
        }

        @Test func aRemoteFetchAcknowledgesOnlyTheFirstCompletionAndHandlesDelegateRemoval() throws {
            let previous = UIApplication._shared
            let app = UIApplication()
            UIApplication._shared = app
            defer { UIApplication._shared = previous }
            let log = ReminderDelegate()
            app.delegate = log
            let info = RemotePush.userInfo(from: RemotePushMessage(data: [
                "title": "Pickup", "click_action": "reserve", "thread_id": "room",
                "content_available": "yes", "entry": #"{"section":7}"#, "google.sent_time": "discard"
            ]))
            var completions = 0
            _UserNotificationsBridge.deliverRemoteNotification(info) { completions += 1 }
            #expect(completions == 0 && log.fetches.count == 1)
            let delivered = try #require(log.fetches.first)
            let content = RemotePush.content(fromUserInfo: delivered)
            #expect(content.categoryIdentifier == "reserve" && content.threadIdentifier == "room")
            #expect((content.userInfo["entry"] as? [String: Any])?["section"] as? Int == 7)
            #expect(delivered["google.sent_time"] == nil)
            let finish = try #require(log.finish)
            finish(.newData)
            finish(.failed)
            #expect(completions == 1)
            app.delegate = nil
            _UserNotificationsBridge.deliverRemoteNotification(info) { completions += 1 }
            #expect(completions == 2 && log.fetches.count == 1)
        }

        @Test func storingAnAttachmentRecoversWhenContentCopiesAreNotNotifications() throws {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            let bytes = Data([0x89, 0x50, 0x4e, 0x47])
            try bytes.write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let content = ArchivedReminderContent()
            content.title = "Book cover"
            content.attachments = [try UNNotificationAttachment(identifier: "cover", url: file)]
            let request = UNNotificationRequest(identifier: "loan", content: content, trigger: nil)
            #expect(request.content === content)
            let stored = try UNUserNotificationCenter.storingAttachments(request)
            let attachment = try #require(stored.content.attachments.first)
            let folder = attachment.url.deletingLastPathComponent()
            try #require(folder.deletingLastPathComponent().path == UNUserNotificationCenter.attachmentsDirectory.path)
            try #require(UUID(uuidString: folder.lastPathComponent) != nil)
            defer { try? FileManager.default.removeItem(at: folder) }
            #expect(stored.identifier == request.identifier && stored.content !== content)
            #expect(attachment.identifier == "cover" && attachment.url != file)
            #expect(try Data(contentsOf: attachment.url) == bytes)
            #expect(content.attachments.first?.url == file)
        }
    }
}

extension SharedStateTests {
    @MainActor @Suite struct CalendarPlatformPathTests {
        @MainActor private final class Delegate: NSObject, @preconcurrency EKEventEditViewDelegate {
            var actions: [EKEventEditViewAction] = []
            func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
                actions.append(action)
            }
        }

        @Test func editorWithoutAStoreCreatesOneHourDraftAndDeliversCancellationOnce() throws {
            useTestFonts()
            let old = SystemAppServicesOverride.services
            let services = FakeSystemApps()
            SystemAppServicesOverride.services = services
            defer { SystemAppServicesOverride.services = old }
            let delegate = Delegate()
            let editor = EKEventEditViewController()
            editor.eventStore = nil
            editor.editViewDelegate = delegate
            editor.loadViewIfNeeded()
            editor.viewDidAppear(false)
            let draft = try #require(services.edited.first)
            #expect(draft.end - draft.start == 3600 && draft.calendarIdentifier == nil)
            #expect(editor.event != nil)
            let complete = try #require(services.editDone)
            complete(.cancelled)
            complete(.unknown)
            #expect(delegate.actions == [.canceled])
        }

        @Test func aStartOnlyEventDisplaysTheSameRangeAsAnExplicitZeroLengthEvent() throws {
            let event = EKEvent(eventStore: EKEventStore())
            event.title = nil
            event.timeZone = TimeZone(secondsFromGMT: 0)
            event.startDate = Date(timeIntervalSince1970: 1_700_000_000)
            let sections = _EventRows.sections(for: event, deletable: false)
            let header = try #require(sections.first)
            #expect(header.first?.text == "New Event")
            event.endDate = event.startDate
            let dates = _EventRows.dates(of: event)
            #expect(!dates.isEmpty && header.last?.text == dates)
        }

        @Test func detachedCalendarRowsRecoverAsAnEmptyTable() throws {
            useTestFonts()
            var chooser: EKCalendarChooser? = EKCalendarChooser(selectionStyle: .single, displayStyle: .allCalendars,
                                                                eventStore: EKEventStore())
            let table = try #require(chooser?.view.subviews.compactMap { $0 as? UITableView }.first)
            let source = try #require(table.dataSource)
            chooser = nil
            #expect(source.tableView(table, numberOfRowsInSection: 0) == 0)
        }
    }
}
