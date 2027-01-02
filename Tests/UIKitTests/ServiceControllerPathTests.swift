import Dispatch
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import QuartzCore
import Rasterizer
import Testing
import UIKitPlatform
import UIKitFoundationShims
import UniformTypeIdentifiers
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

// The manifest resolves these two top-level names through the same path as an app bundle.
@MainActor final class ServiceControllerApplication: UIResponder, UIApplicationDelegate {
    var started = false
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        started = true
        return true
    }
}

@MainActor final class ServiceControllerScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    var connectedSession: UISceneSession?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        connectedSession = session
    }
}

extension SharedStateTests {
    @MainActor @Suite struct ServiceControllerPathTests {
        @Test func manifestSuppliesTheSceneWhenTheApplicationDelegateProvidesNoConfiguration() throws {
            let oldApplication = UIApplication._shared
            let oldPlatform = Platforms.current
            let oldSystem = SystemPlatforms.override
            let oldHost = _AppHost.current
            let oldInfo = _InfoPlist.cached
            let oldDirty = CALayer.onDirty
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let system = HeadlessSystem()
            system.filesDirectory = folder.path
            let platform = HeadlessPlatform()
            platform.display = nil
            Platforms.current = platform
            SystemPlatforms.override = system
            _InfoPlist.cached = ["UIApplicationSceneManifest": [
                "UISceneConfigurations": ["UIWindowSceneSessionRoleApplication": [[
                    "UISceneConfigurationName": "Workspace",
                    "UISceneDelegateClassName": String(reflecting: ServiceControllerScene.self),
                ]]]
            ]]
            defer {
                UIApplication._shared = oldApplication
                Platforms.current = oldPlatform
                SystemPlatforms.override = oldSystem
                _AppHost.current = oldHost
                _InfoPlist.cached = oldInfo
                CALayer.onDirty = oldDirty
                _AccessibilityState.refresh(posting: false)
                try? FileManager.default.removeItem(at: folder)
            }
            var end: UnsafeMutablePointer<CChar>?
            let status = withUnsafeMutablePointer(to: &end) { argv in
                UIApplicationMain(0, argv, nil, String(reflecting: ServiceControllerApplication.self))
            }
            #expect(status == 0)
            let app = try #require(UIApplication._shared)
            let delegate = try #require(app.delegate as? ServiceControllerApplication)
            #expect(delegate.started && app.connectedScenes.count == 1)
            let scene = try #require(app.connectedScenes.first as? UIWindowScene)
            let receiver = try #require(scene.delegate as? ServiceControllerScene)
            #expect(receiver.connectedSession === scene.session)
            #expect(scene.session.configuration.name == "Default Configuration")
            #expect(scene.session.configuration.delegateClass == ServiceControllerScene.self)
        }

        private final class NoPolicy: NSObject, UIWebViewDelegate {}

        @Test func legacyWebViewHandlesUnknownEncodingsAndPreservesBaseURLsAcrossDataLoads() async throws {
            useTestFonts()
            let oldService = DocumentServicesOverride.webViews
            let service = FakeExtendedWebViews()
            DocumentServicesOverride.webViews = service
            defer { DocumentServicesOverride.webViews = oldService }
            let url = try #require(URL(string: "https://example.org/local/"))
            var browser: UIWebView? = UIWebView(frame: .zero)
            let delegate = NoPolicy()
            browser?.delegate = delegate
            browser?.loadHTMLString("<p>Index</p>", baseURL: url)
            let handle = try #require(service.made.first)
            #expect(browser?.request?.url == url)
            let decision = try #require(handle.shouldStartLoad)
            withExtendedLifetime(delegate) {
                #expect(decision(url.absoluteString, .formResubmitted))
            }
            for (mime, body) in [("application/json", "{\"count\":2}"), ("application/xml", "<city>Zürich</city>")] {
                browser?.load(Data(body.utf8), mimeType: mime, textEncodingName: "missing-charset", baseURL: url)
                #expect(handle.html.last?.0 == body)
                #expect(handle.html.last?.1 == url.absoluteString)
            }
            browser?.load(Data([0, 255]), mimeType: "application/octet-stream", textEncodingName: "UTF-8", baseURL: url)
            #expect(handle.loaded.last == "data:application/octet-stream;base64,AP8=")
            #expect(browser?.stringByEvaluatingJavaScript(from: "document.title") == nil)
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            #expect(handle.scripts.last == "document.title")
            weak var owner = browser
            browser = nil
            #expect(owner == nil)
            #expect(decision(url.absoluteString, .reload))
        }
    }
}

