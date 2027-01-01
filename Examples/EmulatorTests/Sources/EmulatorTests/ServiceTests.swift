import Accessibility
import AdSupport
import AppIntents
import AppTrackingTransparency
import Contacts
import ContactsUI
import CoreLocation
import CoreSpotlight
import CoreTelephony
import DeclaredAgeRange
import DeviceCheck
import EventKit
import EventKitUI
import Intents
import LocalAuthentication
import MapKit
import MessageUI
import Messages
import MetricKit
import PassKit
import StoreKit
import UIKit
import UserNotifications
import UserNotificationsUI
import WidgetKit
#if os(Android)
import AVFoundation
import AVKit
import NDKPlatform
import UIKitPlatform
#endif

@MainActor
func testServices() async throws {
    try await testDeviceServices()
    try await testNotifications()
    try testContactAndEvent()
    try await testDiscovery()
    try await testPayments()
    try await testMapSharing()
}

// Exercise the system services on the activity thread, without presenting permission prompts.
@MainActor
private func testDeviceServices() async throws {
#if os(Android)
    // Resolve each bridge while the activity is live. These checks don't open the camera,
    // start sensors, read contacts or require a SIM or an account on the emulator.
    guard let platform = Platforms.current as? NDKPlatform else { throw CheckFailure(module: "NDKPlatform") }
    try check("Activity services", AppExitServices.current != nil && platform.haptics != nil && platform.sharing != nil)
    if let feedback = platform.haptics {
        // The activity disables view feedback and has no vibrator service.
        let impacts = (0...4).map { HapticFeedback.impact(style: $0, intensity: 0.5) }
        let effects: [HapticFeedback] = [.selection, .notification(type: 2)] + impacts
        try check("Disabled haptic feedback", effects.allSatisfy { !feedback.perform($0) })
    }
    try check("Media services", platform.audioRoutes != nil && platform.captureServices != nil
              && platform.glSurfaceServices != nil && platform.pictureInPicture != nil && platform.speechSynthesis != nil)
    try check("Device features", platform.contactsProvider != nil && DeviceFeatureServices.credentials != nil
              && DeviceFeatureServices.faceDetection != nil)
    try check("Location services", platform.headingService != nil && platform.geocoderService != nil
              && platform.regionMonitoringService != nil)
    try check("Network services", NetworkServices.telephony != nil && NetworkServices.tls != nil
              && NetworkServices.serviceDiscovery != nil && platform.callState != nil && NetworkServices.slicing != nil)
    try testReadOnlyBridges(platform)
    try testIdleMediaSurfaces(platform)
    try await testMissingMedia(platform)
#endif
    let focus = INFocusStatusCenter.default
    let status = await focus.requestAuthorization()
    try check("Intents", status == .authorized && focus.focusStatus.isFocused != nil)

    let cellular = CTCellularData()
    try check("CoreTelephony", cellular.restrictedState != .restrictedStateUnknown)

    let context = LAContext()
    var error: NSError?
    let ready = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    let needsPIN = error?.domain == LAErrorDomain && error?.code == LAError.passcodeNotSet.rawValue
    var biometricError: NSError?
    let biometric = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &biometricError)
    let biometricFailures = [LAError.passcodeNotSet, .biometryNotAvailable, .biometryNotEnrolled]
    try check("Biometric availability", biometric ? ready && biometricError == nil :
              biometricError?.domain == LAErrorDomain && biometricFailures.contains { $0.rawValue == biometricError?.code })
    context.invalidate()
    let invalidated = !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    try check("LocalAuthentication", (ready || needsPIN) && invalidated && error?.code == LAError.invalidContext.rawValue)

    let table = AXBrailleTable(identifier: "en-ueb-g1")
    let translator = table.map { AXBrailleTranslator(brailleTable: $0) }
    let cells = translator?.translatePrintText("art").resultString ?? ""
    try check("Accessibility", cells == "⠁⠗⠞" && translator?.backTranslateBraille(cells).resultString == "art"
              && AccessibilitySettings.animatedImagesEnabled == !UIAccessibility.isReduceMotionEnabled)
    try check("Activity interface idiom", UI_USER_INTERFACE_IDIOM() == UIDevice.current.userInterfaceIdiom)
    typealias Change = Accessibility.AccessibilitySettings.ApplicationAccessibilityEnabledDidChangeMessage
    let center = NotificationCenter.default
    var changes = 0
    let observer = center.addObserver(of: Accessibility.AccessibilitySettings.self, for: .applicationAccessibilityEnabledDidChange) {
        (_: Change) in changes += 1
    }
    center.post(name: UIAccessibility.switchControlStatusDidChangeNotification, object: nil)
    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
        DispatchQueue.main.async { done.resume() }
    }
    center.removeObserver(observer)
    try check("Typed accessibility change", changes == 1)
    AccessibilityNotification.PageScrolled("Page 2 of 3").post()

    // The stock APK doesn't have the Play Integrity library: DCDevice's failure path.
    var unsupported = false
    do { _ = try await DCDevice.current.generateToken() }
    catch let failure as DCError { unsupported = failure.code == .featureUnsupported }
    try check("DeviceCheck", unsupported && !DCDevice.current.isSupported)

    // App Attest is on the Keystore: an emulator whose Keystore is software reports it unsupported.
    if DCAppAttestService.shared.isSupported {
        let key = try await DCAppAttestService.shared.generateKey()
        let attestation = try await DCAppAttestService.shared.attestKey(key, clientDataHash: Data(repeating: 7, count: 32))
        let assertion = try await DCAppAttestService.shared.generateAssertion(key, clientDataHash: Data(repeating: 8, count: 32))
        try check("App Attest", attestation.first == 0xa3 && assertion.first == 0xa2)
    } else {
        var attestUnsupported = false
        do { _ = try await DCAppAttestService.shared.generateKey() }
        catch let failure as DCError { attestUnsupported = failure.code == .featureUnsupported }
        try check("App Attest", attestUnsupported)
    }

    // Tracking follows Play services' ads choice: restricted on an image without Play services.
    let tracking = await ATTrackingManager.requestTrackingAuthorization()
    let zeros = ASIdentifierManager.shared().advertisingIdentifier.uuidString == "00000000-0000-0000-0000-000000000000"
    try check("AppTrackingTransparency", tracking != .notDetermined && ATTrackingManager.trackingAuthorizationStatus == tracking)
    try check("AdSupport", zeros == (tracking != .authorized))

    // Nor the Age Signals library.
    var unavailable = false
    do { _ = try await AgeRangeService.shared.requestAgeRange(ageGates: 18, in: UIViewController()) }
    catch AgeRangeService.Error.notAvailable { unavailable = true }
    try check("DeclaredAgeRange", unavailable)

    // A tracking error must still run the work. An empty task ID always fails, independent of launch time.
    var trackingError: MetricManager.LaunchTaskError?
    let features = try await MetricManager().trackLaunchTask(id: "", onTrackingError: { trackingError = $0 }) {
        try await AgeRangeService.shared.requiredRegulatoryFeatures
    }
    try check("MetricKit", features.isEmpty && trackingError?.reason == .invalidID)
}

