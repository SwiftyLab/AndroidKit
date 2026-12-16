import UIKit

/// Color emoji with text effects: shadows (`NSShadow`) under emoji as under letters, and emoji in text of
/// several colors and opacities. A card with a layer shadow sits underneath, for the renderers to blur. The
/// page scrolls when it doesn't fit, as in landscape.
final class ColorEmojiDemoViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let labels = (0..<4).map { _ in UILabel() }
    private let card = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Color emoji"
        view.backgroundColor = .systemBackground
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)

        card.backgroundColor = .systemYellow
        card.layer.cornerRadius = 20
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.25
        card.layer.shadowRadius = 10
        card.layer.shadowOffset = CGSize(width: 0, height: 4)
        scrollView.addSubview(card)

        let hardShadow = NSShadow()
        hardShadow.shadowColor = UIColor.systemRed
        hardShadow.shadowOffset = CGSize(width: 4, height: 4)
        let softShadow = NSShadow()
        softShadow.shadowColor = UIColor.black.withAlphaComponent(0.5)
        softShadow.shadowOffset = CGSize(width: 0, height: 3)
        softShadow.shadowBlurRadius = 6

        let texts: [NSAttributedString] = [
            NSAttributedString(string: "Shadows 👋🔥🌈", attributes: [
                .font: UIFont.boldSystemFont(ofSize: 30), .foregroundColor: UIColor.label, .shadow: hardShadow,
            ]),
            NSAttributedString(string: "Blurred 🚀❤️😀", attributes: [
                .font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor.label, .shadow: softShadow,
            ]),
            NSAttributedString(string: "Blue text 🎉 keeps emoji colors", attributes: [
                .font: UIFont.systemFont(ofSize: 22), .foregroundColor: UIColor.systemBlue,
            ]),
            NSAttributedString(string: "Half opacity 🌍🍀", attributes: [
                .font: UIFont.systemFont(ofSize: 22), .foregroundColor: UIColor.label.withAlphaComponent(0.5),
            ]),
        ]
        for (label, text) in zip(labels, texts) {
            label.attributedText = text
            label.numberOfLines = 0
            scrollView.addSubview(label)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The scroll view insets its content by the top and bottom of the safe area; the sides are done here.
        scrollView.frame = view.bounds
        let safe = view.safeAreaInsets
        let bounds = CGRect(x: safe.left + 20, y: 24, width: max(0, view.bounds.width - safe.left - safe.right - 40), height: 0)
        var y = bounds.minY
        for label in labels {
            let size = label.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude))
            label.frame = CGRect(x: bounds.minX, y: y, width: bounds.width, height: size.height)
            y = label.frame.maxY + 20
        }
        card.frame = CGRect(x: bounds.minX, y: y + 12, width: bounds.width, height: 120)
        scrollView.contentSize = CGSize(width: view.bounds.width, height: card.frame.maxY + 32)
    }
}
