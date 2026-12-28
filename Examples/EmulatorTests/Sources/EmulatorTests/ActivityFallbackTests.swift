#if os(Android)
import AndroidJNIServices
import Foundation
import NDKPlatform
import UIKit
import UIKitPlatform

@MainActor
func testActivityFallbacks() async throws {
    guard let platform = Platforms.current as? NDKPlatform,
          let pip = platform.pictureInPicture, let documents = platform.documentServices,
          let directory = documents.cacheDirectory, let apps = platform.systemApps,
          let site = platform.webViews as? any WebSiteDataService,
          let speech = platform.speechSynthesis, let calls = platform.callState,
          let discovery = NetworkServices.serviceDiscovery, let tls = NetworkServices.tls else {
        throw CheckFailure(module: "Activity fallback services")
    }

    if let compass = platform.headingService, compass.isAvailable {
        var left: HeadingSample?
        var right: HeadingSample?
        let first = compass.startUpdates(axis: .left) { left = $0 }
        let second = compass.startUpdates(axis: .right) { right = $0 }
        defer { first?.stop(); second?.stop() }
        try check("Compass subscriptions", first != nil && second != nil)
        // Some virtual devices advertise sensors but never deliver a usable rotation.
        // Validate any samples received without depending on a particular device orientation.
        for _ in 0..<20 {
            if left != nil && right != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        if let left, let right {
            try check("Compass readings", (0..<360).contains(left.magneticHeading)
                      && (0..<360).contains(right.magneticHeading) && left.timestamp > 0 && right.timestamp > 0)
        }
        first?.stop()
    }

    let sheet = UIActionSheet(title: "Workshop", delegate: nil, cancelButtonTitle: "Close", destructiveButtonTitle: nil)
    sheet.show(from: UIBarButtonItem(), animated: false)
    try check("Bar item action sheet", sheet.isVisible)
    sheet.dismiss(withClickedButtonIndex: sheet.cancelButtonIndex, animated: false)
    try check("Dismiss bar item action sheet", !sheet.isVisible)

    // The test manifest opts out of picture in picture and grants network state at installation.
    pip.setAutoEnter(false, width: 320, height: 180)
    pip.expand()
    try check("Unavailable picture in picture", !pip.enter(width: 320, height: 180) && !pip.isActive)
    let permission = ["android.permission.ACCESS_NETWORK_STATE"]
    // A failed Java call must not leave a pending exception on this thread.
    let blocked = apps.permissionState(["test.permission.RESTRICTED"])
    try check("Permission lookup recovery", blocked == .notDetermined && apps.permissionState(permission) == .granted)
    try check("Installed normal permission", apps.permissionState(permission) == .granted)
    let granted = await withCheckedContinuation { continuation in
        if !apps.requestPermissions(permission, completion: { continuation.resume(returning: $0) }) {
            continuation.resume(returning: false)
        }
    }
    try check("Existing permission", granted)

    let path = URL(fileURLWithPath: directory).appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: path) }
    let image = path.appendingPathComponent("capture.jpg")
    let started = documents.capture(video: false, front: false, maximumDuration: 0, outputPath: image.path) { _ in }
    try check("Rejected camera intent", !started && ((try? Data(contentsOf: image))?.isEmpty ?? true))

    // Cancel both silent requests, whether the emulator has a speech engine or not.
    let speaking = speech.speak(text: "", voice: "fixture", language: "en-US", rate: 1, pitch: 1, volume: 0) { _ in }
    speech.stop()
    let writing = speech.synthesize(text: "", voice: "fixture", language: "en-US", rate: 1, pitch: 1,
                                    to: path.appendingPathComponent("empty.wav").path) { _ in }
    speech.stop()
    try check("Speech engine availability", speaking == writing)

    // Only the test APK uses this WebView store.
    site.removeAllCookies()
    site.clearCache()
    try check("Cleared test cookies", site.cookies(for: "https://fixtures.invalid")?.contains("visit=sample") != true)
    calls.removeObserver(-1)
    platform.systemBars?.setSystemGestureExclusion(left: false, right: false)
    let service = JNIConnectivity.shared(settingUpOnMain: { nil })
    try check("Shared network service", service === NetworkServices.connectivity)

    // Empty discovery types and port zero cannot advertise or resolve a service.
    let search = discovery.browse(type: "", domain: nil) { _ in }
    discovery.stopBrowsing(search)
    let registration = discovery.register(name: nil, type: "", domain: nil, port: 0, attributes: []) { _ in }
    discovery.unregister(registration)
    // The equals sign is illegal in a TXT key. Android rejects the attributes before any advertisement.
    let attributeError = await withCheckedContinuation { continuation in
        _ = discovery.register(name: "Sample", type: "", domain: nil, port: 0,
                               attributes: [("flag", nil), ("note", Data("Café".utf8)), ("bad=key", nil)]) { event in
            if case .failed(let code) = event { continuation.resume(returning: code) }
        }
    }
    try check("Invalid discovery attributes", attributeError == ServiceDiscoveryError.badParam.code)
    let unavailable = await withCheckedContinuation { continuation in
        discovery.resolve(DiscoveredService(name: "", type: "")) { result in
            if case .failure = result { continuation.resume(returning: true) }
            else { continuation.resume(returning: false) }
        }
    }
    try check("Invalid local service", unavailable)

    // Port zero cannot accept connections. Keep socket creation off Android's UI thread.
    let closed = await Task.detached {
        do {
            let connection = try tls.open(host: "127.0.0.1", port: 0, timeout: 2)
            connection.close()
            return false
        } catch { return true }
    }.value
    try check("Unavailable local TLS endpoint", closed)
    let file = URL(fileURLWithPath: directory).appendingPathComponent("loopback.port")
    guard let port = UInt16(try String(contentsOf: file, encoding: .ascii)) else {
        throw CheckFailure(module: "Loopback port")
    }
    let (delivered, rejected) = try await Task.detached {
        do {
            let first = try tls.open(host: "127.0.0.1", port: port, timeout: 5)
            first.close()
            return (false, false)
        } catch {
            // The peer closes the first connection before sending a certificate.
        }
        let stream = try tls.open(host: "127.0.0.1", port: port, timeout: 5)
        defer { stream.close() }
        try stream.write([])
        try stream.write([0, 1])
        try stream.write([254, 255])
        var response: [UInt8] = []
        while let pair = try stream.read(maximum: 2) {
            guard !pair.isEmpty, pair.count <= 2, response.count < 4 else { return (false, false) }
            response.append(contentsOf: pair)
        }
        let valid = response == [42, 255, 0, 7] && stream.remoteAddress?.port == port
            && stream.remoteAddress?.host == "127.0.0.1" && (stream.localAddress?.port ?? 0) > 0
        stream.close()
        guard try stream.read(maximum: 1) == nil else { return (valid, false) }
        do {
            try stream.write([0])
            return (valid, false)
        } catch { return (valid, true) }
    }.value
    try check("Loopback TLS stream", delivered)
    try check("Closed TLS stream", rejected)
}
#endif

