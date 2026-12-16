import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

/// A platform service that reports every status, and pins the screen when allowed.
private final class StatusService: AccessibilityService, AccessibilityStatusService {
    var settings = AccessibilitySettings()
    var status = AccessibilityStatus()
    var mayPin = false
    var announced: [String] = []
    func currentSettings() -> AccessibilitySettings { settings }
    func currentStatus() -> AccessibilityStatus { status }
    func announce(_ text: String) { announced.append(text) }
    func setScreenPinned(_ pinned: Bool) -> Bool {
        guard mayPin || !pinned else { return false }
        status.isScreenPinned = pinned
        return true
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AccessibilityStatusTests {
    let platform = HeadlessPlatform()

    private func install() -> StatusService {
        let service = StatusService()
        platform.accessibility = service
        Platforms.current = platform
        _AccessibilityState.refresh(posting: false)
        return service
    }

    private func restore(_ service: StatusService) {
        service.settings = AccessibilitySettings()
        service.status = AccessibilityStatus()
        _AccessibilityState.refresh(posting: true)
    }

    @Test func statusComesFromTheService() {
        let service = install()
        defer { restore(service) }
        #expect(!UIAccessibility.isSwitchControlRunning)
        #expect(!UIAccessibility.isGrayscaleEnabled)
        service.status = AccessibilityStatus(isSwitchControlRunning: true, isAssistiveTouchRunning: true, isSpeakScreenEnabled: true,
                                             isGrayscaleEnabled: true, isDifferentiateWithoutColorEnabled: true, isInvertColorsEnabled: true,
                                             isHighContrastTextEnabled: true, isClosedCaptioningEnabled: true, isMonoAudioEnabled: true,
                                             isScreenPinned: true)
        service.settings.isReduceMotionEnabled = true
        let expected = [UIAccessibility.switchControlStatusDidChangeNotification, UIAccessibility.assistiveTouchStatusDidChangeNotification,
                        UIAccessibility.speakScreenStatusDidChangeNotification, UIAccessibility.speakSelectionStatusDidChangeNotification,
                        UIAccessibility.grayscaleStatusDidChangeNotification, UIAccessibility.differentiateWithoutColorDidChangeNotification,
                        UIAccessibility.invertColorsStatusDidChangeNotification, UIAccessibility.darkerSystemColorsStatusDidChangeNotification,
                        UIAccessibility.closedCaptioningStatusDidChangeNotification, UIAccessibility.monoAudioStatusDidChangeNotification,
                        UIAccessibility.guidedAccessStatusDidChangeNotification, UIAccessibility.reduceMotionStatusDidChangeNotification,
                        UIAccessibility.prefersCrossFadeTransitionsStatusDidChange]
        // Named observers: Android's Foundation traps delivering typed messages to catch-all observers.
        var names: Set<String> = []
        let tokens = expected.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { names.insert($0.name.rawValue) }
        }
        defer { tokens.forEach(NotificationCenter.default.removeObserver) }
        _AccessibilityState.refresh(posting: true)
        #expect(UIAccessibility.isSwitchControlRunning)
        #expect(UIAccessibility.isAssistiveTouchRunning)
        #expect(UIAccessibility.isSpeakScreenEnabled && UIAccessibility.isSpeakSelectionEnabled)
        #expect(UIAccessibility.isGrayscaleEnabled)
        #expect(UIAccessibility.shouldDifferentiateWithoutColor)
        #expect(UIAccessibility.isInvertColorsEnabled)
        #expect(UIAccessibility.isDarkerSystemColorsEnabled)
        #expect(UIAccessibility.isClosedCaptioningEnabled)
        #expect(UIAccessibility.isMonoAudioEnabled)
        #expect(UIAccessibility.isGuidedAccessEnabled)
        #expect(UIAccessibility.prefersCrossFadeTransitions)
        for name in expected {
            #expect(names.contains(name.rawValue), "\(name.rawValue)")
        }
    }

    /// Darker system colors and bold text show in the screen's traits as they change, as on iOS.
    @Test func contrastAndBoldTextUpdateTheTraits() {
        let service = install()
        defer { restore(service) }
        #expect(UIScreen.main.traitCollection.accessibilityContrast == .normal)
        service.status.isHighContrastTextEnabled = true
        _AccessibilityState.refresh(posting: true)
        #expect(UIAccessibility.isDarkerSystemColorsEnabled)
        #expect(UIScreen.main.traitCollection.accessibilityContrast == .high)
        service.settings.isBoldTextEnabled = true
        _AccessibilityState.refresh(posting: true)
        #expect(UIScreen.main.traitCollection.legibilityWeight == .bold)
        service.status.isHighContrastTextEnabled = false
        service.settings.isBoldTextEnabled = false
        _AccessibilityState.refresh(posting: true)
        #expect(UIScreen.main.traitCollection.accessibilityContrast == .normal)
        #expect(UIScreen.main.traitCollection.legibilityWeight == .regular)
    }

    @Test func settingsAndroidLacksReadAsOff() {
        let service = install()
        defer { restore(service) }
        #expect(!UIAccessibility.isReduceTransparencyEnabled)
        #expect(!UIAccessibility.isShakeToUndoEnabled)
        #expect(UIAccessibility.isVideoAutoplayEnabled)
        #expect(!UIAccessibility.isOnOffSwitchLabelsEnabled)
        #expect(!UIAccessibility.buttonShapesEnabled)
        #expect(UIAccessibility.hearingDevicePairedEar == [])
        #expect(UIAccessibility.guidedAccessRestrictionState(forIdentifier: "com.example.restriction") == .allow)
        UIAccessibility.registerGestureConflictWithZoom()
        UIAccessibility.zoomFocusChanged(zoomType: .insertionPoint, toFrame: .zero, in: UIView())
        UIAccessibility.post(notification: .pauseAssistiveTechnology, argument: UIAccessibility.AssistiveTechnologyIdentifier.notificationSwitchControl)
        UIAccessibility.post(notification: .resumeAssistiveTechnology, argument: UIAccessibility.AssistiveTechnologyIdentifier.notificationSwitchControl)
        #expect(service.announced.isEmpty)
        #expect(UIAccessibilityVoiceOverStatusChanged == "UIAccessibilityVoiceOverStatusChanged")
        // Switch Control's focus is the screen reader's, while Switch Access runs.
        #expect(UIAccessibility.focusedElement(using: .notificationSwitchControl) == nil)
    }

    /// Requests a session with the service installed.
    private func request(_ enable: Bool, from service: StatusService) async -> Bool {
        platform.accessibility = service
        Platforms.current = platform
        return await withCheckedContinuation { continuation in
            UIAccessibility.requestGuidedAccessSession(enabled: enable) { continuation.resume(returning: $0) }
        }
    }

    /// Whether UIKit reports Guided Access with the service installed.
    private func guidedAccess(_ service: StatusService) -> Bool {
        platform.accessibility = service
        Platforms.current = platform
        _AccessibilityState.refresh(posting: false)
        return UIAccessibility.isGuidedAccessEnabled
    }

    @Test func guidedAccessPinsOnlyWhenAllowed() async throws {
        let service = install()
        defer { restore(service) }
        #expect(await request(true, from: service) == false)
        #expect(!guidedAccess(service))
        service.mayPin = true
        #expect(await request(true, from: service))
        #expect(service.status.isScreenPinned)
        #expect(guidedAccess(service))
        #expect(await request(false, from: service))
        #expect(!guidedAccess(service))
        let error: (any Error)? = await withCheckedContinuation { continuation in
            UIAccessibility.configureForGuidedAccess(features: .assistiveTouch, enabled: true) { ok, e in
                #expect(!ok)
                continuation.resume(returning: e)
            }
        }
        #expect((error as? UIAccessibility.GuidedAccessError)?.code == .permissionDenied)
    }

    @Test func announcementsFinishWhileAScreenReaderRuns() {
        let service = install()
        defer { restore(service) }
        var finished: [(String, Bool)] = []
        let token = NotificationCenter.default.addObserver(forName: UIAccessibility.announcementDidFinishNotification, object: nil, queue: nil) { note in
            let text = note.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String ?? ""
            let ok = (note.userInfo?[UIAccessibility.announcementWasSuccessfulUserInfoKey] as? NSNumber)?.boolValue ?? false
            finished.append((text, ok))
        }
        defer { NotificationCenter.default.removeObserver(token) }
        var typed: [UIAccessibility.AnnouncementDidFinishMessage] = []
        let typedToken = NotificationCenter.default.addObserver(of: UIAccessibility.self, for: .announcementDidFinish) { typed.append($0) }
        defer { NotificationCenter.default.removeObserver(typedToken) }
        // Without a screen reader the text goes to the platform, and nothing finishes.
        UIAccessibility.post(notification: .announcement, argument: "Quiet")
        #expect(service.announced == ["Quiet"])
        service.settings.isScreenReaderRunning = true
        _AccessibilityState.refresh(posting: false)
        UIAccessibility.post(notification: .announcement, argument: "First")
        // A second announcement interrupts the first.
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(string: "Hi"))
        #expect(finished.count == 1)
        #expect(finished.first?.0 == "First" && finished.first?.1 == false)
        // The finish comes after about the time TalkBack takes to say it; the test ends it now.
        #expect(_Announcements.current?.text == "Hi")
        #expect(_Announcements.estimatedDuration("Hi") == 0.6)
        #expect(abs(_Announcements.estimatedDuration(String(repeating: "a", count: 30)) - 2.3) < 0.0001)
        _Announcements.finishCurrent()
        #expect(_Announcements.current == nil)
        #expect(finished.count == 2)
        #expect(finished.last?.0 == "Hi" && finished.last?.1 == true)
        #expect(typed.last?.announcement == "Hi")
        #expect(typed.last?.wasSuccessful == true)
    }

