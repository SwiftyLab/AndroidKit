import Foundation
import Testing
@testable import UIKit
import UIKitPlatform
import UIKitFoundationShims

/// Installs a headless platform and system service, and the app on top of them.
@MainActor private func installSystem(display: DisplayInfo = DisplayInfo(width: 390, height: 844, scale: 1)) -> (HeadlessPlatform, HeadlessSystem) {
    let platform = HeadlessPlatform(display: display)
    let system = HeadlessSystem()
    system.filesDirectory = (NSTemporaryDirectory() as NSString).appendingPathComponent("uikit-tests-\(UUID().uuidString)")
    Platforms.current = platform
    SystemPlatforms.override = system
    _UIApplicationRun(delegateType: nil)
    return (platform, system)
}

@MainActor private func uninstallSystem(_ system: HeadlessSystem) {
    if let dir = system.filesDirectory { try? FileManager.default.removeItem(atPath: dir) }
    SystemPlatforms.override = nil
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct DeviceAndScreenTests {
    @Test func deviceDescribesTheSystem() {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        system.device = DeviceDetails(name: "Living room", model: "Pixel 9", manufacturer: "Google", systemVersion: "15", apiLevel: 35)
        let device = UIDevice.current
        #expect(device.systemName == "Android")
        #expect(device.model == "Pixel 9")
        #expect(device.name == "Living room")
        #expect(device.systemVersion == "15")
        #expect(device.userInterfaceIdiom == .phone)
        #expect(!device.isProximityMonitoringEnabled)
    }

    @Test func vendorIdentifierPersistsInTheFilesDirectory() throws {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        let device = UIDevice()
        let id = try #require(device.identifierForVendor)
        #expect(UIDevice().identifierForVendor == id)
        let stored = try String(contentsOf: _SystemEnvironment.directory.appendingPathComponent("identifierForVendor"), encoding: .utf8)
        #expect(stored == id.uuidString)
    }

    @Test func batteryIsReportedOnlyWhileMonitoring() {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        let device = UIDevice()
        system.batteryStatus = BatteryStatus(level: 0.4237, state: .charging)
        #expect(device.batteryLevel == -1)
        #expect(device.batteryState == .unknown)
        device.isBatteryMonitoringEnabled = true
        #expect(device.batteryLevel == 0.42)
        #expect(device.batteryState == .charging)

        var posted: [NSNotification.Name] = []
        let names = [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification]
        let observers = names.map { name in NotificationCenter.default.addObserver(forName: name, object: device, queue: nil) { posted.append($0.name) } }
        defer { observers.forEach(NotificationCenter.default.removeObserver) }
        system.batteryStatus = BatteryStatus(level: 1, state: .full)
        device._refreshBattery()
        #expect(Set(posted) == Set(names))
        device.isBatteryMonitoringEnabled = false
        #expect(device.batteryLevel == -1)
    }

    @Test func orientationFollowsTheDisplayRotation() {
        let (platform, system) = installSystem()
        defer { uninstallSystem(system) }
        let device = UIDevice()
        #expect(device.orientation == .unknown)
        device.beginGeneratingDeviceOrientationNotifications()
        defer { device.endGeneratingDeviceOrientationNotifications() }
        #expect(device.orientation == .portrait)

        var count = 0
        let observer = NotificationCenter.default.addObserver(forName: UIDevice.orientationDidChangeNotification, object: device, queue: nil) { _ in count += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        // Android's ROTATION_90: the device turned counterclockwise, the interface landscapeRight.
        system.rotation = 1
        platform.display = DisplayInfo(width: 844, height: 390, scale: 1)
        UIScreen.main._update(platform.display!)
        device._displayDidChange()
        #expect(device.orientation == .landscapeLeft)
        #expect(_SystemEnvironment.interfaceOrientation == .landscapeRight)
        #expect(count == 1)
        system.rotation = 3
        device._displayDidChange()
        #expect(device.orientation == .landscapeRight)
        UIScreen.main._update(DisplayInfo(width: 390, height: 844, scale: 1))
    }

    @Test func screenReportsBrightnessAndRefreshRate() {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        system.rate = 120
        #expect(UIScreen.main.maximumFramesPerSecond == 120)
        system.brightness = 0.3
        #expect(abs(UIScreen.main.brightness - 0.3) < 0.001)
        UIScreen.main.brightness = 0.8
        #expect(abs((system.brightness ?? 0) - 0.8) < 0.001)
        #expect(UIScreen.main.nativeBounds.size == CGSize(width: 390, height: 844))
        #expect(UIScreen.screens.count == 1)
        #expect(UIScreen.main.mirrored == nil)
        #expect(!UIScreen.main.isCaptured)
    }
}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct ApplicationSystemTests {
    @Test func openingURLsGoesThroughTheSystem() {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        let app = UIApplication.shared
        #expect(app.canOpenURL(URL(string: "https://example.com")!))
        #expect(!app.canOpenURL(URL(string: "unknown-scheme://x")!))
        #expect(app._open(URL(string: "https://example.com/page")!, nonBrowserOnly: false))
        #expect(system.openedURLs == ["https://example.com/page"])
        app.open(URL(string: UIApplication.openSettingsURLString)!)
        #expect(system.openedSettings == 1)
    }

    @Test func idleTimerAndShortcutsReachTheSystem() {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        let app = UIApplication.shared
        app.isIdleTimerDisabled = true
        #expect(system.keepScreenOn)
        app.isIdleTimerDisabled = false
        #expect(!system.keepScreenOn)

        app.shortcutItems = [UIApplicationShortcutItem(type: "compose", localizedTitle: "New note", localizedSubtitle: "Blank",
                                                       icon: nil)]
        #expect(system.shortcuts.map(\.type) == ["compose"])
        #expect(system.shortcuts.first?.subtitle == "Blank")
        #expect(app._shortcutItem(type: "compose").localizedTitle == "New note")
        #expect(!app.supportsMultipleScenes)
        #expect(!app.supportsAlternateIcons)
    }

    @Test func layoutDirectionFollowsTheSystem() {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        #expect(UIApplication.shared.userInterfaceLayoutDirection == .leftToRight)
        system.appearance = SystemAppearance(isDark: false, isRightToLeft: true)
        #expect(UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft)
    }

    @Test func backgroundTasksHaveABudgetInTheBackground() {
        let tasks = _BackgroundTasks()
        let id = tasks.begin(nil)
        #expect(id != .invalid)
        #expect(tasks.timeRemaining == .greatestFiniteMagnitude)
        tasks.didEnterBackground()
        #expect(tasks.timeRemaining <= _BackgroundTasks.budget && tasks.timeRemaining > _BackgroundTasks.budget - 5)
        tasks.end(id)
        #expect(tasks.activeCount == 0)
        tasks.willEnterForeground()
        #expect(tasks.timeRemaining == .greatestFiniteMagnitude)
    }

    @Test func orientationMasksMapToAndroidsRequestedOrientations() {
        #expect(_OrientationLock.requested(for: .portrait) == .portrait)
        #expect(_OrientationLock.requested(for: .landscape) == .userLandscape)
        #expect(_OrientationLock.requested(for: .landscapeLeft) == .reverseLandscape)
        #expect(_OrientationLock.requested(for: .landscapeRight) == .landscape)
        #expect(_OrientationLock.requested(for: .all) == .fullUser)
        #expect(_OrientationLock.requested(for: .allButUpsideDown) == .unspecified)
        #expect(_OrientationLock.requested(for: [.portrait, .portraitUpsideDown]) == .userPortrait)
    }

    @Test func viewControllerOrientationsLockTheActivity() {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        final class LandscapeOnly: UIViewController {
            override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
        }
        let window = UIWindow(frame: UIScreen.main.bounds)
        let controller = LandscapeOnly()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.setNeedsUpdateOfSupportedInterfaceOrientations()
        _OrientationLock.update(nil)
        #expect(system.requestedOrientations.last == .userLandscape)
        window.rootViewController = UIViewController()
        window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        _OrientationLock.update(nil)
        #expect(system.requestedOrientations.last == .unspecified)
        window.isHidden = true
    }
}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct TraitEnvironmentTests {
    final class ObservingView: UIView {
        var changes: [UIUserInterfaceStyle] = []
        override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
            super.traitCollectionDidChange(previousTraitCollection)
            changes.append(traitCollection.userInterfaceStyle)
        }
    }

    @Test func darkModeReachesViewsLive() {
        let (platform, system) = installSystem()
        defer {
            system.appearance = SystemAppearance()
            platform.client?.platformWindowDidChange(platform.display!)
            uninstallSystem(system)
        }
        let window = UIWindow(frame: UIScreen.main.bounds)
        let view = ObservingView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        window.addSubview(view)
        window.makeKeyAndVisible()
        #expect(view.traitCollection.userInterfaceStyle == .light)

        var registered = 0
        view.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (_: ObservingView, _: UITraitCollection) in registered += 1 }
        system.appearance = SystemAppearance(isDark: true)
        platform.client?.platformWindowDidChange(platform.display!)
        #expect(view.traitCollection.userInterfaceStyle == .dark)
        #expect(view.changes.last == .dark)
        #expect(registered == 1)
        let dynamic = UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
        #expect(dynamic.resolvedColor(with: view.traitCollection) == .white)
        window.isHidden = true
    }

    @Test func traitOverridesFlowDownTheHierarchy() {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        let window = UIWindow(frame: UIScreen.main.bounds)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        let child = UIView()
        controller.view.addSubview(child)
        controller.traitOverrides.userInterfaceStyle = .dark
        controller.traitOverrides.horizontalSizeClass = .regular
        #expect(controller.traitOverrides.contains(UITraitUserInterfaceStyle.self))
        #expect(child.traitCollection.userInterfaceStyle == .dark)
        #expect(child.traitCollection.horizontalSizeClass == .regular)
        child.traitOverrides.userInterfaceStyle = .light
        #expect(child.traitCollection.userInterfaceStyle == .light)
        controller.traitOverrides.remove(UITraitUserInterfaceStyle.self)
        child.traitOverrides.remove(UITraitUserInterfaceStyle.self)
        #expect(child.traitCollection.userInterfaceStyle == .light)
        window.isHidden = true
    }

    struct Theme: UITraitDefinition {
        static let defaultValue = "plain"
        static let affectsColorAppearance = true
    }

    @Test func customTraitsAndCollections() {
        let traits = UITraitCollection { mutable in
            mutable.userInterfaceStyle = .dark
            mutable[Theme.self] = "bold"
        }
        #expect(traits.userInterfaceStyle == .dark)
        #expect(traits[Theme.self] == "bold")
        #expect(UITraitCollection()[Theme.self] == "plain")
        let changed = traits.modifyingTraits { $0[Theme.self] = "quiet" }
        #expect(changed[Theme.self] == "quiet")
        #expect(changed.changedTraits(from: traits).contains { $0 == Theme.self })
        #expect(changed.hasDifferentColorAppearance(comparedTo: traits))
        #expect(traits.containsTraits(in: UITraitCollection(userInterfaceStyle: .dark)))
        #expect(!traits.containsTraits(in: UITraitCollection(userInterfaceStyle: .light)))
        var seen: UIUserInterfaceStyle?
        traits.performAsCurrent { seen = UITraitCollection.current.userInterfaceStyle }
        #expect(seen == .dark)
    }
}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct FontDescriptorTests {
    @Test func descriptorsRoundTripFonts() {
        let font = UIFont.systemFont(ofSize: 15, weight: .bold)
        let descriptor = font.fontDescriptor
        #expect(descriptor.pointSize == 15)
        #expect(descriptor.symbolicTraits.contains(.traitBold))
        let again = UIFont(descriptor: descriptor, size: 0)
        #expect(again == font)
        #expect(UIFont(descriptor: descriptor, size: 20).pointSize == 20)
    }

    @Test func traitsAndDesigns() throws {
        let body = UIFont.systemFont(ofSize: 17).fontDescriptor
        let italicBold = try #require(body.withSymbolicTraits([.traitBold, .traitItalic]))
        let font = UIFont(descriptor: italicBold, size: 0)
        #expect(font._weight == 700)
        #expect(font._italic)
        #expect(italicBold.symbolicTraits.contains(.traitItalic))
        #expect(body.withSymbolicTraits(.traitVertical) == nil)
        let mono = try #require(body.withDesign(.monospaced))
        #expect(UIFont(descriptor: mono, size: 0).fontDescriptor.symbolicTraits.contains(.traitMonoSpace) == _Fonts.monospacedFamilies.contains(where: _Fonts.collection.families.contains))
        #expect(body.withSize(30).pointSize == 30)
        let added = body.addingAttributes([.textStyle: UIFont.TextStyle.headline.rawValue])
        #expect(added.object(forKey: .textStyle) as? String == UIFont.TextStyle.headline.rawValue)
        let headline = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .headline)
        #expect(UIFont(descriptor: headline, size: 0).pointSize == UIFont.preferredFont(forTextStyle: .headline).pointSize)
        #expect(UIFontDescriptor(name: "Roboto-Bold", size: 12).postscriptName == "Roboto-Bold")
    }
}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct ImageSystemTests {
    private func alphaCount(_ image: UIImage) -> Int {
        guard let cg = image.cgImage else { return 0 }
        return stride(from: 3, to: cg.bitmap.pixels.count, by: 4).filter { cg.bitmap.pixels[$0] > 0 }.count
    }

    @Test func systemSymbolsDraw() throws {
        _ = installSystem()
        defer { SystemPlatforms.override = nil }
        for name in _Symbols.names {
            let image = try #require(UIImage(systemName: name), "\(name)")
            #expect(image.isSymbolImage)
            #expect(alphaCount(image) > 0, "\(name) drew nothing")
        }
        #expect(UIImage(systemName: "no.such.symbol") == nil)
        let star = try #require(UIImage(systemName: "star.fill"))
        #expect(star._isTemplate)
        #expect(star.size.width > 15 && star.size.width < 25)
        let big = try #require(star.applyingSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 40, weight: .bold)))
        #expect(big.size.width > star.size.width * 2)
        #expect(big.symbolConfiguration?._weight == .bold)
        let large = star.withConfiguration(UIImage.SymbolConfiguration(scale: .large))
        #expect(large.size.width > star.size.width)
        #expect(UIImage(named: "missing")?.applyingSymbolConfiguration(.unspecified) == nil)
        #expect(UIImage.checkmark.isSymbolImage)
    }

    @Test func pngDataEncodesAValidFile() throws {
        _ = installSystem()
        defer { SystemPlatforms.override = nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 7, height: 3), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 7, height: 3))
        }
        let png = try #require(image.pngData())
        #expect(Array(png.prefix(8)) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        // IHDR's width and height.
        #expect(Array(png[16..<24]) == [0, 0, 0, 7, 0, 0, 0, 3])
        #expect(_PNGEncoder.crc32(Array("IEND".utf8)) == 0xAE426082)
        // No system JPEG encoder headless.
        #expect(image.jpegData(compressionQuality: 0.8) == nil)
    }

    @Test func imageAssetsPickTheVariantForTheTraits() {
        let light = UIImage(cgImage: CGImage(bitmap: .init(width: 1, height: 1)))
        let dark = UIImage(cgImage: CGImage(bitmap: .init(width: 2, height: 2)))
        let asset = UIImageAsset()
        asset.register(light, with: UITraitCollection(userInterfaceStyle: .light))
        asset.register(dark, with: UITraitCollection(userInterfaceStyle: .dark))
        #expect(asset.image(with: UITraitCollection(userInterfaceStyle: .dark)).cgImage === dark.cgImage)
        #expect(asset.image(with: UITraitCollection(userInterfaceStyle: .light)).cgImage === light.cgImage)
        let picked = asset.image(with: UITraitCollection(userInterfaceStyle: .dark))
        #expect(picked.imageAsset === asset)
        #expect(picked.traitCollection.userInterfaceStyle == .dark)
    }

    @Test func resizableImagesKeepTheirCorners() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // A 9×9 image: red 3-point corners, blue elsewhere.
        let source = UIGraphicsImageRenderer(size: CGSize(width: 9, height: 9), format: format).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 9, height: 9))
            UIColor.red.setFill()
            for (x, y) in [(0, 0), (6, 0), (0, 6), (6, 6)] { context.fill(CGRect(x: x, y: y, width: 3, height: 3)) }
        }.resizableImage(withCapInsets: UIEdgeInsets(top: 3, left: 3, bottom: 3, right: 3), resizingMode: .stretch)
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 20), format: format).image { _ in
            source.draw(in: CGRect(x: 0, y: 0, width: 30, height: 20))
        }
        let bitmap = try #require(drawn.cgImage).bitmap
        #expect(bitmap.color(x: 28, y: 18).r > 0.9)   // bottom-right corner stays red
        #expect(bitmap.color(x: 15, y: 10).b > 0.9)   // center stretched blue
        #expect(bitmap.color(x: 5, y: 1).b > 0.9)     // top edge past the corner is blue
    }
}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct PasteboardRichContentTests {
    @Test func imagesColorsAndDataStayInTheProcess() throws {
        Platforms.current = HeadlessPlatform()
        let board = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: board.name) }
        let image = UIImage(cgImage: CGImage(bitmap: .init(width: 2, height: 2)))
        board.image = image
        #expect(board.hasImages)
        #expect(board.image === image)
        #expect(!board.hasStrings)
        #expect(board.types == ["public.png"])

        board.color = .red
        #expect(board.hasColors)
        #expect(board.color == .red)
        #expect(!board.hasImages)

        board.setData(Data([1, 2, 3]), forPasteboardType: "com.example.raw")
        #expect(board.data(forPasteboardType: "com.example.raw") == Data([1, 2, 3]))
        board.setData(Data("hi".utf8), forPasteboardType: "public.utf8-plain-text")
        #expect(board.string == "hi")

        board.items = [["public.utf8-plain-text": "one"], ["com.example.raw": Data([9])], ["public.utf8-plain-text": "two"]]
        let set = try #require(board.itemSet(withPasteboardTypes: ["public.utf8-plain-text"]))
        #expect(Array(set) == [0, 2])
        #expect(board.values(forPasteboardType: "public.utf8-plain-text", inItemSet: set) as? [String] == ["one", "two"])
        #expect(board.contains(pasteboardTypes: ["com.example.raw"], inItemSet: IndexSet([1])))
        #expect(board.types(forItemSet: IndexSet([1])) == [["com.example.raw"]])
    }

    @Test func detectsPatterns() async throws {
        Platforms.current = HeadlessPlatform()
        let board = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: board.name) }
        board.string = "https://example.com/a"
        let found = try await board.detectedPatterns(for: [\UIPasteboard.DetectedValues.probableWebURL, \UIPasteboard.DetectedValues.number])
        #expect(found == [\UIPasteboard.DetectedValues.probableWebURL])
        board.string = "42.5"
        let values = try await board.detectedValues(for: [\UIPasteboard.DetectedValues.number])
        #expect(values.number == 42.5)
        board.string = "swift testing"
        let patterns: Set<UIPasteboard.DetectionPattern> = await withCheckedContinuation { continuation in
            board.detectPatterns(for: [.probableWebSearch, .probableWebURL]) { continuation.resume(returning: (try? $0.get()) ?? []) }
        }
        #expect(patterns == [.probableWebSearch])
    }
}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct StateRestorationTests {
    final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
        var window: UIWindow?
        var restored: NSUserActivity?
        func stateRestorationActivity(for scene: UIScene) -> NSUserActivity? {
            let activity = NSUserActivity(activityType: "com.example.viewing")
            activity.title = "Item"
            activity.userInfo = ["item": 7]
            return activity
        }
        func scene(_ scene: UIScene, restoreInteractionStateWith stateRestorationActivity: NSUserActivity) {
            restored = stateRestorationActivity
        }
    }

    @Test func userActivitiesArchiveAsPropertyLists() throws {
        let activity = NSUserActivity(activityType: "com.example.a")
        activity.title = "Title"
        activity.userInfo = ["count": 3, "name": "x"]
        activity.webpageURL = URL(string: "https://example.com")
        let plist = try #require(activity._propertyList())
        let back = try #require(NSUserActivity(_propertyList: plist))
        #expect(back.activityType == "com.example.a")
        #expect(back.title == "Title")
        #expect(back.userInfo?["count"] as? Int == 3)
        #expect(back.webpageURL == activity.webpageURL)
        activity.userInfo = ["view": UIView()]
        #expect(activity._propertyList() == nil)
    }

    @Test func sceneActivityIsSavedAndHandedBack() throws {
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        let app = UIApplication.shared
        let session = UISceneSession(role: .windowApplication, configuration: UISceneConfiguration(name: nil, sessionRole: .windowApplication))
        let scene = UIWindowScene(session: session, connectionOptions: UIScene.ConnectionOptions())
        let delegate = SceneDelegate()
        scene.delegate = delegate
        app._scenes = [scene]
        defer { app._scenes = [] }
        _StateRestoration.saveScenes(app)
        #expect(session.stateRestorationActivity?.activityType == "com.example.viewing")

        let next = UISceneSession(role: .windowApplication, configuration: UISceneConfiguration(name: nil, sessionRole: .windowApplication))
        _StateRestoration.prepare(next, options: UIScene.ConnectionOptions())
        #expect(next.persistentIdentifier == session.persistentIdentifier)
        let restored = try #require(next.stateRestorationActivity)
        #expect(restored.title == "Item")
        #expect(restored.userInfo?["item"] as? Int == 7)
        _StateRestoration.discard()
        let fresh = UISceneSession(role: .windowApplication, configuration: UISceneConfiguration(name: nil, sessionRole: .windowApplication))
        _StateRestoration.prepare(fresh, options: UIScene.ConnectionOptions())
        #expect(fresh.stateRestorationActivity == nil)
    }
}
}

