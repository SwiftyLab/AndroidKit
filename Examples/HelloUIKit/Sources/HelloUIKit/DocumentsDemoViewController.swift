import UIKit
import UniformTypeIdentifiers

/// Documents, media, printing, sharing, the pasteboard, notifications and the web: opening and saving files
/// with Android's document picker, the in-app document browser, the photo picker and camera, saving to Photos,
/// making a PDF and printing it, sharing with a custom activity, a paste control, a local notification and a
/// web view.
final class DocumentsDemoViewController: UIViewController, UIDocumentPickerDelegate, UIImagePickerControllerDelegate,
    UINavigationControllerDelegate, UIDocumentBrowserViewControllerDelegate, UIDocumentInteractionControllerDelegate {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let statusLabel = UILabel()
    private let imageView = UIImageView()
    private let pasteTarget = PasteTargetLabel()
    private var webView: UIWebView?
    private var interaction: UIDocumentInteractionController?
    private var observers: [NSObjectProtocol] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Documents"
        view.backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
        ])

        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.text = "Results show here."
        stack.addArrangedSubview(statusLabel)

        stack.addArrangedSubview(section("Documents"))
        stack.addArrangedSubview(row([
            button("Open…") { [weak self] in self?.openDocument() },
            button("Save a file…") { [weak self] in self?.exportDocument() },
        ]))
        stack.addArrangedSubview(button("Document browser") { [weak self] in self?.showBrowser() })

        stack.addArrangedSubview(section("Photos"))
        stack.addArrangedSubview(row([
            button("Pick a photo") { [weak self] in self?.pickImage(.photoLibrary) },
            button("Camera") { [weak self] in self?.pickImage(.camera) },
            button("Save to Photos") { [weak self] in self?.saveImage() },
        ]))
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .secondarySystemGroupedBackground
        imageView.layer.cornerRadius = 8
        imageView.clipsToBounds = true
        imageView.image = Self.sampleImage()
        imageView.heightAnchor.constraint(equalToConstant: 160).isActive = true
        stack.addArrangedSubview(imageView)

        stack.addArrangedSubview(section("PDF and printing"))
        stack.addArrangedSubview(row([
            button("Make a PDF") { [weak self] in self?.makePDF() },
            button("Print text") { [weak self] in self?.printText() },
            button("Print image") { [weak self] in self?.printImage() },
        ]))

        stack.addArrangedSubview(section("Share and paste"))
        stack.addArrangedSubview(button("Share with a custom activity") { [weak self] in self?.share() })
        pasteTarget.text = "Copy some text, then paste it here."
        pasteTarget.numberOfLines = 0
        pasteTarget.pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        pasteTarget.onPaste = { [weak self] text in self?.status("Pasted \"\(text)\"") }
        let pasteControl = UIPasteControl(configuration: UIPasteControl.Configuration())
        pasteControl.target = pasteTarget
        stack.addArrangedSubview(row([pasteControl, button("Copy greeting") { UIPasteboard.general.string = "Hello from AndroidKit" }]))
        stack.addArrangedSubview(pasteTarget)

        stack.addArrangedSubview(section("Notifications"))
        stack.addArrangedSubview(button("Notify in 5 seconds") { [weak self] in self?.scheduleNotification() })

        stack.addArrangedSubview(section("Web"))
        stack.addArrangedSubview(row([
            button("Show web view") { [weak self] in self?.showWebView() },
            button("Back") { [weak self] in self?.webView?.goBack() },
        ]))

        observers.append(NotificationCenter.default.addObserver(forName: AppDelegate.localNotificationReceived, object: nil, queue: nil) { [weak self] note in
            MainActor.assumeIsolated {
                let n = note.object as? UILocalNotification
                self?.status("Notification received: \(n?.alertBody ?? "")")
            }
        })
    }

    deinit {
        for o in observers { NotificationCenter.default.removeObserver(o) }
    }

    private func status(_ text: String) {
        statusLabel.text = text
    }

    // MARK: Documents

    private func openDocument() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.plainText, .pdf, .image], asCopy: true)
        picker.delegate = self
        present(picker, animated: true)
    }

    private func exportDocument() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Hello.txt")
        try? "Saved from AndroidKit at \(Date())\n".write(to: url, atomically: true, encoding: .utf8)
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        picker.delegate = self
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let names = urls.map { url -> String in
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
            // A saved document's URL is Android's `content://` one, which may end in a number.
            return (url.isFileURL ? url.lastPathComponent : "Hello.txt") + (size.map { " (\($0) bytes)" } ?? "")
        }
        status((controller.documentPickerMode == .exportToService ? "Saved: " : "Opened: ") + names.joined(separator: ", "))
        if let url = urls.first, url.isFileURL, let image = UIImage(contentsOfFile: url.path) { imageView.image = image }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        status("Document picker cancelled")
    }

    private func showBrowser() {
        let browser = UIDocumentBrowserViewController(forOpening: [.plainText, .pdf, .image])
        browser.delegate = self
        browser.modalPresentationStyle = .fullScreen
        browser.additionalLeadingNavigationBarButtonItems = [UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak browser] _ in
            browser?.dismiss(animated: true)
        })]
        present(browser, animated: true)
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didRequestDocumentCreationWithHandler importHandler: @escaping (URL?, UIDocumentBrowserViewController.ImportMode) -> Void) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Untitled.txt")
        try? "A new document\n".write(to: url, atomically: true, encoding: .utf8)
        importHandler(url, .move)
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentsAt documentURLs: [URL]) {
        controller.dismiss(animated: true)
        status("Browser picked: " + documentURLs.map(\.lastPathComponent).joined(separator: ", "))
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didImportDocumentAt sourceURL: URL, toDestinationURL destinationURL: URL) {
        status("Created \(destinationURL.lastPathComponent)")
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, failedToImportDocumentAt documentURL: URL, error: (any Error)?) {
        status("Couldn't add \(documentURL.lastPathComponent): \(error.map { "\($0)" } ?? "unknown error")")
    }

    // MARK: Photos

    private func pickImage(_ source: UIImagePickerController.SourceType) {
        guard UIImagePickerController.isSourceTypeAvailable(source) else {
            status("\(source == .camera ? "Camera" : "Photo library") isn't available")
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = source
        picker.delegate = self
        present(picker, animated: true)
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        // As on iOS, a delegate that implements this dismisses the picker.
        picker.dismiss(animated: true)
        if let image = info[.originalImage] as? UIImage {
            imageView.image = image
            status("Picked an image \(Int(image.size.width))×\(Int(image.size.height))")
        } else if let url = info[.mediaURL] as? URL {
            status("Picked a video: \(url.lastPathComponent)")
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
        status("Image picker cancelled")
    }

    private func saveImage() {
        guard let image = imageView.image else { return }
        UIImageWriteToSavedPhotosAlbum(image, self, "image:didFinishSavingWithError:contextInfo:", nil)
    }

    private func photoSaved(_ error: NSError?) {
        if let error {
            status("Couldn't save: \(error.localizedDescription)")
        } else {
            status("Saved to Photos (Pictures/HelloUIKit)")
        }
    }

    #if !os(Android)
    /// The save-to-Photos callback.
    @objc(image:didFinishSavingWithError:contextInfo:)
    private func image(_ image: UIImage, didFinishSavingWithError error: NSError?, contextInfo: UnsafeMutableRawPointer?) {
        photoSaved(error)
    }
    #endif

    static func sampleImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 240, height: 160)).image { ctx in
            UIColor.systemIndigo.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 160))
            UIColor.systemYellow.setFill()
            UIBezierPath(ovalIn: CGRect(x: 80, y: 40, width: 80, height: 80)).fill()
            ("AndroidKit" as NSString).draw(at: CGPoint(x: 70, y: 128), withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: 16), .foregroundColor: UIColor.white,
            ])
        }
    }

    // MARK: PDF and printing

    private func makePDF() {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AndroidKit Demo.pdf")
        let image = imageView.image
        do {
            try renderer.writePDF(to: url) { ctx in
                ctx.beginPage()
                ("A PDF made with UIGraphicsPDFRenderer" as NSString).draw(at: CGPoint(x: 72, y: 72), withAttributes: [
                    .font: UIFont.boldSystemFont(ofSize: 22), .foregroundColor: UIColor.label,
                ])
                UIColor.systemBlue.setFill()
                UIBezierPath(roundedRect: CGRect(x: 72, y: 120, width: 200, height: 120), cornerRadius: 16).fill()
                UIColor.systemRed.setStroke()
                let path = UIBezierPath(ovalIn: CGRect(x: 320, y: 120, width: 200, height: 120))
                path.lineWidth = 6
                path.stroke()
                image?.draw(in: CGRect(x: 72, y: 280, width: 240, height: 160))
                ctx.beginPage()
                ("Page two" as NSString).draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.systemFont(ofSize: 18)])
            }
        } catch {
            status("Couldn't write the PDF: \(error.localizedDescription)")
            return
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        status("Wrote \(url.lastPathComponent), \(size) bytes")
        let interaction = UIDocumentInteractionController(url: url)
        interaction.delegate = self
        self.interaction = interaction
        if !interaction.presentPreview(animated: true) { status("Wrote the PDF, but no app can show it") }
    }

    func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController { self }

    private func printText() {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.jobName = "AndroidKit text"
        controller.printInfo = info
        let text = (1...60).map { "Line \($0): printing a simple text formatter across pages." }.joined(separator: "\n")
        let formatter = UISimpleTextPrintFormatter(text: text)
        formatter.perPageContentInsets = UIEdgeInsets(top: 36, left: 36, bottom: 36, right: 36)
        controller.printFormatter = formatter
        controller.present(animated: true) { [weak self] _, completed, error in
            self?.status(completed ? "Print job sent" : error.map { "Print failed: \($0.localizedDescription)" } ?? "Printing cancelled")
        }
    }

    private func printImage() {
        guard let image = imageView.image else { return }
        let controller = UIPrintInteractionController.shared
        controller.printFormatter = nil
        controller.printPageRenderer = nil
        controller.printingItem = image
        controller.present(animated: true) { [weak self] _, completed, _ in
            self?.status(completed ? "Image print job sent" : "Printing cancelled")
        }
    }

    // MARK: Sharing

    private func share() {
        var items: [Any] = ["Shared from AndroidKit's documents demo"]
        if let image = imageView.image { items.append(image) }
        let share = UIActivityViewController(activityItems: items, applicationActivities: [UppercaseActivity { [weak self] text in
            self?.status("Custom activity: \(text)")
        }])
        share.completionWithItemsHandler = { [weak self] type, completed, _, _ in
            self?.status("Share finished: \(type?.rawValue ?? "system chooser"), completed: \(completed)")
        }
        present(share, animated: true)
    }

    // MARK: Notifications

    private func scheduleNotification() {
        let app = UIApplication.shared
        app.registerUserNotificationSettings(UIUserNotificationSettings(types: [.alert, .sound], categories: nil))
        let notification = UILocalNotification()
        notification.fireDate = Date().addingTimeInterval(5)
        notification.alertTitle = "HelloUIKit"
        notification.alertBody = "A local notification, five seconds later"
        notification.soundName = UILocalNotificationDefaultSoundName
        notification.userInfo = ["demo": true]
        app.scheduleLocalNotification(notification)
        status("Scheduled for \(DateFormatter.localizedString(from: notification.fireDate!, dateStyle: .none, timeStyle: .medium)); go to the home screen to see it posted")
    }

    // MARK: Web

    private func showWebView() {
        if webView == nil {
            let web = UIWebView()
            web.scalesPageToFit = true
            web.layer.cornerRadius = 8
            web.heightAnchor.constraint(equalToConstant: 320).isActive = true
            stack.addArrangedSubview(web)
            webView = web
        }
        webView?.loadHTMLString("""
            <html><body style="font-family:sans-serif;padding:12px">
            <h2>UIWebView</h2><p>An Android WebView kept over a UIKit view.</p>
            <p><a href="https://www.swift.org">Open swift.org</a></p></body></html>
            """, baseURL: nil)
        DispatchQueue.main.async { [weak self] in
            guard let self, let web = self.webView else { return }
            // The new web view has no frame until then.
            self.view.layoutIfNeeded()
            self.scrollView.scrollRectToVisible(web.frame, animated: true)
        }
    }

    // MARK: Helpers

    private func section(_ title: String) -> UILabel {
        let label = UILabel()
        label.text = title
        label.accessibilityTraits = .header
        label.font = .preferredFont(forTextStyle: .headline)
        return label
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        var config = UIButton.Configuration.tinted()
        config.title = title
        b.configuration = config
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func row(_ views: [UIView]) -> UIStackView {
        let r = UIStackView(arrangedSubviews: views)
        r.axis = .horizontal
        r.spacing = 8
        r.distribution = .fillEqually
        return r
    }
}