extension SharedStateTests.ServiceControllerPathTests {
    private final class Creation: NSObject, UIDocumentBrowserViewControllerDelegate {
        var requests = 0
        func documentBrowser(_ controller: UIDocumentBrowserViewController,
                             didRequestDocumentCreationWithHandler importHandler: @escaping (URL?, UIDocumentBrowserViewController.ImportMode) -> Void) {
            requests += 1
            importHandler(nil, .none)
        }
    }

    @Test func documentLaunchFindsTheBrowserFromAChildSheetAndDisablesUndoBeforeOpening() throws {
        useTestFonts()
        let previous = UIApplication._shared
        UIApplication._shared = UIApplication()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 480, height: 800))
        let document = UIDocumentViewController(document: nil)
        let buttons = document.undoRedoItemGroup.barButtonItems
        #expect(buttons.count == 2 && buttons.allSatisfy { !$0.isEnabled })
        let browser = document.launchOptions.browserViewController
        let events = Creation()
        browser.delegate = events
        let navigation = UINavigationController(rootViewController: document)
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        defer {
            browser.dismiss(animated: false)
            navigation.dismiss(animated: false)
            window.isHidden = true
            window.rootViewController = nil
            UIApplication._shared = previous
        }
        window.layoutIfNeeded()
        try #require(navigation.presentedViewController === browser)
        let overlay = UIViewController()
        overlay.modalPresentationStyle = .overFullScreen
        browser.present(overlay, animated: false)
        try #require(overlay.presentingViewController === browser)
        let create = UIDocumentViewController.LaunchOptions.createDocumentAction(withIntent: .default)
        create._perform(sender: overlay)
        #expect(events.requests == 1)
        #expect(browser.activeDocumentCreationIntent == nil)
        #expect(document.document == nil)
    }

    @Test func aDetachedBrowserListReloadsWithoutCustomActionsOrAStaleFileExtensionPolicy() throws {
        useTestFonts()
        let file = _DocumentPlatform.documentsDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("Draft".utf8).write(to: file, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: file) }
        let controller = UIDocumentBrowserViewController(forOpening: [.plainText])
        let inert = UIDocumentBrowserAction()
        inert.supportedContentTypes = []
        controller.customActions = [inert]
        controller.shouldShowFileExtensions = true
        let list = controller._list
        let table = try #require(list.tableView)
        func row() throws -> IndexPath {
            let index = try #require(list.urls.firstIndex { $0.lastPathComponent == file.lastPathComponent })
            return IndexPath(row: index, section: 0)
        }
        let path = try row()
        let cell = list.tableView(table, cellForRowAt: path)
        #expect(cell.textLabel?.text == file.lastPathComponent)
        let configuration = try #require(list.tableView(table, contextMenuConfigurationForRowAt: path, point: .zero))
        let menu = try #require(configuration._actionProvider?([]))
        let action = try #require(menu.children.first as? UIAction)
        #expect(action.title == inert.localizedTitle)
        action._perform(sender: table)
        #expect(FileManager.default.fileExists(atPath: file.path))
        list.browser = nil
        list._reload()
        let detachedRow = try row()
        let detached = list.tableView(table, cellForRowAt: detachedRow)
        #expect(detached.textLabel?.text == file.deletingPathExtension().lastPathComponent)
        #expect(list.tableView(table, contextMenuConfigurationForRowAt: detachedRow, point: .zero) == nil)
    }

    @Test func aRetainedMenuProviderDropsActionsOnceItsDocumentBrowserHasGoneAway() throws {
        useTestFonts()
        let file = _DocumentPlatform.documentsDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("Project".utf8).write(to: file, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: file) }
        func buildMenu() throws -> UIContextMenuConfiguration {
            let browser = UIDocumentBrowserViewController(forOpening: [.plainText])
            let action = UIDocumentBrowserAction(identifier: "inspect", localizedTitle: "Inspect", availability: .menu) { _ in }
            action.supportedContentTypes = []
            browser.customActions = [action]
            let list = browser._list
            let table = try #require(list.tableView)
            let index = try #require(list.urls.firstIndex { $0.lastPathComponent == file.lastPathComponent })
            let menu = try #require(list.tableView(table, contextMenuConfigurationForRowAt: IndexPath(row: index, section: 0), point: .zero))
            #expect(menu._actionProvider?([])?.children.first?.title == "Inspect")
            return menu
        }
        let configuration = try buildMenu()
        let menu = try #require(configuration._actionProvider?([]))
        #expect(menu.children.map(\.title) == ["Rename", "Share", "Delete"])
    }

    @Test func browserTransitionFadesInTheDestinationViewAtItsFinalFrame() async {
        useTestFonts()
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 440, height: 780))
        let animator = UIDocumentBrowserTransitionController()
        let detail = UIViewController()
        let final = CGRect(x: 20, y: 40, width: 400, height: 660)
        let context = _TransitionContext(container: container, from: nil, to: detail, fromView: nil, toView: nil,
                                         animated: true, style: .custom, animator: animator, interactor: nil)
        context._finalFrames[ObjectIdentifier(detail)] = final
        let saved = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        defer { UIView.setAnimationsEnabled(saved) }
        animator.animateTransition(using: context)
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        #expect(detail.view.superview === container && detail.view.frame == final)
        #expect(detail.view.alpha == 1)
        #expect(context._isFinished && !context.transitionWasCancelled)
    }
}

