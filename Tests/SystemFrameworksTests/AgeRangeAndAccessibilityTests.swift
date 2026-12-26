import DeclaredAgeRange
import Foundation
import LinkPresentation
import Testing
@testable import Accessibility
@testable import UIKit

/// A share sheet item with a link preview, as apps write them (compiled, not run: a share sheet needs the app).
final class LinkItem: UIActivityItemProvider, @unchecked Sendable {
    override func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = "Shared link"
        metadata.url = URL(string: "https://example.com")
        return metadata
    }

    override func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
        "A subject"
    }
}

final class AdultAgeRange: AgeRangeProvider, @unchecked Sendable {
    var gates: [Int] = []
    @MainActor func requestAgeRange(ageGates: [Int], in viewController: UIViewController) async throws -> AgeRangeService.Response {
        gates = ageGates
        return .sharing(range: .init(lowerBound: 18, upperBound: nil, ageRangeDeclaration: .selfDeclared))
    }
}

@Suite(.serialized, .sharedState) @MainActor struct AgeRangeTests {
    @Test func notAvailableByDefault() async {
        let controller = UIViewController()
        do {
            _ = try await AgeRangeService.shared.requestAgeRange(ageGates: 18, in: controller)
            Issue.record("requestAgeRange didn't throw")
        } catch AgeRangeService.Error.notAvailable {
        } catch {
            Issue.record("Unexpected \(error)")
        }
    }

    @Test func invalidGates() async {
        await #expect(throws: AgeRangeService.Error.invalidRequest) {
            try await AgeRangeService.shared.requestAgeRange(ageGates: 18, 13, in: UIViewController())
        }
    }

    @Test func aProviderAnswers() async throws {
        let original = AgeRangeService.provider
        defer { AgeRangeService.provider = original }
        let provider = AdultAgeRange()
        AgeRangeService.provider = provider
        let response = try await AgeRangeService.shared.requestAgeRange(ageGates: 13, 18, in: UIViewController())
        guard case .sharing(range: let range) = response else {
            Issue.record("Not sharing: \(response)")
            return
        }
        #expect(range.lowerBound == 18 && range.upperBound == nil)
        #expect(provider.gates == [13, 18])
    }
}

@Suite(.serialized, .sharedState) @MainActor struct AccessibilityNotificationTests {
    /// Waits for what's queued on the main queue so far.
    private func mainQueue() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in DispatchQueue.main.async { done.resume() } }
    }

    @Test func notificationsGoToUIAccessibility() async {
        var posted: [(UIAccessibility.Notification, String?)] = []
        let original = AccessibilityNotification.poster
        defer { AccessibilityNotification.poster = original }
        AccessibilityNotification.poster = { notification, argument in posted.append((notification, argument as? String)) }

        AccessibilityNotification.Announcement("Saved").post()
        AccessibilityNotification.PageScrolled(AttributedString("Page 2 of 3")).post()
        AccessibilityNotification.ScreenChanged().post()
        let announce: (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
        announce("Done")
        // Posted at once on the main thread, else on the main queue.
        await mainQueue()
        #expect(posted.map(\.0) == [.announcement, .pageScrolled, .screenChanged, .announcement])
        #expect(posted.map(\.1) == ["Saved", "Page 2 of 3", nil, "Done"])

        // From another thread it arrives on the main queue.
        await Task.detached { AccessibilityNotification.Announcement("Later").post() }.value
        await mainQueue()
        #expect(posted.last?.1 == "Later")
    }
}
