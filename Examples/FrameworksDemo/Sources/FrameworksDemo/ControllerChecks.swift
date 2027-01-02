import AVFoundation
import AVKit
import MapKit
import Photos
import PhotosUI
import SafariServices
import SwiftUI
import UIKit
import WebKit

/// Loads a page that posts a message to a handler as it loads, then reads the page's title with a script.
final class WebKitCheckViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler {
    private var webView: WKWebView!
    private var message: String?
    /// A page from the network to load in place of the HTML (`frameworksdemo://run/webkit?url=<URL>`), logging
    /// whether it loads or fails.
    private let url: URL?

    init(url: URL? = nil) {
        self.url = url
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "WebKit"
        view.backgroundColor = .systemBackground
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(self, name: "smoke")
        let script = WKUserScript(source: "window.smokeStarted = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true)
        configuration.userContentController.addUserScript(script)
        webView = WKWebView(frame: view.bounds, configuration: configuration)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.navigationDelegate = self
        view.addSubview(webView)
        let html = """
        <!doctype html><html><head><title>Smoke page</title>
        <meta name="viewport" content="width=device-width"></head>
        <body><h1>WKWebView</h1><p id="p">Waiting</p><script>
        document.getElementById('p').textContent = 'Script ran, user script ' + (window.smokeStarted === true);
        window.webkit.messageHandlers.smoke.postMessage({sum: 1 + 2, text: 'hello', list: [1, 'two']});
        </script></body></html>
        """
        if let url {
            let navigation = webView.load(URLRequest(url: url))
            Smoke.log("webkit", .info, "loading \(url.absoluteString), navigation \(navigation != nil)")
            return
        }
        let navigation = webView.loadHTMLString(html, baseURL: URL(string: "https://example.com/"))
        Smoke.log("webkit", .info, "loading, navigation \(navigation != nil)")
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // The user content controller keeps its handlers, as on iOS: remove this one so the controller can go.
        if isMovingFromParent { webView.configuration.userContentController.removeScriptMessageHandler(forName: "smoke") }
    }

    deinit { Smoke.log("webkit", .info, "controller released") }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        self.message = "\(message.body)"
        Smoke.log("webkit", .info, "message \(message.name): \(message.body)")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Smoke.log("webkit", .info, "didFinish, title \(webView.title ?? "nil")")
        if let url {
            Smoke.log("webkit", .pass, "loaded \(url.absoluteString)")
            return
        }
        webView.evaluateJavaScript("document.title + ' / ' + (6 * 7) + ' / ' + window.smokeStarted") { result, error in
            if let result = result as? String, result == "Smoke page / 42 / true", let message = self.message {
                Smoke.log("webkit", .pass, "evaluateJavaScript gave \(result); the page's inline script posted \(message)")
            } else {
                Smoke.log("webkit", .fail, "evaluateJavaScript gave \(String(describing: result)), error \(String(describing: error)), "
                          + "message \(self.message ?? "none")")
            }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Smoke.log("webkit", .fail, "didFailProvisionalNavigation \(error)")
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Smoke.log("webkit", .fail, "didFail \(error)")
    }
}

/// Presents a Safari view controller and reports when the user comes back.
final class SafariCheck: NSObject, SFSafariViewControllerDelegate {
    static let shared = SafariCheck()

    func run(from presenter: UIViewController) {
        let configuration = SFSafariViewController.Configuration()
        configuration.barCollapsingEnabled = true
        let safari = SFSafariViewController(url: URL(string: "https://example.com/")!, configuration: configuration)
        safari.delegate = self
        safari.preferredBarTintColor = .systemIndigo
        presenter.present(safari, animated: true) {
            Smoke.log("safari", .info, "presented; presentedViewController is Safari: \(presenter.presentedViewController === safari)")
        }
    }

    func safariViewController(_ controller: SFSafariViewController, didCompleteInitialLoad didLoadSuccessfully: Bool) {
        Smoke.log("safari", didLoadSuccessfully ? .pass : .fail, "in-app fallback finished its first load: \(didLoadSuccessfully)")
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        Smoke.log("safari", .pass, "safariViewControllerDidFinish")
    }
}

/// A map over a city, reporting when its tiles have loaded or failed.
final class MapCheckViewController: UIViewController, MKMapViewDelegate {
    private let mapView = MKMapView()
    /// A tile server to use in place of the default one, such as one on the development machine
    /// (`frameworksdemo://run/map?tiles=http://10.0.2.2:8000/{z}/{x}/{y}.png` from the emulator).
    private let tileTemplate: String?
    private let check: String

    init(tileTemplate: String? = nil) {
        self.tileTemplate = tileTemplate
        check = tileTemplate == nil ? "map" : "maptiles"
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "MapKit"
        mapView.frame = view.bounds
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mapView.delegate = self
        view.addSubview(mapView)
        let center = CLLocationCoordinate2D(latitude: 51.5007, longitude: -0.1246)
        mapView.setRegion(MKCoordinateRegion(center: center, latitudinalMeters: 2_000, longitudinalMeters: 2_000), animated: false)
        let pin = MKPointAnnotation()
        pin.coordinate = center
        pin.title = "A pin"
        mapView.addAnnotation(pin)
        if let tileTemplate {
            let overlay = MKTileOverlay(urlTemplate: tileTemplate)
            overlay.canReplaceMapContent = true
            mapView.addOverlay(overlay, level: .aboveLabels)
        }
    }

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let tiles = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tiles) }
        return MKOverlayRenderer(overlay: overlay)
    }

    func mapViewWillStartLoadingMap(_ mapView: MKMapView) {
        Smoke.log(check, .info, "will start loading tiles")
    }

    func mapViewDidFinishLoadingMap(_ mapView: MKMapView) {
        Smoke.log(check, .pass, "finished loading tiles, \(mapView.annotations.count) annotation(s)")
    }

    func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: Error) {
        Smoke.log(check, .fail, "failed loading tiles: \(error)")
    }
}

