import UIKit

/// TextKit 1: text flowing around an exclusion path, an inline image and an inline view (a switch hosted by
/// a view provider), a bulleted list and a two-column table, tab stops, links (one set, one found by the
/// data detectors), and a string drawn smaller with `NSStringDrawingContext` to fit its box.
final class TextKitDemoViewController: UIViewController, UITextViewDelegate {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let linkStatus = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "TextKit"
        view.backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
        ])

        addSection("Exclusion path", exclusionDemo())
        addSection("Attachments", attachmentDemo())
        addSection("List and table", listAndTableDemo())
        addSection("Tab stops", tabDemo())
        addSection("Links", linkDemo())
        linkStatus.font = .preferredFont(forTextStyle: .footnote)
        linkStatus.textColor = .secondaryLabel
        linkStatus.text = "Tap a link."
        stack.addArrangedSubview(linkStatus)
        addSection("NSStringDrawingContext", ScaledTextView())
    }

    private func addSection(_ title: String, _ content: UIView) {
        let label = UILabel()
        label.text = title.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = title
        label.accessibilityTraits = .header
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .secondaryLabel
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(content)
    }

    private func textView(editable: Bool = false) -> UITextView {
        let tv = UITextView()
        tv.isScrollEnabled = false
        tv.isEditable = editable
        tv.font = .systemFont(ofSize: 16)
        tv.layer.cornerRadius = 8
        tv.textContainerInset = UIEdgeInsets(top: 8, left: 6, bottom: 8, right: 6)
        return tv
    }

    // MARK: Sections

    /// An editable text view whose text flows around a square in its top-left corner.
    private func exclusionDemo() -> UIView {
        let tv = textView(editable: true)
        tv.text = "This text flows around the orange square: the text container has an exclusion path where the "
            + "square sits, so the lines beside it start after it. Type here to see the text reflow around it as it grows."
        let square = UIView(frame: CGRect(x: 6, y: 8, width: 70, height: 70))
        square.backgroundColor = .systemOrange
        square.layer.cornerRadius = 6
        tv.addSubview(square)
        tv.textContainer.exclusionPaths = [UIBezierPath(rect: CGRect(x: 0, y: 0, width: 78, height: 74))]
        return tv
    }

    /// An inline image (drawn by the layout manager) and an inline switch (a view the text view hosts).
    private func attachmentDemo() -> UIView {
        let tv = textView()
        let text = NSMutableAttributedString(string: "An image ", attributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.label])
        let image = UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { ctx in
            UIColor.systemPurple.setFill()
            UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: 20, height: 20)).fill()
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: 7, y: 7, width: 8, height: 8)).fill()
        }
        let imageAttachment = NSTextAttachment(image: image)
        imageAttachment.bounds = CGRect(x: 0, y: -4, width: 22, height: 22)
        text.append(NSAttributedString(attachment: imageAttachment))
        text.append(NSAttributedString(string: " sits in the line, and so does a live switch ",
                                       attributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.label]))
        text.append(NSAttributedString(attachment: SwitchAttachment()))
        text.append(NSAttributedString(string: " that you can toggle.", attributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.label]))
        tv.attributedText = text
        return tv
    }

    private func listAndTableDemo() -> UIView {
        let tv = textView()
        let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.label]
        let text = NSMutableAttributedString(string: "")
        let bullets = NSMutableParagraphStyle()
        bullets.textLists = [NSTextList(markerFormat: .disc, options: 0)]
        let numbers = NSMutableParagraphStyle()
        numbers.textLists = [NSTextList(markerFormat: .decimal, options: 0)]
        for item in ["Glyphs from the text storage", "Lines in the text container"] {
            text.append(NSAttributedString(string: item + "\n", attributes: body.merging([.paragraphStyle: bullets]) { $1 }))
        }
        for item in ["Measure", "Draw"] {
            text.append(NSAttributedString(string: item + "\n", attributes: body.merging([.paragraphStyle: numbers]) { $1 }))
        }
        let table = NSTextTable()
        table.numberOfColumns = 2
        let rows = [("Class", "Role"), ("NSTextStorage", "Text"), ("NSLayoutManager", "Layout")]
        for (row, cells) in rows.enumerated() {
            for (column, cell) in [cells.0, cells.1].enumerated() {
                let block = NSTextTableBlock(table: table, startingRow: row, rowSpan: 1, startingColumn: column, columnSpan: 1)
                block.setWidth(1, type: .absolute, for: .border)
                block.setBorderColor(.systemGray3)
                block.setWidth(4, type: .absolute, for: .padding)
                if row == 0 { block.backgroundColor = .systemGray5 }
                let style = NSMutableParagraphStyle()
                style.textBlocks = [block]
                let font = row == 0 ? UIFont.boldSystemFont(ofSize: 15) : UIFont.systemFont(ofSize: 15)
                let last = row == rows.count - 1 && column == 1
                text.append(NSAttributedString(string: cell + (last ? "" : "\n"),
                                               attributes: [.font: font, .foregroundColor: UIColor.label, .paragraphStyle: style]))
            }
        }
        tv.attributedText = text
        return tv
    }

    private func tabDemo() -> UIView {
        let label = UILabel()
        label.numberOfLines = 0
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .left, location: 110), NSTextTab(textAlignment: .right, location: 250)]
        let rows = ["Item\tQty\tPrice", "Apples\t3\t1.20", "Pears\t12\t14.75"]
        label.attributedText = NSAttributedString(string: rows.joined(separator: "\n"),
                                                  attributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .regular),
                                                               .paragraphStyle: style])
        label.backgroundColor = .systemBackground
        return label
    }

    private func linkDemo() -> UIView {
        let tv = textView()
        tv.dataDetectorTypes = [.link, .phoneNumber]
        tv.delegate = self
        let text = NSMutableAttributedString(string: "Read the Swift book, visit www.swift.org, or call +1 555 010 9999.",
                                             attributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.label])
        text.addAttribute(.link, value: URL(string: "https://docs.swift.org/swift-book/")!, range: NSRange(location: 9, length: 10))
        tv.attributedText = text
        tv.linkTextAttributes = [.foregroundColor: UIColor.systemBlue, .underlineStyle: NSUnderlineStyle.single.rawValue]
        return tv
    }

    func textView(_ textView: UITextView, shouldInteractWith URL: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
        linkStatus.text = "Tapped \(URL.absoluteString)"
        return false
    }
}

