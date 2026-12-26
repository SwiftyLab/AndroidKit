import SafariServices
import UIKit

/// Opens a page with SFSafariViewController and logs what its delegate hears.
final class Small3SafariDemoViewController: Small3StackViewController, SFSafariViewControllerDelegate {
    private let field = UITextField()
    private var log: UILabel!
    private var tinted: UISwitch!
    private var collapsing: UISwitch!
    private var events: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("Opens the page in the browser's in-app tab (or in the app when no browser takes it). Come back to see the delegate's calls.",
                 style: .footnote)
        field.borderStyle = .roundedRect
        field.text = "https://www.swift.org"
        field.keyboardType = .URL
        field.autocapitalizationType = .none
        stack.addArrangedSubview(field)
        tinted = addSwitch("Orange toolbar", isOn: true)
        collapsing = addSwitch("Hide the toolbar on scroll", isOn: true)
        addButton("Open with Done") { [weak self] in self?.open(style: .done) }
        addButton("Open with Close") { [weak self] in self?.open(style: .close) }
        log = addLabel("No events yet.", style: .callout)
    }

    private func open(style: SFSafariViewController.DismissButtonStyle) {
        guard let url = URL(string: field.text ?? ""), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            record("Not an http or https URL")
            return
        }
        let configuration = SFSafariViewController.Configuration()
        configuration.barCollapsingEnabled = collapsing.isOn
        let controller = SFSafariViewController(url: url, configuration: configuration)
        controller.delegate = self
        controller.dismissButtonStyle = style
        if tinted.isOn {
            controller.preferredBarTintColor = .systemOrange
            controller.preferredControlTintColor = .white
        }
        record("Presented \(url.host ?? url.absoluteString)")
        present(controller, animated: true)
    }

    private func record(_ event: String) {
        events.append(event)
        log.text = events.suffix(8).joined(separator: "\n")
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        record("safariViewControllerDidFinish")
    }

    func safariViewController(_ controller: SFSafariViewController, didCompleteInitialLoad didLoadSuccessfully: Bool) {
        record("didCompleteInitialLoad: \(didLoadSuccessfully)")
    }

    func safariViewController(_ controller: SFSafariViewController, initialLoadDidRedirectTo URL: URL) {
        record("Redirected to \(URL.absoluteString)")
    }
}

/// Prewarms connections and shows SafariServices' errors.
final class Small3PrewarmDemoViewController: Small3StackViewController {
    private var token: SFSafariViewController.PrewarmingToken?
    private var status: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("prewarmConnections(to:) looks up the servers ahead of opening them; keep the token while the pages may open.",
                 style: .footnote)
        status = addLabel("No prewarming.")
        addButton("Prewarm swift.org and github.com") { [weak self] in
            guard let self else { return }
            let urls = [URL(string: "https://www.swift.org")!, URL(string: "https://github.com")!]
            let started = Date()
            self.token = SFSafariViewController.prewarmConnections(to: urls)
            self.status.text = "Prewarming \(urls.compactMap(\.host).joined(separator: ", ")) at \(started.formatted(date: .omitted, time: .standard))"
        }
        addButton("Invalidate the token") { [weak self] in
            guard let self else { return }
            self.token?.invalidate()
            self.status.text = self.token == nil ? "Nothing to invalidate." : "Invalidated."
            self.token = nil
        }
        addButton("Open swift.org") { [weak self] in
            self?.present(SFSafariViewController(url: URL(string: "https://www.swift.org")!), animated: true)
        }

        addLabel("Errors", style: .headline)
        let nsError = NSError(domain: SFErrorDomain, code: SFError.Code.noExtensionFound.rawValue)
        var lines = ["SFErrorDomain: \(SFErrorDomain)"]
        if let error = nsError as Error as? SFError {
            lines.append("An NSError in the domain casts to SFError: code \(error.code == .noExtensionFound ? "noExtensionFound" : "other")")
        }
        do {
            throw SFError(.loadingInterrupted)
        } catch SFError.loadingInterrupted {
            lines.append("catch SFError.loadingInterrupted matched")
        } catch {
            lines.append("Unexpected: \(error)")
        }
        lines.append("SSReadingListError code: \(SSReadingListError(.urlSchemeNotAllowed).errorCode)")
        addLabel(lines.joined(separator: "\n"), style: .callout)
    }
}
