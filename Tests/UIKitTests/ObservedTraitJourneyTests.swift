import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ObservedTraitJourneyTests {
        private enum Route: UITraitDefinition { static var defaultValue: String { "" } }
        private enum Scale: UITraitDefinition { static var defaultValue: CGFloat? { nil } }
        private enum Fare: UITraitDefinition { static var defaultValue: Double { 0 } }
        private enum Ceiling: UITraitDefinition { static var defaultValue: Double? { nil } }
        private enum Page: UITraitDefinition { static var defaultValue: Int { 0 } }
        private enum Selection: UITraitDefinition { static var defaultValue: Int? { nil } }
        private enum Weight: UITraitDefinition { static var defaultValue: UIFont.Weight { .regular } }
        private enum Rate: UITraitDefinition {
            enum Speed: Double { case normal = 1, fast = 2 }
            static var defaultValue: Speed { .normal }
        }

        @Test func composingTraitCollectionsPreservesTypesAndOverridesOnlyTheChosenPage() {
            let settings: [UITraitCollection] = [
                UITraitCollection(Route.self, value: "West"),
                UITraitCollection(UITraitPreferredContentSizeCategory.self, value: .extraLarge),
                UITraitCollection(Weight.self, value: .bold),
                UITraitCollection(Rate.self, value: .fast),
                UITraitCollection(UITraitUserInterfaceStyle.self, value: .dark),
                UITraitCollection(UITraitSystemPrefersReducedResourceUsage.self, value: true),
                UITraitCollection(UITraitDisplayScale.self, value: 2),
                UITraitCollection(Scale.self, value: 1.25),
                UITraitCollection(Fare.self, value: 8.5),
                UITraitCollection(Ceiling.self, value: 15.5),
                UITraitCollection(Page.self, value: 2),
                UITraitCollection(Selection.self, value: 4)
            ]
            let trip = UITraitCollection(traitsFrom: settings)
            let next = UITraitCollection(traitsFrom: [trip, UITraitCollection(Page.self, value: 3)])
            #expect(next[Page.self] == 3 && trip[Page.self] == 2 && next[Selection.self] == 4)
            #expect(next[Scale.self] == 1.25 && next[Fare.self] == 8.5 && next[Ceiling.self] == 15.5)
            #expect(next[Rate.self] == .fast && next[Weight.self] == .bold && next[Route.self] == "West")
            #expect(next.userInterfaceStyle == .dark && next.displayScale == 2)
            #expect(next.preferredContentSizeCategory == .extraLarge && next.systemPrefersReducedResourceUsage)
        }

        private struct Refresh: UIViewInvalidating {
            let index: Int
            init(_ index: Int) { self.index = index }
            func invalidate(view: UIView) {
                MainActor.assumeIsolated { (view as? Panel)?.changes.append(index) }
            }
        }

        private final class Panel: UIView {
            var changes: [Int] = []
            @Invalidating(Refresh(1), Refresh(2), Refresh(3)) var group3 = 0
            @Invalidating(Refresh(1), Refresh(2), Refresh(3), Refresh(4)) var group4 = 0
            @Invalidating(Refresh(1), Refresh(2), Refresh(3), Refresh(4), Refresh(5)) var group5 = 0
            @Invalidating(Refresh(1), Refresh(2), Refresh(3), Refresh(4), Refresh(5), Refresh(6)) var group6 = 0
            @Invalidating(Refresh(1), Refresh(2), Refresh(3), Refresh(4), Refresh(5), Refresh(6), Refresh(7)) var group7 = 0
            @Invalidating(Refresh(1), Refresh(2), Refresh(3), Refresh(4), Refresh(5), Refresh(6), Refresh(7), Refresh(8)) var group8 = 0
            @Invalidating(Refresh(1), Refresh(2), Refresh(3), Refresh(4), Refresh(5), Refresh(6), Refresh(7), Refresh(8), Refresh(9)) var group9 = 0
            @Invalidating(Refresh(1), Refresh(2), Refresh(3), Refresh(4), Refresh(5), Refresh(6), Refresh(7), Refresh(8), Refresh(9), Refresh(10)) var group10 = 0
        }

        @Test func compoundRefreshersRunInOrderAndSkipUnchangedValues() {
            let panel = Panel()
            let fields: [ReferenceWritableKeyPath<Panel, Int>] = [
                \.group3, \.group4, \.group5, \.group6, \.group7, \.group8, \.group9, \.group10
            ]
            for (offset, field) in fields.enumerated() {
                panel.changes.removeAll()
                panel[keyPath: field] = 1
                panel[keyPath: field] = 1
                #expect(panel.changes == Array(1...(offset + 3)))
            }
        }

        private struct InsetBadge: UIShapeProvider {
            let margin: CGFloat
            func resolve(in context: UIShape.ResolutionContext) -> UIShape.Resolved {
                context.contentShape.inset(by: margin)
            }
        }

        @Test func aCustomShapeResolvesAgainstEachNewContentRect() {
            let provider = UIShape(InsetBadge(margin: 3))
            let wrapped = UIShape(provider)
            for width in [CGFloat(100), 250] {
                let bounds = CGRect(x: 10, y: 20, width: width, height: 50)
                let context = UIShape.ResolutionContext(_contentRect: bounds)
                let shape = wrapped.resolve(in: context)
                #expect(shape == provider.resolve(in: context))
                #expect(shape.boundingRect == bounds.insetBy(dx: 3, dy: 3))
            }
        }

        @Test func formattingDescriptorReadsOnlyTheSelectedRuns() {
            typealias Keys = AttributeScopes.UIKitAttributes
            var route = AttributedString("East")
            route[Keys.UnderlineStyleAttribute.self] = .single
            route[Keys.ForegroundColorAttribute.self] = .blue
            var end = AttributedString(" closed")
            end[Keys.StrikethroughStyleAttribute.self] = .single
            let line = route + end
            let all = UITextFormattingViewController.FormattingDescriptor(string: line)
            let name = UITextFormattingViewController.FormattingDescriptor(string: line[line.startIndex..<line.index(line.startIndex, offsetByCharacters: 4)])
            #expect(all.underlinePresent && all.strikethroughPresent)
            #expect(name.underlinePresent && !name.strikethroughPresent && name.textColors == [.blue])
        }
    }
}
