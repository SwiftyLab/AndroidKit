// A Cassowary incremental simplex solver (Badros, Borning and Stuckey), the algorithm Auto Layout is
// built on. It's ported from the kiwi solver, whose licence is below: constraints are added and removed one at a
// time, and each change re-optimizes the tableau from where it was rather than solving from scratch.
//
// Required constraints must hold: adding one that can't throws `_Cassowary.Error.unsatisfiable` and
// leaves the solver as it was. Other constraints have a strength and are satisfied as well as possible, in
// strength order, as Auto Layout satisfies priorities from the highest down: the errors of the strongest
// constraints are minimized first, then those of the next strength, and so on (the objective is
// lexicographic, as in Cassowary's symbolic strengths, rather than one weighted sum in which enough weaker
// constraints could outweigh a stronger one). Edit variables aren't
// supported: callers change a constraint by removing it and adding the new one.
//
// The solver is ported from kiwi (https://github.com/nucleic/kiwi), with changes, under the Modified BSD License:
//
// Copyright (c) 2013-2026, Nucleic Development Team
//
// All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are met:
//
// Redistributions of source code must retain the above copyright notice, this
// list of conditions and the following disclaimer.
//
// Redistributions in binary form must reproduce the above copyright notice, this
// list of conditions and the following disclaimer in the documentation and/or
// other materials provided with the distribution.
//
// Neither the name of the Nucleic Development Team nor the names of its
// contributors may be used to endorse or promote products derived from this
// software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
// ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
// WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED.  IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE
// FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
// DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
// SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
// CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
// OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

/// Namespace for the solver's types.
enum _Cassowary {
    enum Error: Swift.Error, Equatable {
        case unsatisfiable
        case duplicate
        case unknownConstraint
        /// The objective is unbounded: can't happen with positive strengths, kept for safety.
        case internalError
    }

    enum Relation: Equatable { case lessThanOrEqual, equal, greaterThanOrEqual }

    /// A solver variable. Its `value` is updated by `Solver.updateVariables()`.
    final class Variable: Hashable, CustomStringConvertible {
        let id: Int
        let name: String
        var value: Double = 0
        nonisolated(unsafe) private static var nextID = 0

        init(_ name: String = "") {
            Variable.nextID += 1
            id = Variable.nextID
            self.name = name
        }

        static func == (a: Variable, b: Variable) -> Bool { a === b }
        func hash(into h: inout Hasher) { h.combine(id) }
        var description: String { name.isEmpty ? "v\(id)" : name }
    }

    /// A linear expression: the sum of `terms` plus `constant`.
    struct Expression: CustomStringConvertible {
        var terms: [(Variable, Double)] = []
        var constant: Double = 0

        init(_ constant: Double = 0) { self.constant = constant }
        init(_ v: Variable, _ coefficient: Double = 1) { terms = [(v, coefficient)] }

        static func + (a: Expression, b: Expression) -> Expression {
            var r = a
            r.terms += b.terms
            r.constant += b.constant
            return r
        }
        static func - (a: Expression, b: Expression) -> Expression { a + b * -1 }
        static func * (a: Expression, k: Double) -> Expression {
            var r = a
            r.terms = r.terms.map { ($0.0, $0.1 * k) }
            r.constant *= k
            return r
        }
        static func + (a: Expression, k: Double) -> Expression { var r = a; r.constant += k; return r }

        /// The same expression with each variable once and zero terms dropped, in variable order.
        var reduced: Expression {
            var r = Expression(constant)
            // Layout expressions have a handful of terms: merging in place costs less than hashing them (every
            // full layout pass reduces each constraint's expression).
            if terms.count <= 24 {
                var merged: [(Variable, Double)] = []
                merged.reserveCapacity(terms.count)
                for (v, c) in terms {
                    if let i = merged.firstIndex(where: { $0.0 === v }) { merged[i].1 += c } else { merged.append((v, c)) }
                }
                merged.removeAll { abs($0.1) < _Cassowary.epsilon }
                if merged.count > 1 { merged.sort { $0.0.id < $1.0.id } }
                r.terms = merged
                return r
            }
            var sums: [Variable: Double] = [:]
            var order: [Variable] = []
            for (v, c) in terms {
                if sums[v] == nil { order.append(v) }
                sums[v, default: 0] += c
            }
            r.terms = order.sorted { $0.id < $1.id }.compactMap { v in
                let c = sums[v]!
                return abs(c) < _Cassowary.epsilon ? nil : (v, c)
            }
            return r
        }

