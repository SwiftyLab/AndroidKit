// lint-allow: platform: the timing bound doesn't hold with coverage counters compiled in.
import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
/// Layouts that iOS 27 solves without a conflict (numbers measured on the iOS simulator), and the constraint it
/// gives up when there is one.
@MainActor @Suite(.serialized) struct AutoLayoutConflictTests {
    private func box(height: CGFloat? = nil, width: CGFloat? = nil) -> UIView {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        if let height { v.heightAnchor.constraint(equalToConstant: height).isActive = true }
        if let width { v.widthAnchor.constraint(equalToConstant: width).isActive = true }
        return v
    }

    @Test func stackInATableHeaderSizedByFitting() {
        let before = _AutoLayout.messages.count
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 411, height: 600))
        let header = UIView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(stack)
        let item = box(height: 48)
        stack.addArrangedSubview(item)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: header.topAnchor),
            stack.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: header.trailingAnchor),
        ])
        let size = header.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        #expect(size == .zero)
        header.frame = CGRect(x: 0, y: 0, width: 411, height: size.height)
        table.tableHeaderView = header
        table.layoutIfNeeded()
        #expect(item.frame == CGRect(x: 0, y: 0, width: 411, height: 48))
        #expect(stack.frame == CGRect(x: 0, y: 0, width: 411, height: 48))
        #expect(_AutoLayout.messages.count == before)

        // Pinned at the bottom too, the header fits the stack.
        let bottom = stack.bottomAnchor.constraint(equalTo: header.bottomAnchor)
        bottom.isActive = true
        #expect(header.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height == 48)
        #expect(header.systemLayoutSizeFitting(CGSize(width: 411, height: 0), withHorizontalFittingPriority: .required,
                                               verticalFittingPriority: .fittingSizeLevel) == CGSize(width: 411, height: 48))
    }

    @Test func labelTextGrowingInAStack() {
        let before = _AutoLayout.messages.count
        useTestFonts()
        let root = autoLayoutRoot(300, 100)
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        let label = UILabel()
        label.text = "abc"
        stack.addArrangedSubview(label)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.widthAnchor.constraint(equalToConstant: 20),
        ])
        root.layoutIfNeeded()
        #expect(label.frame.width == 20)
        label.text = "a much longer text than fits in the stack"
        root.layoutIfNeeded()
        #expect(label.frame.width == 20)
        #expect(_AutoLayout.messages.count == before)
    }

    @Test func hiddenViewWithARequiredHeight() {
        let before = _AutoLayout.messages.count
        let root = autoLayoutRoot(402, 800)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        let a = box(height: 40), b = box(height: 30), c = box(height: 20)
        for v in [a, b, c] { stack.addArrangedSubview(v) }
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 100),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.widthAnchor.constraint(equalToConstant: 100),
        ])
        root.layoutIfNeeded()
        #expect(c.frame == CGRect(x: 0, y: 86, width: 100, height: 20))
        #expect(stack.frame == CGRect(x: 0, y: 100, width: 100, height: 106))
        b.isHidden = true
        root.layoutIfNeeded()
        // The app's required height wins over hiding, without a conflict; the view takes no room, half a
        // spacing below the view before it.
        #expect(_AutoLayout.messages.count == before)
        #expect(a.frame == CGRect(x: 0, y: 0, width: 100, height: 40))
        #expect(b.frame == CGRect(x: 0, y: 44, width: 100, height: 30))
        #expect(c.frame == CGRect(x: 0, y: 48, width: 100, height: 20))
        #expect(stack.frame == CGRect(x: 0, y: 100, width: 100, height: 68))
    }

    @Test func hiddenFirstViewWithARequiredWidth() {
        let before = _AutoLayout.messages.count
        let root = autoLayoutRoot(402, 800)
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        let icon = box(width: 12), item = box(height: 20, width: 40)
        icon.isHidden = true
        stack.addArrangedSubview(icon)
        stack.addArrangedSubview(item)
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 300),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
        ])
        root.layoutIfNeeded()
        #expect(_AutoLayout.messages.count == before)
        #expect(icon.frame == CGRect(x: -12, y: 0, width: 12, height: 20))
        #expect(item.frame == CGRect(x: 0, y: 0, width: 40, height: 20))
        #expect(stack.frame == CGRect(x: 0, y: 300, width: 40, height: 20))
    }

    @Test func requiredCompressionResistanceGivesWayToPinnedEdges() {
        let before = _AutoLayout.messages.count
        let root = autoLayoutRoot(402, 800)
        let container = UIView(frame: CGRect(x: 0, y: 500, width: 50, height: 40))
        let content = UIView(frame: container.bounds)
        content.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(content)
        root.addSubview(container)
        final class Sized: UIView {
            override var intrinsicContentSize: CGSize { CGSize(width: 123, height: 30) }
        }
        let button = Sized()
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        content.addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            button.topAnchor.constraint(equalTo: content.topAnchor),
        ])
        root.layoutIfNeeded()
        #expect(button.frame == CGRect(x: 0, y: 0, width: 50, height: 30))
        #expect(_AutoLayout.messages.count == before)
    }

    @Test func appConstraintBreaksAgainstAStackInAShortHeader() {
        let root = autoLayoutRoot(402, 800)
        let header = UIView(frame: CGRect(x: 0, y: 400, width: 200, height: 10))
        root.addSubview(header)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        let item = box(height: 48)
        stack.addArrangedSubview(item)
        header.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: header.topAnchor),
            stack.bottomAnchor.constraint(equalTo: header.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: header.trailingAnchor),
        ])
        root.layoutIfNeeded()
        #expect(item.frame == CGRect(x: 0, y: 0, width: 200, height: 10))
        #expect(stack.frame == CGRect(x: 0, y: 0, width: 200, height: 10))
    }
}

