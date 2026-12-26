import Testing
@testable import UIKit

extension SharedStateTests {
/// The Cassowary solver on its own.
@Suite struct AutoLayoutSolverTests {
    typealias V = _Cassowary.Variable
    typealias E = _Cassowary.Expression
    typealias C = _Cassowary.Constraint

    private func value(_ v: V, _ solver: _Cassowary.Solver) -> Double {
        solver.updateVariables()
        return v.value
    }

    @Test func equalitiesChain() throws {
        let solver = _Cassowary.Solver()
        let x = V("x"), y = V("y"), z = V("z")
        try solver.addConstraint(C(E(x) + -10, .equal))
        try solver.addConstraint(C(E(y) - E(x) + -5, .equal))
        try solver.addConstraint(C(E(z) - E(y) * 2, .equal))
        solver.updateVariables()
        #expect(x.value == 10)
        #expect(y.value == 15)
        #expect(z.value == 30)
    }

    @Test func requiredInequalitiesBoundWeakerWishes() throws {
        let solver = _Cassowary.Solver()
        let x = V("x")
        try solver.addConstraint(C(E(x) + -10, .greaterThanOrEqual))
        try solver.addConstraint(C(E(x) + -20, .lessThanOrEqual))
        let low = C(E(x), .equal, strength: 1)
        try solver.addConstraint(low)
        #expect(value(x, solver) == 10)
        try solver.removeConstraint(low)
        let high = C(E(x) + -30, .equal, strength: 1)
        try solver.addConstraint(high)
        #expect(value(x, solver) == 20)
    }

    @Test func strongerPriorityWins() throws {
        let solver = _Cassowary.Solver()
        let x = V("x")
        try solver.addConstraint(C(E(x) + -100, .equal, strength: _LayoutEngine.strength(.defaultHigh)))
        try solver.addConstraint(C(E(x), .equal, strength: _LayoutEngine.strength(.defaultLow)))
        #expect(value(x, solver) == 100)
        // An optional inequality pulls only when broken.
        let y = V("y")
        try solver.addConstraint(C(E(y) + -50, .lessThanOrEqual, strength: _LayoutEngine.strength(.defaultLow)))
        try solver.addConstraint(C(E(y) + -80, .equal, strength: _LayoutEngine.strength(UILayoutPriority(251))))
        #expect(value(y, solver) == 80)
    }

    @Test func weightedErrorsSplitBetweenConstraints() throws {
        // width = a + b, both wanting 100 at different priorities, width fixed at 150: the weaker gives way.
        let solver = _Cassowary.Solver()
        let a = V("a"), b = V("b")
        try solver.addConstraint(C(E(a) + E(b) + -150, .equal))
        try solver.addConstraint(C(E(a) + -100, .equal, strength: _LayoutEngine.strength(UILayoutPriority(750))))
        try solver.addConstraint(C(E(b) + -100, .equal, strength: _LayoutEngine.strength(UILayoutPriority(250))))
        solver.updateVariables()
        #expect(a.value == 100)
        #expect(b.value == 50)
    }

