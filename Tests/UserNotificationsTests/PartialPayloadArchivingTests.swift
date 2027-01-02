import Foundation
import Testing
@testable import UserNotifications

@Suite struct PartialPayloadArchivingTests {
    @Test func partialPushPayloadsUseDefaultsAndKeepBadgeThroughArchiving() throws {
        let message = RemotePushMessage(data: ["body": "Order ready", "badge": "unknown"])
        let info = RemotePush.userInfo(from: message)
        let content = RemotePush.content(fromUserInfo: info)
        #expect(content.body == "Order ready")
        #expect(content.title.isEmpty)
        #expect(content.badge?.intValue == 0)
        let soundOnly = RemotePush.content(fromUserInfo: ["aps": ["sound": ["critical": 1]]])
        #expect(soundOnly.sound == UNNotificationSound.defaultCriticalSound(withAudioVolume: 1))

        let restored = _UNCoding.content([
            "interruption": 99, "badge": 3, "sound": ["name": "chime"],
            "attachments": [["id": "receipt", "url": "file:///receipt"], ["id": "missing"]]
        ])
        #expect(restored.title.isEmpty)
        #expect(restored.interruptionLevel == .active)
        #expect(restored.badge?.intValue == 3)
        #expect(restored.attachments.map(\.type) == ["public.data"])
        #expect(restored.attachments.first?._isImage == false)
        #expect(restored.sound == UNNotificationSound(named: UNNotificationSoundName("chime")))
        let request = UNNotificationRequest(identifier: "pickup", content: restored, trigger: nil)
        let encoded = _UNCoding.text(_UNCoding.requestJSON(request))
        let object = try #require(_UNCoding.object(encoded))
        let decoded = try #require(_UNCoding.request(object))
        #expect(decoded.content.badge == restored.badge)
        #expect(decoded.trigger == nil)
    }

    @Test func sparseSchedulesRoundTripWithoutRegisteringAlarms() throws {
        let empty = try #require(_UNCoding.request(["id": "draft"]))
        #expect(empty.content.body.isEmpty && empty.trigger == nil)
        let interval = try #require(_UNCoding.trigger(["type": "interval"]) as? UNTimeIntervalNotificationTrigger)
        #expect(!interval.repeats && interval.timeInterval == 1)
        #expect(interval._json["start"] as? Double == 0)
        let day = try #require(_UNCoding.trigger(["type": "calendar"]) as? UNCalendarNotificationTrigger)
        #expect(day.dateComponents.day == nil)
        let zone = UNCalendarNotificationTrigger._components(["timeZone": "GMT", "hour": 7])
        #expect(zone.timeZone?.secondsFromGMT() == 0 && zone.hour == 7)
        let area: [String: Any] = ["latitude": 35.0, "longitude": -70.0, "radius": 160.0]
        let trigger = try #require(_UNCoding.trigger(["type": "location", "geofence": area]) as? UNLocationNotificationTrigger)
        let fence = try #require(trigger._geofence)
        #expect(fence.notifyOnEntry && fence.notifyOnExit)
        #expect(fence.radius == 160)
        let copy = try #require(_UNCoding.trigger(trigger._json) as? UNLocationNotificationTrigger)
        #expect(copy._geofence?.latitude == 35)
        let noRegion = try #require(_UNCoding.trigger(["type": "location"]) as? UNLocationNotificationTrigger)
        #expect(noRegion._geofence == nil)
        let base = UNNotificationTrigger(repeats: false)
        #expect(_UNCoding.trigger(base._json) == nil)
    }

    @Test func legacyActionsPreserveIdentityWhenDisplayMetadataIsMissing() throws {
        let basic = try #require(UNNotificationCategory._make(["id": "pickup"]))
        #expect(basic.actions.isEmpty && basic.intentIdentifiers.isEmpty && basic.options.isEmpty)
        let action: [String: Any] = ["id": "reply", "text": true, "systemImage": "reply"]
        let restored = try #require(UNNotificationCategory._make(["id": "pickup", "actions": [action]]))
        let reply = try #require(restored.actions.first as? UNTextInputNotificationAction)
        #expect(reply.title.isEmpty && reply.textInputButtonTitle.isEmpty && reply.textInputPlaceholder.isEmpty)
        let icon = try #require(reply.icon)
        #expect(Set([icon, UNNotificationActionIcon(systemImageName: "reply")]).count == 1)
        let blank = UNNotificationActionIcon(template: nil, system: nil)
        #expect(blank.hash == "".hashValue)
    }

    @Test func keyedArchiveReadersTolerateOlderObjectsWithOmittedFields() throws {
        let coder = NSKeyedArchiver(requiringSecureCoding: false)
        coder.encode("{}", forKey: "UNTrigger")
        coder.encode("{}", forKey: "UNRequest")
        coder.encode("{}", forKey: "UNNotification")
        coder.encode(#"{"action":"reply"}"#, forKey: "UNResponse")
        coder.encode(NSNumber(value: 0), forKey: "UNUserText")
        coder.encode(#"{"id":"reply","text":true}"#, forKey: "UNAction")
        coder.encode("missing", forKey: "UNSound")
        coder.encode(999, forKey: "status")
        coder.encode(false, forKey: "providesSettings")
        coder.finishEncoding()
        let reader = try NSKeyedUnarchiver(forReadingFrom: coder.encodedData)
        reader.requiresSecureCoding = false
        defer { reader.finishDecoding() }
        let request = try #require(UNNotificationRequest(coder: reader))
        #expect(request.identifier.isEmpty && request.content.title.isEmpty)
        let interval = try #require(UNTimeIntervalNotificationTrigger(coder: reader))
        #expect(!interval.repeats && interval.timeInterval == 1)
        let calendar = try #require(UNCalendarNotificationTrigger(coder: reader))
        #expect(calendar.dateComponents.month == nil)
        let reply = try #require(UNTextInputNotificationAction(coder: reader))
        #expect(reply.identifier == "reply")
        #expect(reply.textInputPlaceholder.isEmpty && reply.textInputButtonTitle.isEmpty)
        let response = try #require(UNTextInputNotificationResponse(coder: reader))
        #expect(response.actionIdentifier == reply.identifier)
        #expect(response.userText.isEmpty)
        #expect(response.notification.request.identifier.isEmpty)
        let sound = try #require(UNNotificationSound(coder: reader))
        #expect(sound == UNNotificationSound.default)
        let settings = try #require(UNNotificationSettings(coder: reader))
        #expect(settings.authorizationStatus == .notDetermined)
    }
}