#if os(Android)
@MainActor
private func testReadOnlyBridges(_ platform: NDKPlatform) throws {
    guard let url = Bundle.main.url(forResource: "Notebook", withExtension: "txt"),
          let bytes = platform.asset(named: "AndroidKit/Bundle/Notebook.txt") else {
        throw CheckFailure(module: "Packaged resources")
    }
    let resource = try Data(contentsOf: url)
    try check("Application bundle", resource == Data(bytes)
              && String(decoding: resource, as: UTF8.self).trimmingCharacters(in: .newlines) == "Sketch • 2"
              && Bundle.main.localizedString(forKey: "title", value: nil, table: "Notebook") == "Class notes")
    try check("Default activity type", NSUserActivity().activityType == "com.soumyamahunt.emulatortests.activity")
    try check("Missing indexed asset", Bundle.main.url(forResource: "MissingNote", withExtension: "txt") == nil
              && platform.asset(named: "AndroidKit/Bundle/MissingNote.txt") == nil)
    guard let text = platform.textServices else { throw CheckFailure(module: "Text services") }
    let words = ["café", "notebook"]
    let checked = text.checkSpelling(words, language: "en-US", suggestionLimit: 3)
    // System images without a dictionary return nil. An empty query always has a known answer.
    try check("Spelling results", text.checkSpelling([], language: "en-US", suggestionLimit: 3) == []
              && (checked == nil || checked?.count == words.count))
    guard let capture = platform.captureServices, let audio = platform.audioRoutes,
          let documents = platform.documentServices, let pip = platform.pictureInPicture,
          let regions = platform.regionMonitoringService, let heading = platform.headingService,
          let geocoder = platform.geocoderService, let apps = platform.systemApps,
          let exits = AppExitServices.current, let detector = DeviceFeatureServices.faceDetection,
          let speech = platform.speechSynthesis, let radio = NetworkServices.telephony,
          let slicing = NetworkServices.slicing else { throw CheckFailure(module: "Device service lookup") }

    // A virtual device can have zero cameras. AVFoundation should expose exactly the available media.
    let cameras = capture.cameras()
    try check("Camera inventory", Set(cameras.map(\.identifier)).count == cameras.count
              && cameras.allSatisfy { !$0.identifier.isEmpty && $0.sensorOrientation.isMultiple(of: 90) }
              && (AVCaptureDevice.default(for: .video) != nil) == !cameras.isEmpty
              && (AVCaptureDevice.default(for: .audio) != nil) == capture.hasMicrophone)
    let features = documents.cameraAvailability()
    try check("Camera intents", features.hasCamera == UIImagePickerController.isSourceTypeAvailable(.camera)
              && features.hasFrontCamera == UIImagePickerController.isCameraDeviceAvailable(.front)
              && features.hasRearCamera == UIImagePickerController.isCameraDeviceAvailable(.rear)
              && (features.hasRearCamera && features.hasFlash) == UIImagePickerController.isFlashAvailable(for: .rear))
    try check("Capture storage", capture.storageVolumes().allSatisfy {
        !$0.path.isEmpty && $0.freeBytes >= 0 && $0.freeBytes <= $0.totalBytes
    })
    guard let path = documents.cacheDirectory else { throw CheckFailure(module: "Application cache") }
    var directory: ObjCBool = false
    try check("Application cache", FileManager.default.fileExists(atPath: path, isDirectory: &directory)
              && directory.boolValue)

    // Android's local FaceDetector takes pixels directly. A solid bitmap should have no faces.
    let pixels = [UInt32](repeating: 0xff000000, count: 64 * 64)
    try check("Offline face detection", detector.detectFaces(argb: pixels, width: 64, height: 64, maximumCount: 1).isEmpty)
    let route = audio.currentRoute
    try check("Audio routes", (route.inputs + audio.availableInputs).allSatisfy { !$0.isOutput && $0.channelCount >= 0 }
              && route.outputs.allSatisfy { $0.isOutput && $0.channelCount >= 0 })
    try check("Speech inventory", speech.defaultLanguage?.isEmpty != true
              && speech.voices.allSatisfy { !$0.identifier.isEmpty && !$0.language.isEmpty })
    let allowed = pip.isAllowed
    try check("Picture in picture", pip.isSupported == AVPictureInPictureController.isPictureInPictureSupported()
              && (!pip.isActive || (pip.isSupported && allowed)))

    let declination = heading.declination(latitude: 40, longitude: -75, altitude: 0, timestamp: 1_735_689_600)
    try check("Magnetic heading", heading.isAvailable == CLLocationManager.headingAvailable()
              && declination.map { (-180...180).contains($0) } == true)
    try check("Location capabilities", regions.maximumRadius > 0
              && regions.maximumRadius == CLLocationManager().maximumRegionMonitoringDistance
              && geocoder.isAvailable == platform.geocoderService?.isAvailable)
    let country = radio.cellularProvider()?.isoCountryCode
    let networkType = radio.dataNetworkType()
    try check("Cellular capabilities", country == country?.lowercased() && (networkType ?? 0) >= 0
              && radio.supportsEmbeddedSubscriptions() == CTCellularPlanProvisioning().supportsEmbeddedSIM)
    let slices = slicing.availableSlices()
    try check("Network slices", slices?.isSubset(of: [.lowLatency, .highBandwidth]) != false)
    try check("Message capabilities", apps.canComposeMail == MFMailComposeViewController.canSendMail()
              && apps.canComposeTextMessage == MFMessageComposeViewController.canSendText())
    try check("Application exit records", exits.exitRecords().allSatisfy { $0.timestamp.timeIntervalSince1970.isFinite })
}

