import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct SnapToOrigin: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        if context.isScrollEnabled { target.rect.origin = .zero }
    }
}

private struct ArchiveReader: View {
    @State var destination: Int? = nil
    var body: some View {
        ScrollViewReader { proxy in
            VStack {
                Button("Newest") { destination = 10 }
                Button("Oldest") { proxy.scrollTo(1, anchor: .top) }
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(1..<11) { number in
                            Text("Page \(number)").frame(height: 100).id(number)
                        }
                    }.scrollTargetLayout()
                }
                .scrollPosition(id: $destination, anchor: .bottom)
                .scrollIndicators(.hidden).scrollBounceBehavior(.always)
                .scrollDismissesKeyboard(.immediately).scrollTargetBehavior(.viewAligned)
                .scrollContentBackground(.hidden).scrollClipDisabled()
                .onScrollPhaseChange { _, _ in }
                .onScrollPhaseChange { _, _, _ in }
            }
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ScrollAnchorJourneyTests {
    @Test func boundIDAndReaderNavigateBothEndsOfTheArchive() async throws {
        let host = Hosted(ArchiveReader(), size: CGSize(width: 400, height: 380))
        let scroll = try #require(host.all(UIScrollView.self).first)
        #expect(!scroll.showsVerticalScrollIndicator)
        #expect(scroll.alwaysBounceVertical && !scroll.alwaysBounceHorizontal)
        #expect(scroll.keyboardDismissMode == .onDrag && scroll.delegate != nil)
        #expect(scroll.contentOffset.y == 0)
        await host.tap(text: "Newest")
        #expect(scroll.contentOffset.y > 0)
        #expect(abs(scroll.contentOffset.y + scroll.bounds.height - scroll.contentSize.height) < 1)
        await host.tap(text: "Oldest")
        #expect(scroll.contentOffset.y == 0)
    }

    @Test func lockedScrollAreaKeepsContentAndSuppressesInput() throws {
        let view = ScrollView { Text("Locked").frame(height: 600) }
            .scrollDisabled(true).scrollIndicators(.visible).scrollBounceBehavior(.basedOnSize)
            .contentMargins(4).contentMargins(.horizontal, 8)
            .contentMargins(.vertical, EdgeInsets(top: 3, leading: 0, bottom: 5, trailing: 0))
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        let host = Hosted(view, size: CGSize(width: 340, height: 360))
        let scroll = try #require(host.all(UIScrollView.self).first)
        #expect(!scroll.isScrollEnabled && !scroll.alwaysBounceVertical)
        #expect(scroll.showsVerticalScrollIndicator)
        #expect(scroll.contentSize.height >= 600 && host.texts == ["Locked"])
    }

    @Test func alignedRestingPlacesRespectTheConfiguredDragLimit() {
        let rects = (0..<10).map { CGRect(x: 0, y: CGFloat($0 * 80), width: 200, height: 80) }
        let original = ScrollTarget(rect: rects[0], anchor: nil)
        let context = ScrollTargetBehaviorContext(originalTarget: original, velocity: .zero,
            contentSize: CGSize(width: 200, height: 800), containerSize: rects[0].size, axes: .vertical,
            environment: EnvironmentValues(), alignmentRects: rects)
        let props = ScrollTargetBehaviorPropertiesContext(axes: .vertical, environment: EnvironmentValues())
        let targets: [(ViewAlignedScrollTargetBehavior, Int)] = [
            (.viewAligned(anchor: .center), 7),
            (.viewAligned(limitBehavior: .alwaysByOne, anchor: .top), 1),
            (.viewAligned(limitBehavior: .alwaysByFew, anchor: .top), 3),
            (.viewAligned(limitBehavior: .automatic), 7)
        ]
        var results: Set<ScrollTarget> = []
        for (behavior, index) in targets {
            var proposal = ScrollTarget(rect: rects[7], anchor: .center)
            let erased = AnyScrollTargetBehavior(behavior)
            #expect(erased.properties(context: props).limitsScrolls)
            erased.updateTarget(&proposal, context: context)
            #expect(proposal.rect == rects[index] && proposal.anchor == nil)
            results.insert(proposal)
        }
        #expect(results.count == 3)
        let home = AnyScrollTargetBehavior(SnapToOrigin())
        #expect(!home.properties(context: props).limitsScrolls)
        var current = ScrollTarget(rect: rects[5], anchor: nil)
        home.updateTarget(&current, context: context)
        #expect(current == original)
    }

    @Test func positionsSeparateUserInputFromProgrammaticDestinations() {
        var position = ScrollPosition(id: "End", anchor: .bottom)
        #expect(position.viewID as? String == "End")
        let initial = position
        position.isPositionedByUser = true
        #expect(initial != position)
        position.scrollTo(point: CGPoint(x: 8, y: 40))
        #expect(position.viewID == nil && !position.isPositionedByUser)
        #expect(position == ScrollPosition(x: 8, y: 40))
        position.scrollTo(x: 2)
        #expect(position.point == nil && position.x == 2 && position.y == nil)
        position.scrollTo(x: 12, y: 60)
        let viewport = ScrollGeometry(contentOffset: position.point ?? .zero, contentSize: CGSize(width: 500, height: 500),
                                      contentInsets: EdgeInsets(), containerSize: CGSize(width: 250, height: 150))
        #expect(viewport.visibleRect == CGRect(x: 12, y: 60, width: 250, height: 150))
        let phases: [ScrollPhase] = [.idle, .tracking, .interacting, .decelerating, .animating]
        #expect(phases.map(\.isScrolling) == [false, true, true, true, true])
        #expect(ScrollContentOffsetAdjustmentBehavior.automatic.adjusts && !ScrollContentOffsetAdjustmentBehavior.disabled.adjusts)
        #expect(Set<ScrollGestureAxisLock>([.automatic, .directional, .disabled]).count == 3)
        let transition = ScrollTransitionConfiguration.interactive(timingCurve: .easeInOut)
        #expect(transition.interactive && transition.timingCurve == .easeInOut)
    }
}
}
