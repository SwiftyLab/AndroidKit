import Foundation
import Testing
@testable import UIKitFoundationShims

@Suite struct CollectionEnumerationAndObserverTests {
    @Test func enumerationSnapshotsPreserveOrderAndDictionaryKeys() {
        func values(_ collection: any NSFastEnumeration) -> [String] {
            var iterator = NSFastEnumerationIterator(collection)
            var result: [String] = []
            while let string = iterator.next() as? String { result.append(string) }
            #expect(iterator.next() == nil)
            return result
        }

        let array = NSArray(array: ["b", "a", "b"])
        #expect(values(array) == ["b", "a", "b"])
        #expect(values(NSSet(array: ["b", "a", "b"])).sorted() == ["a", "b"])
        #expect(values(NSOrderedSet(array: ["b", "a", "b"])) == ["b", "a"])
        #expect(values(NSDictionary(dictionary: ["b": 2, "a": 1])).sorted() == ["a", "b"])
        let enumerator = array.reverseObjectEnumerator()
        #expect(values(enumerator) == ["b", "a", "b"])
        #expect(values(enumerator).isEmpty)
    }

    @Test func observerInvalidationStopsFurtherUpdates() {
        final class Counter { var value = 1 }
        let counter = Counter()
        let observers = _KeyValueObservers<Counter>()
        var events: [Int] = []
        #expect(observers.isEmpty)
        let token = observers.observe(counter, \.value, options: [.old, .new, .prior]) { _, change in
            if let value = change.isPrior ? change.oldValue : change.newValue { events.append(value) }
        }
        #expect(!observers.isEmpty)
        observers.willChange(counter, \Counter.value)
        counter.value = 2
        observers.didChange(counter, \Counter.value)
        token.invalidate()
        observers.didChange(counter, \Counter.value)
        #expect(observers.isEmpty && events == [1, 2])
    }

    @Test func failedItemConversionsExposeAnNSError() {
        let error = NSItemProvider.error(.unavailableCoercionError, "Cannot convert")
        #expect(error.domain == NSItemProviderErrorDomain && error.code == -1200)
        #expect(error.localizedDescription == "Cannot convert")
    }
}