#if os(Android)
/// Only the host running a fresh, disposable AVD opts in. The Java side also
/// checks focus and refuses to replace a pre-existing clip of any type.
@MainActor
func testIsolatedClipboard() throws {
    guard let platform = Platforms.current as? NDKPlatform,
          platform.systemApps?.permissionState(["test.permission.EMPTY_CLIPBOARD"]) == .granted,
          let board = platform.pasteboard else { return }
    defer { board.setItems([]) }
    let note = PasteboardItem.text("Café 🌱")
    let link = PasteboardItem.url("https://example.invalid/notes/17")
    let title = PasteboardItem.text("Draft")
    board.setItems([note, link, title])
    try check("Clipboard text and URL order", board.items() == [note, link, title] && board.hasText)
    board.setItems([link, note])
    try check("Clipboard URL first", board.items() == [link, note] && board.contentsVersion != nil)
    board.setItems([])
    try check("Isolated clipboard round trip", board.items().isEmpty && !board.hasText && board.contentsVersion == nil)
}

@MainActor
func testUnavailableServices() async throws {
    guard let platform = Platforms.current as? NDKPlatform,
          let documents = platform.documentServices, let cache = documents.cacheDirectory,
          let geocoder = platform.geocoderService, let notifications = platform.userNotifications,
          let credentials = DeviceFeatureServices.credentials, let audio = platform.audioRoutes,
          let slicing = NetworkServices.slicing, let apps = platform.systemApps else {
        throw CheckFailure(module: "Unavailable service fixtures")
    }
    // TestActivity disables print and credential providers before it starts the native app.
    let missing = URL(fileURLWithPath: cache).appendingPathComponent("absent.pdf").path
    let printing = documents.printPDF(path: missing, jobName: "Sample") { _ in }
    try check("Missing print service", !printing)
    let save = await withCheckedContinuation { continuation in
        credentials.savePassword(.init(account: "fixture", password: "")) { result in
            if case .failure(.unavailable) = result { continuation.resume(returning: true) }
            else { continuation.resume(returning: false) }
        }
    }
    let load = await withCheckedContinuation { continuation in
        credentials.requestPassword { result in
            if case .failure(.unavailable) = result { continuation.resume(returning: true) }
            else { continuation.resume(returning: false) }
        }
    }
    try check("Absent credential provider", save && load)

    // Android rejects out-of-range coordinates locally, before contacting a geocoder.
    let invalid = GeoBounds(south: -91, west: -181, north: 91, east: 181)
    let reverse = geocoder.reverseGeocode(latitude: 91, longitude: 181, localeIdentifier: "en_US") { _ in }
    let forward = geocoder.geocode(address: "Sample", within: invalid, localeIdentifier: "es_MX") { _ in }
    reverse?.cancel()
    forward?.cancel()
    try check("Cancel invalid geocoding", reverse != nil && forward != nil)

    // A second rejected lookup should still complete after the earlier requests were cancelled.
    var failures = [LocationFailure]()
    let invalidLookup = geocoder.reverseGeocode(latitude: -92, longitude: 0, localeIdentifier: nil) { result in
        if case .failure(let failure) = result { failures.append(failure) }
    }
    defer { invalidLookup?.cancel() }
    for _ in 0..<200 where failures.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
    try check("Invalid latitude callback", invalidLookup != nil && failures.count == 1 && failures.first == .noResult)

    let before = notifications.deliveredNotifications()
    notifications.present(spec: "")
    try check("Malformed notification ignored", notifications.deliveredNotifications() == before)

    // Release any route overrides belonging to this test client.
    _ = audio.setSpeakerOverride(false)
    _ = audio.setCommunicationMode(false)
    try check("Released audio overrides", audio.currentRoute.outputs.allSatisfy(\.isOutput))
    platform.systemBars?.playInputClick()

    if apps.permissionState(["android.permission.CHANGE_NETWORK_STATE"]) != .granted {
        let refused = await withCheckedContinuation { continuation in
            slicing.activate(.highBandwidth) { result in
                if case .failure = result { continuation.resume(returning: true) }
                else { continuation.resume(returning: false) }
            }
        }
        slicing.deactivate()
        try check("Unprivileged network request", refused)
    }
}
#endif