@MainActor
private func testIdleMediaSurfaces(_ platform: NDKPlatform) throws {
    // Until a view is visible or has a source, none of these handles should produce media.
    guard let session = platform.captureServices?.makeCameraSession() else { throw CheckFailure(module: "Camera session") }
    var events = 0
    session.onEvent = { _ in events += 1 }
    session.setVisible(false)
    session.setFrame(x: 0, y: 0, width: 0, height: 0)
    session.destroy()
    try check("Idle camera session", events == 0)

    guard let surface = platform.glSurfaceServices?.makeSurface() else { throw CheckFailure(module: "GL surface") }
    var windows = 0
    surface.onSurface = { _ in windows += 1 }
    surface.setVisible(false)
    surface.setFrame(x: 0, y: 0, width: 0, height: 0)
    surface.destroy()
    try check("Hidden GL surface", windows == 0)

    guard let player = platform.mediaServices?.makePlayer() else { throw CheckFailure(module: "Media player") }
    defer { player.destroy() }
    player.setVisible(false)
    player.setSource(nil, headers: [:])
    player.setFrame(x: 4, y: 4, width: 160, height: 90)
    player.setRate(1.25)
    player.play()
    player.seek(to: 2, exact: true, id: 7)
    player.pause()
    try check("Empty media player", player.tracks().isEmpty && !player.selectTrack(0, selected: true)
              && player.currentTime == 0)
}

