import Foundation
import UIKit
import WebKit

/// A web extension's content script and style sheet in a web view: the app writes a small extension to a folder,
/// loads it into a WKWebExtensionController, and grants or denies it the demo pages' host. Pages come from the app
/// under the `demo:` scheme, registered for match patterns; the attributed string below is read from HTML.
final class WebExtensionDemoViewController: UIViewController {
    private var webView: WKWebView!
    private let controller = WKWebExtensionController(configuration: .nonPersistent())
    private var context: WKWebExtensionContext?
    private let pages = DemoPagesHandler()
    private let granted = UISwitch()
    private let status = UILabel()
    private let preview = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        WKWebExtension.MatchPattern.registerCustomURLScheme("demo")

        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(pages, forURLScheme: "demo")
        configuration.webExtensionController = controller
        webView = WKWebView(frame: .zero, configuration: configuration)

        granted.addAction(UIAction { [weak self] _ in self?.grantChanged() }, for: .valueChanged)
        status.numberOfLines = 0
        status.font = .preferredFont(forTextStyle: .footnote)
        status.textColor = .secondaryLabel
        preview.numberOfLines = 0
        let grantLabel = UILabel()
        grantLabel.text = "Grant demo:// pages"
        let row = UIStackView(arrangedSubviews: [grantLabel, granted])
        row.spacing = 8
        var reloadConfig = UIButton.Configuration.bordered()
        reloadConfig.title = "Reload"
        let reload = UIButton(configuration: reloadConfig)
        reload.addAction(UIAction { [weak self] _ in self?.webView.reload() }, for: .primaryActionTriggered)
        let stack = UIStackView(arrangedSubviews: [row, reload, status, preview, webView])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        Task { await loadExtension() }
    }

    private func loadExtension() async {
        do {
            let folder = try Self.writeExtension()
            let ext = try await WKWebExtension(resourceBaseURL: folder)
            let context = WKWebExtensionContext(for: ext)
            try controller.load(context)
            self.context = context
            status.text = "\(ext.displayName ?? "?") \(ext.displayVersion ?? "") loaded; asks for "
                + ext.allRequestedMatchPatterns.map(\.string).sorted().joined(separator: ", ")
            let (text, _) = try await NSAttributedString.fromHTML("<b>Content scripts</b> run where the context is <i>granted</i>.")
            preview.attributedText = text
        } catch {
            status.text = "Couldn't load the extension: \(error)"
        }
        webView.load(URLRequest(url: URL(string: "demo://home")!))
    }

    private func grantChanged() {
        guard let context, let pattern = try? WKWebExtension.MatchPattern(string: "demo://*/*") else { return }
        context.setPermissionStatus(granted.isOn ? .grantedExplicitly : .deniedExplicitly, for: pattern)
        status.text = "demo:// is \(granted.isOn ? "granted" : "denied"); reload to see the page change"
    }

    /// The extension's files: a manifest, a script that adds a banner, and a style sheet.
    private static func writeExtension() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("demo-extension", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = [
            "manifest.json": """
            {"manifest_version": 3, "name": "Page Banner", "version": "1.0", "description": "Marks the demo pages",
             "host_permissions": ["demo://*/*"],
             "content_scripts": [{"matches": ["demo://*/*"], "js": ["banner.js"], "css": ["banner.css"]}]}
            """,
            "banner.js": """
            var banner = document.createElement('div');
            banner.className = 'extension-banner';
            banner.textContent = 'Added by the extension\\'s content script';
            document.body.insertBefore(banner, document.body.firstChild);
            """,
            "banner.css": ".extension-banner { background: #2a6; color: white; padding: 8px; border-radius: 6px; }",
        ]
        for (name, contents) in files {
            try contents.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        return folder
    }
}
