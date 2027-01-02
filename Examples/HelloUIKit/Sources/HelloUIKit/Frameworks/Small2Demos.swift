import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var small2: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Age range", subtitle: "DeclaredAgeRange: request a range, regulatory features") {
                Small2AgeRangeViewController()
            },
            FrameworkDemo(title: "Age range in SwiftUI", subtitle: "DeclaredAgeRange: the requestAgeRange environment action") {
                small2AgeRangeSwiftUIDemo()
            },
            FrameworkDemo(title: "Compression", subtitle: "Compression: buffer calls, OutputFilter and InputFilter") {
                Small2CompressionViewController()
            },
            FrameworkDemo(title: "Mail and texts", subtitle: "MessageUI: compose an email or a text message") {
                Small2MessageUIViewController()
            },
            FrameworkDemo(title: "Logger and the log store", subtitle: "OSLog: write at each level, read entries back") {
                Small2LogStoreViewController()
            },
            FrameworkDemo(title: "Signposts and locks", subtitle: "os: OSSignposter intervals, OSAllocatedUnfairLock") {
                Small2SignpostViewController()
            },
        ]
    }
}

/// A scrolling column of controls and results, for this group's screens.
class Small2StackViewController: UIViewController {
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
    func addLabel(_ text: String, style: UIFont.TextStyle = .body, color: UIColor = .label) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.textColor = color
        label.numberOfLines = 0
        stack.addArrangedSubview(label)
        return label
    }

    @discardableResult
    func addButton(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        stack.addArrangedSubview(button)
        return button
    }

    @discardableResult
    func addField(_ placeholder: String, text: String = "") -> UITextField {
        let field = UITextField()
        field.borderStyle = .roundedRect
        field.placeholder = placeholder
        field.text = text
        stack.addArrangedSubview(field)
        return field
    }

    func addSeparator() {
        let line = UIView()
        line.backgroundColor = .separator
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        stack.addArrangedSubview(line)
    }
}