@MainActor
private func testMissingMedia(_ platform: NDKPlatform) async throws {
    guard let library = platform.mediaServices, let assets = platform.mediaAssetServices,
          let cache = platform.documentServices?.cacheDirectory else { throw CheckFailure(module: "Media services") }
    let files = FileManager.default
    let folder = URL(fileURLWithPath: cache).appendingPathComponent(UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: folder) }

    // Both collection flags are off. All identifiers and destinations stay inside this empty folder.
    let missing = folder.appendingPathComponent("missing.jpg").absoluteString
    let image = folder.appendingPathComponent("thumbnail.jpg").path
    try check("Empty media selection", library.libraryAssets(images: false, videos: false).isEmpty
              && library.libraryAssets(identifiers: []).isEmpty && library.libraryAssets(identifiers: [missing]).isEmpty)
    let loaded: Bool? = await withCheckedContinuation { continuation in
        let queued = library.loadImage(identifier: missing, maxWidth: 64, maxHeight: 64, to: image) { success in
            continuation.resume(returning: success)
        }
        if !queued { continuation.resume(returning: nil) }
    }
    try check("Missing thumbnail", loaded == false
              && !library.loadImageNow(identifier: missing, maxWidth: 64, maxHeight: 64, to: image)
              && !files.fileExists(atPath: image))
    let original = folder.appendingPathComponent("original.jpg").path
    try check("Missing original", !library.copyOriginal(identifier: missing, to: original)
              && !library.copyOriginalPrefix(identifier: missing, maxLength: 32, to: original)
              && library.location(identifier: missing) == nil && !files.fileExists(atPath: original))

    let movie = folder.appendingPathComponent("missing.mp4").absoluteString
    let frame = folder.appendingPathComponent("frame.png").path
    let sample = assets.frame(url: movie, headers: [:], seconds: 0, option: .previousSync,
                              maxWidth: 64, maxHeight: 64, to: frame)
    try check("Missing movie frame", assets.describe(url: movie, headers: [:]) == nil
              && sample == nil && !files.fileExists(atPath: frame))
    let destination = folder.appendingPathComponent("export.mp4").path
    // A stale cancellation must not replace the new export's source error.
    let token: Int64 = -1
    assets.cancelRemux(token: token)
    let failure = assets.remux(source: movie, headers: [:], destination: destination, container: .mpeg4,
                               start: 0, end: .infinity, audio: true, video: true, token: token)
    try check("Missing movie export", failure != nil && failure != "cancelled"
              && assets.remuxProgress(token: token) == 0 && !files.fileExists(atPath: destination))
}
#endif