    // MARK: Rotors and descriptors

    @Test func rotorsBecomeNextAndPreviousActions() {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        let first = UILabel(frame: CGRect(x: 0, y: 0, width: 100, height: 20)), second = UILabel(frame: CGRect(x: 0, y: 40, width: 100, height: 20))
        first.text = "One"
        second.text = "Two"
        container.addSubview(first)
        container.addSubview(second)
        var predicates: [(AnyObject?, UIAccessibilityCustomRotor.Direction)] = []
        let rotor = UIAccessibilityCustomRotor(name: "Fruits") { predicate in
            predicates.append((predicate.currentItem.targetElement, predicate.searchDirection))
            return predicate.searchDirection == .next ? UIAccessibilityCustomRotorItemResult(targetElement: second, targetRange: nil) : nil
        }
        container.accessibilityCustomRotors = [rotor]
        let names = _AccessibilityActions.customActions(of: first).map(\.name)
        #expect(names == ["Next Fruits", "Previous Fruits"])
        let actions = _AccessibilityActions.customActions(of: first)
        #expect(actions[0]._perform())
        #expect(!actions[1]._perform())
        #expect(predicates.count == 2)
        #expect(predicates[0].0 === first && predicates[0].1 == .next)
        #expect(predicates[1].1 == .previous)

        let headings = UIAccessibilityCustomRotor(systemType: .heading) { _ in nil }
        #expect(headings.name == "Headings")
        #expect(headings.systemRotorType == .heading)
        let attributed = UIAccessibilityCustomRotor(attributedName: NSAttributedString(string: "Links"), itemSearch: { _ in nil })
        #expect(attributed.name == "Links")
        #expect(UIAccessibilityCustomRotor.name(of: .headingLevel3) == "Headings Level 3")
    }