        var value: Double { terms.reduce(constant) { $0 + $1.0.value * $1.1 } }

        var description: String {
            var parts = terms.map { "\($0.1) * \($0.0)" }
            parts.append("\(constant)")
            return parts.joined(separator: " + ")
        }
    }

    /// `expression relation 0`, with a strength. Strengths at or above `required` must hold.
    final class Constraint {
        let expression: Expression
        let relation: Relation
        let strength: Double

        init(_ expression: Expression, _ relation: Relation, strength: Double = _Cassowary.required) {
            self.expression = expression.reduced
            self.relation = relation
            self.strength = min(strength, _Cassowary.required)
        }

        var isRequired: Bool { strength >= _Cassowary.required }
    }

    static let required: Double = 1_001_001_000
    static let epsilon: Double = 1.0e-8

    @inline(__always) static func nearZero(_ x: Double) -> Bool { abs(x) < epsilon }

    // MARK: Tableau

    struct Symbol: Hashable {
        enum Kind: UInt8 { case invalid, external, slack, error, dummy }
        let id: Int
        let kind: Kind
        static let invalid = Symbol(id: 0, kind: .invalid)
        var isValid: Bool { kind != .invalid }
        /// Slack and error symbols are restricted to non-negative values and can be pivoted.
        var isPivotable: Bool { kind == .slack || kind == .error }
        static func == (a: Symbol, b: Symbol) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    final class Row {
        var cells: [Symbol: Double]
        var constant: Double

        init(_ constant: Double = 0) { cells = [:]; self.constant = constant }
        init(copying other: Row) { cells = other.cells; constant = other.constant }

        func add(_ value: Double) -> Double { constant += value; return constant }

        func insert(_ symbol: Symbol, _ coefficient: Double = 1) {
            let c = (cells[symbol] ?? 0) + coefficient
            if _Cassowary.nearZero(c) { cells[symbol] = nil } else { cells[symbol] = c }
        }

        func insert(_ row: Row, _ coefficient: Double = 1) {
            constant += row.constant * coefficient
            for (s, c) in row.cells { insert(s, c * coefficient) }
        }

        func remove(_ symbol: Symbol) { cells[symbol] = nil }

        func reverseSign() {
            constant = -constant
            for (s, c) in cells { cells[s] = -c }
        }

        /// Solves `0 = row` for `symbol`, which must be in the row: the row becomes `symbol = ...`.
        func solve(for symbol: Symbol) {
            let k = -1.0 / cells[symbol]!
            cells[symbol] = nil
            constant *= k
            for (s, c) in cells { cells[s] = c * k }
        }

        /// Solves `lhs = row` for `rhs`: the row becomes `rhs = ...`.
        func solve(for lhs: Symbol, _ rhs: Symbol) {
            insert(lhs, -1)
            solve(for: rhs)
        }

        func coefficient(for symbol: Symbol) -> Double { cells[symbol] ?? 0 }

        /// Replaces `symbol` by `row`; false if it wasn't in this row.
        @discardableResult
        func substitute(_ symbol: Symbol, _ row: Row) -> Bool {
            guard let c = cells.removeValue(forKey: symbol) else { return false }
            insert(row, c)
            return true
        }
    }

    /// The marker and other symbol that track a constraint in the tableau.
    struct Tag {
        var marker = Symbol.invalid
        var other = Symbol.invalid
    }

    // MARK: Solver

    final class Solver {
        private var constraints: [ObjectIdentifier: (Constraint, Tag)] = [:]
        private var rows: [Symbol: Row] = [:]
        /// The rows each symbol may be in, so a pivot visits those instead of the whole tableau. Entries are
        /// left behind when a symbol cancels out of a row or the row goes, so each is checked when used.
        private var columns: [Symbol: Set<Symbol>] = [:]
        /// While true, the objective waits: `batch` optimizes once after all its changes.
        private var isBatching = false
        private var vars: [Variable: Symbol] = [:]
        private var objective = Objective()
        private var artificial: Row?
        private var nextSymbolID = 0