@MainActor
private func testNotifications() async throws {
    let center = UNUserNotificationCenter.current()
    let action = UNNotificationAction(identifier: "remind", title: "Remind me", options: [])
    let category = UNNotificationCategory(identifier: "class", actions: [action], intentIdentifiers: [], options: [])
    center.setNotificationCategories([category])
    defer { center.setNotificationCategories([]) }
    let content = UNMutableNotificationContent()
    content.categoryIdentifier = category.identifier
    content.title = "Workshop"
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)
    let request = UNNotificationRequest(identifier: "reminder", content: content, trigger: trigger)
    try await center.add(request)
    let pending = await center.pendingNotificationRequests()
    center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
    let remaining = await center.pendingNotificationRequests()
    let scheduled = pending.first { $0.identifier == request.identifier }
    try check("UserNotifications", scheduled?.content.title == content.title && remaining.allSatisfy { $0.identifier != request.identifier })

    // Android doesn't host content extensions, but the app can transfer actions to their contexts.
    let categories = await center.notificationCategories()
    let context = NSExtensionContext()
    context.notificationActions = categories.first { $0.identifier == scheduled?.content.categoryIdentifier }?.actions ?? []
    try check("UserNotificationsUI", !center.supportsContentExtensions && context.notificationActions.map(\.identifier) == ["remind"])
}

@MainActor
private func firstRowTitle(_ controller: UIViewController) -> String? {
    guard let table = controller.view.subviews.first(where: { $0 is UITableView }) as? UITableView,
          let source = table.dataSource, table.numberOfSections > 0, table.numberOfRows(inSection: 0) > 0 else { return nil }
    return source.tableView(table, cellForRowAt: IndexPath(row: 0, section: 0)).textLabel?.text
}

@MainActor
private func testContactAndEvent() throws {
    let contact = CNMutableContact()
    contact.givenName = "Rae"
    contact.familyName = "Reed"
    let vcard = try CNContactVCardSerialization.data(with: [contact])
    let people = try CNContactVCardSerialization.contacts(with: vcard)
    try check("Contacts", people.count == 1 && people.first?.familyName == "Reed"
              && CNContactStore.authorizationStatus(for: .contacts) == .notDetermined)
    let contactViewer = CNContactViewController(for: people[0])
    try check("ContactsUI", firstRowTitle(contactViewer) == "Rae Reed")

    let store = EKEventStore()
    let event = EKEvent(eventStore: store)
    event.title = "Drawing class"
    event.startDate = Date(timeIntervalSince1970: 1_800_000_000)
    event.endDate = event.startDate.addingTimeInterval(-60)
    var rejected = false
    do { try store.save(event, span: .thisEvent) }
    catch let error as EKError { rejected = error.code == .datesInverted }
    try check("EventKit", rejected && EKEventStore.authorizationStatus(for: .event) == .notDetermined)

    event.endDate = event.startDate.addingTimeInterval(3600)
    let viewer = EKEventViewController()
    viewer.event = event
    try check("EventKitUI", firstRowTitle(viewer) == event.title)
}

private struct SeatIntent: AppIntent {
    static let title: LocalizedStringResource = "Available seats"
    @Parameter(title: "Reserved", default: 0) var reserved: Int

    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        .result(value: 12 - reserved)
    }
}

@MainActor
private func testDiscovery() async throws {
    let intent = SeatIntent()
    intent.reserved = 7
    let available = try await intent(donate: false)
    try check("AppIntents", available == 5)

    struct Entry: TimelineEntry {
        let date: Date
        let seats: Int
    }
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let timeline = Timeline(entries: [Entry(date: start, seats: available)], policy: .after(start.addingTimeInterval(300)))
    WidgetCenter.shared.reloadTimelines(ofKind: "Seats")
    let widgets = try await WidgetCenter.shared.currentConfigurations()
    try check("WidgetKit", widgets.isEmpty && timeline.entries.first?.seats == 5 && timeline.policy != .never)

    let index = CSSearchableIndex.default()
    let attributes = CSSearchableItemAttributeSet(contentType: .content)
    attributes.title = "Ink drawing"
    let item = CSSearchableItem(uniqueIdentifier: "ink", domainIdentifier: "classes", attributeSet: attributes)
    try await index.indexSearchableItems([item])
    let query = CSSearchQuery(queryString: "domainIdentifier == \"classes\" && title == \"ink*\"c", queryContext: CSSearchQueryContext())
    var matches: [String] = []
    for try await match in query.results { matches.append(match.id) }
    try await index.deleteSearchableItems(withIdentifiers: [item.uniqueIdentifier])
    try check("CoreSpotlight", matches == ["ink"])
}

