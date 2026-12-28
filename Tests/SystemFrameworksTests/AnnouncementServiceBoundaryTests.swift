import Accessibility
import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

@Suite(.serialized, .sharedState) @MainActor struct AnnouncementServiceBoundaryTests {
    private final class Listener: AccessibilityService {
        var announcements: [String] = []
        func currentSettings() -> UIKitPlatform.AccessibilitySettings { .init() }
        func announce(_ text: String) { announcements.append(text) }
        var exposesElements: Bool { false }
        weak var treeClient: (any AccessibilityTreeClient)?
        func update(_ tree: AccessibilityTree) {}
        func send(_ event: AccessibilityEvent) {}
    }

    @Test func pageChangesReachThePlatformInOrderAndIgnoreEmptyText() async {
        let service = Listener()
        let saved = Platforms.current
        let platform = HeadlessPlatform()
        platform.accessibility = service
        Platforms.current = platform
        defer { Platforms.current = saved }
        AccessibilityNotification.PageScrolled("Page one").post()
        AccessibilityNotification.PageScrolled("").post()
        AccessibilityNotification.PageScrolled(AttributedString("Page two")).post()
        await withCheckedContinuation { completion in
            DispatchQueue.main.async { completion.resume() }
        }
        #expect(service.announcements == ["Page one", "Page two"])
    }
}