        init() {}

        var constraintCount: Int { constraints.count }

        func hasConstraint(_ c: Constraint) -> Bool { constraints[ObjectIdentifier(c)] != nil }

        func addConstraint(_ c: Constraint) throws {
            let key = ObjectIdentifier(c)
            guard constraints[key] == nil else { throw Error.duplicate }
            var tag = Tag()
            let row = createRow(c, &tag)
            var subject = chooseSubject(row, tag)
            if !subject.isValid && allDummies(row) {
                guard _Cassowary.nearZero(row.constant) else {
                    undoObjective(tag, c)
                    throw Error.unsatisfiable
                }
                subject = tag.marker
            }
            if !subject.isValid {
                guard try addWithArtificialVariable(row) else {
                    undoObjective(tag, c)
                    throw Error.unsatisfiable
                }
            } else {
                row.solve(for: subject)
                substitute(subject, row)
                setRow(subject, row)
            }
            constraints[key] = (c, tag)
            if !isBatching { try optimizeObjective() }
        }

        /// Makes many changes, optimizing once after them all: the tableau stays feasible in between, which is
        /// all that adding and removing need.
        func batch(_ changes: () -> Void) {
            isBatching = true
            changes()
            isBatching = false
            try? optimizeObjective()
        }

        func removeConstraint(_ c: Constraint) throws {
            guard let (_, tag) = constraints.removeValue(forKey: ObjectIdentifier(c)) else { throw Error.unknownConstraint }
            removeErrorEffects(c, tag)
            if rows.removeValue(forKey: tag.marker) == nil {
                guard let (leaving, row) = markerLeavingRow(tag.marker) else { throw Error.internalError }
                rows[leaving] = nil
                row.solve(for: leaving, tag.marker)
                substitute(tag.marker, row)
            }
            columns[tag.marker] = nil
            if tag.other.isValid, rows[tag.other] == nil { pruneColumn(tag.other) }
            if !isBatching { try optimizeObjective() }
        }

        /// Copies the solution into each variable's `value`.
        func updateVariables() {
            for (v, s) in vars { v.value = rows[s]?.constant ?? 0 }
        }

        /// A variable's current value, without `updateVariables()`.
        func value(of v: Variable) -> Double {
            guard let s = vars[v] else { return 0 }
            return rows[s]?.constant ?? 0
        }

        // MARK: Internals

        private func newSymbol(_ kind: Symbol.Kind) -> Symbol {
            nextSymbolID += 1
            return Symbol(id: nextSymbolID, kind: kind)
        }

        private func symbol(for v: Variable) -> Symbol {
            if let s = vars[v] { return s }
            let s = newSymbol(.external)
            vars[v] = s
            return s
        }

        /// The tableau row for a constraint, with its slack, error or dummy symbols, which go in `tag`.
        private func createRow(_ c: Constraint, _ tag: inout Tag) -> Row {
            let expr = c.expression
            let row = Row(expr.constant)
            for (v, coefficient) in expr.terms where !_Cassowary.nearZero(coefficient) {
                let s = symbol(for: v)
                if let basic = rows[s] { row.insert(basic, coefficient) } else { row.insert(s, coefficient) }
            }
            switch c.relation {
            case .lessThanOrEqual, .greaterThanOrEqual:
                let k: Double = c.relation == .lessThanOrEqual ? 1 : -1
                let slack = newSymbol(.slack)
                tag.marker = slack
                row.insert(slack, k)
                if !c.isRequired {
                    let error = newSymbol(.error)
                    tag.other = error
                    row.insert(error, -k)
                    objective.insert(error, strength: c.strength)
                }
            case .equal:
                if !c.isRequired {
                    let plus = newSymbol(.error), minus = newSymbol(.error)
                    tag.marker = plus
                    tag.other = minus
                    row.insert(plus, -1)
                    row.insert(minus, 1)
                    objective.insert(plus, strength: c.strength)
                    objective.insert(minus, strength: c.strength)
                } else {
                    let dummy = newSymbol(.dummy)
                    tag.marker = dummy
                    row.insert(dummy)
                }
            }
            if row.constant < 0 { row.reverseSign() }
            return row
        }

