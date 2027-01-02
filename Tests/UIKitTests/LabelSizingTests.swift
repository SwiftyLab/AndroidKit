import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// Insets its text to leave room for a leading icon, the usual way: a wider text rect and an inset drawing rect.
@MainActor private final class PaddedLabel: UILabel {
    static let inset: CGFloat = 36
    let pad = UIEdgeInsets(top: 0, left: PaddedLabel.inset, bottom: 0, right: 0)
    var asked: [CGRect] = []
    var drawnIn: [CGRect] = []
    override func textRect(forBounds b: CGRect, limitedToNumberOfLines n: Int) -> CGRect {
        asked.append(b)
        return super.textRect(forBounds: b.inset(by: pad), limitedToNumberOfLines: n)
            .inset(by: UIEdgeInsets(top: 0, left: -PaddedLabel.inset, bottom: 0, right: 0))
    }
    override func drawText(in r: CGRect) {
        drawnIn.append(r)
        super.drawText(in: r.inset(by: pad))
    }
}

/// A card: a two-line title over a three-line body, in a vertical stack.
@MainActor private final class CardCell: UICollectionViewCell {
    let title = UILabel(), body = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        title.numberOfLines = 2
        body.numberOfLines = 3
        title.font = .boldSystemFont(ofSize: 17)
        body.font = .systemFont(ofSize: 15)
        let stack = UIStackView(arrangedSubviews: [title, body])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            contentView.widthAnchor.constraint(equalToConstant: 330),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

@MainActor private final class CardSource: NSObject, UICollectionViewDataSource {
    func collectionView(_ c: UICollectionView, numberOfItemsInSection s: Int) -> Int { 1 }
    func collectionView(_ c: UICollectionView, cellForItemAt i: IndexPath) -> UICollectionViewCell {
        let cell = c.dequeueReusableCell(withReuseIdentifier: "card", for: i) as! CardCell
        cell.title.text = "Title of the card"
        cell.body.text = longBody
        return cell
    }
}

/// A wrapping label over a button, in a table cell.
@MainActor private final class SummaryCell: UITableViewCell {
    let label = UILabel(), button = UIButton(type: .system)
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        label.numberOfLines = 0
        button.setTitle("Read more", for: .normal)
        let stack = UIStackView(arrangedSubviews: [label, button])
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

@MainActor private final class SummarySource: NSObject, UITableViewDataSource {
    var text = "Short"
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { 1 }
    func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        let cell = t.dequeueReusableCell(withIdentifier: "summary", for: i) as! SummaryCell
        cell.label.text = text
        return cell
    }
}

private let longBody = "A long body text that keeps going and going so that it needs far more than three lines of text at this width, which means the label has to truncate the last line with an ellipsis at the end of it."
private let summaryText = "This is a summary of what people said, long enough to wrap onto several lines in the cell so the label needs more than one line of height."

/// The lines a label draws in its bounds, as `drawText(in:)` lays them out.
@MainActor private func drawnBlock(_ label: UILabel) -> _TextBlock { label._drawnBlock(in: label.bounds) }

extension SharedStateTests {
@MainActor @Suite(.serialized) struct LabelSizingTests {
    // MARK: textRect(forBounds:limitedToNumberOfLines:)

    /// `attributedText` is a copying property on iOS: changing the string afterwards leaves the label as it was.
    @Test func aLabelKeepsACopyOfItsAttributedText() {
        let label = UILabel()
        let text = NSMutableAttributedString(string: "Draft", attributes: [.font: UIFont.systemFont(ofSize: 14)])
        label.attributedText = text
        let size = label.intrinsicContentSize
        text.append(NSAttributedString(string: " and a much longer ending"))
        text.addAttribute(.foregroundColor, value: UIColor.red, range: NSRange(location: 0, length: 5))
        #expect(label.text == "Draft" && label.attributedText?.string == "Draft")
        #expect(label.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
        #expect(label.intrinsicContentSize == size)
    }

