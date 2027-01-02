#if os(Android)
import AVFoundation
import Dispatch
import Foundation
import NDKPlatform
import UIKit
import UIKitPlatform

private final class FocusLog: AccessibilityTreeClient {
    var focused: [Int32] = []
    var actions: [Int32: [AccessibilityAction]] = [:]
    func accessibilityPerform(_ action: AccessibilityAction, on id: Int32) {
        actions[id, default: []].append(action)
    }
    var stateChanges = 0
    func accessibilityStateDidChange() { stateChanges += 1 }
    func accessibilityFocusDidChange(to id: Int32?, from old: Int32?) {
        if let id { focused.append(id) }
    }
}

@MainActor
private func testDeviceSettings(_ platform: NDKPlatform, system: any SystemService) async throws {
    guard let apps = platform.systemApps else { throw CheckFailure(module: "Battery samples") }
    let device = UIDevice.current
    let previousMonitoring = device.isBatteryMonitoringEnabled
    defer {
        device.isBatteryMonitoringEnabled = false
        device.isBatteryMonitoringEnabled = previousMonitoring
    }
    device.isBatteryMonitoringEnabled = false
    try check("Battery monitoring off", device.batteryState == .unknown && device.batteryLevel == -1)
    try check("Battery monitor broadcast", apps.permissionState(["test.permission.BATTERY_UNPLUGGED"]) == .granted)
    device.isBatteryMonitoringEnabled = true
    try check("Battery monitor reading", device.batteryState == .unplugged && device.batteryLevel == 0.5)
    // Advance only this test device's next poll. The normal interval is a minute.
    guard let timer = Mirror(reflecting: device).descendant("_batteryTimer") as? any DispatchSourceTimer,
          apps.permissionState(["test.permission.BATTERY_UNKNOWN"]) == .granted else {
        throw CheckFailure(module: "Battery polling fixture")
    }
    defer { _ = apps.permissionState(["test.permission.BATTERY_RESET"]) }
    timer.schedule(deadline: .now())
    for _ in 0..<200 where device.batteryState != .unknown { try await Task.sleep(for: .milliseconds(10)) }
    try check("Battery refresh", device.batteryState == .unknown && device.batteryLevel == -1)
    try check("Missing battery extras", system.battery() == BatteryStatus(level: -1, state: .unknown))
    _ = apps.permissionState(["test.permission.BATTERY_RESET"])
    try check("Unplugged battery sample", apps.permissionState(["test.permission.BATTERY_UNPLUGGED"]) == .granted
              && system.battery() == BatteryStatus(level: 0.5, state: .unplugged))

    if system.device.apiLevel >= 31, let access = platform.accessibility {
        let previous = access.currentSettings().isBoldTextEnabled
        try check("Bold configuration", apps.permissionState(["test.permission.BOLD_TEXT"]) == .granted
                  && access.currentSettings().isBoldTextEnabled && access.currentSettings().isBoldTextEnabled == previous)
    }
}