        /// Takes back the objective terms `createRow` added for a constraint that couldn't be added.
        private func undoObjective(_ tag: Tag, _ c: Constraint) {
            if tag.marker.kind == .error { objective.remove(tag.marker) }
            if tag.other.kind == .error { objective.remove(tag.other) }
        }

        private func chooseSubject(_ row: Row, _ tag: Tag) -> Symbol {
            var best = Symbol.invalid
            for s in row.cells.keys where s.kind == .external && (!best.isValid || s.id < best.id) { best = s }
            if best.isValid { return best }
            if tag.marker.isPivotable, row.coefficient(for: tag.marker) < 0 { return tag.marker }
            if tag.other.isPivotable, row.coefficient(for: tag.other) < 0 { return tag.other }
            return .invalid
        }

        private func allDummies(_ row: Row) -> Bool { row.cells.keys.allSatisfy { $0.kind == .dummy } }

        private func addWithArtificialVariable(_ row: Row) throws -> Bool {
            let art = newSymbol(.slack)
            setRow(art, Row(copying: row))
            artificial = Row(copying: row)
            try optimize(artificial!)
            let success = _Cassowary.nearZero(artificial!.constant)
            artificial = nil
            guard success else {
                // The artificial variable is still basic, and its row is the only one with the new
                // constraint's symbols: dropping it leaves the tableau equivalent to before (unlike
                // kiwi, which pivots it in and leaves the solver inconsistent). The pivots made on the
                // way may have left the objective short of its optimum.
                rows[art] = nil
                removeColumn(art)
                if !isBatching { try optimizeObjective() }
                return false
            }
            if let r = rows.removeValue(forKey: art) {
                if r.cells.isEmpty { return success }
                let entering = anyPivotableSymbol(r)
                guard entering.isValid else { return false }
                r.solve(for: art, entering)
                substitute(entering, r)
                setRow(entering, r)
            }
            removeColumn(art)
            return success
        }

        private func setRow(_ symbol: Symbol, _ row: Row) {
            rows[symbol] = row
            for s in row.cells.keys { columns[s, default: []].insert(symbol) }
        }

        /// Takes a symbol out of every row and the objective.
        private func removeColumn(_ symbol: Symbol) {
            for key in columns.removeValue(forKey: symbol) ?? [] { rows[key]?.remove(symbol) }
            objective.remove(symbol)
        }

        /// Drops a column's entries for rows that no longer have the symbol.
        private func pruneColumn(_ symbol: Symbol) {
            guard let keys = columns[symbol] else { return }
            let live = keys.filter { rows[$0]?.cells[symbol] != nil }
            columns[symbol] = live.isEmpty ? nil : live
        }

        private func substitute(_ symbol: Symbol, _ row: Row) {
            if let keys = columns.removeValue(forKey: symbol) {
                var changed: [Symbol] = []
                for key in keys where rows[key]?.substitute(symbol, row) == true { changed.append(key) }
                if !changed.isEmpty {
                    for s in row.cells.keys { columns[s, default: []].formUnion(changed) }
                }
            }
            objective.substitute(symbol, row)
            artificial?.substitute(symbol, row)
        }

        private func optimizeObjective() throws { try optimize { objective.enteringSymbol() } }

        private func optimize(_ objective: Row) throws { try optimize { enteringSymbol(objective) } }

        private func optimize(entering enteringSymbol: () -> Symbol) throws {
            var iterations = 0
            while true {
                let entering = enteringSymbol()
                guard entering.isValid else { return }
                guard let (leaving, row) = leavingRow(entering) else { throw Error.internalError }
                rows[leaving] = nil
                row.solve(for: leaving, entering)
                substitute(entering, row)
                setRow(entering, row)
                iterations += 1
                if iterations > 100_000 { throw Error.internalError }
            }
        }