    /// As on iOS, attributed text gives the label the font and color at its start, which code that builds the
    /// next attributed text from `label.font` relies on.
    @Test func attributedTextSetsTheLabelsFontAndColor() {
        let label = UILabel()
        let font = UIFont.systemFont(ofSize: 18, weight: .bold)
        label.attributedText = NSAttributedString(string: "Title", attributes: [.font: font, .foregroundColor: UIColor.red])
        #expect(label.font == font && label.textColor == .red)
        // Text without those attributes leaves them as they were.
        label.attributedText = NSAttributedString(string: "Plain")
        #expect(label.font == font && label.textColor == .red)
        // And setting them applies them throughout the attributed text.
        label.attributedText = NSAttributedString(string: "Mixed", attributes: [.font: font, .kern: 1])
        let other = UIFont.systemFont(ofSize: 12)
        label.font = other
        label.textColor = .blue
        let attributes = label.attributedText!.attributes(at: 4, effectiveRange: nil)
        #expect(attributes[.font] as? UIFont == other && attributes[.foregroundColor] as? UIColor == .blue)
        #expect(attributes[.kern] as? Int == 1)
    }

    @Test func sizingGoesThroughTextRect() {
        useTestFonts()
        let plain = UILabel(), padded = PaddedLabel()
        plain.text = "Description"
        padded.text = "Description"
        let natural = plain.intrinsicContentSize
        #expect(natural.width > 0)
        // As on iOS, the intrinsic size is the text rect for unbounded bounds (FLT_MAX, as iOS passes).
        #expect(padded.intrinsicContentSize == CGSize(width: natural.width + PaddedLabel.inset, height: natural.height))
        let unbounded = CGFloat(Float.greatestFiniteMagnitude)
        #expect(padded.asked.last == CGRect(x: 0, y: 0, width: unbounded, height: unbounded))
        // A single line fits any width: iOS measures it unbounded too, so it isn't clipped to the asked width.
        #expect(padded.sizeThatFits(CGSize(width: 100, height: 100)) == CGSize(width: natural.width + PaddedLabel.inset, height: natural.height))
        #expect(plain.sizeThatFits(CGSize(width: 100, height: 100)) == natural)
        // Multi-line: the asked width bounds the text rect, the height is unbounded.
        padded.numberOfLines = 0
        _ = padded.sizeThatFits(CGSize(width: 100, height: 100))
        #expect(padded.asked.last == CGRect(x: 0, y: 0, width: 100, height: unbounded))
        padded.preferredMaxLayoutWidth = 80
        _ = padded.intrinsicContentSize
        #expect(padded.asked.last == CGRect(x: 0, y: 0, width: 80, height: unbounded))
    }

    @Test func autoLayoutSizesASubclassThroughItsTextRect() {
        useTestFonts()
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        let padded = PaddedLabel(), plain = UILabel()
        padded.text = "Description"
        plain.text = "Description"
        for (i, label) in [padded, plain].enumerated() {
            label.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(label)
            label.leadingAnchor.constraint(equalTo: root.leadingAnchor).isActive = true
            label.topAnchor.constraint(equalTo: root.topAnchor, constant: CGFloat(i) * 40).isActive = true
        }
        root.layoutIfNeeded()
        #expect(padded.frame.width == plain.frame.width + PaddedLabel.inset)
        #expect(padded.frame.height == plain.frame.height)
        // It draws in its bounds; its override insets them, and the text fits what's left untruncated.
        _ = UIGraphicsImageRenderer(bounds: padded.bounds).image { _ in padded.draw(padded.bounds) }
        #expect(padded.drawnIn.last == padded.bounds)
        #expect(!padded._drawnBlock(in: padded.bounds.inset(by: padded.pad)).isTruncated)
    }

    /// A wrapping subclass gets the height of the lines it draws in its inset rect, so its text isn't cut off.
    @Test func aWrappingSubclassIsAsTallAsItsInsetText() {
        useTestFonts()
        guard hasTestFonts() else { return }
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        let padded = PaddedLabel()
        padded.numberOfLines = 0
        padded.text = longBody
        padded.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(padded)
        NSLayoutConstraint.activate([
            padded.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            padded.topAnchor.constraint(equalTo: root.topAnchor),
            padded.widthAnchor.constraint(equalToConstant: 200),
        ])
        root.layoutIfNeeded()
        let plain = UILabel()
        plain.numberOfLines = 0
        plain.text = longBody
        let inner = plain.sizeThatFits(CGSize(width: 200 - PaddedLabel.inset, height: 0)).height
        #expect(inner > plain.sizeThatFits(CGSize(width: 200, height: 0)).height)
        #expect(padded.frame.height == inner)
        #expect(!padded._drawnBlock(in: padded.bounds.inset(by: padded.pad)).isTruncated)
    }

    @Test func anEmptySubclassIsAsWideAsItsInset() {
        useTestFonts()
        let padded = PaddedLabel()
        #expect(padded.intrinsicContentSize == CGSize(width: PaddedLabel.inset, height: 0))
    }

