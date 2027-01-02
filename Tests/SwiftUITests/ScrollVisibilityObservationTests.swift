import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
    @MainActor @Suite struct ScrollVisibilityObservationTests {
        @Test func movingAnEffectBetweenScrollersMovesItsObservationAndVisibility() throws {
            let host = Hosted(Color.clear, size: CGSize(width: 280, height: 340))
            let scrolls = [ScrollViewNode(), ScrollViewNode()]
            let graph = ViewHost()
            graph.view = host.view
            let item = ScrollTrackingNode<_VisualEffectModifier>()
            item.host = graph
            let content = Color.blue.frame(width: 40, height: 40)
                .modifier(_VisualEffectModifier(effect: { _ in [] }))
            item.update(content)
            #expect(item.visibility(along: .vertical) == nil)
            for (index, scroll) in scrolls.enumerated() {
                let viewport = scroll.scrollView
                viewport.frame = CGRect(x: 10, y: 20 + index * 120, width: 180, height: 100)
                viewport.contentInsetAdjustmentBehavior = .never
                viewport.contentSize = CGSize(width: 180, height: 300)
                host.view.addSubview(viewport)
                item.parent = scroll
                let frame = CGRect(x: 20, y: 80, width: 40, height: 40)
                item.place(in: frame, proposal: ProposedViewSize(frame.size), container: viewport)
                let observed = ObjectIdentifier(item)
                #expect(viewport.scrollObservers[observed] != nil)
                let clipped = try #require(item.visibility(along: .vertical))
                #expect(clipped.fraction == 0.5 && !clipped.leading)
                viewport.contentOffset = CGPoint(x: 0, y: 80)
                let shown = try #require(item.visibility(along: .vertical))
                #expect(shown.fraction == 1 && shown.leading)
                if index > 0 { #expect(scrolls[0].scrollView.scrollObservers[observed] == nil) }
            }
            item.unmount()
            for scroll in scrolls {
                #expect(scroll.scrollView.scrollObservers[ObjectIdentifier(item)] == nil)
                scroll.scrollView.removeFromSuperview()
            }
        }

        @Test func emptySelectionFallbackDoesNotWriteUntilThereAreEditableSources() {
            struct Source { let value: Binding<Int> }
            let empty = _sourcesSelection([Source](), \.value, fallback: 3)
            #expect(empty.wrappedValue == 3)
            empty.wrappedValue = 9
            #expect(empty.wrappedValue == 3)
            var values = [2, 4]
            let sources = values.indices.map { index in
                Source(value: Binding(get: { values[index] }, set: { values[index] = $0 }))
            }
            let selected = _sourcesSelection(sources, \.value, fallback: 3)
            #expect(selected.wrappedValue == 2)
            selected.wrappedValue = 9
            #expect(values == [9, 9])
        }
    }
}
