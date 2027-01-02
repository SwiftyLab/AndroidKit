import Foundation
import Testing
import UIKitFoundationShims

@Suite struct ItemRepresentationReaderTests {
    private func data(_ provider: NSItemProvider, _ type: String) async throws -> Data {
        try await withCheckedThrowingContinuation { result in
            provider.loadDataRepresentation(forTypeIdentifier: type) { bytes, error in
                if let bytes { result.resume(returning: bytes) }
                else { result.resume(throwing: error ?? CocoaError(.fileReadUnknown)) }
            }
        }
    }

    @Test func lazyWriterExportsTheSameContentsToItemAndFileReaders() async throws {
        let provider = NSItemProvider()
        provider.registerObject(ofClass: NSString.self, visibility: .ownProcess) { finish in
            finish("café" as NSString, nil)
            return nil
        }
        let type = try #require(provider.registeredContentTypes.first)
        let expected = Data("café".utf8)
        #expect(provider._immediateValue(forTypeIdentifier: type.identifier) as? Data == expected)
        let item: Data? = await withCheckedContinuation { result in
            provider.loadItem(forTypeIdentifier: type.identifier) { value, _ in
                result.resume(returning: value as? Data)
            }
        }
        #expect(item == expected)
        for inPlace in [false, true] {
            let copy: Data? = await withCheckedContinuation { result in
                provider.loadFileRepresentation(for: type, openInPlace: inPlace) { url, shared, _ in
                    // The temporary copy is valid only while the callback runs.
                    result.resume(returning: shared ? nil : url.flatMap { try? Data(contentsOf: $0) })
                }
            }
            #expect(copy == expected)
        }
    }

    @Test func fileAndLinkRepresentationsHaveDifferentReaders() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let bytes = Data([0, 1, 255])
        try bytes.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let source = try #require(NSItemProvider(contentsOf: file))
        let type = try #require(source.registeredTypeIdentifiers.first)
        #expect(source._immediateValue(forTypeIdentifier: type) as? Data == bytes)
        let item: URL? = await withCheckedContinuation { result in
            source.loadItem(forTypeIdentifier: type) { value, _ in result.resume(returning: value as? URL) }
        }
        #expect(item == file)
        let link = NSItemProvider()
        link.registerObject(file)
        let loaded: URL? = await withCheckedContinuation { result in
            link.loadObject(ofClass: URL.self) { value, _ in result.resume(returning: value) }
        }
        #expect(loaded == file)
        #expect(try await data(link, "public.file-url") == bytes)
    }

    @Test func missingPayloadsReportWhichConversionFailed() async {
        let provider = NSItemProvider()
        provider.registerFileRepresentation(for: .plainText) { finish in finish(nil, false, nil); return nil }
        provider.registerItem(forTypeIdentifier: "public.url") { finish, _, _ in finish?(nil, nil) }
        for type in ["public.plain-text", "public.url", "public.png"] {
            do {
                _ = try await data(provider, type)
                Issue.record("Unexpected payload for \(type)")
            } catch {
                #expect((error as NSError).domain == NSItemProviderErrorDomain)
                #expect((error as NSError).code == NSItemProvider.ErrorCode.itemUnavailableError.rawValue)
            }
        }
        let urlError: Int? = await withCheckedContinuation { result in
            provider.loadObject(ofClass: URL.self) { _, error in result.resume(returning: (error as NSError?)?.code) }
        }
        #expect(urlError == NSItemProvider.ErrorCode.unexpectedValueClassError.rawValue)
        let textError: Int? = await withCheckedContinuation { result in
            NSItemProvider().loadObject(ofClass: String.self) { _, error in
                result.resume(returning: (error as NSError?)?.code)
            }
        }
        #expect(textError == NSItemProvider.ErrorCode.unavailableCoercionError.rawValue)
    }

    @Test func collectionOperatorsFilterAndDeduplicateProjectedValues() {
        let rows = [4, 2, 4, 6].map { ["score": $0] }
        let record: [String: Any] = ["rows": rows, "mixed": [1, "missing", 4], "scalar": 3]
        for (key, expected) in [("rows.@min.score", 2), ("rows.@max.score", 6), ("rows.@avg.score", 4),
                                ("mixed.@sum", 5), ("mixed.@avg", 2.5), ("scalar.@count", 1)] {
            let predicate = NSPredicate(format: "%K == %@", argumentArray: [key, expected])
            #expect(predicate.evaluate(with: record), "Failed aggregate \(key)")
        }
        let path = _PredicateKeyPath.components("rows.@distinctUnionOfObjects.score")
        #expect(_PredicateKeyPath.value(of: record, path: path) as? [Int] == [4, 2, 6])
        let descending = NSSortDescriptor(key: nil, ascending: false)
        #expect(descending.compare("A" as NSString, to: "B" as NSString) == .orderedDescending)
        let byLength = NSSortDescriptor(key: nil, ascending: true) { left, right in
            NSNumber(value: String(describing: left).count).compare(NSNumber(value: String(describing: right).count))
        }
        #expect(byLength.compare("aa" as NSString, to: "b" as NSString) == .orderedDescending)
    }
}
