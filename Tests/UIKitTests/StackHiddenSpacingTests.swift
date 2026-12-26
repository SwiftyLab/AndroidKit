import Testing
@testable import UIKit

extension SharedStateTests {
/// Where a vertical stack puts hidden arranged views, and the room they leave: the numbers are iOS's.
@MainActor @Suite struct StackHiddenSpacingTests {
    /// A vertical stack with spacing 8 of views 20, 30, 40 (and 50) tall, pinned at the top of a root, with
    /// `hidden` hidden before the first layout. Returns each view's minY and height, and the stack's height.
    private func layout(_ hidden: [Int], count: Int = 3, hideAfterLayout: Bool = false) -> ([CGFloat], [CGFloat], CGFloat) {
        let root = autoLayoutRoot(300, 600)
        let views = (0..<count).map { IntrinsicView(100, CGFloat(20 + 10 * $0)) }
        if !hideAfterLayout { for i in hidden { views[i].isHidden = true } }
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
                                     stack.leadingAnchor.constraint(equalTo: root.leadingAnchor)])
        root.layoutIfNeeded()
        if hideAfterLayout {
            for i in hidden { views[i].isHidden = true }
            root.layoutIfNeeded()
        }
        return (views.map(\.frame.minY), views.map(\.frame.height), stack.frame.height)
    }

    @Test func hiddenMiddleViewLeavesOneSpacing() {
        for after in [false, true] {
            let (y, h, height) = layout([1], hideAfterLayout: after)
            #expect(y == [0, 24, 28])
            #expect(h == [20, 0, 40])
            // The gap between the visible views is the spacing, once.
            #expect(y[2] - (y[0] + h[0]) == 8)
            #expect(height == 68)
        }
    }

    @Test func hidingKeepsTheArrangementsOtherConstraints() {
        let root = autoLayoutRoot(300, 600)
        let views = [IntrinsicView(100, 20), IntrinsicView(100, 30), IntrinsicView(100, 40)]
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: root.topAnchor), stack.leadingAnchor.constraint(equalTo: root.leadingAnchor)])
        root.layoutIfNeeded()
        let before = stack.constraints.filter { $0.firstItem === views[0] && $0.identifier == "UISV-alignment" }
        #expect(!before.isEmpty)
        // Arranging again with nothing changed solves nothing.
        let passes = _LayoutEngine.fullPasses
        stack.spacing = 9
        stack.spacing = 8
        root.layoutIfNeeded()
        #expect(_LayoutEngine.fullPasses == passes)
        views[1].isHidden = true
        root.layoutIfNeeded()
        #expect(views[2].frame.minY == 28)
        let after = stack.constraints.filter { $0.firstItem === views[0] && $0.identifier == "UISV-alignment" }
        #expect(after.count == before.count && zip(after, before).allSatisfy { $0 === $1 })
        views[1].isHidden = false
        root.layoutIfNeeded()
        #expect(views[1].frame.minY == 28 && views[2].frame.minY == 66 && stack.frame.height == 106)
    }

    @Test func hiddenEndsTakeNoRoom() {
        var (y, h, height) = layout([2])
        #expect(y == [0, 28, 58] && h == [20, 30, 0] && height == 58)
        (y, h, height) = layout([0])
        #expect(y == [0, 0, 38] && h == [0, 30, 40] && height == 78)
        (y, h, height) = layout([1, 2])
        #expect(y == [0, 20, 20] && h == [20, 0, 0] && height == 20)
        (y, h, height) = layout([1, 2], count: 4)
        #expect(y == [0, 24, 24, 28] && h == [20, 0, 0, 50] && height == 78)
        (y, h, height) = layout([0, 1, 2])
        #expect(y == [0, 0, 0] && h == [0, 0, 0] && height == 0)
    }

    /// A self-sizing cell like a section header: a stack (spacing 8) of a wrapping title and a description that
    /// is hidden unless there is one, 32 below the top and 16 above the bottom.
    @Test func headerCellWithHiddenDescriptionFitsItsTitle() {
        useTestFonts()
        func fit(description: Bool, lineHeight: CGFloat?) -> (fit: CGFloat, title: CGRect, titleHeight: CGFloat, detail: CGRect) {
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.frame = CGRect(x: 0, y: 0, width: 402, height: 150)
            let stack = UIStackView()
            stack.axis = .vertical
            stack.spacing = 8
            stack.translatesAutoresizingMaskIntoConstraints = false
            stack.setContentHuggingPriority(.required, for: .vertical)
            stack.setContentCompressionResistancePriority(.required, for: .vertical)
            let title = UILabel(), detail = UILabel()
            title.numberOfLines = 0
            title.font = .systemFont(ofSize: 18)
            title.setContentHuggingPriority(UILayoutPriority(750), for: .vertical)
            title.setContentCompressionResistancePriority(.required, for: .vertical)
            detail.numberOfLines = 0
            detail.font = .systemFont(ofSize: 14, weight: .semibold)
            detail.text = "Details"
            detail.setContentHuggingPriority(UILayoutPriority(751), for: .vertical)
            detail.setContentCompressionResistancePriority(UILayoutPriority(999), for: .vertical)
            stack.addArrangedSubview(title)
            stack.addArrangedSubview(detail)
            cell.contentView.addSubview(stack)
            NSLayoutConstraint.activate([
                cell.contentView.bottomAnchor.constraint(equalTo: stack.bottomAnchor, constant: 16),
                cell.contentView.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: 16),
                stack.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
                stack.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 32),
            ])
            detail.isHidden = true
            title.preferredMaxLayoutWidth = 370
            detail.preferredMaxLayoutWidth = 370
            if let lineHeight {
                let style = NSMutableParagraphStyle()
                style.minimumLineHeight = lineHeight
                style.maximumLineHeight = lineHeight
                title.attributedText = NSAttributedString(string: "Section title",
                                                          attributes: [.paragraphStyle: style, .font: UIFont.systemFont(ofSize: 18)])
            } else {
                title.text = "Section title"
            }
            if description { detail.isHidden = false; detail.text = "Price" }
            let size = cell.systemLayoutSizeFitting(CGSize(width: 402, height: 0), withHorizontalFittingPriority: .required,
                                                    verticalFittingPriority: .fittingSizeLevel)
            cell.frame.size.height = size.height
            cell.layoutIfNeeded()
            return (size.height, title.frame, title.intrinsicContentSize.height, detail.frame)
        }
        // iOS: a point for the separator below the content, which the title takes up once the cell has that height.
        for lineHeight in [nil, 24] as [CGFloat?] {
            let plain = fit(description: false, lineHeight: lineHeight)
            if let lineHeight { #expect(plain.titleHeight == lineHeight) }
            #expect(close(plain.fit, 32 + plain.titleHeight + 16 + 1))
            #expect(close(plain.title.minY, 0) && close(plain.title.height, plain.titleHeight + 1))
            #expect(plain.detail.height == 0)
            let described = fit(description: true, lineHeight: lineHeight)
            #expect(described.detail.height > 0)
            #expect(close(described.detail.minY - described.title.maxY, 8))
            #expect(close(described.fit, 32 + described.titleHeight + 8 + described.detail.height + 16 + 1))
        }
    }

    /// A cell given as a section header (dequeued from the table, say) is as tall as its content, as on iOS.
    @Test func cellAsSectionHeaderFitsItsContent() {
        final class Source: NSObject, UITableViewDataSource, UITableViewDelegate {
            func numberOfSections(in tableView: UITableView) -> Int { 1 }
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell { UITableViewCell() }
            func tableView(_ tableView: UITableView, estimatedHeightForHeaderInSection section: Int) -> CGFloat { 90 }
            func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
                let cell = UITableViewCell(style: .default, reuseIdentifier: "header")
                cell.frame = CGRect(x: 0, y: 0, width: 402, height: 150)
                let box = IntrinsicView(100, 20)
                box.translatesAutoresizingMaskIntoConstraints = false
                cell.contentView.addSubview(box)
                NSLayoutConstraint.activate([
                    box.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
                    cell.contentView.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: 10),
                    box.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor),
                ])
                return cell
            }
        }
        for style in [UITableView.Style.plain, .grouped] {
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 402, height: 800), style: style)
            let source = Source()
            table.dataSource = source
            table.delegate = source
            table.sectionHeaderHeight = UITableView.automaticDimension
            table.layoutIfNeeded()
            // iOS: 41, the content's 40 and a point for the separator.
            #expect(table.rectForHeader(inSection: 0).height == 41)
            withExtendedLifetime(source) {}
        }
    }
}
}
