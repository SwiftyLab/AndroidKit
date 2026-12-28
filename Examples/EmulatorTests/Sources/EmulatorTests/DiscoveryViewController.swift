import UIKit

/// A small booking flow on the emulator's 360 × 640 point canvas. Dates, prices and artwork stay
/// local so that a test exercises the same views at any time, in any time zone and without a network.
final class DiscoveryViewController: UIViewController {
    enum Workshop: String, CaseIterable {
        case print = "Printmaking"
        case clay = "Ceramics"

        var title: String { self == .print ? "Block print a coastline" : "Throw a clay cup" }
        var studio: String { self == .print ? "Tide Press" : "Ochre Studio" }
        var price: String { self == .print ? "$28" : "$42" }
        var supplies: String { self == .print ? "Ink, tools and paper included" : "Clay, glaze and firing included" }
    }

    private let ink = color(0x113C3A)
    private let muted = color(0x496864)
    private let mint = color(0xD7EBDE)
    private let times = ["10:00", "14:30", "16:00"]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = color(0xF6F4EB)
        browse()
    }

    private func browse(_ filter: Workshop? = nil) {
        view.subviews.forEach { $0.removeFromSuperview() }
        label("RIVER DISTRICT    /    SAT 18 MAY", in: view, y: 36, size: 12, weight: .bold, color: muted)
        label("Local workshops", in: view, y: 57, size: 30, weight: .bold)
        choices(["All"] + Workshop.allCases.map(\.rawValue), at: 106, selected: filter?.rawValue ?? "All") { [weak self] name in
            self?.browse(Workshop(rawValue: name))
        }

        let results = Workshop.allCases.filter { filter == nil || filter == $0 }
        for (index, workshop) in results.enumerated() {
            let card = UIControl(frame: CGRect(x: 20, y: 163 + CGFloat(index) * 214, width: 320, height: 200))
            card.backgroundColor = .white
            card.layer.cornerRadius = 18
            card.clipsToBounds = true
            card.isAccessibilityElement = true
            card.accessibilityTraits = .button
            card.accessibilityLabel = "\(workshop.title), \(workshop.studio), \(workshop.price)"
            card.addAction(UIAction { [weak self] _ in
                self?.detail(workshop, filter: filter)
            }, for: .touchUpInside)
            view.addSubview(card)
            card.addSubview(UIImageView(image: Self.banner(workshop)))
            label(workshop.title, in: card, y: 132, size: 19, weight: .bold)
            label(workshop.price, in: card, y: 132, size: 18, weight: .bold, alignment: .right)
            label("\(workshop.studio)   /   90 min   /   3 times", in: card, y: 161, size: 14, color: muted)
        }
        report("screen " + (filter?.rawValue.lowercased() ?? "browse"))
    }

    private func detail(_ workshop: Workshop, filter: Workshop?, time: String? = nil) {
        view.subviews.forEach { $0.removeFromSuperview() }
        let back = button("Back to workshops", filled: false) { [weak self] in self?.browse(filter) }
        back.frame = CGRect(x: 20, y: 38, width: 164, height: 40)
        view.addSubview(back)
        let art = UIImageView(image: Self.banner(workshop))
        art.frame.origin = CGPoint(x: 20, y: 96)
        art.layer.cornerRadius = 18
        art.clipsToBounds = true
        view.addSubview(art)
        label(workshop.title, in: view, y: 232, size: 26, weight: .bold)
        label("\(workshop.studio)   /   90 min", in: view, y: 272, size: 16)
        label(workshop.supplies, in: view, y: 300, size: 15, color: muted)
        label("START TIME    /    SAT 18 MAY", in: view, y: 356, size: 12, weight: .bold, color: muted)
        choices(times, at: 390, selected: time) { [weak self] choice in
            self?.detail(workshop, filter: filter, time: choice)
        }
        label("1 place", in: view, y: 474, size: 17)
        label(workshop.price, in: view, y: 474, size: 19, weight: .bold, alignment: .right)
        footer(time.map { "Reserve for \($0)" } ?? "Choose a start time", enabled: time != nil) { [weak self] in
            if let time { self?.confirmation(workshop, time: time) }
        }
        report(time == nil ? "screen detail" : "screen selected")
    }

    private func confirmation(_ workshop: Workshop, time: String) {
        view.subviews.forEach { $0.removeFromSuperview() }
        label("BOOKING CONFIRMED", in: view, y: 56, size: 12, weight: .bold, color: muted, alignment: .center)
        label("You’re on the list!", in: view, y: 84, size: 28, weight: .bold, alignment: .center)
        let ticket = UIView(frame: CGRect(x: 20, y: 150, width: 320, height: 334))
        ticket.backgroundColor = .white
        ticket.layer.cornerRadius = 18
        ticket.clipsToBounds = true
        view.addSubview(ticket)
        ticket.addSubview(UIImageView(image: Self.banner(workshop)))
        label(workshop.title, in: ticket, y: 141, size: 23, weight: .bold)
        label("\(workshop.studio)   /   River District", in: ticket, y: 177, size: 15, color: muted)
        label("Sat 18 May   /   \(time)   /   90 min", in: ticket, y: 211, size: 16, weight: .bold)
        let stub = UIView(frame: CGRect(x: 0, y: 266, width: 320, height: 68))
        stub.backgroundColor = mint
        ticket.addSubview(stub)
        label("1 place", in: stub, y: 21, size: 16)
        label("Pay \(workshop.price) at the studio", in: stub, y: 21, size: 16, weight: .bold, alignment: .right)
        footer("Done") { [weak self] in
            self?.browse()
            #if EMULATOR_COVERAGE
            AppDelegate.readyToExit = true
            #endif
        }
        report("screen confirmed")
    }

    private func label(_ text: String, in parent: UIView, y: CGFloat, size: CGFloat, weight: UIFont.Weight = .regular,
                       color: UIColor? = nil, alignment: NSTextAlignment = .left) {
        let width: CGFloat = parent === view ? 320 : 280
        let label = UILabel(frame: CGRect(x: 20, y: y, width: width, height: size + 10))
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color ?? ink
        label.text = text
        label.textAlignment = alignment
        parent.addSubview(label)
    }

    private func button(_ text: String, filled: Bool, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .custom)
        button.setTitle(text, for: .normal)
        button.setTitleColor(filled ? .white : ink, for: .normal)
        button.titleLabel?.font = .boldSystemFont(ofSize: 15)
        button.backgroundColor = filled ? ink : mint
        button.layer.cornerRadius = 20
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func choices(_ options: [String], at y: CGFloat, selected: String?, action: @escaping (String) -> Void) {
        let row = UIStackView(frame: CGRect(x: 20, y: y, width: 320, height: 40))
        row.distribution = .fillEqually
        row.spacing = 7
        for option in options {
            let choice = button(option, filled: option == selected) { action(option) }
            choice.isSelected = option == selected
            row.addArrangedSubview(choice)
        }
        view.addSubview(row)
    }

    private func footer(_ title: String, enabled: Bool = true, action: @escaping () -> Void) {
        let submit = button(title, filled: true, action: action)
        submit.frame = CGRect(x: 20, y: 524, width: 320, height: 52)
        submit.layer.cornerRadius = 26
        submit.isEnabled = enabled
        if !enabled { submit.backgroundColor = muted }
        view.addSubview(submit)
    }

    // Two original prints, drawn at screen scale and cropped by the card's rounded corners.
    static func banner(_ workshop: Workshop) -> UIImage {
        let ink = color(0x113C3A), mint = color(0xD7EBDE)
        return UIGraphicsImageRenderer(size: CGSize(width: 320, height: 120)).image { context in
            func rect(_ fill: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
                fill.setFill()
                context.fill(CGRect(x: x, y: y, width: w, height: h))
            }
            func oval(_ fill: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
                fill.setFill()
                UIBezierPath(ovalIn: CGRect(x: x, y: y, width: w, height: h)).fill()
            }
            let cream = color(0xFFF0CA)
            let clay = color(0xC95432)
            let gold = color(0xF8B347)
            switch workshop {
            case .print:
                rect(color(0xF9D597), 0, 0, 320, 120)
                oval(clay, 193, 10, 78, 78)
                rect(color(0x4B9E92), 0, 67, 320, 53)
                for i in 0..<5 {
                    let inset = CGFloat(i) * 6
                    rect(cream, 192 + inset, 71 + CGFloat(i) * 8, 80 - inset * 2, 2)
                }
                oval(ink, -110, 36, 250, 108)
                oval(ink, 45, 96, 147, 56)
                oval(ink, 261, 83, 164, 96)
                rect(cream, 75, 24, 19, 48)
                rect(clay, 75, 38, 19, 9)
                rect(ink, 71, 19, 27, 6)
                rect(ink, 82, 8, 5, 12)
            case .clay:
                rect(color(0xF4C4AC), 0, 0, 320, 120)
                oval(gold, -18, -15, 152, 152)
                oval(cream, 166, 18, 180, 180)
                rect(color(0xE29979), 0, 88, 320, 32)
                oval(color(0xA04426), 66, 91, 185, 17)
                oval(clay, 83, 32, 86, 70)
                rect(clay, 106, 14, 40, 32)
                oval(ink, 106, 10, 40, 9)
                for i in 0..<5 { oval(cream, 96 + CGFloat(i) * 13, 61, 8, 8) }
                oval(ink, 213, 59, 34, 32)
                oval(cream, 221, 66, 19, 17)
                let cup = CGRect(x: 155, y: 56, width: 70, height: 47)
                ink.setFill()
                UIBezierPath(roundedRect: cup, cornerRadius: 13).fill()
                rect(ink, 155, 55, 70, 17)
                oval(mint, 155, 49, 70, 12)
                oval(ink, 160, 52, 60, 7)
                rect(gold, 155, 73, 70, 4)
            }
        }
    }
}

private func color(_ rgb: Int) -> UIColor {
    UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
