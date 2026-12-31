import UIKit

/// Colors, text and controls shared by the workshop journeys, so their snapshots look like one app.
enum WorkshopStyle {
    static let ink = rgb(0x113C3A)
    static let muted = rgb(0x496864)
    static let mint = rgb(0xD7EBDE)
    static let paper = rgb(0xF6F4EB)
    static let clay = rgb(0xC95432)

    static func rgb(_ value: Int) -> UIColor {
        UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    static func label(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor = ink,
                      lines: Int = 1) -> UILabel {
        let label = UILabel()
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.text = text
        label.numberOfLines = lines
        return label
    }

    /// A rounded chip that shows its selection by filling in.
    static func chip(_ title: String, selected: Bool) -> UIButton {
        let chip = UIButton(type: .custom)
        chip.setTitle(title, for: .normal)
        chip.titleLabel?.font = .boldSystemFont(ofSize: 14)
        chip.layer.cornerRadius = 16
        style(chip, selected: selected)
        return chip
    }

    static func style(_ chip: UIButton, selected: Bool) {
        chip.isSelected = selected
        chip.backgroundColor = selected ? ink : mint
        chip.setTitleColor(selected ? .white : ink, for: .normal)
    }

    /// The wide button at the bottom of a screen or sheet; grey while it can't be used.
    static func primary(_ title: String, enabled: Bool = true) -> UIButton {
        let button = UIButton(type: .custom)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .boldSystemFont(ofSize: 16)
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = 24
        setEnabled(button, enabled)
        return button
    }

    static func setEnabled(_ button: UIButton, _ enabled: Bool) {
        button.isEnabled = enabled
        button.backgroundColor = enabled ? ink : muted
    }
}

/// Every view under `root` of a type, depth first.
func descendants<T: UIView>(of root: UIView, _ type: T.Type) -> [T] {
    var found: [T] = []
    func visit(_ view: UIView) {
        if let match = view as? T { found.append(match) }
        view.subviews.forEach(visit)
    }
    visit(root)
    return found
}

/// Reports each screen once, and the checks that come with it, or the failure.
@MainActor
func screen(_ name: String, _ checks: () throws -> Void = {}) {
    do {
        try checks()
        report("screen \(name)")
    } catch {
        report("FAIL \(error)")
    }
}