/// A SwiftUI counter whose state changes three times by itself, then on each tap.
struct CounterView: View {
    @State private var count = 0

    var body: some View {
        VStack(spacing: 16) {
            Text("Count: \(count)").font(.title)
            Button("Increment") { count += 1 }
        }
        .padding()
        .onChange(of: count) { oldValue, newValue in
            Smoke.log("swiftui", newValue >= 3 ? .pass : .info, "count changed from \(oldValue) to \(newValue)")
        }
        .task {
            for _ in 0..<3 {
                try? await Task.sleep(nanoseconds: 300_000_000)
                await MainActor.run { count += 1 }
            }
        }
    }
}

enum SwiftUICheck {
    @MainActor static func make() -> UIViewController {
        let controller = UIHostingController(rootView: CounterView())
        controller.title = "SwiftUI"
        Smoke.log("swiftui", .info, "made a UIHostingController")
        return controller
    }
}

/// Asks for the library and opens the photo pickers.
final class PhotosCheck: NSObject, PHPickerViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    static let shared = PhotosCheck()

    func run(from presenter: UIViewController) {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            let count = status == .authorized || status == .limited ? PHAsset.fetchAssets(with: .image, options: nil).count : -1
            Smoke.log("photos", .info, "authorization \(status.rawValue), \(count) image(s)")
            DispatchQueue.main.async {
                var configuration = PHPickerConfiguration(photoLibrary: .shared())
                configuration.filter = .images
                configuration.selectionLimit = 1
                let picker = PHPickerViewController(configuration: configuration)
                picker.delegate = self
                presenter.present(picker, animated: true) {
                    Smoke.log("photos", .info, "PHPickerViewController presented")
                }
            }
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let result = results.first else {
            Smoke.log("photos", .pass, "picker finished with no results")
            return
        }
        let asset = result.assetIdentifier.map { PHAsset.fetchAssets(withLocalIdentifiers: [$0], options: nil).count } ?? -1
        guard result.itemProvider.canLoadObject(ofClass: UIImage.self) else {
            Smoke.log("photos", .fail, "the result can't load a UIImage")
            return
        }
        result.itemProvider.loadObject(ofClass: UIImage.self) { image, error in
            if let image = image as? UIImage {
                Smoke.log("photos", .pass, "picked a \(Int(image.size.width))x\(Int(image.size.height)) image; \(asset) asset(s) for its identifier")
            } else {
                Smoke.log("photos", .fail, "loading the image failed: \(String(describing: error))")
            }
        }
    }

    func runImagePicker(from presenter: UIViewController) {
        guard UIImagePickerController.isSourceTypeAvailable(.photoLibrary) else {
            Smoke.log("imagepicker", .fail, "photo library source unavailable")
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = self
        presenter.present(picker, animated: true) {
            Smoke.log("imagepicker", .info, "UIImagePickerController presented")
        }
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        Smoke.log("imagepicker", .pass, "picked, image \(info[.originalImage] != nil)")
        picker.dismiss(animated: true)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        Smoke.log("imagepicker", .pass, "cancelled")
        picker.dismiss(animated: true)
    }
}

/// Plays a one-second tone the app writes as a WAV file, and shows it in AVKit's controller.
@MainActor final class PlayerCheck: NSObject {
    static let shared = PlayerCheck()
    private var player: AVPlayer?
    private var observations: [NSKeyValueObservation] = []
    private var endObserver: NSObjectProtocol?

    /// 16-bit mono PCM at 8 kHz: a 440 Hz sine for `seconds`.
    static func toneFile(seconds: Double = 1) throws -> URL {
        let rate = 8_000, samples = Int(Double(rate) * seconds)
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + samples * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(samples * 2))
        for i in 0..<samples { append(Int16(sin(Double(i) * 2 * .pi * 440 / Double(rate)) * 8_000)) }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("smoke-tone.wav")
        try data.write(to: url)
        return url
    }

    private func makePlayer() -> AVPlayer? {
        do {
            let item = AVPlayerItem(url: try Self.toneFile())
            let player = AVPlayer(playerItem: item)
            observations = [
                item.observe(\.status, options: [.new]) { item, _ in
                    Smoke.log("avplayer", item.status == .failed ? .fail : .info,
                              "item status \(item.status.rawValue), duration \(item.duration.seconds), error \(String(describing: item.error))")
                },
                player.observe(\.timeControlStatus, options: [.new]) { player, _ in
                    Smoke.log("avplayer", .info, "timeControlStatus \(player.timeControlStatus.rawValue)")
                },
            ]
            if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
            endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { _ in
                Smoke.log("avplayer", .pass, "played to the end")
            }
            self.player = player
            return player
        } catch {
            Smoke.log("avplayer", .fail, "couldn't write the tone: \(error)")
            return nil
        }
    }

    func run() {
        makePlayer()?.play()
    }

    func present(from presenter: UIViewController) {
        guard let player = makePlayer() else { return }
        let controller = AVPlayerViewController()
        controller.player = player
        presenter.present(controller, animated: true) {
            Smoke.log("avkit", .pass, "AVPlayerViewController presented")
            player.play()
        }
    }
}
