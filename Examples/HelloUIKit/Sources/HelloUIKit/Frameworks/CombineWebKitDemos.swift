import Combine
import UIKit
import WebKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var combineWebKit: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Combine pipelines",
                          subtitle: "Debounce typing, batch taps by time or count, buffer and scan",
                          make: { CombinePipelinesDemoViewController() }),
            FrameworkDemo(title: "Web view with app pages",
                          subtitle: "Scheme handler pages, replying message handler, async scripts, history, find",
                          make: { WebPagesDemoViewController() }),
            FrameworkDemo(title: "Web extension content scripts",
                          subtitle: "A manifest, match patterns, granted hosts and HTML read into text",
                          make: { WebExtensionDemoViewController() }),
            FrameworkDemo(title: "WebPage in a SwiftUI WebView",
                          subtitle: "Observed title and progress, navigation events, history, a script call",
                          make: { makeWebPageDemo() }),
        ]
    }
}

// MARK: - Combine

/// Types into a debounced label, taps into batches made every two seconds or five taps, and a running total.
final class CombinePipelinesDemoViewController: UIViewController {
    private let typed = PassthroughSubject<String, Never>()
    private let taps = PassthroughSubject<Int, Never>()
    private var cancellables = Set<AnyCancellable>()
    private var tapCount = 0

    private let field = UITextField()
    private let debouncedLabel = UILabel()
    private let batchLabel = UILabel()
    private let totalLabel = UILabel()
    private let clockLabel = UILabel()
    private let shortcutLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        field.borderStyle = .roundedRect
        field.placeholder = "Type; the label waits for a pause"
        field.addAction(UIAction { [weak self] _ in self?.typed.send(self?.field.text ?? "") }, for: .editingChanged)

        let tapButton = UIButton(type: .system)
        tapButton.setTitle("Tap", for: .normal)
        tapButton.addAction(UIAction { [weak self] _ in self?.tapped() }, for: .touchUpInside)

        for label in [debouncedLabel, batchLabel, totalLabel, clockLabel, shortcutLabel] {
            label.numberOfLines = 0
            label.font = .preferredFont(forTextStyle: .body)
        }
        debouncedLabel.text = "Settled text: (none)"
        batchLabel.text = "Batches: tap the button"
        totalLabel.text = "Running total: 0"
        clockLabel.textColor = .secondaryLabel
        // Operators on Just and sequence publishers return simple publishers, so these run at once.
        let squares: Publishers.Sequence<[Int], Never> = (1...5).publisher.map { $0 * $0 }
        let sum: Result<Int, Never>.Publisher = squares.reduce(0, +)
        let greeting: Just<String> = Just("hello").map { $0.uppercased() }
        var total = 0
        if case .success(let value) = sum.result { total = value }
        shortcutLabel.text = "Squares \(squares.sequence), sum \(total), \(greeting.output)"

        let stack = UIStackView(arrangedSubviews: [field, debouncedLabel, tapButton, batchLabel, totalLabel, clockLabel, shortcutLabel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])

        typed
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .removeDuplicates()
            .debounce(for: .milliseconds(600), scheduler: DispatchQueue.main)
            .sink { [weak self] text in self?.debouncedLabel.text = "Settled text: \(text.isEmpty ? "(none)" : text)" }
            .store(in: &cancellables)

        taps
            .collect(.byTimeOrCount(DispatchQueue.main, .seconds(2), 5))
            .sink { [weak self] batch in
                self?.batchLabel.text = "Last batch: \(batch.map { String($0) }.joined(separator: ", "))"
            }
            .store(in: &cancellables)

        taps
            .buffer(size: 10, prefetch: .byRequest, whenFull: .dropOldest)
            .scan(0, +)
            .sink { [weak self] total in self?.totalLabel.text = "Running total: \(total)" }
            .store(in: &cancellables)

        Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .scan(0) { count, _ in count + 1 }
            .sink { [weak self] seconds in self?.clockLabel.text = "Open for \(seconds) s" }
            .store(in: &cancellables)
    }

    private func tapped() {
        tapCount += 1
        taps.send(tapCount)
    }
}