@MainActor
private func testPayments() async throws {
    let request = PKPaymentRequest()
    request.countryCode = "US"
    request.currencyCode = "USD"
    request.paymentSummaryItems = [PKPaymentSummaryItem(label: "Materials", amount: NSDecimalNumber(value: 5))]
    let presented = await PKPaymentAuthorizationController(paymentRequest: request).present()
    try check("PassKit", !PKPaymentAuthorizationController.canMakePayments() && !presented)

    // The local store signs a transaction without contacting a billing service or charging anyone.
    let item = Product(id: "kit", type: .consumable, displayName: "Kit", description: "Drawing kit", price: 5)
    let store = LocalStoreProvider(products: [item])
    store.confirmsPurchases = false
    let previous = StoreProviders.current
    StoreProviders.current = store
    defer { StoreProviders.current = previous }
    let catalog = try await Product.products(for: [item.id])
    var purchased = false
    if let product = catalog.first, case .success(.verified(let transaction)) = try await product.purchase() {
        purchased = transaction.productID == item.id
        await transaction.finish()
    }
    let unfinished = await store.unfinishedTransactions()
    try check("StoreKit", purchased && unfinished.isEmpty)
}

// Feed the snapshotter a local tile instead of relying on a public map server.
private final class OfflineTiles: MKTileSource {
    let tileSize = CGSize(width: 256, height: 256)
    let minimumZ = 0
    let maximumZ = 18
    let attribution: String? = nil

    func loadTileImage(at path: MKTileOverlayPath, result: @escaping @Sendable (CGImage?) -> Void) {
        let context = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0)
        context?.setFillColor(CGColor(red: 0, green: 0.5, blue: 1, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        result(context?.makeImage())
    }
}

@MainActor
private func testMapSharing() async throws {
    let origin = CLLocation(latitude: 0, longitude: 0)
    let distance = origin.distance(from: CLLocation(latitude: 0, longitude: 1))
    let manager = CLLocationManager()
    try check("CoreLocation", abs(distance - 111_319.49) < 1 && manager.authorizationStatus == .notDetermined
              && CLLocationManager.significantLocationChangeMonitoringAvailable())

    let options = MKMapSnapshotter.Options()
    options.tileSource = OfflineTiles()
    options.size = CGSize(width: 96, height: 96)
    options.scale = 1
    options.region = MKCoordinateRegion(center: origin.coordinate, span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1))
    let snapshot = try await MKMapSnapshotter(options: options).start()
    let point = snapshot.point(for: origin.coordinate)
    let data = snapshot.image.pngData() ?? Data()
    try check("MapKit", abs(point.x - 48) < 0.01 && abs(point.y - 48) < 0.01 && !data.isEmpty)

    let map = MKMapView(frame: CGRect(origin: .zero, size: options.size))
    map.tileSource = OfflineTiles()
    let marker = MKCircle(center: origin.coordinate, radius: 50)
    map.addOverlay(marker)
    guard let renderer = map.renderer(for: marker) else { throw CheckFailure(module: "Offline overlay") }
    renderer.setNeedsDisplay(marker.boundingMapRect)
    try check("Overlay refresh", map.renderer(for: marker) === renderer)
    map.removeOverlay(marker)
    renderer.setNeedsDisplay()
    try check("Overlay removal", map.renderer(for: marker) == nil)

    let file = FileManager.default.temporaryDirectory.appendingPathComponent("map.png")
    try data.write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let sticker = try MSSticker(contentsOfFileURL: file, localizedDescription: "Workshop map")
    let view = MSStickerView(frame: CGRect(origin: .zero, size: options.size), sticker: sticker)
    let decoded = (view.subviews.first as? UIImageView)?.image
    try check("Messages", decoded?.size == options.size && view.accessibilityLabel == sticker.localizedDescription)

    let composer = MFMessageComposeViewController()
    composer.body = sticker.localizedDescription
    let attached = composer.addAttachmentURL(file, withAlternateFilename: nil)
    try check("MessageUI", !attached && composer.attachments == nil && composer.body == "Workshop map")
    try await testSupportingModules(imageURL: file)
}
