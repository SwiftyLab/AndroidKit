import UIKit

/// Auto Layout and UIStackView: a header stack of labels and a row of buttons pinned to the safe area,
/// a card centred in the space below it whose size follows the screen (it fits portrait and landscape),
/// and a footer of labels aligned on their first baselines. The buttons change constraint constants and
/// hide a stack view's arranged view, animating the new layout.
final class AutoLayoutDemoViewController: UIViewController {
    private let header = UIStackView()
    private let detailLabel = UILabel()
    private let card = UIView()
    private let space = UILayoutGuide()
    private let sizeLabel = UILabel()
    private var cardWidth: NSLayoutConstraint!
    private var widthFraction: CGFloat = 0.7

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Auto Layout"
        view.backgroundColor = .systemBackground

        // Header: a vertical stack of labels and a row of equal-width buttons.
        let titleLabel = UILabel()
        titleLabel.text = "Constraints and stack views"
        titleLabel.font = .boldSystemFont(ofSize: 24)
        titleLabel.numberOfLines = 0
        detailLabel.text = "The card stays centred below this header and keeps a 3:2 shape as the screen rotates."
        detailLabel.font = .systemFont(ofSize: 15)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0

        let buttons = UIStackView(arrangedSubviews: [
            makeButton("Narrower") { [weak self] in self?.resizeCard(by: -0.15) },
            makeButton("Wider") { [weak self] in self?.resizeCard(by: 0.15) },
            makeButton("Details") { [weak self] in self?.toggleDetails() },
        ])
        buttons.distribution = .fillEqually
        buttons.spacing = 12

        header.axis = .vertical
        header.spacing = 8
        for v in [titleLabel, detailLabel, buttons] { header.addArrangedSubview(v) }
        header.setCustomSpacing(16, after: detailLabel)
        header.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)

        // Footer: labels of different sizes sharing a baseline.
        let footer = UIStackView(arrangedSubviews: [
            makeLabel("Baseline", size: 28, color: .systemBlue),
            makeLabel("aligned", size: 15, color: .label),
            makeLabel("labels", size: 20, color: .systemPink),
        ])
        footer.alignment = .firstBaseline
        footer.spacing = 8
        footer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(footer)

        // The card: centred in a layout guide between the header and the footer.
        view.addLayoutGuide(space)
        card.backgroundColor = .systemIndigo
        card.layer.cornerRadius = 20
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        let cardTitle = makeLabel("Centred card", size: 22, color: .white)
        sizeLabel.font = .systemFont(ofSize: 15)
        sizeLabel.textColor = .white
        let cardStack = UIStackView(arrangedSubviews: [cardTitle, sizeLabel])
        cardStack.axis = .vertical
        cardStack.alignment = .center
        cardStack.spacing = 4
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardStack)

        let safe = view.safeAreaLayoutGuide
        let margins = view.layoutMarginsGuide
        // Below the labels' compression resistance (750), so the card gives way when space is short.
        cardWidth = card.widthAnchor.constraint(equalTo: space.widthAnchor, multiplier: widthFraction)
        cardWidth.priority = UILayoutPriority(500)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 16),
            header.leadingAnchor.constraint(equalTo: margins.leadingAnchor, constant: 8),
            header.trailingAnchor.constraint(equalTo: margins.trailingAnchor, constant: -8),

            footer.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            footer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -16),

            space.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 16),
            space.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -16),
            space.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            space.trailingAnchor.constraint(equalTo: margins.trailingAnchor),

            card.centerXAnchor.constraint(equalTo: space.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: space.centerYAnchor),
            card.heightAnchor.constraint(equalTo: card.widthAnchor, multiplier: 2.0 / 3.0),
            card.widthAnchor.constraint(lessThanOrEqualTo: space.widthAnchor),
            card.heightAnchor.constraint(lessThanOrEqualTo: space.heightAnchor),
            cardWidth,

            cardStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            cardStack.centerYAnchor.constraint(equalTo: card.centerYAnchor),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let text = "\(Int(card.bounds.width.rounded())) × \(Int(card.bounds.height.rounded())) pt"
        if sizeLabel.text != text { sizeLabel.text = text }
    }

    private func resizeCard(by delta: CGFloat) {
        widthFraction = min(1, max(0.25, widthFraction + delta))
        // A multiplier can't change, so swap the constraint for one with the new fraction.
        cardWidth.isActive = false
        cardWidth = card.widthAnchor.constraint(equalTo: space.widthAnchor, multiplier: widthFraction)
        cardWidth.priority = UILayoutPriority(500)
        cardWidth.isActive = true
        UIView.animate(withDuration: 0.3) { self.view.layoutIfNeeded() }
    }

    private func toggleDetails() {
        detailLabel.isHidden.toggle()
        UIView.animate(withDuration: 0.3) { self.view.layoutIfNeeded() }
    }

    private func makeLabel(_ text: String, size: CGFloat, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size, weight: .semibold)
        label.textColor = color
        return label
    }

    private func makeButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        button.backgroundColor = .systemGray5
        button.layer.cornerRadius = 10
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }
}