// MARK: - WebKit

/// Serves the demo's pages from the app, under the `demo:` scheme.
final class DemoPagesHandler: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else { return }
        let body: String
        switch url.host ?? "home" {
        case "second":
            body = """
            <h2>Second page</h2>
            <p>Served by the app too. Use Back to return.</p>
            """
        default:
            body = """
            <h2>Home page</h2>
            <p>This page comes from a scheme handler in the app.</p>
            <p><a href="demo://second">Go to the second page</a></p>
            <p><button onclick="ask()">Ask the app for the time</button></p>
            <p id="answer"></p>
            <script>
            async function ask() {
              const reply = await window.webkit.messageHandlers.clock.postMessage("time");
              document.getElementById("answer").textContent = "The app says: " + reply;
            }
            </script>
            """
        }
        let html = "<html><head><meta name='viewport' content='width=device-width'></head>"
            + "<body style='font-family: sans-serif'>\(body)</body></html>"
        let data = Data(html.utf8)
        urlSchemeTask.didReceive(URLResponse(url: url, mimeType: "text/html", expectedContentLength: data.count,
                                             textEncodingName: "utf-8"))
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}
}

/// Answers the page's `clock` messages with the current time.
final class DemoClockHandler: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        replyHandler(formatter.string(from: Date()), nil)
    }
}

/// A web view showing pages the app serves, with buttons for history, an async script and find.
final class WebPagesDemoViewController: UIViewController, WKNavigationDelegate {
    private var webView: WKWebView!
    private let status = UILabel()
    private let pages = DemoPagesHandler()
    private let clock = DemoClockHandler()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(pages, forURLScheme: "demo")
        configuration.userContentController.addScriptMessageHandler(clock, contentWorld: .page, name: "clock")
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.translatesAutoresizingMaskIntoConstraints = false

        status.numberOfLines = 0
        status.font = .preferredFont(forTextStyle: .footnote)
        status.textColor = .secondaryLabel
        status.text = "Loading..."
        status.translatesAutoresizingMaskIntoConstraints = false

        let buttons = UIStackView(arrangedSubviews: [
            button("Back") { $0.webView.goBack() },
            button("Forward") { $0.webView.goForward() },
            button("Sum in page") { $0.sumInPage() },
            button("Find \"app\"") { $0.findText() },
        ])
        buttons.distribution = .fillEqually
        buttons.spacing = 8
        buttons.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(buttons)
        view.addSubview(status)
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            buttons.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            buttons.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            buttons.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            status.topAnchor.constraint(equalTo: buttons.bottomAnchor, constant: 8),
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            webView.topAnchor.constraint(equalTo: status.bottomAnchor, constant: 8),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        if let url = URL(string: "demo://home") { webView.load(URLRequest(url: url)) }
    }

    private func button(_ title: String, _ action: @escaping (WebPagesDemoViewController) -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.addAction(UIAction { [weak self] _ in if let self { action(self) } }, for: .touchUpInside)
        return button
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let list = webView.backForwardList
        status.text = "Showing \(webView.url?.absoluteString ?? "?"); "
            + "\(list.backList.count) back, \(list.forwardList.count) forward"
    }

    private func sumInPage() {
        webView.callAsyncJavaScript("return a + b;", arguments: ["a": 20, "b": 22], in: nil, in: .page) { [weak self] result in
            switch result {
            case .success(let value): self?.status.text = "The page added 20 and 22: \(value)"
            case .failure(let error): self?.status.text = "The script failed: \(error.localizedDescription)"
            }
        }
    }

    private func findText() {
        webView.find("app") { [weak self] result in
            self?.status.text = result.matchFound ? "Found \"app\" on the page" : "No \"app\" on this page"
        }
    }
}