extension SharedStateTests {
@Suite(.serialized) struct DocumentTests {
    final class TextDocument: UIDocument, @unchecked Sendable {
        var text = ""
        override func contents(forType typeName: String) throws -> Any { Data(text.utf8) }
        override func load(fromContents contents: Any, ofType typeName: String?) throws {
            text = String(decoding: contents as? Data ?? Data(), as: UTF8.self)
        }
    }

    @MainActor @Test func savesAndOpensFiles() async throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("doc-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let document = TextDocument(fileURL: url)
        document.text = "hello"
        let saved = await withCheckedContinuation { continuation in
            document.save(to: url, for: .forCreating) { continuation.resume(returning: $0) }
        }
        #expect(saved)
        #expect(try String(contentsOf: url, encoding: .utf8) == "hello")
        #expect(document.localizedName == url.deletingPathExtension().lastPathComponent)

        let reopened = TextDocument(fileURL: url)
        #expect(reopened.documentState == .closed)
        let opened = await withCheckedContinuation { continuation in
            reopened.open { continuation.resume(returning: $0) }
        }
        #expect(opened)
        #expect(reopened.text == "hello")
        #expect(reopened.documentState == .normal)
        reopened.text = "changed"
        reopened.updateChangeCount(.done)
        #expect(reopened.hasUnsavedChanges)
        let closed = await withCheckedContinuation { continuation in
            reopened.close { continuation.resume(returning: $0) }
        }
        #expect(closed)
        #expect(!reopened.hasUnsavedChanges)
        #expect(try String(contentsOf: url, encoding: .utf8) == "changed")
    }
}
}