    @Test func anyStrongerPriorityOutweighsManyWeakerOnes() throws {
        // As in Auto Layout, priorities are satisfied from the highest down: one constraint at 253 beats one
        // at 250 and one at 251 together, even though their summed weights are larger.
        let solver = _Cassowary.Solver()
        let x = V("x")
        let strong = C(E(x), .equal, strength: _LayoutEngine.strength(UILayoutPriority(253)))
        try solver.addConstraint(strong)
        try solver.addConstraint(C(E(x) + -10, .equal, strength: _LayoutEngine.strength(UILayoutPriority(250))))
        try solver.addConstraint(C(E(x) + -10, .equal, strength: _LayoutEngine.strength(UILayoutPriority(251))))
        #expect(value(x, solver) == 0)
        // Many constraints one level lower still lose, inequalities too.
        let y = V("y")
        try solver.addConstraint(C(E(y) + -5, .lessThanOrEqual, strength: _LayoutEngine.strength(UILayoutPriority(500))))
        for _ in 0..<20 {
            try solver.addConstraint(C(E(y) + -40, .greaterThanOrEqual, strength: _LayoutEngine.strength(UILayoutPriority(499))))
        }
        #expect(value(y, solver) == 5)
        // Once the stronger one goes, the weaker ones decide, and the next strongest of them first.
        try solver.removeConstraint(strong)
        #expect(value(x, solver) == 10)
        try solver.addConstraint(C(E(x) + -20, .equal, strength: _LayoutEngine.strength(UILayoutPriority(252))))
        #expect(value(x, solver) == 20)
        // Batched changes optimize the same way.
        let z = V("z")
        solver.batch {
            try? solver.addConstraint(C(E(z) + -1, .equal, strength: _LayoutEngine.strength(UILayoutPriority(260))))
            for _ in 0..<5 { try? solver.addConstraint(C(E(z) + -9, .equal, strength: _LayoutEngine.strength(UILayoutPriority(259)))) }
        }
        #expect(value(z, solver) == 1)
    }

    @Test func unsatisfiableRequiredConstraintThrowsAndKeepsTheSolver() throws {
        let solver = _Cassowary.Solver()
        let x = V("x"), y = V("y")
        let first = C(E(x) + -10, .equal)
        try solver.addConstraint(first)
        try solver.addConstraint(C(E(y) - E(x), .greaterThanOrEqual))
        #expect(throws: _Cassowary.Error.unsatisfiable) { try solver.addConstraint(C(E(x) + -20, .equal)) }
        #expect(throws: _Cassowary.Error.unsatisfiable) { try solver.addConstraint(C(E(y) + -5, .lessThanOrEqual)) }
        solver.updateVariables()
        #expect(x.value == 10)
        #expect(y.value >= 10)
        // Without the first constraint the second fits.
        try solver.removeConstraint(first)
        try solver.addConstraint(C(E(x) + -20, .equal))
        #expect(value(x, solver) == 20)
    }

    @Test func incrementalChangesMatchAFreshSolve() throws {
        let solver = _Cassowary.Solver()
        let left = V("left"), width = V("width"), right = V("right")
        try solver.addConstraint(C(E(right) - E(left) - E(width), .equal))
        try solver.addConstraint(C(E(left) + -20, .equal))
        var widthConstraint = C(E(width) + -100, .equal)
        try solver.addConstraint(widthConstraint)
        #expect(value(right, solver) == 120)
        for w in [50.0, 300, 0, 75] {
            try solver.removeConstraint(widthConstraint)
            widthConstraint = C(E(width) + -w, .equal)
            try solver.addConstraint(widthConstraint)
            #expect(value(right, solver) == 20 + w)
        }
        #expect(throws: _Cassowary.Error.duplicate) { try solver.addConstraint(widthConstraint) }
        #expect(throws: _Cassowary.Error.unknownConstraint) { try solver.removeConstraint(C(E(left), .equal)) }
    }

    @Test func manyConstraintsStayConsistent() throws {
        // A chain of 200 boxes, each 10 wide with 2 between, then the chain squeezed into 1000.
        let solver = _Cassowary.Solver()
        var previous: V?
        var lefts: [V] = []
        for i in 0..<200 {
            let l = V("l\(i)")
            lefts.append(l)
            if let previous { try solver.addConstraint(C(E(l) - E(previous) + -12, .equal, strength: _LayoutEngine.strength(.defaultHigh))) }
            else { try solver.addConstraint(C(E(l), .equal)) }
            previous = l
        }
        solver.updateVariables()
        #expect(lefts[199].value == 12 * 199)
        try solver.addConstraint(C(E(lefts[199]) + -1000, .lessThanOrEqual))
        solver.updateVariables()
        #expect(lefts[199].value == 1000)
        #expect(lefts[0].value == 0)
    }
}
}
