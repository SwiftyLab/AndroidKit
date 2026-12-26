import Testing
@testable import UIKit

extension SharedStateTests {
/// UIStackView's distributions and alignments, solved through Auto Layout.
@MainActor @Suite struct UIStackViewTests {
    /// A stack view pinned to a root of the given size, with views of the given intrinsic sizes.
    private func stack(_ sizes: [(CGFloat, CGFloat)], axis: NSLayoutConstraint.Axis = .horizontal, width: CGFloat = 300,
                       height: CGFloat = 100) -> (UIView, UIStackView, [IntrinsicView]) {
        let root = autoLayoutRoot(width, height)
        let views = sizes.map { IntrinsicView($0.0, $0.1) }
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = axis
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        return (root, stack, views)
    }

    @Test func arrangedSubviewsBookkeeping() {
        let a = UIView(), b = UIView(), c = UIView()
        let stack = UIStackView(arrangedSubviews: [a, b])
        #expect(stack.arrangedSubviews == [a, b])
        #expect(stack.subviews == [a, b])
        #expect(!a.translatesAutoresizingMaskIntoConstraints)
        stack.insertArrangedSubview(c, at: 1)
        #expect(stack.arrangedSubviews == [a, c, b])
        stack.removeArrangedSubview(a)
        #expect(stack.arrangedSubviews == [c, b])
        #expect(a.superview === stack)
        b.removeFromSuperview()
        #expect(stack.arrangedSubviews == [c])
        #expect(UIStackView.Alignment.top == .leading)
        #expect(UIStackView.Alignment.bottom == .trailing)
        stack.setCustomSpacing(20, after: c)
        #expect(stack.customSpacing(after: c) == 20)
        #expect(stack.customSpacing(after: a) == UIStackView.spacingUseDefault)
    }

    @Test func fillStretchesTheFirstViewWhenHuggingTies() {
        let (root, stack, v) = stack([(50, 20), (60, 20), (70, 20)])
        stack.spacing = 10
        root.layoutIfNeeded()
        #expect(v[0].frame == CGRect(x: 0, y: 0, width: 150, height: 100))
        #expect(v[1].frame == CGRect(x: 160, y: 0, width: 60, height: 100))
        #expect(v[2].frame == CGRect(x: 230, y: 0, width: 70, height: 100))
        // Too little room: the last view shrinks.
        root.frame = CGRect(x: 0, y: 0, width: 150, height: 100)
        root.layoutIfNeeded()
        #expect(v[0].frame.width == 50)
        #expect(v[1].frame.width == 60)
        #expect(v[2].frame == CGRect(x: 130, y: 0, width: 20, height: 100))
    }