/// The test activity replays callbacks in response to the intercepted settings intent. No system
/// setting changes and no other app takes focus during this transaction.
@MainActor
private func checkServiceEvents(_ platform: NDKPlatform, system: any SystemService) throws {
    guard let audio = platform.audioRoutes, let media = platform.mediaServices,
          let pip = platform.pictureInPicture, let network = platform.connectivity, let calls = platform.callState else {
        throw CheckFailure(module: "Event services")
    }
    let oldDevices = audio.onDevicesChanged
    let oldLibrary = media.onLibraryChange
    let oldWindow = pip.onEvent
    var devices = [Bool](), changes = 0, transitions = [PictureInPictureEvent]()
    audio.onDevicesChanged = { devices.append($0) }
    media.onLibraryChange = { changes += 1 }
    pip.onEvent = { transitions.append($0) }
    defer {
        audio.onDevicesChanged = oldDevices
        media.onLibraryChange = oldLibrary
        pip.onEvent = oldWindow
    }

    final class Paths: @unchecked Sendable {
        private let lock = NSLock()
        private var events = [(Int, NetworkPathSnapshot)]()
        func record(_ index: Int, _ path: NetworkPathSnapshot) {
            guard path.interfaceName?.hasPrefix("fixture-") == true else { return }
            lock.withLock { events.append((index, path)) }
        }
        var values: [(Int, NetworkPathSnapshot)] { lock.withLock { events } }
    }
    let paths = Paths()
    let first = network.addObserver { paths.record(1, $0) }
    let removed = network.addObserver { paths.record(2, $0) }
    let last = network.addObserver { paths.record(3, $0) }
    network.removeObserver(removed)
    defer { network.removeObserver(first); network.removeObserver(last) }

    final class EventCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func record() { lock.withLock { count += 1 } }
        var received: Int { lock.withLock { count } }
    }
    let observer = EventCounter()
    if let token = calls.addObserver({ _ in observer.record() }) { calls.removeObserver(token) }
    // The activity replays the engine-ready event while the observer is registered.
    // No utterance is queued and no installed voice is required.
    let synthesizer = AVSpeechSynthesizer()
    let changesToVoices = EventCounter()
    let voiceToken = NotificationCenter.default.addObserver(
        forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: nil
    ) { _ in changesToVoices.record() }
    defer { NotificationCenter.default.removeObserver(voiceToken) }
    let before = observer.received
    try check("App settings intent intercepted", !system.openAppSettings())
    try check("Voice catalog change", changesToVoices.received == 1 && !synthesizer.isSpeaking)
    try check("Late call events ignored", observer.received == before)
    try check("Audio device callbacks", devices == [true, false])
    try check("Media library callback", changes == 1)
    try check("Picture in Picture transitions", transitions == [.entered, .expanded, .entered, .closed])
    let cellular = NetworkPathSnapshot(isSatisfied: true, transports: [.cellular], interfaceName: "fixture-cell",
                                       isExpensive: true, hasIPv6: true)
    let wifi = NetworkPathSnapshot(isSatisfied: true, transports: [.wifi], interfaceName: "fixture-wifi",
                                   hasIPv4: true, hasDNS: true)
    let events = paths.values
    try check("Network observer order and removal", events.map { $0.0 } == [1, 3, 1, 3])
    try check("Duplicate network paths coalesce", events.map { $0.1 } == [cellular, cellular, wifi, wifi])
}

