import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ConstraintLayoutFlowTests {
        @Test func substitutingAnInsetInACopiedRowPreservesTheOriginalGeometry() {
            let width = _Cassowary.Symbol(id: 1, kind: .external)
            let inset = _Cassowary.Symbol(id: 2, kind: .external)
            // width + 2 * inset = 320. Solve for width before applying a new parent width.
            let original = _Cassowary.Row(-320)
            original.insert(width)
            original.insert(inset, 2)
            original.solve(for: width)
            let resized = _Cassowary.Row(copying: original)
            let available = resized.add(80)
            #expect(available == 400)
            let replaced = resized.substitute(inset, _Cassowary.Row(24))
            #expect(replaced && resized.constant == 352 && resized.cells.isEmpty)
            #expect(original.constant == 320 && original.coefficient(for: inset) == -2)
        }

        @Test func wideRowOfCellsCanBeResizedAfterTheTotalWidthChanges() throws {
            typealias E = _Cassowary.Expression
            typealias C = _Cassowary.Constraint
            let solver = _Cassowary.Solver()
            let widths = (0..<28).map { _Cassowary.Variable("cell\($0)") }
            let gutter = _Cassowary.Variable()
            // Shared edges appear on both sides of the equation and must cancel.
            let sum = widths.reversed().reduce(E(gutter)) { $0 + E($1) } - E(gutter)
            let total = C(sum + -560, .equal)
            #expect(total.expression.terms.map { $0.0 } == widths)
            try solver.addConstraint(total)
            #expect(solver.value(of: widths[27]) == 0)
            for width in widths.dropFirst() {
                try solver.addConstraint(C(E(width) - E(widths[0]), .equal))
            }
            #expect(solver.constraintCount == widths.count)
            #expect(widths.allSatisfy { abs(solver.value(of: $0) - 20) < 0.001 })
            try solver.removeConstraint(total)
            #expect(!solver.hasConstraint(total))
            let narrower = C(sum + -420, .equal)
            try solver.addConstraint(narrower)
            solver.updateVariables()
            #expect(solver.hasConstraint(narrower))
            #expect(widths.allSatisfy { abs($0.value - 15) < 0.001 })
            #expect(abs(sum.value - 420) < 0.001)
            #expect(solver.value(of: gutter) == 0)
        }

        @Test func changingStackDistributionRetiresItsOldGapsAndBaselinesFollowVisibleChildren() {
            let root = autoLayoutRoot(300, 160)
            let views = [IntrinsicView(20, 20), IntrinsicView(60, 20), IntrinsicView(20, 20)]
            let row = UIStackView(arrangedSubviews: views)
            row.translatesAutoresizingMaskIntoConstraints = false
            row.distribution = .equalSpacing
            root.addSubview(row)
            NSLayoutConstraint.activate([
                row.leftAnchor.constraint(equalTo: root.leftAnchor),
                row.rightAnchor.constraint(equalTo: root.rightAnchor),
                row.topAnchor.constraint(equalTo: root.topAnchor),
                row.bottomAnchor.constraint(equalTo: root.bottomAnchor)
            ])
            root.layoutIfNeeded()
            let original = row.layoutGuides.filter { $0.identifier == "UISV-distributing" }
            #expect(original.count == 2 && original.allSatisfy { $0.layoutFrame.width == 100 })
            #expect(row.forFirstBaselineLayout === views[0] && row.forLastBaselineLayout === views[0])
            row.distribution = .equalCentering
            root.layoutIfNeeded()
            #expect(original.allSatisfy { $0.owningView == nil })
            #expect(views[1].frame.midX == 150)
            views[0].isHidden = true
            row.axis = .vertical
            root.layoutIfNeeded()
            #expect(row.forFirstBaselineLayout === views[1] && row.forLastBaselineLayout === views[2])
            views[1].isHidden = true
            views[2].isHidden = true
            #expect(row.forFirstBaselineLayout === row && row.forLastBaselineLayout === row)
        }

        @Test func theDistanceBetweenTwoAnchorsCanDriveAnIndependentDimension() {
            let root = autoLayoutRoot(320, 480)
            let panel = autoLayoutChild(of: root)
            let distance = root.leftAnchor.anchorWithOffset(to: root.rightAnchor)
            #expect(distance._ref.isDimension && panel.widthAnchor._ref.isDimension)
            #expect(panel.heightAnchor._ref.isDimension && !panel.leftAnchor._ref.isDimension)
            NSLayoutConstraint.activate([
                panel.widthAnchor.constraint(equalTo: distance, multiplier: 0.5),
                panel.heightAnchor.constraint(equalTo: panel.widthAnchor, multiplier: 0.25),
                panel.leftAnchor.constraint(equalTo: root.leftAnchor),
                panel.topAnchor.constraint(equalTo: root.topAnchor)
            ])
            root.layoutIfNeeded()
            #expect(panel.frame.size == CGSize(width: 160, height: 40))
            root.frame.size.width = 480
            root.layoutIfNeeded()
            #expect(panel.frame.size == CGSize(width: 240, height: 60))
        }

        @Test func replacingHundredsOfGuidesDoesNotLeaveStaleDimensionsOnTheSurvivingView() throws {
            let root = autoLayoutRoot(320, 480)
            let strip = autoLayoutChild(of: root)
            NSLayoutConstraint.activate([
                strip.topAnchor.constraint(equalTo: root.topAnchor),
                strip.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                strip.trailingAnchor.constraint(equalTo: root.trailingAnchor),
                strip.heightAnchor.constraint(equalToConstant: 40)
            ])
            // Exercise compaction of a long-lived layout engine without building a large view tree.
            let guides = (0..<514).map { _ in UILayoutGuide() }
            let constraints = guides.enumerated().map { index, guide in
                root.addLayoutGuide(guide)
                return guide.widthAnchor.constraint(equalToConstant: CGFloat(index + 1))
            }
            NSLayoutConstraint.activate(constraints)
            root.layoutIfNeeded()
            #expect(guides.last?.layoutFrame.width == 514)
            NSLayoutConstraint.deactivate(constraints)
            for guide in guides { root.removeLayoutGuide(guide) }
            root.layoutIfNeeded()
            root.frame.size.width = 448
            root.layoutIfNeeded()
            #expect(strip.frame == CGRect(x: 0, y: 0, width: 448, height: 40))
            let reused = try #require(guides.last)
            root.addLayoutGuide(reused)
            reused.widthAnchor.constraint(equalTo: strip.widthAnchor, multiplier: 0.25).isActive = true
            root.layoutIfNeeded()
            #expect(reused.layoutFrame.width == 112)
        }

        @Test func systemGuideConflictsNameThePinnedOriginsAndRecoverAfterRemovingBadOffsets() {
            let oldMessages = _AutoLayout.messages
            let oldKeys = _AutoLayout.reportedBroken
            defer {
                _AutoLayout.messages = oldMessages
                _AutoLayout.reportedBroken = oldKeys
            }
            let root = autoLayoutRoot(360, 580)
            let scroll = UIScrollView(frame: CGRect(x: 10, y: 15, width: 300, height: 470))
            scroll.contentSize = CGSize(width: 340, height: 720)
            root.addSubview(scroll)
            let locked = UIView(frame: CGRect(x: 40, y: 80, width: 50, height: 30))
            root.addSubview(locked)
            let guides = [root.safeAreaLayoutGuide, root.keyboardLayoutGuide, root.layoutMarginsGuide,
                          scroll.contentLayoutGuide, scroll.frameLayoutGuide]
            var conflicts = [
                root.widthAnchor.constraint(equalToConstant: 45),
                root.heightAnchor.constraint(equalToConstant: 44),
                locked.leftAnchor.constraint(equalTo: root.leftAnchor, constant: 7),
                locked.topAnchor.constraint(equalTo: root.topAnchor, constant: 8)
            ]
            for guide in guides {
                conflicts.append(guide.leftAnchor.constraint(equalTo: locked.leftAnchor, constant: -500))
                conflicts.append(guide.topAnchor.constraint(equalTo: locked.topAnchor, constant: -500))
            }
            for (index, constraint) in conflicts.enumerated() { constraint.identifier = "Pinned-origin-\(index)" }
            _AutoLayout.messages = []
            _AutoLayout.reportedBroken = []
            NSLayoutConstraint.activate(conflicts)
            root.layoutIfNeeded()
            let messages = _AutoLayout.messages.joined(separator: "\n")
            #expect(messages.contains("(root)") && messages.contains("NSAutoresizingMaskLayoutConstraint"))
            #expect(messages.contains(".minX == ") && messages.contains(".minY == "))
            #expect(root.bounds.size == CGSize(width: 360, height: 580))
            NSLayoutConstraint.deactivate(conflicts)
            locked.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                locked.leftAnchor.constraint(equalTo: root.leftAnchor, constant: 7),
                locked.topAnchor.constraint(equalTo: root.topAnchor, constant: 8),
                locked.widthAnchor.constraint(equalToConstant: 50), locked.heightAnchor.constraint(equalToConstant: 30)
            ])
            root.layoutIfNeeded()
            #expect(locked.frame == CGRect(x: 7, y: 8, width: 50, height: 30))
        }
    }
}
