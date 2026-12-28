import Foundation
import Testing
@testable import UserNotifications

@Suite struct NotificationArchiveJourneyTests {
    private func restore<T: NSObject & NSSecureCoding>(_ value: T) throws -> T {
        #expect(T.supportsSecureCoding)
        let data = try NSKeyedArchiver.archivedData(withRootObject: value, requiringSecureCoding: true)
        return try #require(NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data) as? T)
    }

    @Test func aReplyKeepsItsRequestAfterTheDraftIsEdited() throws {
        let draft = UNMutableNotificationContent()
        draft.title = "Board meeting"
        draft.body = "Are you coming?"
        draft.categoryIdentifier = "meeting"
        draft.userInfo = ["room": "blue"]
        draft.launchImageName = "lobby"
        draft.summaryArgument = "Board"
        draft.summaryArgumentCount = 2
        draft.targetContentIdentifier = "board-17"
        draft.interruptionLevel = .timeSensitive
        draft.relevanceScore = 0.75
        draft.filterCriteria = "board"
        let snapshot = try restore(draft)
        #expect(snapshot.interruptionLevel == .timeSensitive && snapshot.relevanceScore == 0.75)
        #expect(snapshot.summaryArgument == "Board" && snapshot.summaryArgumentCount == 2)
        #expect(snapshot.filterCriteria == "board" && snapshot.targetContentIdentifier == "board-17")
        #expect(snapshot.launchImageName == "lobby" && snapshot.attachments.isEmpty)
        let request = UNNotificationRequest(identifier: "17", content: snapshot, trigger: nil)
        snapshot.title = "Updated"
        let saved = try restore(request)
        #expect(saved.content.title == "Board meeting" && saved.content.userInfo["room"] as? String == "blue")
        #expect(saved.content.interruptionLevel == .timeSensitive && saved.content.relevanceScore == 0.75)
        #expect(saved.content.summaryArgument == "Board" && saved.content.summaryArgumentCount == 2)
        #expect(saved.content.filterCriteria == "board" && saved.content.targetContentIdentifier == "board-17")
        #expect(saved.content.launchImageName == "lobby")
        let original = try restore(request.content)
        #expect(Set([original, request.content]).count == 1)
        #expect(request.copy() as? UNNotificationRequest === request && saved == request && saved.hash == request.hash)
        final class Provider: NSObject, UNNotificationContentProviding {}
        #expect(throws: UNError.self) { try original.updating(from: Provider()) }
        let service = UNNotificationServiceExtension()
        var forwarded: [UNNotificationContent] = []
        service.didReceive(saved) { forwarded.append($0) }
        service.serviceExtensionTimeWillExpire()
        #expect(forwarded == [original])

        let delivered = UNNotification(date: Date(timeIntervalSince1970: 100), request: saved)
        let reply = UNTextInputNotificationResponse(notification: delivered, actionIdentifier: "reply", userText: "Yes")
        let restored = try restore(reply)
        #expect(restored.actionIdentifier == "reply" && restored.userText == "Yes")
        #expect(restored.notification.request == saved)
        #expect(Set([delivered, restored.notification, try restore(delivered)]).count == 1)
        #expect(delivered.copy() as? UNNotification === delivered && reply.copy() as? UNNotificationResponse === reply)
    }

    @Test func categoryRetainsActionOrderIconsAndPlaceholder() throws {
        let icon = UNNotificationActionIcon(templateImageName: "arrow")
        let savedIcon = try restore(icon)
        #expect(icon.copy() as? UNNotificationActionIcon === icon && Set([savedIcon, icon]).count == 1)
        let replyIcon = UNNotificationActionIcon(systemImageName: "reply")
        let message = UNTextInputNotificationAction(identifier: "reply", title: "Reply", icon: replyIcon,
                                                    textInputButtonTitle: "Send", textInputPlaceholder: "Note")
        let action = UNNotificationAction(identifier: "join", title: "Join", options: [.foreground], icon: icon)
        let savedAction = try restore(action)
        #expect(action.copy() as? UNNotificationAction === action && Set([savedAction, action]).count == 1)
        let reply = try restore(message)
        #expect(reply.textInputPlaceholder == "Note" && reply.textInputButtonTitle == "Send")
        #expect(reply.icon == replyIcon)
        #expect(try restore(UNNotificationAction(identifier: "skip", title: "Skip")).icon == nil)
        let category = UNNotificationCategory(identifier: "meeting", actions: [action, message], intentIdentifiers: ["meeting"],
                                              hiddenPreviewsBodyPlaceholder: "Invitation", categorySummaryFormat: "Meetings")
        let archived = try restore(category)
        #expect(archived.actions.map(\.identifier) == ["join", "reply"])
        #expect(archived.actions.first?.icon == icon && archived.actions.last is UNTextInputNotificationAction)
        #expect(archived.actions.last?.icon == replyIcon)
        #expect(archived.categorySummaryFormat == "Meetings" && archived.hiddenPreviewsBodyPlaceholder == "Invitation")
        #expect(category.copy() as? UNNotificationCategory === category)
        let updated = UNNotificationCategory(identifier: "meeting", actions: archived.actions, intentIdentifiers: [],
                                             hiddenPreviewsBodyPlaceholder: "New invitation")
        #expect(updated.hiddenPreviewsBodyPlaceholder == "New invitation" && updated.categorySummaryFormat.isEmpty)
    }

    @Test func settingsReflectAuthorizationAfterRestoring() throws {
        for enabled in [false, true] {
            let source = UNNotificationSettings(authorizationStatus: enabled ? .authorized : .denied,
                                                providesAppNotificationSettings: true)
            let settings = try restore(source)
            #expect(settings.providesAppNotificationSettings && settings.authorizationStatus == source.authorizationStatus)
            #expect(settings.copy() as? UNNotificationSettings === settings)
            let expected: UNNotificationSetting = enabled ? .enabled : .disabled
            let toggles = [settings.soundSetting, settings.badgeSetting, settings.lockScreenSetting,
                           settings.alertSetting, settings.notificationCenterSetting]
            #expect(toggles.allSatisfy { $0 == expected })
            #expect(settings.alertStyle == (enabled ? .banner : .none) && settings.showPreviewsSetting == .always)
            let extras = [settings.carPlaySetting, settings.criticalAlertSetting, settings.announcementSetting,
                          settings.timeSensitiveSetting, settings.scheduledDeliverySetting, settings.directMessagesSetting]
            #expect(extras.allSatisfy { $0 == .notSupported })
        }
    }

    @Test func namedSoundsAndFileAttachmentsSurviveArchiving() throws {
        let name = UNNotificationSoundName(rawValue: "arrival.wav")
        let sounds: [UNNotificationSound] = [.default, .defaultCritical, .defaultCriticalSound(withAudioVolume: 0.5),
            .ringtoneSoundNamed(name), .criticalSoundNamed(name), .criticalSoundNamed(name, withAudioVolume: 0.25),
            UNNotificationSound(named: name)]
        for sound in sounds {
            let saved = try restore(sound)
            #expect(saved == sound && saved.hash == sound.hash)
            #expect(sound.copy() as? UNNotificationSound === sound)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try Data([1, 2, 3]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let attachment = try UNNotificationAttachment(identifier: "preview", url: url)
        let archived = try restore(attachment)
        #expect(archived.type == "public.png" && archived.url == url && archived.identifier == "preview")
        #expect(Set([archived, attachment]).count == 1)
        #expect(attachment.copy() as? UNNotificationAttachment === attachment)
    }
}
