import Foundation
import Testing
import UIKitFoundationShims

@Suite struct ItemTransferJourneyTests {
    @Test func copyingAProviderSnapshotsTheAvailableRepresentations() async throws {
        let provider = NSItemProvider(item: "memo", typeIdentifier: "public.plain-text")
        provider.suggestedName = "notes"
        let copy = try #require(provider.copy() as? NSItemProvider)
        provider.registerObject(ofClass: NSString.self, visibility: .all) { finish in
            finish("expanded memo" as NSString, nil)
            return nil
        }
        #expect(provider.canLoadObject(ofClass: String.self))
        #expect(!provider.canLoadObject(ofClass: URL.self))
        let value: String? = await withCheckedContinuation { result in
            provider.loadObject(ofClass: String.self) { value, _ in result.resume(returning: value) }
        }
        #expect(value == "expanded memo")
        let item: String? = await withCheckedContinuation { result in
            copy.loadItem(forTypeIdentifier: "public.plain-text") { value, _ in result.resume(returning: value as? String) }
        }
        #expect(item == "memo")
        #expect(copy.suggestedName == "notes" && copy.registeredTypeIdentifiers == ["public.plain-text"])
        let text = try NSString.object(withItemProviderData: Data("résumé".utf8), typeIdentifier: "public.plain-text")
        #expect(text == "résumé")
    }

    @Test func linksCrossTheDataAndObjectInterfaces() async throws {
        let link = try #require(URL(string: "https://example.org/notes?id=1"))
        let source = link as NSURL
        let type = try #require(NSURL.writableTypeIdentifiersForItemProvider.first)
        #expect(NSURL.readableTypeIdentifiersForItemProvider.contains(type))
        #expect(source.itemProviderVisibilityForRepresentation(withTypeIdentifier: type) == .all)
        let data: Data? = await withCheckedContinuation { result in
            _ = source.loadData(withTypeIdentifier: type) { bytes, _ in result.resume(returning: bytes) }
        }
        let bytes = try #require(data)
        let decoded = try NSURL.object(withItemProviderData: bytes, typeIdentifier: type)
        #expect(decoded == source)
        let provider = NSItemProvider(object: decoded)
        #expect(provider.canLoadObject(ofClass: URL.self))
        let loaded: URL? = await withCheckedContinuation { result in
            provider.loadObject(ofClass: URL.self) { value, _ in result.resume(returning: value) }
        }
        #expect(loaded == link)
    }

    @Test func copiedFileEditsLeaveTheInPlaceRepresentationUnchanged() async throws {
        let original = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        let contents = Data("first draft".utf8)
        try contents.write(to: original)
        defer { try? FileManager.default.removeItem(at: original) }
        let provider = NSItemProvider()
        provider.registerFileRepresentation(for: .plainText, openInPlace: true) { finish in
            finish(original, true, nil)
            return nil
        }
        #expect(provider.registeredContentTypes(conformingTo: .text) == [.plainText])
        #expect(provider.registeredTypeIdentifiers(fileOptions: .openInPlace) == ["public.plain-text"])
        #expect(provider.hasRepresentationConforming(toTypeIdentifier: "public.text", fileOptions: .openInPlace))
        let opened: URL? = await withCheckedContinuation { result in
            provider.loadFileRepresentation(for: .plainText, openInPlace: true) { file, shared, _ in
                result.resume(returning: shared ? file : nil)
            }
        }
        #expect(opened == original)
        let copied: Bool = await withCheckedContinuation { result in
            provider.loadFileRepresentation(forTypeIdentifier: "public.plain-text") { file, _ in
                guard let file, file != original else { result.resume(returning: false); return }
                do {
                    let bytes = try Data(contentsOf: file)
                    try Data("changes".utf8).write(to: file)
                    result.resume(returning: bytes == contents)
                } catch {
                    result.resume(returning: false)
                }
            }
        }
        #expect(copied)
        #expect(try Data(contentsOf: original) == contents)
    }
}
