import Foundation
import Testing
@testable import UIKitFoundationShims

@Suite struct ObservationModelFlowTests {
    private final class Entry: NSObject {
        var position = 1
        var title = ""
    }

    @Test func keyPathChangesFollowRegistrationOrderAndInvalidateIndividually() {
        let entry = Entry()
        let observers = _KeyValueObservers<Entry>()
        var events: [String] = []
        let first = observers.observe(entry, \.position, options: [.prior, .old, .new]) { _, change in
            if change.isPrior {
                #expect(change.oldValue == 1 && change.newValue == nil)
                events.append("before")
            } else {
                #expect(change.oldValue == 1 && change.newValue == 2)
                events.append("after")
            }
        }
        let otherKey = observers.observe(entry, \.title, options: [.new]) { _, _ in
            Issue.record("Changing the position must not notify title subscribers")
        }
        let second = observers.observe(entry, \.position, options: [.initial, .new]) { _, change in
            if let value = change.newValue { events.append(String(value)) }
        }
        observers.willChange(entry, \Entry.position)
        entry.position = 2
        observers.didChange(entry, \Entry.position)
        first.invalidate()
        observers.willChange(entry, \Entry.position)
        entry.position = 3
        observers.didChange(entry, \Entry.position)
        #expect(events == ["1", "before", "after", "2", "3"])
        second.invalidate()
        otherKey.invalidate()
        #expect(observers.isEmpty)
    }

    @Test func manyRowsKeepIndependentObservationsAcrossRegistryCleanup() {
        let rows = (0..<80).map { _ in Entry() }
        var changed: [Int] = []
        let observations = rows.enumerated().map { index, row in
            row.observe(\.position, options: [.old, .new]) { _, change in
                #expect(change.oldValue == 1 && change.newValue == 4)
                changed.append(index)
            }
        }
        observations[20].invalidate()
        for index in [79, 20, 0] {
            let row = rows[index]
            row.position = 4
            KeyValueObservers.didChange(row, key: "position", from: 1, to: 4)
        }
        #expect(changed == [79, 0])
        for observation in observations { observation.invalidate() }
        #expect(rows.allSatisfy { !KeyValueObservers.hasObservers($0) })
    }

    @Test func livePredicatesKeepTheirOriginThroughRegistryPruning() {
        let filters = (0..<320).map { NSPredicate(format: "position == %d", $0) }
        let selected = NSDictionary(dictionary: ["position": 172])
        #expect(filters.indices.filter { filters[$0].evaluate(with: selected) } == [172])
        let origins = filters.compactMap { _ShimOrigins.origin(of: $0) }
        #expect(Set(origins).count == filters.count)
        let repeated = NSPredicate(format: "position == %d", 172)
        #expect(_ShimOrigins.origin(of: repeated) == _ShimOrigins.origin(of: filters[172]))
    }

    @Test func familyFirstNamesAndInitialsTrimIndividualComponents() {
        var components = PersonNameComponents()
        components.givenName = " 花 "
        components.familyName = "山田 "
        components.namePrefix = "A"
        components.nameSuffix = "B"
        #expect(components.formatted(.name(style: .short)) == "山田花")
        #expect(components.formatted(.name(style: .long)) == "A山田花B")
        #expect(components.formatted(.name(style: .abbreviated)) == "山")
        components.familyName = nil
        #expect(components.formatted(.name(style: .abbreviated)) == "花")
    }

    @Test func localizingThroughAnExplicitBundlePreservesFallbackValues() {
        let localized: String.LocalizationValue = "Entry \(3)"
        let value = String(localized: localized, bundle: .main, locale: Locale(identifier: "en_US"))
        let fallback = String(localized: "catalog.empty.key", defaultValue: "Empty", bundle: .main)
        #expect(value == "Entry 3")
        #expect(fallback == "Empty")
    }

    @Test func extendedMarkdownPreservesTheLabelAndRemovesTheAttributeDestination() throws {
        let options = AttributedString.MarkdownParsingOptions(allowsExtendedAttributes: true)
        let label = try AttributedString(markdown: "^[**Title**](custom)", options: options)
        #expect(String(label.characters) == "Title")
        #expect(label.link == nil && label.inlinePresentationIntent == .stronglyEmphasized)
    }

    @Test func codeSpansTrimOnePaddingSpaceOnlyForNonblankContent() throws {
        let text = try AttributedString(markdown: "\u{60}  code  \u{60}")
        #expect(String(text.characters) == " code ")
        #expect(text.inlinePresentationIntent == .code)
        let spaces = try AttributedString(markdown: "\u{60}   \u{60}")
        #expect(String(spaces.characters) == "   ")
    }
}