extension SharedStateTests.ServiceControllerPathTests {
    private final class Picks: NSObject, UIDocumentPickerDelegate {
        var locations: [[URL]] = []
        var cancellations = 0
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            locations.append(urls)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { cancellations += 1 }
    }

    @Test func providerDirectoriesAndMixedExportLocationsReachTheDocumentDelegateOnce() throws {
        useTestFonts()
        let oldService = DocumentServicesOverride.documents
        let service = FakeDocuments()
        DocumentServicesOverride.documents = service
        defer { DocumentServicesOverride.documents = oldService }
        let document = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("Notes".utf8).write(to: document)
        defer { try? FileManager.default.removeItem(at: document) }
        let results = Picks()
        let reader = UIDocumentPickerViewController(documentTypes: ["org.example.work-in-progress"], in: .open)
        reader.directoryURL = URL(string: "content://workspace/folder")
        reader.delegate = results
        reader.viewDidAppear(false)
        try #require(service.opened.count == 1)
        let folder = service.opened[0].directory
        defer { try? FileManager.default.removeItem(atPath: folder) }
        #expect(service.opened[0].mimeTypes == ["*/*"])
        let finish = try #require(service.pending)
        finish(.cancelled)
        finish(.picked([PickedFile(path: document.path, name: document.lastPathComponent)]))
        #expect(results.cancellations == 1 && results.locations.isEmpty)

        let exporter = UIDocumentPickerViewController(forExporting: [document], asCopy: true)
        exporter.delegate = results
        exporter.viewDidAppear(false)
        #expect(service.exported == [[document.path]])
        let remote = try #require(URL(string: "content://workspace/notes"))
        service.pending?(.picked([
            PickedFile(path: "/staging/first.txt", name: "first.txt", sourceURI: remote.absoluteString),
            PickedFile(path: document.path, name: document.lastPathComponent),
        ]))
        #expect(results.locations == [[remote, document]])
        #expect(try Data(contentsOf: document) == Data("Notes".utf8))
    }

