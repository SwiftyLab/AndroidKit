import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct RowMoveAndDeleteCommandTests {
    @Test func boundRowButtonsMoveInEachDirectionAndDeleteAtTheNewPosition() throws {
        let lines = State(initialValue: ["One", "Two", "Three"])
        func press(_ command: Int, at index: Int) throws {
            let rows = ForEach(lines.projectedValue, id: \.self, editActions: EditActions<[String]>(rawValue: 0)) {
                Text($0.wrappedValue)
            }
            let item = rows.content(rows.data[index])
            let host = Hosted(item.environment(\._editModeBinding, Binding.constant(.active)))
            #expect(host.texts == [lines.wrappedValue[index]])
            let buttons = host.all(_ButtonControl.self)
            try #require(buttons.count == 3)
            #expect(buttons[1].isEnabled == (index > 0))
            #expect(buttons[2].isEnabled == (index + 1 < lines.wrappedValue.count))
            buttons[command].sendActions(for: .touchUpInside)
        }
        try press(1, at: 1)
        #expect(lines.wrappedValue == ["Two", "One", "Three"])
        try press(2, at: 0)
        #expect(lines.wrappedValue == ["One", "Two", "Three"])
        try press(0, at: 1)
        #expect(lines.wrappedValue == ["One", "Three"])
    }

    @Test func changingMonthsKeepsSelectionAndRemovesTheDayWithoutAnExplicitEra() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let lower = try #require(calendar.date(from: DateComponents(year: 2096, month: 2, day: 1)))
        let upper = try #require(calendar.date(from: DateComponents(year: 2096, month: 4, day: 1)))
        let initial = DateComponents(year: 2096, month: 2, day: 29)
        let selected = State(initialValue: Set([initial]))
        let host = Hosted(MultiDatePicker("Visits", selection: selected.projectedValue, in: lower..<upper)
            .environment(\.calendar, calendar).environment(\.locale, Locale(identifier: "en_US")))
        await host.settle()
        let buttons = host.all(_ButtonControl.self)
        try #require(buttons.count >= 2)
        buttons[1].sendActions(for: .touchUpInside)
        await host.settle()
        try #require(host.texts.contains("31"))
        await host.tap(text: "31")
        #expect(selected.wrappedValue.compactMap(\.month).sorted() == [2, 3])
        let previous = try #require(host.all(_ButtonControl.self).first)
        previous.sendActions(for: .touchUpInside)
        await host.settle()
        #expect(!host.texts.contains("31"))
        await host.tap(text: "29")
        #expect(selected.wrappedValue.compactMap(\.day) == [31])
    }

    @Test func tabBodiesApplyChangesWithoutMutatingTheOriginalEntries() throws {
        let source = _ResolvedTabContent<Int>(entries: {
            [_TabEntry(content: AnyView(Text("Saved")), label: AnyView(Text("Library")), value: 2)]
        })
        let changed = _ModifiedTabContent(base: source) { $0.badge = "4" }
        let original = try #require(source.body._tabEntries().first)
        let copy = try #require(changed.body._tabEntries().first)
        #expect(original.badge == nil && copy.badge == "4")
        #expect(copy.value == original.value)
        let host = Hosted(VStack {
            Text("Directory")
            TabView { Text("Saved").tabItem { Text("Library") } }
        })
        #expect(host.texts.contains("Saved"))
        let transaction = Transaction()
        #expect(!transaction.tracksVelocity && transaction.scrollTargetAnchor == nil)
    }
}
}