@MainActor
func testActivityBridges(in view: UIView) async throws {
    guard let platform = Platforms.current as? NDKPlatform,
          let system = platform.system, let accessibility = platform.accessibility,
          let documents = platform.documentServices, let folder = documents.cacheDirectory else {
        throw CheckFailure(module: "Native activity services")
    }
    if let status = accessibility as? any AccessibilityStatusService, !status.currentStatus().isScreenPinned {
        try check("Already unpinned", !status.setScreenPinned(false))
    }
    try check("Empty intent", !system.open(url: "", nonBrowserOnly: true))
    let device = system.device
    try check("Android device description", device.apiLevel >= 30 && !device.systemVersion.isEmpty)
    if let battery = system.battery() {
        try check("Battery fraction", battery.level == -1 || (0...1).contains(battery.level))
    }
    if let brightness = system.screenBrightness {
        try check("Window brightness", (0...1).contains(brightness))
        system.setScreenBrightness(brightness)
        system.setScreenBrightness(nil)
    }
    system.setKeepScreenOn(true)
    system.setKeepScreenOn(false)
    let absent = "androidkit-unregistered-test://unavailable"
    try check("Unregistered intent", !system.canOpen(url: absent) && !system.open(url: absent, nonBrowserOnly: true))
    if let settings = system as? any SystemSettingsService {
        let action = "test.androidkit.NO_SETTINGS_PAGE"
        try check("Unregistered settings", !settings.canOpenSystemSettings(action: action)
                  && !settings.openSystemSettings(action: action))
    }

    try await testDeviceSettings(platform, system: system)
    try await testPickerCancellation(documents, folder: URL(fileURLWithPath: folder))
    try await testDocumentImport(documents, folder: URL(fileURLWithPath: folder))
    try await testInputConnection(in: view, system: system)
    // Resigning the field also queues a restart to retire the active connection.
    await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    system.setRequestedOrientation(.portrait)
    system.setShortcuts([AppShortcut(type: "edit", title: "Edit", subtitle: "Draft"),
                         AppShortcut(type: "new", title: "New")])
    defer { system.setShortcuts([]) }

    // Exercise tree replacement, focus and removal before the app installs the first screen.
    let previous = accessibility.treeClient
    let tree = FocusLog()
    accessibility.treeClient = tree
    defer { accessibility.update(AccessibilityTree()); accessibility.treeClient = previous }
    var item = AccessibilityNode(id: 14, role: .button, label: "Save", frame: SIMD4(0, 0, 80, 40), isClickable: true)
    accessibility.update(AccessibilityTree(roots: [item.id], nodes: [item.id: item]))
    accessibility.send(.screenChanged(title: "Editor"))
    accessibility.send(.focus(item.id))
    item.isSelected = true
    accessibility.update(AccessibilityTree(roots: [item.id], nodes: [item.id: item]))
    let list = AccessibilityNode(id: 16, children: [17, 18], role: .list,
                                 frame: SIMD4(0, 40, 180, 80), canScrollBackward: true,
                                 collectionInfo: .init(rowCount: 2, columnCount: 1))
    let field = AccessibilityNode(id: 17, parent: list.id, role: .textField, label: "Name", hint: "Name",
                                  identifier: "draft.name", frame: SIMD4(0, 40, 180, 40), isEditable: true,
                                  placeholder: "Untitled", isInputFocused: true, collectionItemInfo: .init(row: 0))
    let toggle = AccessibilityNode(id: 18, parent: list.id, role: .toggle, label: "Pin",
                                   frame: SIMD4(0, 80, 180, 40), isChecked: true, isClickable: true,
                                   customActions: ["Move", "Archive"], collectionItemInfo: .init(row: 1))
    accessibility.update(AccessibilityTree(roots: [item.id, list.id],
        nodes: Dictionary(uniqueKeysWithValues: [item, list, field, toggle].map { ($0.id, $0) })))
    guard let reminders = platform.localNotifications, let center = platform.userNotifications else {
        throw CheckFailure(module: "Reminder services")
    }
    let oldNotification = center.onDeliverWhileActive
    let oldResponse = center.onResponse
    var notifications = [String](), responses = [String]()
    center.onDeliverWhileActive = { notifications.append($0) }
    center.onResponse = { responses.append($0) }
    defer {
        center.cancelScheduled(identifiers: ["draft-review"])
        center.onDeliverWhileActive = oldNotification
        center.onResponse = oldResponse
    }
    let fire = Int64((Date().timeIntervalSince1970 + 3600) * 1000)
    let spec = #"{"id":"draft-review","fire":\#(fire),"payload":"review-17"}"#
    try check("Scheduled foreground notification", center.schedule(spec: spec))
    let oldDelivery = reminders.onDeliverWhileActive
    var deliveries = [String]()
    reminders.onDeliverWhileActive = { deliveries.append($0) }
    let reminder = LocalNotificationRequest(identifier: "draft-reminder", title: "Draft", body: "Finish editing",
        fireDate: Date().timeIntervalSince1970 + 3600, repeatInterval: 0, playsSound: false, payload: "draft-17")
    defer {
        reminders.cancel(identifier: reminder.identifier)
        reminders.onDeliverWhileActive = oldDelivery
    }
    try check("Scheduled reminder", reminders.schedule(reminder))
    // The activity sends the pending broadcast and drives the virtual controls instead of opening Settings.
    try checkServiceEvents(platform, system: system)
    accessibility.send(.clicked(item.id))
    accessibility.send(.scrolled(item.id))
    accessibility.send(.contentChanged)
    accessibility.announce("Saved")
    accessibility.send(.screenChanged(title: nil))
    // Android's accessibility and notification callbacks can take seconds on a loaded emulator.
    let deadline = ContinuousClock.now + .seconds(15)
    while ContinuousClock.now < deadline {
        if tree.stateChanges > 0 && !deliveries.isEmpty && !notifications.isEmpty && !responses.isEmpty { break }
        try await Task.sleep(for: .milliseconds(20))
    }
    try check("Foreground reminder payload", deliveries == [reminder.payload])
    let notices = try notifications.map { try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    let actions = try responses.map { try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    try check("Foreground notification delivery", notices.count == 1 && notices[0]?["payload"] as? String == "review-17"
        && (notices[0]?["date"] as? NSNumber)?.int64Value ?? 0 > 0)
    try check("Notification action response", actions.count == 1 && actions[0]?["payload"] as? String == "review-17"
        && actions[0]?["action"] as? String == "archive")
    try check("Accessibility service callback", tree.stateChanges > 0)
    try check("Accessibility focus events", tree.focused == [item.id, field.id])
    try check("Android accessibility button activation", tree.actions[item.id] == [.activate])
    try check("Virtual list scroll direction", tree.actions[list.id] == [.scrollBackward])
    try check("Virtual text replacement", tree.actions[field.id] == [.setText("Café"), .setText(""), .clearFocus])
    try check("Virtual custom action", tree.actions[toggle.id] == [.custom(1)])
    try checkEditorFocus(platform, accessibility: accessibility, field: field)
    try testFailedCapture(platform, folder: URL(fileURLWithPath: folder))
    try await testOfflineWebSurface(platform)
}

@MainActor
private func testDocumentImport(_ service: any DocumentServices, folder: URL) async throws {
    let source = folder.appendingPathComponent("Note.txt")
    let output = folder.appendingPathComponent(UUID().uuidString)
    let bytes = Data("Notes • line 1\nline 2".utf8)
    try bytes.write(to: source)
    defer {
        try? FileManager.default.removeItem(at: source)
        try? FileManager.default.removeItem(at: output)
    }
    let result: PickerResult? = await withCheckedContinuation { reply in
        let started = service.openDocuments(mimeTypes: ["application/x-androidkit-note"], allowsMultiple: false,
                                            folders: false, initialDirectoryURI: nil, copyTo: output.path) {
            reply.resume(returning: $0)
        }
        if !started { reply.resume(returning: nil) }
    }
    guard case .picked(let items) = result, items.count == 1, let item = items.first else {
        throw CheckFailure(module: "Document import")
    }
    let copy = URL(fileURLWithPath: item.path)
    try check("File provider round trip", item.name == "Note.txt" && !item.isDirectory &&
              item.sourceURI?.hasPrefix("content://") == true && copy.path != source.path &&
              (try Data(contentsOf: copy)) == bytes)
    try check("Unavailable document chooser", !service.viewFile(path: copy.path, mimeType: "text/plain", chooserTitle: "Open"))
    try check("Unavailable share sheet", !service.shareFiles(paths: [source.path, copy.path], mimeTypes: ["text/plain", "text/plain"],
                                                            text: nil, subject: nil, title: nil))
}

@MainActor
private func testPickerCancellation(_ service: any DocumentServices, folder: URL) async throws {
    let type = "application/x-androidkit-draft"
    let output = folder.appendingPathComponent(UUID().uuidString)
    let source = folder.appendingPathComponent(UUID().uuidString + ".draft")
    let bytes = Data("Unsent".utf8)
    try bytes.write(to: source)
    defer { try? FileManager.default.removeItem(at: source) }
    let open: PickerResult? = await withCheckedContinuation { reply in
        let started = service.openDocuments(mimeTypes: [type], allowsMultiple: false, folders: false,
                                            initialDirectoryURI: nil, copyTo: output.path) { reply.resume(returning: $0) }
        if !started { reply.resume(returning: nil) }
    }
    let export: PickerResult? = await withCheckedContinuation { reply in
        let started = service.exportDocuments(paths: [source.path], mimeTypes: [type]) { reply.resume(returning: $0) }
        if !started { reply.resume(returning: nil) }
    }
    let media: PickerResult? = await withCheckedContinuation { reply in
        let started = service.pickMedia(images: false, videos: true, limit: 1, copyTo: output.path) { reply.resume(returning: $0) }
        if !started { reply.resume(returning: nil) }
    }
    try check("Picker cancellation callbacks", open == .cancelled && export == .cancelled && media == .cancelled)
    try check("Cancelled import and export preserve files",
              !FileManager.default.fileExists(atPath: output.path) && (try Data(contentsOf: source)) == bytes)
    defer { try? FileManager.default.removeItem(at: output) }
    let camera: PickerResult? = await withCheckedContinuation { reply in
        let started = service.capture(video: false, front: true, maximumDuration: 0, outputPath: output.path) {
            reply.resume(returning: $0)
        }
        if !started { reply.resume(returning: nil) }
    }
    try check("Cancelled external camera", camera == .cancelled)
}

@MainActor
private func testInputConnection(in view: UIView, system: any SystemService) async throws {
    let field = UITextField(frame: CGRect(x: 8, y: 8, width: 180, height: 44))
    field.text = "A🌱B"
    field.returnKeyType = .done
    view.addSubview(field)
    defer { field.resignFirstResponder(); field.removeFromSuperview() }
    try check("Input responder", field.becomeFirstResponder())
    // UIKit restarts the platform input connection on the next turn.
    await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    try check("Input connection intent intercepted", !system.openAppSettings())
    // The activity delivered a configuration change while this editor owned the
    // keyboard. Allow the deferred inset refresh to run with that same responder.
    try await Task.sleep(for: .milliseconds(350))
    try check("Configuration preserves editor", field.isFirstResponder)
    try check("Android input connection edits", field.text == "Café42" && field.markedTextRange == nil)
}

@MainActor
private func testFailedCapture(_ platform: NDKPlatform, folder: URL) throws {
    guard let session = platform.captureServices?.makeCameraSession() else {
        throw CheckFailure(module: "Camera controls")
    }
    defer { session.destroy() }
    let output = folder.appendingPathComponent(UUID().uuidString)
    var events: [CameraSessionEvent] = []
    session.onEvent = { events.append($0) }
    session.setVisible(false)
    session.setScaling(.aspectFill)
    session.setFocus(.once, x: 0.4, y: 0.6)
    session.setExposure(.continuous, x: 0.5, y: 0.5, bias: 0.25)
    session.setManualExposure(duration: 1.0 / 60, iso: 100)
    session.setLensFocusDistance(1)
    session.setLensFocusDistance(nil)
    session.setWhiteBalance(.locked)
    session.setWhiteBalance(.gains(red: 1, green: 1, blue: 1))
    session.setWhiteBalance(.auto)
    session.setTorch(false, level: 0)
    session.setZoom(1)
    session.setFrameRateRange(min: 24, max: 30)
    session.setPhotoSize(width: 640, height: 480)
    session.start(camera: "missing-device", width: 640, height: 480)
    session.capturePhoto(to: output.path, flash: 0, token: 19)
    session.startRecording(to: output.path, audio: false, maxSeconds: 1, maxBytes: 1024)
    session.pauseRecording()
    session.resumeRecording()
    session.stopRecording()
    session.stop()
    guard events.count == 3, case .failed(let code, let reason) = events[0],
          case .photoFinished(19, let photoError) = events[1],
          case .recordingFinished(let videoError) = events[2] else {
        throw CheckFailure(module: "Camera failure callbacks")
    }
    try check("Rejected camera callbacks", code == -1 && !reason.isEmpty && photoError != nil && videoError != nil)
    try check("Failed capture leaves no file", !FileManager.default.fileExists(atPath: output.path))
}

@MainActor
private func checkEditorFocus(_ platform: NDKPlatform, accessibility: any AccessibilityService, field: AccessibilityNode) throws {
    guard let apps = platform.systemApps else { throw CheckFailure(module: "Editor focus service") }
    var editor = field
    editor.isInputFocused = false
    editor.parent = AccessibilityTree.rootID
    editor.value = "A🌱B"
    accessibility.update(AccessibilityTree(roots: [editor.id], nodes: [editor.id: editor]))
    defer { _ = apps.permissionState(["test.permission.RESTORE_FOCUS"]) }
    try check("No focused editor", apps.permissionState(["test.permission.EDITOR_FOCUS"]) == .granted)
    editor.value = "AéB"
    editor.isInputFocused = true
    accessibility.update(AccessibilityTree(roots: [editor.id], nodes: [editor.id: editor]))
    try check("Accessible text edit", accessibility.exposesElements)
}

@MainActor
private func testOfflineWebSurface(_ platform: NDKPlatform) async throws {
    guard let web = platform.webViews?.makeWebView() as? any ExtendedWebViewHandle else {
        throw CheckFailure(module: "Native browser surface")
    }
    defer { web.destroy() }
    // Address this instance rather than assuming it is the first WebView created in the process.
    guard let id = Mirror(reflecting: web).descendant("id") as? Int64, let apps = platform.systemApps else {
        throw CheckFailure(module: "Browser callback target")
    }
    var failed = false, message = false, alert = false
    var requests: [WebSchemeRequest] = []
    web.didFailLoad = { url, code, text in failed = url.isEmpty && code == -6 && text.isEmpty }
    web.didReceiveMessage = { name, json in message = name == "preview" && json == "null" }
    web.runDialog = { kind, prompt, value, reply in
        alert = kind == .alert && prompt.isEmpty && value == nil
        reply(false, nil)
        return true
    }
    web.startSchemeTask = { _, request in requests.append(request) }
    try check("Browser default policy", apps.permissionState(["test.permission.OFFLINE_PAGE.\(id)"]) == .granted)
    try check("Incomplete browser events", failed && message && alert)
    try check("Browser request defaults", requests == [
        WebSchemeRequest(url: "fixture://draft", method: "GET", headers: [:]),
        WebSchemeRequest(url: "fixture://archive", method: "POST", headers: [:])
    ])
    web.didFailLoad = nil
    web.didReceiveMessage = nil
    web.runDialog = nil
    web.startSchemeTask = nil
    web.setVisible(false)
    web.setUserAgent("LocalFixture/1")
    web.setAllowsFileAccess(false)
    web.setInspectable(false)
    web.goBack()
    web.goForward()
    web.goBackOrForward(-1)
    let history = web.history
    try check("Initial browser navigation", !web.canGoBack && !web.canGoForward && history.entries.isEmpty)
    try check("Initial browser URL", web.currentURL?.isEmpty != false || web.currentURL == "about:blank")
    web.setFrame(x: 0, y: 0, width: 80, height: 48)
    let png = web.capture(pdf: false)
    let pdf = web.capture(pdf: true)
    try check("Browser image signature", png?.starts(with: [137, 80, 78, 71]) == true)
    try check("Browser PDF signature", pdf?.starts(with: "%PDF".utf8) == true)
    var loaded = false
    var rejected: String?
    web.didFinishLoad = { _ in loaded = true }
    web.shouldStartLoad = { url, _ in
        rejected = url
        return false
    }
    web.loadHTML("<title>Notebook</title><a href='fixture://notes/2'>Next</a>",
                 baseURL: "https://notes.invalid/", mimeType: "text/html", encoding: "utf-8")
    for _ in 0..<200 where !loaded { try await Task.sleep(for: .milliseconds(25)) }
    let current = web.history
    try check("Native browser history", loaded && current.currentIndex == 0 && current.entries.count == 1
              && current.entries.first?.title == "Notebook")
    web.evaluateJavaScript("document.querySelector('a').click()") { _ in }
    for _ in 0..<200 where rejected == nil { try await Task.sleep(for: .milliseconds(25)) }
    try check("Native browser policy", rejected == "fixture://notes/2" && web.history == current && !web.canGoBack)
    web.loadURL("about:blank", headers: ["X-Example": "offline"])
    web.reload()
    web.stopLoading()
    web.setUserAgent(nil)
}
#endif
