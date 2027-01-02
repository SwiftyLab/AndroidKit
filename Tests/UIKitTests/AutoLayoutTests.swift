import Testing
@testable import UIKit
import UIKitPlatform

/// A view with a fixed intrinsic content size.
final class IntrinsicView: UIView {
    var size: CGSize { didSet { invalidateIntrinsicContentSize() } }
    init(_ width: CGFloat, _ height: CGFloat) {
        size = CGSize(width: width, height: height)
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { size = .zero; super.init(coder: coder) }
    override var intrinsicContentSize: CGSize { size }
}

@MainActor func autoLayoutRoot(_ width: CGFloat = 320, _ height: CGFloat = 480) -> UIView {
    UIView(frame: CGRect(x: 0, y: 0, width: width, height: height))
}

@MainActor func autoLayoutChild(of parent: UIView) -> UIView {
    let v = UIView()
    v.translatesAutoresizingMaskIntoConstraints = false
    parent.addSubview(v)
    return v
}

/// Labels need fonts: without a platform UIKit has none, so tests that measure text use the
/// container's fonts through HeadlessPlatform.
@MainActor func useTestFonts() {
    guard Platforms.current == nil else { return }
    Platforms.current = HeadlessPlatform()
    _Fonts._collection = nil
}

func close(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.01) -> Bool { abs(a - b) <= tolerance }
func close(_ a: CGRect, _ b: CGRect, _ tolerance: CGFloat = 0.01) -> Bool {
    close(a.minX, b.minX, tolerance) && close(a.minY, b.minY, tolerance) && close(a.width, b.width, tolerance) && close(a.height, b.height, tolerance)
}

extension SharedStateTests {
/// Anchor-based layouts through the view tree's engine (headless: no window needed).
@MainActor @Suite struct AutoLayoutTests {
    @Test func centeredFixedSizeView() {
        let root = autoLayoutRoot()
        let v = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            v.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            v.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            v.widthAnchor.constraint(equalToConstant: 100),
            v.heightAnchor.constraint(equalToConstant: 50),
        ])
        root.layoutIfNeeded()
        #expect(v.frame == CGRect(x: 110, y: 215, width: 100, height: 50))
        // Installed on the common ancestor.
        #expect(root.constraints.count == 2)
        #expect(v.constraints.count == 2)
    }

