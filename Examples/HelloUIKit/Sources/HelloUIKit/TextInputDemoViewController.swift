import UIKit

/// Text input: a text field with a placeholder and clear button, a secure field and a text view, in a scroll
/// view that ends above the keyboard with `keyboardLayoutGuide`; plus the clipboard and what the system reports (safe-area
/// insets, the keyboard's frame, the screen reader and the content size category).
final class TextInputDemoViewController: UIViewController, UITextFieldDelegate, UITextViewDelegate {
    private let nameField = UITextField()
    private let passwordField = UITextField()
    private let notesView = UITextView()
    private let copyButton = UIButton(type: .system)
    private let pasteButton = UIButton(type: .system)
    private let doneButton = UIButton(type: .system)
    private let announceButton = UIButton(type: .system)
    private let infoLabel = UILabel()
    private var keyboardFrame = CGRect.zero
    private var observers: [NSObjectProtocol] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Text input"
        view.backgroundColor = .systemGroupedBackground

        nameField.borderStyle = .roundedRect
        nameField.placeholder = "Name"
        nameField.clearButtonMode = .whileEditing
        nameField.autocapitalizationType = .words
        nameField.returnKeyType = .next
        nameField.font = .preferredFont(forTextStyle: .body)
        nameField.adjustsFontForContentSizeCategory = true
        nameField.delegate = self
        nameField.addAction(UIAction { [weak self] _ in self?.updateInfo() }, for: .editingChanged)

        passwordField.borderStyle = .roundedRect
        passwordField.placeholder = "Password"
        passwordField.isSecureTextEntry = true
        passwordField.returnKeyType = .done
        passwordField.font = .preferredFont(forTextStyle: .body)
        passwordField.adjustsFontForContentSizeCategory = true
        passwordField.delegate = self

        notesView.font = .preferredFont(forTextStyle: .body)
        notesView.adjustsFontForContentSizeCategory = true
        notesView.text = "Notes: type several lines here. The view wraps text, scrolls to keep the caret in view, "
            + "and shrinks when the keyboard shows."
        notesView.layer.cornerRadius = 8
        notesView.layer.borderWidth = 1
        notesView.layer.borderColor = UIColor.systemGray4.cgColor
        notesView.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
        notesView.delegate = self

        copyButton.setTitle("Copy", for: .normal)
        copyButton.addAction(UIAction { [weak self] _ in
            UIPasteboard.general.string = self?.nameField.text
            self?.updateInfo()
        }, for: .touchUpInside)
        pasteButton.setTitle("Paste", for: .normal)
        pasteButton.addAction(UIAction { [weak self] _ in self?.notesView.paste(nil) }, for: .touchUpInside)
        doneButton.setTitle("Done", for: .normal)
        doneButton.addAction(UIAction { [weak self] _ in self?.view.endEditing(true) }, for: .touchUpInside)
        announceButton.setTitle("Announce", for: .normal)
        announceButton.addAction(UIAction { _ in
            UIAccessibility.post(notification: .announcement, argument: "Hello from UIKit")
        }, for: .touchUpInside)
        let buttons = UIStackView(arrangedSubviews: [copyButton, pasteButton, doneButton, announceButton])
        buttons.distribution = .fillEqually
        for button in [copyButton, pasteButton, doneButton, announceButton] {
            button.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        }

        infoLabel.font = .preferredFont(forTextStyle: .footnote)
        infoLabel.adjustsFontForContentSizeCategory = true
        infoLabel.textColor = .secondaryLabel
        infoLabel.numberOfLines = 0

        let column = UIStackView(arrangedSubviews: [nameField, passwordField, buttons, infoLabel])
        column.axis = .vertical
        column.spacing = 12
        // Everything scrolls, so the focused field or text view can still be brought into view when the
        // keyboard leaves little room, as it does in landscape.
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        for v in [column, notesView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            scrollView.addSubview(v)
        }
        let content = scrollView.contentLayoutGuide, frame = scrollView.frameLayoutGuide
        // The content fills the visible area when it can, which gives the notes the remaining height.
        let fill = content.heightAnchor.constraint(equalTo: frame.heightAnchor)
        fill.priority = .defaultLow
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            // The page ends just above the keyboard, or above the bottom safe area while it's hidden.
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            column.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            column.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 8),
            column.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -8),
            content.widthAnchor.constraint(equalTo: frame.widthAnchor),
            buttons.heightAnchor.constraint(equalToConstant: 44),
            notesView.topAnchor.constraint(equalTo: column.bottomAnchor, constant: 12),
            notesView.leadingAnchor.constraint(equalTo: column.leadingAnchor),
            notesView.trailingAnchor.constraint(equalTo: column.trailingAnchor),
            notesView.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
            notesView.heightAnchor.constraint(greaterThanOrEqualToConstant: 160),
            content.heightAnchor.constraint(greaterThanOrEqualTo: frame.heightAnchor),
            fill,
        ])

        let center = NotificationCenter.default
        let refresh: [NSNotification.Name] = [
            UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidHideNotification,
            UIResponder.keyboardDidChangeFrameNotification, UIAccessibility.voiceOverStatusDidChangeNotification,
            UIContentSizeCategory.didChangeNotification, UIPasteboard.changedNotification,
        ]
        observers = refresh.map { name in
            // UIKit posts these on the main thread.
            center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
                MainActor.assumeIsolated {
                    guard let self else { return }
                    // A hidden keyboard's frame is just below the screen.
                    if let frame { self.keyboardFrame = frame.minY >= UIScreen.main.bounds.maxY ? .zero : frame }
                    self.updateInfo()
                }
            }
        }
        updateInfo()
    }

    // The window's safe area is only known once the view is on screen, and changes on rotation.
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateInfo()
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: UITextFieldDelegate

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === nameField { passwordField.becomeFirstResponder() } else { textField.resignFirstResponder() }
        return true
    }

    // MARK: UITextViewDelegate

    func textViewDidChange(_ textView: UITextView) { updateInfo() }

    // MARK: Info

    private func updateInfo() {
        let s = view.window?.safeAreaInsets ?? view.safeAreaInsets
        func f(_ v: CGFloat) -> String { String(Int(v.rounded())) }
        let lines = [
            "Name: \(nameField.text ?? ""), notes: \((notesView.text ?? "").count) characters",
            "Window safe area: top \(f(s.top)), left \(f(s.left)), bottom \(f(s.bottom)), right \(f(s.right))",
            "Keyboard: " + (keyboardFrame == .zero ? "hidden" : "y \(f(keyboardFrame.minY)), height \(f(keyboardFrame.height))"),
            "Screen reader: \(UIAccessibility.isVoiceOverRunning ? "on" : "off"), reduce motion: \(UIAccessibility.isReduceMotionEnabled ? "on" : "off")",
            "Text size: \(traitCollection.preferredContentSizeCategory.rawValue.replacingOccurrences(of: "UICTContentSizeCategory", with: ""))",
            "Pasteboard changes: \(UIPasteboard.general.changeCount)",
        ]
        let text = lines.joined(separator: "\n")
        guard infoLabel.text != text else { return }
        infoLabel.text = text
    }
}