    @Test func fileMetadataAndVideoCompatibilityUseTheReadableFilesExtension() throws {
        useTestFonts()
        let old = DocumentServicesOverride.documents
        let fake = FakeDocuments()
        DocumentServicesOverride.documents = fake
        defer { DocumentServicesOverride.documents = old }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".WEBM")
        #expect(!UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(url.path))
        try Data([1, 2, 3]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(url.path))
        let document = UIDocumentInteractionController(url: url)
        document.uti = "org.example.unknown-container"
        let generic = UIDocumentInteractionController()
        #expect(document.icons.count == generic.icons.count)
        #expect(document.presentOpenInMenu(from: .zero, in: UIView(), animated: false))
        #expect(fake.viewed.first?.path == url.path)
        #expect(fake.viewed.first?.mime == _DocumentPlatform.mimeType(forPath: url.path))
        let picker = UIImagePickerController()
        let file = PickedFile(path: url.path, name: url.lastPathComponent, mimeType: "video/x-unregistered")
        let media = try #require(picker._info(for: file))
        #expect(media[.mediaURL] as? URL == url)
        #expect(media[.mediaType] as? String == UTType.movie.identifier)
        #expect(media[.originalImage] == nil)
        #expect(picker._info(for: PickedFile(path: "/unavailable/item", name: "item")) == nil)
    }

    @Test func portraitImageReaderResizesWhenOnlyHeightExceedsTheThumbnail() throws {
        let previous = Platforms.current
        let platform = HeadlessPlatform()
        platform.imageDecoder = { bytes in
            guard bytes == [7, 14] else { return nil }
            return Bitmap(width: 20, height: 80, pixels: Array(repeating: 255, count: 20 * 80 * 4))
        }
        Platforms.current = platform
        defer { Platforms.current = previous }
        var configuration = UIImageReader.Configuration()
        configuration.preferredThumbnailSize = CGSize(width: 40, height: 32)
        let reader = UIImageReader(configuration: configuration)
        let image = try #require(reader.image(data: Data([7, 14])))
        #expect(image.size == CGSize(width: 8, height: 32))
        #expect(image.cgImage != nil)
    }
}

extension SharedStateTests.ServiceControllerPathTests {
    private final class CameraWithoutService: UIImagePickerController {
        override class func isCameraDeviceAvailable(_ cameraDevice: UIImagePickerController.CameraDevice) -> Bool {
            cameraDevice == .rear
        }
    }

    @Test func missingCameraMetadataAndAnEmptyBitmapCannotStartAPhotoSave() async throws {
        let oldPlatform = Platforms.current
        let oldDocuments = DocumentServicesOverride.documents
        defer { Platforms.current = oldPlatform; DocumentServicesOverride.documents = oldDocuments }
        Platforms.current = HeadlessPlatform()
        DocumentServicesOverride.documents = nil
        #expect(CameraWithoutService.isCameraDeviceAvailable(.rear))
        #expect(!CameraWithoutService.isFlashAvailable(for: .rear))
        let documents = FakeDocuments()
        DocumentServicesOverride.documents = documents
        let target = SharedStateTests.DocumentsTests.SaveTarget()
        UIImageWriteToSavedPhotosAlbum(UIImage(), target, "image:didFinishSavingWithError:contextInfo:", nil)
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        try #require(target.results.count == 1)
        let error = try #require(target.results[0] as? NSError)
        #expect(error.domain == "ALAssetsLibraryErrorDomain" && error.code == -3301)
        #expect(documents.saved.isEmpty)
    }

    private final class RemovingWebPanel: UIView {
        weak var lastWindow: UIWindow?
        override var window: UIWindow? {
            defer { lastWindow = nil }
            return lastWindow
        }
    }

    @Test func losingTheWindowBetweenVisibilityAndPlacementUsesTheScreenScaleThenHides() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 480, height: 800))
        let panel = RemovingWebPanel(frame: CGRect(x: 0, y: 0, width: 140, height: 80))
        let bridge = FakeWebView()
        let placement = _WebViewPlacement(view: panel)
        placement.handle = bridge
        panel.lastWindow = window
        placement.sync()
        let frame = try #require(bridge.frames.first)
        let scale = UIScreen.main.scale
        #expect(frame.2 == Int((140 * scale).rounded()) && frame.3 == Int((80 * scale).rounded()))
        placement.sync()
        #expect(bridge.visible == [true, false])
        #expect(bridge.frames.count == 1)
    }
}
