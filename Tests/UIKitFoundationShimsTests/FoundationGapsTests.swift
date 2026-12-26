import Foundation
import Testing
import UIKitFoundationShims

@Suite struct NotificationSequenceTests {
    @Test func deliversPostedNotificationsInOrder() async {
        let center = NotificationCenter()
        let name = Notification.Name("NotificationSequenceTests.ordered")
        let notifications = center.notifications(named: name)
        // Posted before iteration starts: buffered, as the observation began with the sequence.
        center.post(name: name, object: nil, userInfo: ["index": 0])
        center.post(name: name, object: nil, userInfo: ["index": 1])
        center.post(name: Notification.Name("NotificationSequenceTests.other"), object: nil)
        let iterator = notifications.makeAsyncIterator()
        let first = await iterator.next()
        let second = await iterator.next()
        #expect(first?.userInfo?["index"] as? Int == 0)
        #expect(second?.userInfo?["index"] as? Int == 1)
    }

    @Test func waitsForTheNextPost() async {
        let center = NotificationCenter()
        let name = Notification.Name("NotificationSequenceTests.waiting")
        let notifications = center.notifications(named: name)
        let received = Task { () -> Notification.Name? in
            for await notification in notifications {
                return notification.name
            }
            return nil
        }
        // Post until the iteration has picked one up: the task may not have started waiting yet.
        let poster = Task {
            while !Task.isCancelled {
                center.post(name: name, object: nil)
                try? await Task.sleep(nanoseconds: 1_000_000)
            }
        }
        #expect(await received.value == name)
        poster.cancel()
    }

    @Test func filtersBySender() async {
        final class Sender: Sendable {}
        let center = NotificationCenter()
        let name = Notification.Name("NotificationSequenceTests.sender")
        let mine = Sender()
        let notifications = center.notifications(named: name, object: mine)
        center.post(name: name, object: Sender())
        center.post(name: name, object: mine)
        let iterator = notifications.makeAsyncIterator()
        let notification = await iterator.next()
        #expect(notification?.object as AnyObject? === mine)
    }

    @Test func cancellationEndsTheIteration() async {
        let center = NotificationCenter()
        let notifications = center.notifications(named: Notification.Name("NotificationSequenceTests.cancelled"))
        let iteration = Task {
            var count = 0
            for await _ in notifications { count += 1 }
            return count
        }
        iteration.cancel()
        #expect(await iteration.value == 0)
    }

    @Test func cancellingAWaitingIterationEndsIt() async throws {
        let center = NotificationCenter()
        let name = Notification.Name("NotificationSequenceTests.cancelledWhileWaiting")
        let notifications = center.notifications(named: name)
        let iteration = Task {
            var count = 0
            for await _ in notifications { count += 1 }
            return count
        }
        // Long enough for the iteration to be waiting for a post when it's cancelled.
        try await Task.sleep(nanoseconds: 100_000_000)
        iteration.cancel()
        // Posted after the cancellation: the iteration has already ended, so it doesn't count this one.
        center.post(name: name, object: nil)
        #expect(await iteration.value == 0)
    }
}

@Suite struct ProcessAndThreadTests {
    @Test func mainThreadHasIOSsName() {
        let thread: Thread = .main
        #expect(thread === Thread.mainThread)
        #expect(thread.isMainThread)
    }

    @Test func neverAnIOSAppOnAMac() {
        #expect(!ProcessInfo.processInfo.isiOSAppOnMac)
        #expect(!ProcessInfo.processInfo.isMacCatalystApp)
    }
}

@Suite struct UserActivityTypeTests {
    @Test func browsingWebHasIOSsValue() {
        let activity = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
        activity.webpageURL = URL(string: "https://example.com/page")
        #expect(activity.activityType == "NSUserActivityTypeBrowsingWeb")
    }
}