/// A custom share sheet activity: shows the shared text in capitals.
private final class UppercaseActivity: UIActivity {
    private var text = ""
    private let done: (String) -> Void

    init(done: @escaping (String) -> Void) {
        self.done = done
        super.init()
    }

    override var activityType: UIActivity.ActivityType? { UIActivity.ActivityType("com.soumyamahunt.hellouikit.uppercase") }
    override var activityTitle: String? { "Shout it" }
    override var activityImage: UIImage? { UIImage(systemName: "textformat") }

    override func canPerform(withActivityItems activityItems: [Any]) -> Bool { activityItems.contains { $0 is String } }

    override func prepare(withActivityItems activityItems: [Any]) {
        text = activityItems.compactMap { $0 as? String }.joined(separator: " ").uppercased()
    }

    override func perform() {
        done(text)
        activityDidFinish(true)
    }
}

/// A label that takes pasted text through the standard Paste action, which the paste control sends.
private final class PasteTargetLabel: UILabel {
    var onPaste: ((String) -> Void)?

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == "paste:" ? UIPasteboard.general.hasStrings : super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        guard let text = UIPasteboard.general.string else { return }
        self.text = text
        onPaste?(text)
    }
}

#if os(Android)
extension DocumentsDemoViewController: SelectorPerforming {
    /// The save-to-Photos callback: the error (or nil) comes as the sender.
    func perform(_ selector: Selector, with sender: Any?) { photoSaved(sender as? NSError) }
}
#endif