extension SharedStateTests {
/// What a scene app hears, from launch with a URL through backgrounding and a URL opened while it runs.
@MainActor @Suite(.serialized) struct SceneLifecycleTests {
    nonisolated(unsafe) static var events: [String] = []

    final class AppDelegate: UIResponder, UIApplicationDelegate {
        func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
            SceneLifecycleTests.events.append("didFinishLaunching \((launchOptions?[.url] as? URL)?.absoluteString ?? "-")")
            return true
        }
        func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
            let configuration = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
            configuration.delegateClass = SceneDelegate.self
            return configuration
        }
        func applicationDidBecomeActive(_ application: UIApplication) { SceneLifecycleTests.events.append("applicationDidBecomeActive") }
        func applicationDidEnterBackground(_ application: UIApplication) { SceneLifecycleTests.events.append("applicationDidEnterBackground") }
    }

    final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
        var window: UIWindow?
        func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
            SceneLifecycleTests.events.append("willConnect \(connectionOptions.urlContexts.first?.url.absoluteString ?? "-")")
        }
        func sceneWillEnterForeground(_ scene: UIScene) { SceneLifecycleTests.events.append("sceneWillEnterForeground") }
        func sceneDidBecomeActive(_ scene: UIScene) { SceneLifecycleTests.events.append("sceneDidBecomeActive") }
        func sceneWillResignActive(_ scene: UIScene) { SceneLifecycleTests.events.append("sceneWillResignActive") }
        func sceneDidEnterBackground(_ scene: UIScene) { SceneLifecycleTests.events.append("sceneDidEnterBackground \(UIApplication.shared.applicationState == .background)") }
        func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
            SceneLifecycleTests.events.append("openURL \(URLContexts.first?.url.absoluteString ?? "-") from \(URLContexts.first?.options.sourceApplication ?? "-")")
        }
        func windowScene(_ windowScene: UIWindowScene, didUpdate previousCoordinateSpace: any UICoordinateSpace, interfaceOrientation previousInterfaceOrientation: UIInterfaceOrientation, traitCollection previousTraitCollection: UITraitCollection) {
            SceneLifecycleTests.events.append("didUpdate \(Int(previousCoordinateSpace.bounds.width))x\(Int(previousCoordinateSpace.bounds.height)) \(previousInterfaceOrientation == .portrait)")
        }
    }

    @Test func sceneAppsHearTheSceneCallbacksInOrder() throws {
        Self.events = []
        let platform = HeadlessPlatform(display: DisplayInfo(width: 390, height: 844, scale: 1))
        let system = HeadlessSystem()
        system.filesDirectory = (NSTemporaryDirectory() as NSString).appendingPathComponent("uikit-tests-\(UUID().uuidString)")
        system.launchIntent = LaunchIntent(url: "myapp://open/1", sourceApplication: "com.example.sender")
        Platforms.current = platform
        SystemPlatforms.override = system
        defer { uninstallSystem(system); UIApplication.shared._scenes = [] }
        var notifications: [String] = []
        let names = [UIScene.willConnectNotification, UIScene.willEnterForegroundNotification, UIScene.didActivateNotification,
                     UIApplication.didBecomeActiveNotification, UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification,
                     UIApplication.didEnterBackgroundNotification]
        let observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                MainActor.assumeIsolated { SceneLifecycleTests.events.append(note.name.rawValue) }
                notifications.append(note.name.rawValue)
            }
        }
        defer { observers.forEach(NotificationCenter.default.removeObserver) }

        _UIApplicationRun(delegateType: AppDelegate.self)
        let host = try #require(_AppHost.current)
        host.platformLifecycle(.didBecomeActive)
        #expect(Self.events == [
            "didFinishLaunching myapp://open/1",
            "willConnect myapp://open/1", "UISceneWillConnectNotification",
            "sceneWillEnterForeground", "UISceneWillEnterForegroundNotification",
            "sceneDidBecomeActive", "UISceneDidActivateNotification",
            "UIApplicationDidBecomeActiveNotification",
        ])
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        #expect(scene.activationState == .foregroundActive)
        #expect(scene.session.scene === scene)

        // The same intent again (a recreated activity) delivers nothing; a new one opens its URL in the scene.
        Self.events = []
        host.platformSettingsDidChange()
        #expect(Self.events.isEmpty)
        system.launchIntent = LaunchIntent(url: "myapp://open/2", sourceApplication: "com.example.other")
        host.platformSettingsDidChange()
        #expect(Self.events == ["openURL myapp://open/2 from com.example.other"])

        // Rotating tells the scene delegate what the geometry was.
        Self.events = []
        system.rotation = 1
        platform.display = DisplayInfo(width: 844, height: 390, scale: 1)
        host.platformWindowDidChange(DisplayInfo(width: 844, height: 390, scale: 1))
        #expect(Self.events == ["didUpdate 390x844 true"])
        #expect(scene.interfaceOrientation == .landscapeRight)

        // Backgrounding: the scene's callbacks and notifications, then the app's notification; the app
        // delegate's own lifecycle methods stay quiet in a scene app.
        Self.events = []
        host.platformLifecycle(.willResignActive)
        host.platformLifecycle(.didEnterBackground)
        #expect(Self.events == [
            "sceneWillResignActive", "UISceneWillDeactivateNotification",
            "sceneDidEnterBackground true", "UISceneDidEnterBackgroundNotification",
            "UIApplicationDidEnterBackgroundNotification",
        ])
        #expect(scene.activationState == .background)
        host.platformLifecycle(.willEnterForeground)
        #expect(scene.activationState == .foregroundInactive)
    }

    @Test func aRefusedLaunchDoesNotOpenTheURL() {
        final class Refusing: UIResponder, UIApplicationDelegate {
            nonisolated(unsafe) static var opened: [URL] = []
            func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { false }
            func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any]) -> Bool {
                Refusing.opened.append(url)
                return true
            }
        }
        let system = HeadlessSystem()
        system.filesDirectory = (NSTemporaryDirectory() as NSString).appendingPathComponent("uikit-tests-\(UUID().uuidString)")
        system.launchIntent = LaunchIntent(url: "myapp://launch")
        Platforms.current = HeadlessPlatform()
        SystemPlatforms.override = system
        defer { uninstallSystem(system) }
        _UIApplicationRun(delegateType: Refusing.self)
        #expect(Refusing.opened.isEmpty)
        // One that arrives while the app runs is still the delegate's to open.
        system.launchIntent = LaunchIntent(url: "myapp://later")
        _AppHost.current?.platformSettingsDidChange()
        #expect(Refusing.opened.map(\.absoluteString) == ["myapp://later"])
    }
}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct SystemReviewTests {
    @Test func settingTextDropsAnImageKeptInTheProcess() {
        Platforms.current = HeadlessPlatform()
        let board = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: board.name) }
        board.image = UIImage(cgImage: CGImage(bitmap: .init(width: 2, height: 2)))
        #expect(board.hasImages)
        board.string = "text"
        #expect(!board.hasImages)
        #expect(board.image == nil)
        #expect(board.string == "text")
        #expect(board.items.count == 1)
    }

    @Test func backgroundTasksBegunAfterAnotherEndedStillExpire() async {
        let tasks = _BackgroundTasks()
        tasks.didEnterBackground(budget: 0.05)
        tasks.end(tasks.begin(nil))
        let expired = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            _ = tasks.begin { continuation.resume(returning: true) }
        }
        #expect(expired)
        #expect(tasks.timeRemaining == 0)
    }

    @Test func fullScreenPresentationsAndNavigationDelegatesDecideOrientations() {
        final class LandscapeOnly: UIViewController {
            override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
        }
        final class PortraitDelegate: NSObject, UINavigationControllerDelegate {
            func navigationControllerSupportedInterfaceOrientations(_ navigationController: UINavigationController) -> UIInterfaceOrientationMask { .portrait }
        }
        let (_, system) = installSystem()
        defer { uninstallSystem(system) }
        let window = UIWindow(frame: UIScreen.main.bounds)
        // A landscape-only view controller inside a navigation controller isn't asked, as on iOS.
        let navigation = UINavigationController(rootViewController: LandscapeOnly())
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        #expect(_OrientationLock.supportedOrientations(for: nil) == .allButUpsideDown)
        let delegate = PortraitDelegate()
        navigation.delegate = delegate
        #expect(_OrientationLock.supportedOrientations(for: nil) == .portrait)
        navigation.delegate = nil
        // A sheet leaves the orientations alone; a full-screen presentation takes them over.
        let sheet = LandscapeOnly()
        sheet.modalPresentationStyle = .pageSheet
        navigation.present(sheet, animated: false)
        #expect(_OrientationLock.supportedOrientations(for: nil) == .allButUpsideDown)
        navigation.dismiss(animated: false)
        let cover = LandscapeOnly()
        cover.modalPresentationStyle = .fullScreen
        navigation.present(cover, animated: false)
        #expect(_OrientationLock.supportedOrientations(for: nil) == .landscape)
        _OrientationLock.update(nil, force: true)
        #expect(system.requestedOrientations.last == .userLandscape)
        // Closing it frees the orientations again (and leaves the shared lock as other tests expect it).
        navigation.dismiss(animated: false)
        _OrientationLock.update(nil, force: true)
        #expect(system.requestedOrientations.last == .unspecified)
    }

    @Test func shortcutIconsAndSymbolEffectsDoNotTrap() {
        let item = UIApplicationShortcutItem(type: "compose", localizedTitle: "New", localizedSubtitle: nil,
                                             icon: UIApplicationShortcutIcon(systemImageName: "plus"))
        #expect(item.icon == UIApplicationShortcutIcon(systemImageName: "plus"))
        #expect(item.icon != UIApplicationShortcutIcon(type: .compose))
        let configuration = UISceneConfiguration(name: "Default", sessionRole: .windowApplication)
        #expect(configuration.storyboard == nil)
    }

    @Test func imagesWithoutADarkVariantAreLookedUpOnce() {
        Platforms.current = HeadlessPlatform()
        #expect(_ImageAssets.loadDark(named: "review-no-such-image") == nil)
        #expect(_ImageAssets.withoutDark.contains("review-no-such-image"))
    }

    @Test func aDocumentSavedForCreatingIsOpen() async {
        final class Note: UIDocument, @unchecked Sendable {
            override func contents(forType typeName: String) throws -> Any { "note" }
        }
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("doc-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let document = Note(fileURL: url)
        #expect(document.documentState == .closed)
        let saved = await withCheckedContinuation { continuation in
            document.save(to: url, for: .forCreating) { continuation.resume(returning: $0) }
        }
        #expect(saved)
        #expect(document.documentState == .normal)
    }
}
}