    @Test func leadingTrailingAndMargins() {
        let root = autoLayoutRoot()
        // Views start without margins on iOS 27 (LayoutMarginsTests); these are the 8 points older versions gave.
        root.layoutMargins = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            a.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            a.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            a.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            a.heightAnchor.constraint(equalToConstant: 44),
            b.leadingAnchor.constraint(equalTo: root.layoutMarginsGuide.leadingAnchor),
            b.trailingAnchor.constraint(equalTo: root.layoutMarginsGuide.trailingAnchor),
            b.topAnchor.constraint(equalToSystemSpacingBelow: a.bottomAnchor, multiplier: 1),
            b.bottomAnchor.constraint(equalTo: root.layoutMarginsGuide.bottomAnchor),
        ])
        root.layoutIfNeeded()
        #expect(a.frame == CGRect(x: 16, y: 20, width: 288, height: 44))
        #expect(b.frame == CGRect(x: 8, y: 72, width: 304, height: 400))
        #expect(root.layoutMarginsGuide.layoutFrame == CGRect(x: 8, y: 8, width: 304, height: 464))
        // Margin attributes through init(item:...), and a changed margin.
        let c = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            NSLayoutConstraint(item: c, attribute: .leading, relatedBy: .equal, toItem: root, attribute: .leadingMargin, multiplier: 1, constant: 0),
            NSLayoutConstraint(item: c, attribute: .trailing, relatedBy: .equal, toItem: root, attribute: .trailingMargin, multiplier: 1, constant: 0),
            NSLayoutConstraint(item: c, attribute: .top, relatedBy: .equal, toItem: nil, attribute: .notAnAttribute, multiplier: 1, constant: 0),
            NSLayoutConstraint(item: c, attribute: .height, relatedBy: .equal, toItem: nil, attribute: .notAnAttribute, multiplier: 1, constant: 10),
        ])
        root.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 30)
        root.layoutIfNeeded()
        #expect(c.frame == CGRect(x: 20, y: 0, width: 270, height: 10))
        #expect(b.frame.minX == 20)
    }

    @Test func aspectRatioAndMultipliers() {
        let root = autoLayoutRoot()
        let v = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            v.topAnchor.constraint(equalTo: root.topAnchor),
            v.widthAnchor.constraint(equalTo: root.widthAnchor, multiplier: 0.5),
            v.heightAnchor.constraint(equalTo: v.widthAnchor, multiplier: 9.0 / 16.0),
        ])
        root.layoutIfNeeded()
        #expect(v.frame == CGRect(x: 0, y: 0, width: 160, height: 90))
        // Root resized (rotation): the layout follows.
        root.frame = CGRect(x: 0, y: 0, width: 480, height: 320)
        root.layoutIfNeeded()
        #expect(v.frame == CGRect(x: 0, y: 0, width: 240, height: 135))
    }

    @Test func constantChangesRelayout() {
        let root = autoLayoutRoot()
        let v = autoLayoutChild(of: root)
        let width = v.widthAnchor.constraint(equalToConstant: 100)
        let leading = v.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10)
        NSLayoutConstraint.activate([width, leading, v.topAnchor.constraint(equalTo: root.topAnchor), v.heightAnchor.constraint(equalToConstant: 10)])
        root.layoutIfNeeded()
        #expect(v.frame == CGRect(x: 10, y: 0, width: 100, height: 10))
        width.constant = 150
        leading.constant = 30
        root.layoutIfNeeded()
        #expect(v.frame == CGRect(x: 30, y: 0, width: 150, height: 10))
        // Deactivating and replacing a constraint.
        leading.isActive = false
        v.trailingAnchor.constraint(equalTo: root.trailingAnchor).isActive = true
        root.layoutIfNeeded()
        #expect(v.frame == CGRect(x: 170, y: 0, width: 150, height: 10))
        // A priority change swaps which constraint wins.
        let wide = v.widthAnchor.constraint(equalToConstant: 200)
        wide.priority = .defaultLow
        wide.isActive = true
        width.priority = .defaultHigh
        root.layoutIfNeeded()
        #expect(v.frame.width == 150)
        wide.priority = UILayoutPriority(800)
        root.layoutIfNeeded()
        #expect(v.frame.width == 200)
    }

    @Test func unsatisfiableConstraintIsBrokenAndLoggedOnce() {
        let root = autoLayoutRoot()
        let v = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            v.topAnchor.constraint(equalTo: root.topAnchor),
            v.heightAnchor.constraint(equalToConstant: 10),
            v.widthAnchor.constraint(equalToConstant: 100),
        ])
        root.layoutIfNeeded()
        let before = _AutoLayout.messages.count
        let conflicting = v.widthAnchor.constraint(equalToConstant: 200)
        conflicting.identifier = "conflict"
        conflicting.isActive = true
        root.layoutIfNeeded()
        #expect(v.frame.width == 100)
        let logged = _AutoLayout.messages.dropFirst(before)
        #expect(logged.count == 1)
        #expect(logged.first?.contains("Unable to simultaneously satisfy constraints") == true)
        #expect(logged.first?.contains("'conflict'") == true)
        // Laying out again doesn't log again.
        v.heightAnchor.constraint(equalToConstant: 10).isActive = false
        root.setNeedsLayout()
        root.layoutIfNeeded()
        #expect(_AutoLayout.messages.count == before + 1)
        // Once the other constraint goes, the broken one applies.
        v.constraints.first { $0.constant == 100 }?.isActive = false
        root.layoutIfNeeded()
        #expect(v.frame.width == 200)
    }

    @Test func labelsUseIntrinsicSizesWithHugging() {
        useTestFonts()
        let root = autoLayoutRoot()
        let title = UILabel(), value = UILabel()
        title.text = "Name"
        value.text = "A value"
        for l in [title, value] { l.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(l) }
        title.setContentHuggingPriority(.defaultLow + 1, for: .horizontal)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            value.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 8),
            value.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
            title.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            value.firstBaselineAnchor.constraint(equalTo: title.firstBaselineAnchor),
        ])
        root.layoutIfNeeded()
        let size = title.intrinsicContentSize
        #expect(title.frame == CGRect(x: 10, y: 10, width: size.width, height: size.height))
        #expect(close(value.frame.minX, 18 + size.width))
        #expect(close(value.frame.maxX, 310))
        #expect(close(value.frame.height, value.intrinsicContentSize.height))
        #expect(close(value.frame.minY, 10))
        #expect(title.contentHuggingPriority(for: .horizontal) == UILayoutPriority(251))
        #expect(title.contentCompressionResistancePriority(for: .vertical) == .defaultHigh)

        // New text: the label's size follows.
        title.text = "A much longer name"
        root.layoutIfNeeded()
        #expect(close(title.frame.width, title.intrinsicContentSize.width))
        #expect(close(value.frame.minX, 18 + title.intrinsicContentSize.width))
    }

    @Test func compressionResistanceDecidesWhoShrinks() {
        let root = autoLayoutRoot(200, 100)
        let a = IntrinsicView(150, 20), b = IntrinsicView(150, 20)
        for v in [a, b] { v.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(v) }
        a.setContentCompressionResistancePriority(.required - 1, for: .horizontal)
        NSLayoutConstraint.activate([
            a.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            b.leadingAnchor.constraint(equalTo: a.trailingAnchor),
            b.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            a.topAnchor.constraint(equalTo: root.topAnchor),
            b.topAnchor.constraint(equalTo: root.topAnchor),
        ])
        root.layoutIfNeeded()
        #expect(a.frame == CGRect(x: 0, y: 0, width: 150, height: 20))
        #expect(b.frame == CGRect(x: 150, y: 0, width: 50, height: 20))
        // Intrinsic size invalidation re-solves.
        a.size = CGSize(width: 100, height: 30)
        root.layoutIfNeeded()
        #expect(a.frame == CGRect(x: 0, y: 0, width: 100, height: 30))
        #expect(b.frame.width == 100)
    }

    @Test func safeAreaGuideInAWindow() {
        let saved = UIScreen.main._display
        defer { UIScreen.main._update(saved) }
        UIScreen.main._update(DisplayInfo(width: 400, height: 800, scale: 1, safeArea: SIMD4(40, 0, 20, 0)))
        let window = UIWindow(frame: UIScreen.main.bounds)
        let content = UIView(frame: window.bounds)
        window.addSubview(content)
        let bar = autoLayoutChild(of: content), bottom = autoLayoutChild(of: content)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: content.safeAreaLayoutGuide.topAnchor),
            bar.leadingAnchor.constraint(equalTo: content.safeAreaLayoutGuide.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: content.safeAreaLayoutGuide.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 44),
            bottom.bottomAnchor.constraint(equalTo: content.safeAreaLayoutGuide.bottomAnchor),
            bottom.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            bottom.widthAnchor.constraint(equalToConstant: 100),
            bottom.heightAnchor.constraint(equalToConstant: 30),
        ])
        window.layoutIfNeeded()
        #expect(bar.frame == CGRect(x: 0, y: 40, width: 400, height: 44))
        #expect(bottom.frame == CGRect(x: 150, y: 750, width: 100, height: 30))
        #expect(content.safeAreaLayoutGuide.layoutFrame == CGRect(x: 0, y: 40, width: 400, height: 740))
        // The readable content guide stays within the margins and 672 points.
        #expect(content.readableContentGuide.layoutFrame.width <= 672)
        #expect(content.readableContentGuide.layoutFrame.minX >= content.layoutMargins.left)
    }

    @Test func autoresizingMaskViewsTakePart() {
        let root = autoLayoutRoot(300, 300)
        // A frame-positioned view other views are constrained to.
        let fixed = UIView(frame: CGRect(x: 10, y: 10, width: 50, height: 50))
        root.addSubview(fixed)
        let next = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            next.leadingAnchor.constraint(equalTo: fixed.trailingAnchor, constant: 5),
            next.topAnchor.constraint(equalTo: fixed.topAnchor),
            next.widthAnchor.constraint(equalTo: fixed.widthAnchor),
            next.heightAnchor.constraint(equalTo: fixed.heightAnchor, multiplier: 2),
        ])
        root.layoutIfNeeded()
        #expect(next.frame == CGRect(x: 65, y: 10, width: 50, height: 100))
        // Moving the frame-positioned view moves the constrained one.
        fixed.frame = CGRect(x: 20, y: 30, width: 40, height: 40)
        root.layoutIfNeeded()
        #expect(next.frame == CGRect(x: 65, y: 30, width: 40, height: 80))

        // A flexible-width view inside a container that Auto Layout sizes follows the container.
        let container = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            container.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            container.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
            container.topAnchor.constraint(equalTo: root.topAnchor, constant: 200),
            container.heightAnchor.constraint(equalToConstant: 50),
        ])
        root.layoutIfNeeded()
        let stretchy = UIView(frame: CGRect(x: 10, y: 0, width: 260, height: 20))
        stretchy.autoresizingMask = [.flexibleWidth]
        container.addSubview(stretchy)
        let follower = autoLayoutChild(of: container)
        NSLayoutConstraint.activate([
            follower.trailingAnchor.constraint(equalTo: stretchy.trailingAnchor),
            follower.topAnchor.constraint(equalTo: stretchy.bottomAnchor),
            follower.widthAnchor.constraint(equalToConstant: 30),
            follower.heightAnchor.constraint(equalToConstant: 10),
        ])
        root.layoutIfNeeded()
        #expect(follower.frame == CGRect(x: 240, y: 20, width: 30, height: 10))
        root.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        root.layoutIfNeeded()
        #expect(container.frame.width == 380)
        #expect(stretchy.frame == CGRect(x: 10, y: 0, width: 360, height: 20))
        #expect(follower.frame == CGRect(x: 340, y: 20, width: 30, height: 10))
    }

    @Test func crossHierarchyConstraintsAndRemoval() {
        let root = autoLayoutRoot()
        let box = autoLayoutChild(of: root)
        let inner = autoLayoutChild(of: box)
        let sibling = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            box.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            box.topAnchor.constraint(equalTo: root.topAnchor, constant: 30),
            box.widthAnchor.constraint(equalToConstant: 200),
            box.heightAnchor.constraint(equalToConstant: 100),
            inner.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
            inner.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            inner.widthAnchor.constraint(equalToConstant: 50),
            inner.heightAnchor.constraint(equalToConstant: 50),
            // Between a view in the box and one outside it.
            sibling.leadingAnchor.constraint(equalTo: inner.trailingAnchor),
            sibling.topAnchor.constraint(equalTo: inner.bottomAnchor),
            sibling.widthAnchor.constraint(equalToConstant: 10),
            sibling.heightAnchor.constraint(equalToConstant: 10),
        ])
        root.layoutIfNeeded()
        #expect(box.frame == CGRect(x: 20, y: 30, width: 200, height: 100))
        #expect(inner.frame == CGRect(x: 10, y: 10, width: 50, height: 50))
        #expect(sibling.frame == CGRect(x: 80, y: 90, width: 10, height: 10))
        // Installed on the nearest common ancestors: root has box's position and sibling-to-inner.
        #expect(root.constraints.count == 4)
        #expect(box.constraints.count == 4)
        // Removing the box removes the constraints that tie its subtree to the rest, and keeps its own.
        box.removeFromSuperview()
        #expect(root.constraints.isEmpty)
        #expect(box.constraints.count == 4)
        root.layoutIfNeeded()
        #expect(sibling.frame.size == CGSize(width: 10, height: 10))
    }

    @Test func rightToLeftFlipsLeadingAndTrailing() {
        let root = autoLayoutRoot()
        let v = autoLayoutChild(of: root)
        root.semanticContentAttribute = .forceRightToLeft
        v.semanticContentAttribute = .forceRightToLeft
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            v.widthAnchor.constraint(equalToConstant: 100),
            v.topAnchor.constraint(equalTo: root.topAnchor),
            v.heightAnchor.constraint(equalToConstant: 10),
        ])
        root.layoutIfNeeded()
        #expect(v.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        #expect(v.frame == CGRect(x: 200, y: 0, width: 100, height: 10))
        root.semanticContentAttribute = .forceLeftToRight
        v.semanticContentAttribute = .unspecified
        root.layoutIfNeeded()
        #expect(v.frame.minX == 20)
    }

    @Test func layoutGuidesAndOffsetDimensions() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root)
        let gap = UILayoutGuide()
        root.addLayoutGuide(gap)
        #expect(gap.owningView === root)
        #expect(root.layoutGuides.count == 1)
        NSLayoutConstraint.activate([
            a.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            gap.leadingAnchor.constraint(equalTo: a.trailingAnchor),
            b.leadingAnchor.constraint(equalTo: gap.trailingAnchor),
            b.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            a.widthAnchor.constraint(equalToConstant: 100),
            b.widthAnchor.constraint(equalToConstant: 100),
            gap.topAnchor.constraint(equalTo: root.topAnchor),
            gap.heightAnchor.constraint(equalToConstant: 5),
            a.topAnchor.constraint(equalTo: root.topAnchor),
            b.topAnchor.constraint(equalTo: root.topAnchor),
            a.heightAnchor.constraint(equalToConstant: 10),
            // The distance from a's top to b's bottom is 40.
            a.topAnchor.anchorWithOffset(to: b.bottomAnchor).constraint(equalToConstant: 40),
        ])
        root.layoutIfNeeded()
        #expect(gap.layoutFrame == CGRect(x: 100, y: 0, width: 120, height: 5))
        #expect(b.frame == CGRect(x: 220, y: 0, width: 100, height: 40))
        root.removeLayoutGuide(gap)
        #expect(gap.owningView == nil)
        #expect(root.layoutGuides.isEmpty)
    }

    @Test func updateConstraintsPass() {
        final class Custom: UIView {
            var updates = 0
            var widthConstraint: NSLayoutConstraint?
            var wantedWidth: CGFloat = 40
            override func updateConstraints() {
                updates += 1
                if widthConstraint == nil {
                    widthConstraint = widthAnchor.constraint(equalToConstant: wantedWidth)
                    widthConstraint?.isActive = true
                }
                widthConstraint?.constant = wantedWidth
                super.updateConstraints()
            }
        }
        let root = autoLayoutRoot()
        let v = Custom()
        v.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(v)
        NSLayoutConstraint.activate([v.leadingAnchor.constraint(equalTo: root.leadingAnchor), v.topAnchor.constraint(equalTo: root.topAnchor),
                                     v.heightAnchor.constraint(equalToConstant: 10)])
        v.setNeedsUpdateConstraints()
        #expect(v.needsUpdateConstraints())
        root.layoutIfNeeded()
        #expect(!v.needsUpdateConstraints())
        #expect(v.updates == 1)
        #expect(v.frame.width == 40)
        v.wantedWidth = 70
        v.setNeedsUpdateConstraints()
        root.layoutIfNeeded()
        #expect(v.updates == 2)
        #expect(v.frame.width == 70)
        root.layoutIfNeeded()
        #expect(v.updates == 2)
    }

    @Test func systemLayoutSizeFitting() {
        useTestFonts()
        let card = UIView()
        let label = UILabel()
        label.text = "Hello, Auto Layout"
        label.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            label.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
            label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),
        ])
        let intrinsic = label.intrinsicContentSize
        let size = card.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        #expect(close(size.width, intrinsic.width + 24))
        #expect(close(size.height, intrinsic.height + 16))
        // A required width: the height still comes from the label.
        let wide = card.systemLayoutSizeFitting(CGSize(width: 300, height: 0), withHorizontalFittingPriority: .required,
                                                verticalFittingPriority: .fittingSizeLevel)
        #expect(close(wide.width, 300))
        #expect(close(wide.height, intrinsic.height + 16))
        // A view without constraints keeps the target size, or its intrinsic size.
        #expect(UIView().systemLayoutSizeFitting(CGSize(width: 10, height: 20)) == CGSize(width: 10, height: 20))
        #expect(IntrinsicView(30, 40).systemLayoutSizeFitting(.zero) == CGSize(width: 30, height: 40))
        #expect(UIView.noIntrinsicMetric == -1)
    }

    @Test func multilineLabelHeightFollowsItsWidth() {
        useTestFonts()
        let root = autoLayoutRoot(200, 600)
        let label = UILabel()
        label.numberOfLines = 0
        label.text = String(repeating: "word ", count: 40)
        label.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
            label.topAnchor.constraint(equalTo: root.topAnchor),
        ])
        root.layoutIfNeeded()
        let expected = label.sizeThatFits(CGSize(width: 180, height: CGFloat.greatestFiniteMagnitude)).height
        #expect(label.frame.width == 180)
        #expect(close(label.frame.height, expected))
        if label.intrinsicContentSize.width > 180 { #expect(label.frame.height > label.intrinsicContentSize.height) }
    }
}
}