    // MARK: Lines that fit the bounds

    @Test func aShortLabelDrawsTheLinesThatFitAndTruncatesTheLast() {
        useTestFonts()
        guard hasTestFonts() else { return }
        let label = UILabel(frame: CGRect(x: 0, y: 0, width: 306, height: 0))
        label.numberOfLines = 3
        label.font = .systemFont(ofSize: 15)
        label.text = longBody
        let line = label.font.lineHeight
        // As on iOS: one line fits 25 pt and two fit 40, each ending in an ellipsis.
        label.frame.size.height = ceil(line) + 6
        var block = drawnBlock(label)
        #expect(block.lineCount == 1)
        #expect(block.isTruncated)
        label.frame.size.height = ceil(line * 2) + 4
        block = drawnBlock(label)
        #expect(block.lineCount == 2)
        #expect(block.isTruncated)
        // Room for all three: three lines, the last truncated.
        label.frame.size.height = label.sizeThatFits(CGSize(width: 306, height: 20)).height
        block = drawnBlock(label)
        #expect(block.lineCount == 3)
        #expect(block.isTruncated)
        // The text rect for short bounds is as tall as the bounds, centred on the text as on iOS.
        let full = label.sizeThatFits(CGSize(width: 306, height: 0)).height
        let short = label.textRect(forBounds: CGRect(x: 0, y: 0, width: 306, height: 25), limitedToNumberOfLines: 3)
        #expect(short.height == 25)
        #expect(abs(short.minY - (25 - full) / 2) <= 0.5)
    }

    /// Attributed text whose paragraph style truncates (and fixes the line height), in a three-line label: as on
    /// iOS the label still wraps, to three 20 pt lines (six with no limit), and truncates the third.
    @Test func attributedTextWithATruncatingParagraphStyleWrapsToTheLabelsLines() {
        useTestFonts()
        guard hasTestFonts() else { return }
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = 20
        style.maximumLineHeight = 20
        style.lineBreakMode = .byTruncatingTail
        let text = NSAttributedString(string: longBody, attributes: [.paragraphStyle: style, .font: UIFont.systemFont(ofSize: 14)])
        let label = UILabel()
        label.numberOfLines = 3
        label.attributedText = text
        #expect(label.intrinsicContentSize.height == 20)
        let fits = label.sizeThatFits(CGSize(width: 245, height: 1000))
        #expect(fits.height == 60)
        #expect(fits.width <= 245 && fits.width > 200)
        label.frame = CGRect(x: 0, y: 0, width: 245, height: 60)
        let block = drawnBlock(label)
        #expect(block.lineCount == 3)
        #expect(block.isTruncated)
        label.numberOfLines = 0
        let all = label.sizeThatFits(CGSize(width: 245, height: 1000)).height
        #expect(all > 60 && all.truncatingRemainder(dividingBy: 20) == 0)
    }

    // MARK: Self-sizing cells

    @Test func aSelfSizingCardFitsThreeBodyLines() {
        useTestFonts()
        guard hasTestFonts() else { return }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.isHidden = false
        let flow = UICollectionViewFlowLayout()
        flow.estimatedItemSize = UICollectionViewFlowLayout.automaticSize
        let cv = UICollectionView(frame: CGRect(x: 0, y: 0, width: 390, height: 380), collectionViewLayout: flow)
        cv.register(CardCell.self, forCellWithReuseIdentifier: "card")
        let source = CardSource()
        cv.dataSource = source
        window.addSubview(cv)
        window.layoutIfNeeded()
        cv.layoutIfNeeded()
        let cell = try! #require(cv.cellForItem(at: IndexPath(item: 0, section: 0)) as? CardCell)
        cell.layoutIfNeeded()
        // The heights of one title line and three body lines, at the body's width.
        let title = cell.title.sizeThatFits(CGSize(width: 306, height: 0)).height
        let body = cell.body.sizeThatFits(CGSize(width: 306, height: 0)).height
        #expect(body > cell.body.intrinsicContentSize.height * 2.5)
        // iOS: 330 × (12 + 20.33 + 4 + 54 + 12), the body 306 wide and three lines tall.
        #expect(cell.frame.width == 330)
        #expect(abs(cell.body.frame.width - 306) < 0.5)
        #expect(abs(cell.body.frame.height - body) <= 1)
        #expect(abs(cell.title.frame.height - title) <= 1)
        #expect(abs(cell.frame.height - (12 + cell.title.frame.height + 4 + cell.body.frame.height + 12)) <= 1)
        let block = drawnBlock(cell.body)
        #expect(block.lineCount == 3)
        #expect(block.isTruncated)
    }

