import Testing
@testable import UIKit

extension SharedStateTests {
/// Edge cases: the solver after rejected constraints, and the update-constraints pass
/// when only part of a tree is updated.
@MainActor @Suite struct AutoLayoutEdgeCaseTests {
    typealias V = _Cassowary.Variable
    typealias E = _Cassowary.Expression
    typealias C = _Cassowary.Constraint

    /// A small deterministic generator, so failures reproduce.
    struct LCG {
        var state: UInt64
        mutating func next(_ n: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(n))
        }
    }

    private func violation(_ c: C) -> Double {
        let v = c.expression.value
        switch c.relation {
        case .equal: return abs(v)
        case .lessThanOrEqual: return max(0, v)
        case .greaterThanOrEqual: return max(0, -v)
        }
    }

    private func cost(_ cs: [C]) -> Double {
        cs.filter { !$0.isRequired }.reduce(0) { $0 + $1.strength * violation($1) }
    }

    /// Random required and optional constraints, some conflicting, added and removed in turn: the
    /// incremental solver must keep every accepted required constraint satisfied and stay optimal, the
    /// same as a solver built from scratch with just the accepted constraints.
    @Test func rejectedConstraintsLeaveTheSolverConsistent() throws {
        var rng = LCG(state: 42)
        for round in 0..<300 {
            let vars = (0..<4).map { V("x\($0)") }
            let solver = _Cassowary.Solver()
            var accepted: [C] = []
            for _ in 0..<14 {
                if !accepted.isEmpty, rng.next(5) == 0 {
                    let c = accepted.remove(at: rng.next(accepted.count))
                    try solver.removeConstraint(c)
                    continue
                }
                var e = E(Double(rng.next(41) - 20))
                for v in vars where rng.next(2) == 0 { e = e + E(v, Double(rng.next(5) - 2)) }
                let relation: _Cassowary.Relation = [.equal, .lessThanOrEqual, .greaterThanOrEqual][rng.next(3)]
                let strength = rng.next(2) == 0 ? _Cassowary.required : _LayoutEngine.strength(UILayoutPriority(Float(1 + rng.next(999))))
                let c = C(e, relation, strength: strength)
                do {
                    try solver.addConstraint(c)
                    accepted.append(c)
                } catch _Cassowary.Error.unsatisfiable {
                    // Rejected: the solver must be as it was.
                }
                solver.updateVariables()
                for a in accepted where a.isRequired {
                    #expect(violation(a) < 1e-6, "round \(round): required constraint violated after rejection")
                }
                let incremental = cost(accepted)
                let fresh = _Cassowary.Solver()
                for a in accepted { try fresh.addConstraint(a) }
                fresh.updateVariables()
                let scratch = cost(accepted)
                #expect(abs(incremental - scratch) <= 1e-6 * max(1, scratch), "round \(round): \(incremental) vs \(scratch)")
                // Put the incremental solver's values back for the next comparison.
                solver.updateVariables()
            }
        }
    }

    /// `updateConstraintsIfNeeded()` on one view (or `systemLayoutSizeFitting`, which runs it) mustn't
    /// drop another view's pending `updateConstraints()`.
    @Test func partialUpdateConstraintsKeepsOtherPendingUpdates() {
        final class Custom: UIView {
            var updates = 0
            override func updateConstraints() { updates += 1; super.updateConstraints() }
        }
        let root = autoLayoutRoot()
        let a = Custom(), b = Custom()
        for v in [a, b] { v.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(v) }
        NSLayoutConstraint.activate([a.widthAnchor.constraint(equalToConstant: 10), b.widthAnchor.constraint(equalToConstant: 10)])
        root.layoutIfNeeded()
        a.setNeedsUpdateConstraints()
        b.setNeedsUpdateConstraints()
        b.updateConstraintsIfNeeded()
        #expect(b.updates == 1)
        root.layoutIfNeeded()
        #expect(a.updates == 1)

        a.setNeedsUpdateConstraints()
        _ = b.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        root.layoutIfNeeded()
        #expect(a.updates == 2)
    }

    /// A stack view elsewhere in the tree still re-arranges after a sibling is measured.
    @Test func stackViewRearrangesAfterSiblingIsMeasured() {
        let root = autoLayoutRoot(300, 100)
        let views = [IntrinsicView(50, 20), IntrinsicView(60, 20)]
        let stack = UIStackView(arrangedSubviews: views)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let other = autoLayoutChild(of: root)
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            other.widthAnchor.constraint(equalToConstant: 10),
            other.heightAnchor.constraint(equalToConstant: 10),
        ])
        root.layoutIfNeeded()
        #expect(views[1].frame.minX == 50)
        stack.axis = .vertical
        _ = other.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        root.layoutIfNeeded()
        #expect(views[1].frame.minX == 0)
        #expect(views[1].frame.minY == 20)
    }

    /// Constraints position a view's alignment rect, as on iOS.
    @Test func alignmentRectInsetsApplyToTheViewsFrame() {
        final class Inset: UIView {
            override var alignmentRectInsets: UIEdgeInsets { UIEdgeInsets(top: 4, left: 5, bottom: 6, right: 7) }
        }
        let root = autoLayoutRoot()
        let v = Inset()
        v.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(v)
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            v.topAnchor.constraint(equalTo: root.topAnchor),
            v.widthAnchor.constraint(equalToConstant: 100),
            v.heightAnchor.constraint(equalToConstant: 50),
        ])
        root.layoutIfNeeded()
        #expect(v.frame == CGRect(x: -5, y: -4, width: 112, height: 60))
    }

    /// A view tree laid out on its own (no window) is freed once the app lets it go: its engine mustn't
    /// keep the root alive.
    @Test func standaloneTreeIsFreedAfterLayout() {
        weak var weakRoot: UIView?
        weak var weakChild: UIView?
        do {
            let root = autoLayoutRoot()
            let child = autoLayoutChild(of: root)
            NSLayoutConstraint.activate([
                child.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                child.topAnchor.constraint(equalTo: root.topAnchor),
                child.widthAnchor.constraint(equalTo: root.widthAnchor),
                child.heightAnchor.constraint(equalToConstant: 10),
            ])
            root.layoutIfNeeded()
            #expect(child.frame.width == 320)
            weakRoot = root
            weakChild = child
        }
        #expect(weakRoot == nil)
        #expect(weakChild == nil)
    }

    /// Many views coming and going makes the engine start afresh; layout stays right across it.
    @Test func engineResetKeepsLayout() {
        let root = autoLayoutRoot()
        let anchor = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            anchor.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 7),
            anchor.topAnchor.constraint(equalTo: root.topAnchor, constant: 9),
            anchor.widthAnchor.constraint(equalToConstant: 20),
            anchor.heightAnchor.constraint(equalToConstant: 30),
        ])
        for i in 0..<700 {
            let v = autoLayoutChild(of: root)
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: anchor.trailingAnchor, constant: CGFloat(i % 5)),
                v.topAnchor.constraint(equalTo: anchor.bottomAnchor),
                v.widthAnchor.constraint(equalToConstant: 5),
                v.heightAnchor.constraint(equalToConstant: 5),
            ])
            root.layoutIfNeeded()
            #expect(v.frame == CGRect(x: 27 + CGFloat(i % 5), y: 39, width: 5, height: 5))
            v.removeFromSuperview()
        }
        root.layoutIfNeeded()
        #expect(anchor.frame == CGRect(x: 7, y: 9, width: 20, height: 30))
    }
}
}