    /// A rotor that finds text ranges in one element continues from the range it found last, not from the start.
    @Test func rotorsContinueFromTheirLastRangeInTheElement() {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        field.text = "aa bb cc"
        var starts: [Int?] = []
        let rotor = UIAccessibilityCustomRotor(systemType: .misspelledWord) { predicate in
            let current = predicate.currentItem.targetRange.map { field.offset(from: field.beginningOfDocument, to: $0.start) }
            starts.append(current)
            let next = (current ?? -3) + 3
            guard next <= 6, let from = field.position(from: field.beginningOfDocument, offset: next),
                  let to = field.position(from: from, offset: 2), let range = field.textRange(from: from, to: to) else { return nil }
            return UIAccessibilityCustomRotorItemResult(targetElement: field, targetRange: range)
        }
        field.accessibilityCustomRotors = [rotor]
        #expect(rotor._move(from: field, direction: .next))
        #expect(rotor._move(from: field, direction: .next))
        #expect(rotor._move(from: field, direction: .next))
        #expect(starts == [nil, 0, 3])
        #expect(field.selectedTextRange.map { field.offset(from: field.beginningOfDocument, to: $0.start) } == 6)
        // From another element the search starts at that element.
        let other = UILabel()
        _ = rotor._move(from: other, direction: .next)
        #expect(starts.last == .some(nil))
    }

