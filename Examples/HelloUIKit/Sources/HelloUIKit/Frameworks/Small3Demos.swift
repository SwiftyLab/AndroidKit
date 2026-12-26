import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var small3: [FrameworkDemo] {
        [
            FrameworkDemo(title: "SafariServices: web page", subtitle: "SFSafariViewController in the browser's tab, with its delegate",
                          make: { Small3SafariDemoViewController() }),
            FrameworkDemo(title: "SafariServices: prewarming and errors", subtitle: "prewarmConnections(to:) and SFError",
                          make: { Small3PrewarmDemoViewController() }),
            FrameworkDemo(title: "Messages: stickers", subtitle: "MSSticker files in an MSStickerBrowserViewController",
                          make: { Small3StickersDemoViewController() }),
            FrameworkDemo(title: "Messages: conversation", subtitle: "MSConversation's values, critical messaging values",
                          make: { Small3ConversationDemoViewController() }),
            FrameworkDemo(title: "Symbols: effects", subtitle: "Build symbol effects and options, play and compare them",
                          make: { Small3SymbolsDemoViewController() }),
            FrameworkDemo(title: "CoreTelephony: carrier and radio", subtitle: "CTTelephonyNetworkInfo, CTSubscriber, eSIM, live updates",
                          make: { Small3TelephonyDemoViewController() }),
            FrameworkDemo(title: "CoreTelephony: cellular data", subtitle: "CTCellularData's restriction and its notifier",
                          make: { Small3CellularDataDemoViewController() }),
            FrameworkDemo(title: "CoreTelephony: calls", subtitle: "CTCallCenter's current calls and call events",
                          make: { Small3CallCenterDemoViewController() }),
        ]
    }
}

/// A scrolling column of views: the frame of this group's demos.
class Small3StackViewController: UIViewController {
    let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    @discardableResult
    func addLabel(_ text: String, style: UIFont.TextStyle = .body) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: style)
        stack.addArrangedSubview(label)
        return label
    }

    @discardableResult
    func addButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        stack.addArrangedSubview(button)
        return button
    }

    /// A label and switch on one row.
    @discardableResult
    func addSwitch(_ title: String, isOn: Bool = false, changed: @escaping (Bool) -> Void = { _ in }) -> UISwitch {
        let row = UIStackView()
        row.spacing = 8
        let label = UILabel()
        label.text = title
        let toggle = UISwitch()
        toggle.isOn = isOn
        toggle.addAction(UIAction { [weak toggle] _ in changed(toggle?.isOn ?? false) }, for: .valueChanged)
        row.addArrangedSubview(label)
        row.addArrangedSubview(toggle)
        stack.addArrangedSubview(row)
        return toggle
    }
}
