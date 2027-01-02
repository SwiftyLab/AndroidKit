import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct ProminenceReader: View {
    @Environment(\.badgeProminence) private var badge
    @Environment(\.lineHeight) private var lineHeight
    @Environment(\.refresh) private var refresh
    var body: some View {
        Text("badge \(badge == .increased) line \(lineHeight != nil) refresh \(refresh != nil)")
    }
}

private struct RefreshCaller: View {
    @Environment(\.refresh) private var refresh
    var body: some View {
        Button("Refresh") { Task { await refresh?() } }
    }
}

private struct ToolbarBlocks: View {
    var body: some View {
        NavigationStack {
            Text("Body")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Text("One") }
                    ToolbarItem(placement: .topBarTrailing) { Text("Two") }
                    ToolbarItem(placement: .topBarTrailing) { Text("Three") }
                }
        }
    }
}

@MainActor final class Counter {
    var count = 0
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct SystemModifierTests {
        @Test func transformEffectsSetTheWrapperTransform() async {
            let hosted = Hosted(
                VStack {
                    Text("Moved").transformEffect(CGAffineTransform(translationX: 5, y: 9))
                    Text("Projected").projectionEffect(ProjectionTransform(CGAffineTransform(scaleX: 2, y: 3)))
                }
            )
            await hosted.settle()
            let transforms = hosted.all(_SwiftUIContainerView.self).map(\.transform)
            #expect(transforms.contains { $0.tx == 5 && $0.ty == 9 && $0.a == 1 })
            #expect(transforms.contains { $0.a == 2 && $0.d == 3 })
        }

        @Test func aTurnAboutZIsARotationAndAboutYShrinksX() {
            let z = _flattenedRotation(.degrees(90), axis: (0, 0, 1))
            let plain = CGAffineTransform(rotationAngle: .pi / 2)
            #expect(abs(z.a - plain.a) < 1e-9 && abs(z.b - plain.b) < 1e-9 && abs(z.c - plain.c) < 1e-9 && abs(z.d - plain.d) < 1e-9)
            let y = _flattenedRotation(.degrees(60), axis: (0, 1, 0))
            #expect(abs(y.a - 0.5) < 1e-9)
            #expect(abs(y.d - 1) < 1e-9)
            #expect(_flattenedRotation(.degrees(30), axis: (0, 0, 0)) == .identity)
        }

        @Test func environmentValuesReachTheirReaders() async {
            let hosted = Hosted(
                ProminenceReader()
                    .badgeProminence(.increased)
                    .lineHeight(.loose)
                    .refreshable {}
            )
            await hosted.settle()
            #expect(hosted.label("badge true line true refresh true") != nil)

            let plain = Hosted(ProminenceReader())
            await plain.settle()
            #expect(plain.label("badge false line false refresh false") != nil)
        }

        @Test func theRefreshActionRunsTheRefreshableClosure() async {
            let counter = Counter()
            let hosted = Hosted(RefreshCaller().refreshable { counter.count += 1 })
            await hosted.settle()
            await hosted.tap(text: "Refresh")
            await hosted.settle(until: { counter.count == 1 })
            #expect(counter.count == 1)
        }

        @Test func sensoryFeedbackPlaysWhenItsTriggerChanges() async {
            struct Host: View {
                @State var value = 0
                var body: some View {
                    Button("Bump \(value)") { value += 1 }
                        .sensoryFeedback(.success, trigger: value)
                        .sensoryFeedback(.impact(weight: .heavy), trigger: value) { _, new in new > 1 }
                }
            }
            let hosted = Hosted(Host())
            await hosted.settle()
            await hosted.tap(text: "Bump 0")
            await hosted.settle()
            #expect(hosted.label("Bump 1") != nil)
        }

        @Test func concentricRectanglesUseTheirFixedRadiiAndSquareConcentricCorners() {
            let rect = CGRect(x: 0, y: 0, width: 100, height: 50)
            #expect(ConcentricRectangle().path(in: rect).boundingRect == rect)
            let fixed: ConcentricRectangle = .rect(corners: .fixed(10))
            #expect(fixed.path(in: rect).contains(CGPoint(x: 50, y: 1)))
            #expect(!fixed.path(in: rect).contains(CGPoint(x: 1, y: 1)))
            #expect(ConcentricRectangle().path(in: rect).contains(CGPoint(x: 1, y: 1)))
            let mixed = ConcentricRectangle(uniformTopCorners: .fixed(12), uniformBottomCorners: .concentric)
            #expect(mixed.animatableData.radii == [12, 12, 0, 0])
        }

        @Test func toolbarBlocksOfThreeItemsShowEachItem() async {
            let hosted = Hosted(ToolbarBlocks())
            await hosted.settle()
            let texts = Set(hosted.all(UIView.self).compactMap { view -> String? in
                (view as? UILabel)?.attributedText?.string ?? (view as? UIButton)?.title(for: .normal)
            })
            #expect(texts.contains("Body"))
            #expect(_ToolbarList.items(of: ToolbarContentBuilder.buildBlock(
                ToolbarItem { Text("A") }, ToolbarItem { Text("B") }, ToolbarItem { Text("C") })).count == 3)
        }

        @Test func transitionValuesBuild() {
            #expect(AdaptableTabBarPlacement.automatic == .automatic)
            #expect(TabBarMinimizeBehavior.onScrollDown != .never)
            _ = AnyTransition.identity
            let transition: SymbolEffectTransition = .symbolEffect
            _ = transition
            _ = Image(systemName: "star").allowedDynamicRange(.high).symbolVariableValueMode(nil)
            _ = Text("t").typesettingLanguage(.automatic)
        }
    }
}

struct SavedScreen: Codable, Hashable {
    let id: Int
}

@Suite struct NavigationPathCodingTests {
    @Test func aCodablePathRoundTrips() throws {
        var path = NavigationPath()
        path.append(SavedScreen(id: 4))
        path.append("details")
        path.append(7)
        let data = try JSONEncoder().encode(try #require(path.codable))
        let restored = NavigationPath(try JSONDecoder().decode(NavigationPath.CodableRepresentation.self, from: data))
        #expect(restored == path)
        #expect(restored.count == 3)
        // Last element first, a type name then its JSON.
        let strings = try JSONDecoder().decode([String].self, from: data)
        #expect(strings.count == 6)
        #expect(strings[1] == "7")
    }

    @Test func aPathWithAValueThatIsntCodableHasNoCodableForm() {
        struct Plain: Hashable {}
        var path = NavigationPath()
        path.append(Plain())
        #expect(path.codable == nil)
    }
}
