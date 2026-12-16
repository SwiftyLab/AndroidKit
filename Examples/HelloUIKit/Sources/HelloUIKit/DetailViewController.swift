import UIKit

/// A second screen: attributed text and a button that dismisses back with the navigation stack.
final class DetailViewController: UIViewController {
    private let textLabel = UILabel()
    private let backButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Details"
        view.backgroundColor = .secondarySystemBackground

        // Fonts that follow the system font size (the label adjusts them when it changes).
        let metrics = UIFontMetrics(forTextStyle: .body)
        let text = NSMutableAttributedString(string: "Rendered with ", attributes: [
            .font: metrics.scaledFont(for: UIFont.systemFont(ofSize: 20)), .foregroundColor: UIColor.label,
        ])
        text.append(NSAttributedString(string: "FreeType", attributes: [
            .font: metrics.scaledFont(for: UIFont.boldSystemFont(ofSize: 20)), .foregroundColor: UIColor.systemRed,
        ]))
        text.append(NSAttributedString(string: " and shaped with ", attributes: [
            .font: metrics.scaledFont(for: UIFont.systemFont(ofSize: 20)), .foregroundColor: UIColor.label,
        ]))
        text.append(NSAttributedString(string: "HarfBuzz", attributes: [
            .font: metrics.scaledFont(for: UIFont.italicSystemFont(ofSize: 20)), .foregroundColor: UIColor.systemBlue,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]))
        text.append(NSAttributedString(string: ". Multilingual too: नमस्ते, مرحبا, こんにちは, 👋", attributes: [
            .font: metrics.scaledFont(for: UIFont.systemFont(ofSize: 20)), .foregroundColor: UIColor.secondaryLabel,
        ]))
        textLabel.attributedText = text
        textLabel.numberOfLines = 0
        textLabel.adjustsFontForContentSizeCategory = true
        view.addSubview(textLabel)

        backButton.setTitle("Back to start", for: .normal)
        backButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
        backButton.titleLabel?.adjustsFontForContentSizeCategory = true
        backButton.addAction(UIAction { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        }, for: .touchUpInside)
        view.addSubview(backButton)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = view.bounds.inset(by: view.safeAreaInsets).insetBy(dx: 20, dy: 24)
        let size = textLabel.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude))
        textLabel.frame = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: size.height)
        let buttonSize = backButton.intrinsicContentSize
        backButton.frame = CGRect(x: bounds.minX, y: textLabel.frame.maxY + 24, width: buttonSize.width, height: buttonSize.height)
    }
}
