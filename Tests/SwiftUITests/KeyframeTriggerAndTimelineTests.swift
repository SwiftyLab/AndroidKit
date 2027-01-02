import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct PriceStyleProbe: View {
    @Environment(\.font) private var font
    let expected: Font
    let caption: String
    var body: some View {
        Text(verbatim: font == expected ? caption : "Incorrect style")
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct KeyframeTriggerAndTimelineTests {
        @Test func changingTheTriggerRestartsAnInstantTrackAndSettlesBackAtRest() async {
            var samples: [Double] = []
            func render(_ value: Double) -> Text {
                samples.append(value)
                return Text(verbatim: value == 1 ? "Ready" : "Updating")
            }
            func indicator(_ count: Int) -> some View {
                KeyframeAnimator(initialValue: 1.0, trigger: count) { value in
                    render(value)
                } keyframes: { _ in
                    KeyframeTrack { LinearKeyframe(2.0, duration: 0) }
                }
            }
            let host = Hosted(indicator(0))
            await host.settle()
            #expect(host.texts == ["Ready"])
            for count in 1...2 {
                samples.removeAll()
                host.controller.rootView = indicator(count)
                await host.settle(until: { samples.count >= 2 && host.texts == ["Ready"] })
                #expect(samples.count >= 2)
                #expect(samples.last == 1)
                #expect(host.texts == ["Ready"])
            }
        }

        @Test func manuallyInvalidatingAPausedTimelineReadsTheUpdatedValue() async throws {
            var itemCount = 2
            var refresh: TimelineViewDefaultContext?
            func content(_ context: TimelineViewDefaultContext) -> Text {
                refresh = context
                return Text(verbatim: "\(itemCount) items")
            }
            let host = Hosted(TimelineView(.animation(paused: true)) { context in
                content(context)
            })
            await host.settle()
            #expect(host.texts == ["2 items"])
            let current = try #require(refresh)
            #expect(current.cadence == .live)
            itemCount = 5
            current.invalidateTimelineContent()
            await host.settle(until: { host.texts == ["5 items"] })
            #expect(host.texts == ["5 items"])
        }

        @Test func environmentStylesUseBodyWhenTheParentHasNoFont() {
            let host = Hosted(VStack {
                PriceStyleProbe(expected: Font.body.bold(), caption: "Total").bold()
                PriceStyleProbe(expected: Font.body.italic(), caption: "Estimate").italic()
                PriceStyleProbe(expected: Font.body.monospaced(), caption: "SKU").fontDesign(.monospaced)
                PriceStyleProbe(expected: Font.body.monospacedDigit(), caption: "19.95").monospacedDigit()
                PriceStyleProbe(expected: Font.title.bold(), caption: "Orders").bold().font(.title)
            }.font(nil).foregroundColor(.blue))
            #expect(host.texts == ["Total", "Estimate", "SKU", "19.95", "Orders"])
        }

        @Test func iconOnlyActionsKeepTheirRolesAndInvokeTheCorrectNestedHandler() throws {
            var actions: [String] = []
            let host = Hosted(Menu("Tools") {
                Menu {
                    Button(role: .destructive) { actions.append("clear") } label: { Image(systemName: "trash") }
                } label: { Image(systemName: "folder") }
                Section {
                    Button { actions.append("copy") } label: { Image(systemName: "doc") }
                } header: { Image(systemName: "star") }
            })
            let button = try #require(host.all(_MenuButton.self).first)
            let menu = try #require(button.menu)
            let groups = menu.children.compactMap { $0 as? UIMenu }
            try #require(groups.count == 2)
            #expect(groups.map(\.title) == ["", ""])
            #expect(groups[1].options.contains(.displayInline))
            let clear = try #require(groups[0].children.first as? UIAction)
            let copy = try #require(groups[1].children.first as? UIAction)
            #expect(clear.title.isEmpty && copy.title.isEmpty)
            #expect(clear.attributes.contains(.destructive))
            #expect(!copy.attributes.contains(.destructive))
            copy._handler(copy)
            clear._handler(clear)
            #expect(actions == ["copy", "clear"])
        }
    }
}