    @Test func aWrappingLabelInATableCellStaysAboveTheButton() {
        useTestFonts()
        guard hasTestFonts() else { return }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.isHidden = false
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        table.register(SummaryCell.self, forCellReuseIdentifier: "summary")
        let source = SummarySource()
        table.dataSource = source
        window.addSubview(table)
        window.layoutIfNeeded()
        source.text = summaryText
        table.reloadData()
        window.layoutIfNeeded()
        let cell = try! #require(table.cellForRow(at: IndexPath(row: 0, section: 0)) as? SummaryCell)
        cell.layoutIfNeeded()
        let needed = cell.label.sizeThatFits(CGSize(width: cell.label.bounds.width, height: 0)).height
        #expect(cell.label.frame.height >= needed - 0.5)
        #expect(drawnBlock(cell.label).lineCount > 1)
        #expect(!drawnBlock(cell.label).isTruncated)
        let label = cell.label.convert(cell.label.bounds, to: cell.contentView)
        let button = cell.button.convert(cell.button.bounds, to: cell.contentView)
        #expect(label.maxY <= button.minY + 0.5)
        #expect(button.height > 0)
        // Text that changes in place relays the cell out too.
        cell.label.text = summaryText + " " + summaryText
        cell.layoutIfNeeded()
        let taller = cell.label.sizeThatFits(CGSize(width: cell.label.bounds.width, height: 0)).height
        #expect(taller > needed)
    }

    // MARK: Buttons

    @Test func aBorderedButtonTitleIsNotClippedInATallerButton() {
        useTestFonts()
        guard hasTestFonts() else { return }
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        var config = UIButton.Configuration.bordered()
        config.title = "Ask a question"
        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(button)
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: root.topAnchor, constant: 100),
            button.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            button.heightAnchor.constraint(equalToConstant: 48),
        ])
        root.layoutIfNeeded()
        button.layoutIfNeeded()
        let title = try! #require(button.titleLabel)
        let natural = title.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        // iOS: the button is as wide as it asks, 48 tall, the title (111.67 × 20.33) centred in it, uncut.
        #expect(button.frame.height == 48)
        #expect(button.frame.width == button.intrinsicContentSize.width)
        #expect(title.frame.width >= natural.width - 0.5)
        #expect(title.frame.height >= natural.height - 0.5)
        #expect(abs(title.frame.midY - 24) <= 1)
        #expect(button.bounds.contains(title.frame))
        let block = drawnBlock(title)
        #expect(block.lineCount == 1)
        #expect(!block.isTruncated)
    }

    /// A configured button whose title comes from `setTitle(_:for:)` and whose font comes from the
    /// configuration's text attributes transformer, sized by an override of `intrinsicContentSize` that keeps
    /// the width and fixes the height: the title fits in what it draws in.
    @Test(arguments: [false, true])
    func aTransformedTitleFontIsMeasuredWithThatFont(legacyTitle: Bool) {
        useTestFonts()
        guard hasTestFonts() else { return }
        final class FixedHeightButton: UIButton {
            override var intrinsicContentSize: CGSize {
                var size = super.intrinsicContentSize
                size.height = 48
                return size
            }
        }
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        let button = FixedHeightButton(type: .custom)
        let font = UIFont.systemFont(ofSize: 20, weight: .semibold)
        if legacyTitle { button.setTitle("Ask a question", for: .normal) }
        var config = UIButton.Configuration.bordered()
        if !legacyTitle { config.title = "Ask a question" }
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = font
            return outgoing
        }
        button.configuration = config
        button.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(button)
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: root.topAnchor, constant: 100),
            button.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
        ])
        root.layoutIfNeeded()
        button.layoutIfNeeded()
        let title = try! #require(button.titleLabel)
        #expect(title.font == font || title.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont == font)
        let probe = UILabel()
        probe.font = font
        probe.text = "Ask a question"
        let natural = probe.intrinsicContentSize
        #expect(button.frame.height == 48)
        #expect(title.frame.width >= natural.width - 0.5)
        #expect(title.frame.height >= natural.height - 0.5)
        #expect(button.bounds.contains(title.frame))
        #expect(!drawnBlock(title).isTruncated)
    }
}
}
