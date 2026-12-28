import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite struct ScaledLayoutInteractionTests {
        typealias Expression = _Cassowary.Expression
        typealias Constraint = _Cassowary.Constraint

        @Test func removingARedundantBoundAfterRescalingReportsALostMarker() throws {
            let solver = _Cassowary.Solver()
            let leading = _Cassowary.Variable("leading")
            let trailing = _Cassowary.Variable("trailing")
            let seed = Constraint(Expression(leading), .equal)
            let equal = Constraint(Expression(trailing) - Expression(leading), .equal)
            try solver.addConstraint(seed)
            try solver.addConstraint(equal)
            try solver.removeConstraint(seed)

            // The same distance expressed in billionths of the original unit. Solving for
            // either edge scales the marker below the solver's coefficient tolerance.
            let total = (Expression(leading) + Expression(trailing)) * 1_000_000_000
            let centered = Constraint(total, .equal)
            let limit = Constraint(total + 100, .greaterThanOrEqual)
            try solver.addConstraint(centered)
            try solver.addConstraint(limit)
            solver.updateVariables()
            #expect(leading.value == 0 && trailing.value == 0)
            try solver.removeConstraint(equal)
            try solver.removeConstraint(centered)
            #expect(solver.constraintCount == 1 && solver.hasConstraint(limit))
            #expect(throws: _Cassowary.Error.internalError) { try solver.removeConstraint(limit) }
            #expect(solver.constraintCount == 0 && !solver.hasConstraint(limit))
        }

        @Test func transientHighPrecisionPreferenceDoesNotLeaveAnActiveConstraint() throws {
            let solver = _Cassowary.Solver()
            let position = _Cassowary.Variable("position")
            let origin = Constraint(Expression(position), .equal, strength: 750)
            try solver.addConstraint(origin)
            // At this scale a unit contribution to the same priority is lost to rounding.
            // Add and withdraw the temporary preference in a single layout pass.
            let scaled = Constraint(Expression(position, 0x1p55) + 1, .equal, strength: 750)
            solver.batch {
                do {
                    try solver.addConstraint(scaled)
                    try solver.removeConstraint(scaled)
                } catch {
                    Issue.record(error)
                }
            }
            #expect(solver.constraintCount == 1 && !solver.hasConstraint(scaled))
            #expect(solver.value(of: position) == 0)
            #expect(throws: _Cassowary.Error.internalError) { try solver.removeConstraint(origin) }
            #expect(solver.constraintCount == 0)
            #expect(throws: _Cassowary.Error.unknownConstraint) { try solver.removeConstraint(origin) }
        }

        private struct BadgeStyle: _CodableThemePart, CustomReflectable {
            var radius: CGFloat = 4
            var opacity: CGFloat = 0.75

            // This style exposes an unnamed preview alongside its editable properties.
            var customMirror: Mirror {
                let children: [Mirror.Child] = [("radius", radius), (nil, radius * 2), ("opacity", opacity)]
                return Mirror(self, children: children)
            }
        }

        private struct Preview: Decodable {
            var badge = BadgeStyle()

            init(from decoder: Decoder) throws {
                try _ThemeChanges(decoder).change(&badge, "badge")
            }
        }

        @MainActor @Test func unnamedPreviewDoesNotHideNamedThemeChanges() throws {
            let data = Data(#"{"badge":{"radius":8,"opacity":1.5}}"#.utf8)
            let preview = try JSONDecoder().decode(Preview.self, from: data)
            let badge = UIView(frame: CGRect(x: 0, y: 0, width: 32, height: 16))
            badge.layer.cornerRadius = preview.badge.radius
            badge.alpha = preview.badge.opacity
            #expect(badge.layer.cornerRadius == 8)
            #expect(badge.alpha == 0.75)
        }
    }
}
