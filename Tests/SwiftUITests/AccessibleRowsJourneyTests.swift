import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct EntryRow: Identifiable {
    let id: Int
    let title: String
}

private struct RowPadding: ViewModifier {
    func body(content: Content) -> some View { content.padding(2) }
}

private struct RowGesture: UIGestureRecognizerRepresentable {
    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer { UITapGestureRecognizer() }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct AccessibleRowsJourneyTests {
    private let rows = [EntryRow(id: 12, title: "Blue"), EntryRow(id: 16, title: "Red"), EntryRow(id: 24, title: "Green")]

    @Test func rotorOverloadsLeaveRowsAndTheirActionsAvailableToTalkBack() async {
        let name = "Colors"
        let key = LocalizedStringKey("Colors")
        let resource = LocalizedStringResource("Colors")
        let ranges = [name.startIndex..<name.endIndex]
        var selected: [Int] = []
        let rows = rows
        let content = VStack {
            ForEach(rows) { row in Button(row.title) { selected.append(row.id) } }
        }
        .accessibilityRotor(Text(name)) { AccessibilityRotorEntry(Text(name), id: 12) }
        .accessibilityRotor(resource) { AccessibilityRotorEntry(resource, id: 16) }
        .accessibilityRotor(Text(name), entries: rows, entryID: \.id, entryLabel: \.title)
        .accessibilityRotor(resource, entries: rows, entryID: \.id, entryLabel: \.title)
        .accessibilityRotor(.headings, entries: rows, entryID: \.id, entryLabel: \.title)
        .accessibilityRotor(name, entries: rows, entryID: \.id, entryLabel: \.title)
        let all = content.accessibilityRotor(resource, entries: rows, entryLabel: \.title)
            .accessibilityRotor(key, entries: rows, entryLabel: \.title)
            .accessibilityRotor(.lists, entries: rows, entryLabel: \.title)
            .accessibilityRotor(name, entries: rows, entryLabel: \.title)
        let host = Hosted(all.accessibilityRotor(Text(name), textRanges: ranges)
            .accessibilityRotor(resource, textRanges: ranges)
            .accessibilityRotor(.headings, textRanges: ranges)
            .accessibilityRotor(name, textRanges: ranges))
        #expect(host.texts == rows.map(\.title))
        await host.tap(text: "Green")
        #expect(selected == [24])
    }

    @Test func scopedEntriesRetainRangesAndDoNotRunPreparationDuringConstruction() {
        let namespace = Namespace.ID(raw: 33)
        let title = "Colors"
        let range = title.startIndex..<title.endIndex
        var prepared: [Int] = []
        let resource = LocalizedStringResource("Colors")
        let entries = [
            AccessibilityRotorEntry(Text(title), id: 12, in: namespace, textRange: range) { prepared.append(12) },
            AccessibilityRotorEntry(resource, id: 16, in: namespace, textRange: range) { prepared.append(16) },
            AccessibilityRotorEntry(LocalizedStringKey("Colors"), id: 24, in: namespace, textRange: range) { prepared.append(24) }
        ]
        #expect(entries.allSatisfy { $0.namespace == namespace && $0.textRange == range })
        #expect(prepared.isEmpty)
        entries[1].prepare()
        #expect(prepared == [16])
        typealias Builder = AccessibilityRotorContentBuilder
        let repeated = ForEach(rows, id: \.id) { row in AccessibilityRotorEntry(resource, id: row.id) }
        let group = Builder.buildLimitedAvailability(Builder.buildExpression(repeated))
        let selected = Builder.buildEither(second: group)
        #expect(Builder.buildIf(selected).count == rows.count && Builder.buildIf(nil).count == 0)
    }

    @Test func editableRowsUseStableIDsWhenMovingAndRemovingBoundValues() throws {
        let source = State(initialValue: rows)
        let editable = ForEach(source.projectedValue, editActions: .all) { row in Text(row.wrappedValue.title) }
        let ids = editable.data
        let start = ids.startIndex
        let middle = ids.index(after: start)
        let last = ids.index(before: ids.endIndex)
        #expect(ids.index(start, offsetBy: 2) == last && ids.distance(from: start, to: last) == 2)
        #expect(ids[middle].id == 16 && ids[last].id == 24)
        let item = editable.content(ids[middle])
        let host = Hosted(item)
        #expect(host.texts == ["Red"])
        let move = try #require(item.move)
        move(3)
        #expect(source.wrappedValue.map(\.id) == [12, 24, 16])
        let reordered = ForEach(source.projectedValue, editActions: .all) { row in Text(row.wrappedValue.title) }
        let delete = try #require(reordered.content(reordered.data[0]).delete)
        delete()
        #expect(source.wrappedValue.map(\.id) == [24, 16])
        let dynamic = ForEach(rows) { Text($0.title) }
        #expect(dynamic.modifier(RowPadding()).data.map(\.id) == [12, 16, 24])
        let modifiable = dynamic.onDelete { _ in }.onMove { _, _ in }
        let list = Hosted(VStack { modifiable })
        #expect(list.texts == rows.map(\.title))
        func unconstrained<T>(_: T.Type) -> Int { EditActions<T>.all.rawValue }
        func removable<T: RangeReplaceableCollection>(_: T.Type) -> Int { EditActions<T>.all.rawValue }
        func movable<T: MutableCollection>(_: T.Type) -> Int { EditActions<T>.all.rawValue }
        #expect(unconstrained([Int].self) == 0 && removable([Int].self) == 1 && movable([Int].self) == 2)
    }

    @Test func tapRecognizerAndPanConverterReflectTheMountedCoordinateSpace() async throws {
        let host = Hosted(Text("Blue").padding().gesture(RowGesture()))
        await host.tap(text: "Blue")
        let tap = try #require(host.all(UIView.self).flatMap { $0.gestureRecognizers ?? [] }
            .compactMap { $0 as? UITapGestureRecognizer }.first)
        let view = try #require(tap.view)
        let converter = UIGestureRecognizerRepresentableCoordinateSpaceConverter(recognizer: tap)
        #expect(converter.localLocation == tap.location(in: view))
        #expect(converter.localTranslation == nil && converter.localVelocity == nil)
        let point = CGPoint(x: 20, y: 14)
        #expect(converter.convert(globalPoint: point, to: .global) == point)
        #expect(converter.convert(globalPoint: point) == view.convert(point, from: nil))
        let pan = UIPanGestureRecognizer()
        view.addGestureRecognizer(pan)
        let movement = UIGestureRecognizerRepresentableCoordinateSpaceConverter(recognizer: pan)
        pan.setTranslation(CGPoint(x: 7, y: 3), in: view)
        #expect(movement.localTranslation == pan.translation(in: view))
        #expect(movement.localVelocity == pan.velocity(in: view))
    }

    @Test func spatialInputHistoryDistinguishesMovesCancellationsAndModifiers() {
        typealias Event = SpatialEventCollection.Event
        let start = Event(id: .init(value: 1), timestamp: 2, kind: .touch, location: .zero, phase: .active,
                          modifierKeys: .shift, inputDevicePose: nil)
        var moved = start
        moved.location = CGPoint(x: 5, y: 7)
        var ended = moved
        ended.phase = .ended
        let events = SpatialEventCollection([start, moved, ended])
        #expect(events != SpatialEventCollection([start]) && events == SpatialEventCollection([start, moved, ended]))
        #expect(Set(events).count == 3)
        var iterator = events.makeIterator()
        #expect(iterator.next() == start)
        #expect(iterator.next() == moved)
        #expect(iterator.next() == ended)
        #expect(iterator.next() == nil)
        #expect(SensoryFeedback.impact == .impact(weight: .medium))
        #expect(SensoryFeedback.Weight.light != .heavy)
        #expect(SensoryFeedback.release(.slider) != .selection(.off))
    }
}
}