/// An attachment shown as a switch, which the text view hosts in the line.
private final class SwitchAttachment: NSTextAttachment {
    override func viewProvider(for parentView: UIView?, location: any NSTextLocation, textContainer: NSTextContainer?) -> NSTextAttachmentViewProvider? {
        let provider = SwitchProvider(textAttachment: self, parentView: parentView, textLayoutManager: nil, location: location)
        provider.tracksTextAttachmentViewBounds = true
        return provider
    }
}

private final class SwitchProvider: NSTextAttachmentViewProvider {
    override func loadView() {
        MainActor.assumeIsolated {
            let toggle = UISwitch()
            toggle.isOn = true
            toggle.sizeToFit()
            view = toggle
        }
    }
}

/// Draws a long title into a small box with `NSStringDrawingContext`, which scales it down to fit.
private final class ScaledTextView: UIView {
    private let text = NSAttributedString(string: "A title too long for its box shrinks to fit",
                                          attributes: [.font: UIFont.boldSystemFont(ofSize: 22), .foregroundColor: UIColor.label])
    private var scale: CGFloat = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemBackground
        layer.cornerRadius = 8
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 64) }

    override func draw(_ rect: CGRect) {
        let box = bounds.insetBy(dx: 8, dy: 6)
        let context = NSStringDrawingContext()
        context.minimumScaleFactor = 0.4
        text.draw(with: CGRect(x: box.minX, y: box.minY, width: box.width, height: 30), options: [.usesLineFragmentOrigin], context: context)
        let note = String(format: "Drawn at %.0f%% of its size", context.actualScaleFactor * 100)
        NSAttributedString(string: note, attributes: [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.secondaryLabel])
            .draw(at: CGPoint(x: box.minX, y: box.minY + 34))
    }
}