    @Test func speechLanguageFollowsTheCurrentLabel() {
        let label = UILabel()
        label.accessibilityAttributedLabel = NSAttributedString(string: "Bonjour", attributes: [.accessibilitySpeechLanguage: "fr-FR"])
        #expect(label._axSpeechLanguage == "fr-FR")
        label.accessibilityLabel = "Hello"
        #expect(label._axSpeechLanguage == nil)
    }

    @Test func locationDescriptorsKeepTheirPoint() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 60))
        let descriptor = UIAccessibilityLocationDescriptor(name: "Drop here", point: CGPoint(x: 5, y: 6), in: view)
        #expect(descriptor.name == "Drop here")
        #expect(descriptor.point == CGPoint(x: 5, y: 6))
        #expect(descriptor.view === view)
        let centered = UIAccessibilityLocationDescriptor(name: "Center", view: view)
        #expect(centered.point == CGPoint(x: 50, y: 30))
        view.accessibilityDropPointDescriptors = [descriptor]
        #expect(view.accessibilityDropPointDescriptors?.first === descriptor)
    }

    @Test func attributedLabelsSpellOutAndCarryTheirLanguage() {
        let label = UILabel()
        let text = NSMutableAttributedString(string: "Code ")
        text.append(NSAttributedString(string: "AB12", attributes: [.accessibilitySpeechSpellOut: true]))
        label.accessibilityAttributedLabel = text
        #expect(label.accessibilityLabel == "Code AB12")
        #expect(label._axSpokenLabel == "Code A B 1 2")
        #expect(label.accessibilityAttributedLabel?.string == "Code AB12")
        label.accessibilityAttributedLabel = NSAttributedString(string: "Bonjour", attributes: [.accessibilitySpeechLanguage: "fr-FR"])
        #expect(label._axSpeechLanguage == "fr-FR")
        // Setting the plain label replaces the attributed one.
        label.accessibilityLabel = "Hello"
        #expect(label._axSpokenLabel == "Hello")
        #expect(label.accessibilityAttributedLabel?.string == "Hello")
    }

    // MARK: Large content viewer

    @Test func largeContentViewerShowsAtAccessibilitySizes() async throws {
        let service = install()
        defer { restore(service) }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        let bar = UIView(frame: CGRect(x: 0, y: 700, width: 400, height: 50))
        window.addSubview(bar)
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 10, y: 5, width: 40, height: 40)
        button.setTitle("Share", for: .normal)
        button.showsLargeContentViewer = true
        var taps = 0
        button.addAction(UIAction { _ in taps += 1 }, for: .touchUpInside)
        bar.addSubview(button)
        let interaction = UILargeContentViewerInteraction()
        bar.addInteraction(interaction)
        #expect(interaction.view === bar)
        #expect(button.largeContentTitle == "Share")
        #expect(interaction._item(at: CGPoint(x: 20, y: 20)) === button)
        #expect(interaction._item(at: CGPoint(x: 300, y: 20)) == nil)
        #expect(!UILargeContentViewerInteraction.isEnabled)

        var enabledChanges = 0
        let token = NotificationCenter.default.addObserver(forName: UILargeContentViewerInteraction.enabledStatusDidChangeNotification, object: nil, queue: nil) { _ in enabledChanges += 1 }
        defer { NotificationCenter.default.removeObserver(token) }
        service.settings.fontScale = 2
        _AccessibilityState.refresh(posting: true)
        #expect(UILargeContentViewerInteraction.isEnabled)
        #expect(enabledChanges == 1)

        let d = ScrollTouchDriver(window: window)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 30, y: 725))
        try await Task.sleep(for: .milliseconds(450))
        let hud = window.subviews.compactMap { $0 as? _LargeContentHUD }.first
        #expect(hud != nil)
        #expect(hud?.frame.width == _LargeContentHUD.side(in: window.bounds))
        d.time += 0.5
        d.send(id, .ended, CGPoint(x: 30, y: 725))
        #expect(!window.subviews.contains { $0 is _LargeContentHUD })
        #expect(taps == 1)
        bar.removeInteraction(interaction)
        #expect(interaction.view == nil)
    }
}
}
