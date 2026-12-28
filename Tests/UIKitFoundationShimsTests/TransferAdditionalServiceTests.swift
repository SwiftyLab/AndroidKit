import Foundation
import Testing
@testable import UIKitFoundationShims

/// Providers backed by a document can vend bytes on demand without caching a representation.
private final class DocumentTextProvider: NSItemProvider, @unchecked Sendable {
    override func hasItemConformingToTypeIdentifier(_ identifier: String) -> Bool {
        identifier == "public.plain-text"
    }

    override func loadDataRepresentation(
        forTypeIdentifier identifier: String,
        completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void
    ) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        completionHandler(Data("Document body".utf8), nil)
        progress.completedUnitCount = 1
        return progress
    }
}

@Suite struct TransferAdditionalServiceTests {
    private struct Revision { let number: Int }
    private final class Document: NSObject {
        var revision = Revision(number: 1)
    }

    @Test func nonEquatableRevisionsAreDeliveredForEachAnnouncementUntilInvalidation() {
        let document = Document()
        var old: [Int] = []
        var new: [Int] = []
        let token = document.observe(\.revision, options: [.old, .new]) { _, change in
            if let value = change.oldValue { old.append(value.number) }
            if let value = change.newValue { new.append(value.number) }
        }
        for number in [1, 2, 3] {
            if number == 3 { token.invalidate() }
            let previous = document.revision
            document.revision = Revision(number: number)
            KeyValueObservers.didChange(document, key: "revision", from: previous, to: document.revision)
        }
        #expect(old == [1, 1] && new == [1, 2])
    }

    @Test func documentProviderNegotiatesObjectReadingWithoutRegistration() async {
        let provider = DocumentTextProvider()
        #expect(provider.registeredTypeIdentifiers.isEmpty)
        #expect(provider.canLoadObject(ofClass: NSString.self))
        let value: String? = await withCheckedContinuation { result in
            provider.loadObject(ofClass: NSString.self) { object, _ in
                result.resume(returning: (object as? NSString).map { $0 as String })
            }
        }
        #expect(value == "Document body")
    }

    @Test func undeclaredContentIdentifierSurvivesExportAndLoading() async {
        let provider = NSItemProvider()
        let identifier = "org.example.notebook." + UUID().uuidString.lowercased()
        provider.registerDataRepresentation(forTypeIdentifier: identifier, visibility: .all) { finish in
            finish(Data([1, 7]), nil)
            return nil
        }
        #expect(provider.registeredContentTypes.map(\.identifier) == [identifier])
        let loaded: Data? = await withCheckedContinuation { result in
            _ = provider.loadDataRepresentation(forTypeIdentifier: identifier) { data, _ in
                result.resume(returning: data)
            }
        }
        #expect(loaded == Data([1, 7]))
    }

    @Test func missingMainBundlePluralRuleDoesNotRequestAnyArguments() {
        let result = _LocalizedPlurals.resolvedFormat("Missing %#@unregisteredCount@") { _ in
            Issue.record("There are no variables to resolve without a matching plural rule")
            return nil
        }
        #expect(result == nil)
    }

    @Test func invalidateOnlyTokenRemainsRegisteredAcrossAnnouncements() {
        let document = Document()
        var cancellations = 0
        let registration = NSKeyValueObservation(_invalidate: { cancellations += 1 })
        KeyValueObservers.shared.add(registration, to: document)
        KeyValueObservers.didChange(document, key: "revision", from: nil, to: document.revision)
        #expect(KeyValueObservers.hasObservers(document) && cancellations == 0)
        registration.invalidate()
        registration.invalidate()
        #expect(!KeyValueObservers.hasObservers(document) && cancellations == 1)
    }
}