        /// The objective's non-dummy symbol with a negative coefficient and the lowest ID (Bland's rule).
        private func enteringSymbol(_ objective: Row) -> Symbol {
            var best = Symbol.invalid
            for (s, c) in objective.cells where s.kind != .dummy && c < 0 && (!best.isValid || s.id < best.id) { best = s }
            return best
        }

        private func anyPivotableSymbol(_ row: Row) -> Symbol {
            var best = Symbol.invalid
            for s in row.cells.keys where s.isPivotable && (!best.isValid || s.id < best.id) { best = s }
            return best
        }

        /// The row that limits how far `entering` can grow: the minimum ratio test.
        private func leavingRow(_ entering: Symbol) -> (Symbol, Row)? {
            var ratio = Double.greatestFiniteMagnitude
            var found: (Symbol, Row)?
            for s in columns[entering] ?? [] where s.kind != .external {
                guard let row = rows[s] else { continue }
                let c = row.coefficient(for: entering)
                guard c < 0 else { continue }
                let r = -row.constant / c
                if r < ratio || (r == ratio && found.map { s.id < $0.0.id } == true) {
                    ratio = r
                    found = (s, row)
                }
            }
            return found
        }

        /// The row to pivot a removed constraint's marker out of.
        private func markerLeavingRow(_ marker: Symbol) -> (Symbol, Row)? {
            var r1 = Double.greatestFiniteMagnitude, r2 = Double.greatestFiniteMagnitude
            var first: (Symbol, Row)?, second: (Symbol, Row)?, third: (Symbol, Row)?
            for s in (columns[marker] ?? []).sorted(by: { $0.id < $1.id }) {
                guard let row = rows[s] else { continue }
                let c = row.coefficient(for: marker)
                if c == 0 { continue }
                if s.kind == .external {
                    if third == nil { third = (s, row) }
                } else if c < 0 {
                    let r = -row.constant / c
                    if r < r1 { r1 = r; first = (s, row) }
                } else {
                    let r = row.constant / c
                    if r < r2 { r2 = r; second = (s, row) }
                }
            }
            return first ?? second ?? third
        }

        private func removeErrorEffects(_ c: Constraint, _ tag: Tag) {
            if tag.marker.kind == .error { removeMarkerEffects(tag.marker, c.strength) }
            if tag.other.kind == .error { removeMarkerEffects(tag.other, c.strength) }
        }

        private func removeMarkerEffects(_ marker: Symbol, _ strength: Double) {
            if let row = rows[marker] { objective.insert(row, -1, strength: strength) } else { objective.insert(marker, -1, strength: strength) }
        }
    }

    /// The solver's objective: one row of errors per strength, minimized strongest first.
    struct Objective {
        /// The rows by strength, strongest first.
        private var tiers: [(strength: Double, row: Row)] = []

        private mutating func row(_ strength: Double) -> Row {
            if let t = tiers.first(where: { $0.strength == strength }) { return t.row }
            let row = Row()
            let i = tiers.firstIndex { $0.strength < strength } ?? tiers.count
            tiers.insert((strength, row), at: i)
            return row
        }

        mutating func insert(_ symbol: Symbol, _ coefficient: Double = 1, strength: Double) {
            row(strength).insert(symbol, coefficient)
        }

        mutating func insert(_ other: Row, _ coefficient: Double, strength: Double) {
            row(strength).insert(other, coefficient)
        }

        func remove(_ symbol: Symbol) { for t in tiers { t.row.remove(symbol) } }

        func substitute(_ symbol: Symbol, _ row: Row) { for t in tiers { t.row.substitute(symbol, row) } }

        /// The non-dummy symbol whose coefficients, strongest first, start with a negative one (entering it
        /// lowers the strongest errors it changes), with the lowest ID (Bland's rule).
        func enteringSymbol() -> Symbol {
            var decided = Set<Symbol>()
            var best = Symbol.invalid
            for t in tiers {
                for (s, c) in t.row.cells where s.kind != .dummy && !decided.contains(s) {
                    decided.insert(s)
                    if c < 0, !best.isValid || s.id < best.id { best = s }
                }
            }
            return best
        }
    }
}