/// A scroll-driven header that changes one constant each frame changes just that constraint in the solver.
@MainActor @Suite(.serialized) struct ScrollDrivenConstantTests {
    private final class Sticky: NSObject, UIScrollViewDelegate {
        var height: NSLayoutConstraint?
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            height?.constant = max(40, 120 - scrollView.contentOffset.y)
        }
    }

    @Test func changingOneConstantPerFrameDoesntSolveTheTree() {
        let root = autoLayoutRoot(402, 800)
        let header = autoLayoutChild(of: root)
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(scrollView)
        let height = header.heightAnchor.constraint(equalToConstant: 120)
        var constraints = [
            header.topAnchor.constraint(equalTo: root.topAnchor),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            height,
            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ]
        var previous: UIView?
        var rows: [UIView] = []
        for _ in 0..<73 {
            let row = autoLayoutChild(of: scrollView)
            rows.append(row)
            constraints += [
                row.topAnchor.constraint(equalTo: previous?.bottomAnchor ?? scrollView.contentLayoutGuide.topAnchor, constant: 1),
                row.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
                row.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
                row.heightAnchor.constraint(equalToConstant: 44),
            ]
            previous = row
        }
        constraints.append(previous!.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor))
        #expect(constraints.count >= 300)
        NSLayoutConstraint.activate(constraints)
        let sticky = Sticky()
        sticky.height = height
        scrollView.delegate = sticky
        root.layoutIfNeeded()
        #expect(header.frame.height == 120)
        #expect(abs(scrollView.contentSize.height - 73 * 45) < 0.01)

        let fullBefore = _LayoutEngine.fullPasses
        var slowest: TimeInterval = 0
        for step in 1...60 {
            scrollView.contentOffset = CGPoint(x: 0, y: CGFloat(step) * 2)
            let start = Date()
            root.layoutIfNeeded()
            slowest = max(slowest, Date().timeIntervalSince(start))
            let expected = max(40, 120 - CGFloat(step) * 2)
            #expect(header.frame.height == expected)
            #expect(scrollView.frame.minY == expected)
        }
        #expect(_LayoutEngine.fullPasses == fullBefore)
        // The performance budget doesn't apply to a coverage-instrumented build.
        #if !ANDROIDKIT_COVERAGE
        #expect(slowest < 0.004)
        #endif
        #expect(abs(rows[10].frame.minY - (10 * 45 + 1)) < 0.01)
    }

    @Test func aConstantChangeWithOtherChangesStillSolvesThemAll() {
        let root = autoLayoutRoot(400, 400)
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root)
        let width = a.widthAnchor.constraint(equalToConstant: 100)
        NSLayoutConstraint.activate([
            a.leadingAnchor.constraint(equalTo: root.leadingAnchor), a.topAnchor.constraint(equalTo: root.topAnchor),
            width, a.heightAnchor.constraint(equalToConstant: 10),
            b.leadingAnchor.constraint(equalTo: a.trailingAnchor), b.topAnchor.constraint(equalTo: root.topAnchor),
            b.widthAnchor.constraint(equalToConstant: 10), b.heightAnchor.constraint(equalToConstant: 10),
        ])
        root.layoutIfNeeded()
        width.constant = 150
        let added = b.heightAnchor.constraint(equalToConstant: 30)
        b.constraints.first { $0.firstAttribute == .height }?.isActive = false
        added.isActive = true
        root.layoutIfNeeded()
        #expect(a.frame.width == 150)
        #expect(b.frame == CGRect(x: 150, y: 0, width: 10, height: 30))
        // A constant changed on its own afterwards.
        width.constant = 120
        root.layoutIfNeeded()
        #expect(b.frame.minX == 120)
    }
}
}