    @Test func aViewWithNothingSizingItNeverGoesBelowZero() {
        // A stack sized by its content, with an empty container (nothing sizing it) between two views: hugging
        // shrinks the stack to its content, and the empty container stays at zero rather than going negative.
        let root = autoLayoutRoot(300, 600)
        let top = IntrinsicView(50, 100), empty = UIView(), bottom = IntrinsicView(50, 120)
        for axis in [NSLayoutConstraint.Axis.vertical, .horizontal] {
            let stack = UIStackView(arrangedSubviews: [top, empty, bottom])
            stack.axis = axis
            stack.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                stack.topAnchor.constraint(equalTo: root.topAnchor),
            ])
            root.layoutIfNeeded()
            if axis == .vertical {
                #expect(empty.frame.height == 0)
                #expect(bottom.frame.minY == 100)
                #expect(stack.frame.height == 220)
            } else {
                #expect(empty.frame.width == 0)
                #expect(bottom.frame.minX == 50)
                #expect(stack.frame.width == 100)
            }
            stack.removeFromSuperview()
        }
    }

    @Test func fillHonorsHuggingPriorities() {
        let (root, stack, v) = stack([(50, 20), (60, 20), (70, 20)])
        stack.spacing = 10
        v[0].setContentHuggingPriority(.defaultHigh, for: .horizontal)
        v[2].setContentHuggingPriority(.defaultHigh, for: .horizontal)
        root.layoutIfNeeded()
        #expect(v[0].frame.width == 50)
        #expect(v[1].frame == CGRect(x: 60, y: 0, width: 160, height: 100))
        #expect(v[2].frame == CGRect(x: 230, y: 0, width: 70, height: 100))
        // Custom spacing after one view.
        stack.setCustomSpacing(30, after: v[0])
        root.layoutIfNeeded()
        #expect(v[1].frame.minX == 80)
    }

    @Test func fillEqually() {
        let (root, stack, v) = stack([(50, 20), (10, 20), (100, 20)])
        stack.distribution = .fillEqually
        stack.spacing = 6
        root.layoutIfNeeded()
        for (i, view) in v.enumerated() {
            #expect(close(view.frame, CGRect(x: CGFloat(i) * 102, y: 0, width: 96, height: 100)))
        }
    }

    @Test func fillProportionally() {
        let (root, stack, v) = stack([(50, 20), (100, 20)])
        stack.distribution = .fillProportionally
        root.layoutIfNeeded()
        #expect(close(v[0].frame.width, 100))
        #expect(close(v[1].frame, CGRect(x: 100, y: 0, width: 200, height: 100)))
    }

    @Test func equalSpacing() {
        let (root, stack, v) = stack([(50, 20), (50, 20), (50, 20)])
        stack.distribution = .equalSpacing
        root.layoutIfNeeded()
        #expect(v[0].frame.minX == 0)
        #expect(close(v[1].frame.minX, 125))
        #expect(close(v[2].frame.minX, 250))
        #expect(v.allSatisfy { $0.frame.width == 50 })
    }

    @Test func equalCentering() {
        let (root, stack, v) = stack([(20, 20), (60, 20), (20, 20)])
        stack.distribution = .equalCentering
        root.layoutIfNeeded()
        #expect(close(v[0].frame.midX, 10))
        #expect(close(v[1].frame.midX, 150))
        #expect(close(v[2].frame.midX, 290))
    }

    @Test func alignments() {
        let (root, stack, v) = stack([(50, 20), (50, 40)])
        stack.alignment = .leading
        root.layoutIfNeeded()
        #expect(v[0].frame.minY == 0 && v[0].frame.height == 20)
        #expect(v[1].frame.minY == 0 && v[1].frame.height == 40)
        stack.alignment = .center
        root.layoutIfNeeded()
        #expect(v[0].frame.minY == 40)
        #expect(v[1].frame.minY == 30)
        stack.alignment = .trailing
        root.layoutIfNeeded()
        #expect(v[0].frame.maxY == 100)
        #expect(v[1].frame.maxY == 100)
        stack.alignment = .fill
        root.layoutIfNeeded()
        #expect(v[0].frame.height == 100)
        #expect(v[1].frame.height == 100)
    }

    @Test func verticalStackHugsItsContent() {
        let root = autoLayoutRoot()
        let views = [IntrinsicView(80, 20), IntrinsicView(120, 30), IntrinsicView(40, 10)]
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
        ])
        root.layoutIfNeeded()
        #expect(stack.frame == CGRect(x: 100, y: 10, width: 120, height: 76))
        #expect(views[0].frame == CGRect(x: 20, y: 0, width: 80, height: 20))
        #expect(views[1].frame == CGRect(x: 0, y: 28, width: 120, height: 30))
        #expect(views[2].frame == CGRect(x: 40, y: 66, width: 40, height: 10))
        #expect(stack.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize) == CGSize(width: 120, height: 76))
    }

    @Test func hiddenViewsCollapse() {
        let (root, stack, v) = stack([(50, 20), (60, 20), (70, 20)])
        stack.spacing = 10
        v[0].setContentHuggingPriority(.required, for: .horizontal)
        v[1].setContentHuggingPriority(.required, for: .horizontal)
        root.layoutIfNeeded()
        #expect(v[2].frame.minX == 130)
        v[1].isHidden = true
        root.layoutIfNeeded()
        #expect(v[1].frame.width == 0)
        #expect(v[2].frame == CGRect(x: 60, y: 0, width: 240, height: 100))
        v[1].isHidden = false
        root.layoutIfNeeded()
        #expect(v[2].frame.minX == 130)
        // Removing an arranged view re-arranges the rest.
        v[0].removeFromSuperview()
        root.layoutIfNeeded()
        #expect(v[1].frame.minX == 0)
        #expect(v[2].frame.minX == 70)
    }

    @Test func firstBaselineAlignment() {
        useTestFonts()
        let small = UILabel(), big = UILabel()
        small.text = "Small"
        small.font = .systemFont(ofSize: 12)
        big.text = "Big"
        big.font = .systemFont(ofSize: 30)
        let stack = UIStackView(arrangedSubviews: [small, big])
        stack.alignment = .firstBaseline
        stack.spacing = 4
        let root = autoLayoutRoot()
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                                     stack.topAnchor.constraint(equalTo: root.topAnchor)])
        root.layoutIfNeeded()
        // Single-line labels: the first baseline is the ascender below the top.
        #expect(close(small.frame.minY + small.font.ascender, big.frame.minY + big.font.ascender))
        #expect(close(min(small.frame.minY, big.frame.minY), 0))
        #expect(close(stack.frame.height, max(small.frame.maxY, big.frame.maxY)))
    }
}
}
