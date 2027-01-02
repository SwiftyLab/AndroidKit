@testable import CoreText
import Foundation
import Testing

@Suite struct SparseFontCollectionTests {
    /// A provider can know a face's family before it has a PostScript name.
    private final class PreviewCollection: CTFontCollection, @unchecked Sendable {
        override func matches() -> [CTFontDescriptor] { queries ?? [] }
    }

    private final class FaceToken {
        let index: Int
        init(_ index: Int) { self.index = index }
    }

    @Test func unnamedFacesHaveStableAttributeOrderAndKeepDistinctProviderTokens() throws {
        let family = kCTFontFamilyNameAttribute as String
        let name = kCTFontNameAttribute as String
        let token = "ExampleFaceToken"
        let first = CTFontDescriptor(_attributes: [family: "Harbor", token: FaceToken(1)])
        let second = CTFontDescriptor(_attributes: [family: "Cedar", token: FaceToken(2)])
        let third = CTFontDescriptor(_attributes: [family: "Cedar", name: "Cedar-Bold", token: FaceToken(3)])
        let collection = PreviewCollection(queries: [first, second, third], options: [:])

        let descriptors = try #require(CTFontCollectionCreateMatchingFontDescriptorsSortedWithCallback(collection, nil, nil))
        let ordered = try #require(descriptors as? [CTFontDescriptor])
        #expect(ordered.count == 3)
        #expect(ordered.first === second)
        #expect(ordered.last === first)
        let names = CTFontCollectionCopyFontAttribute(collection, name, [.standardSort])
        #expect(names as? [String] == ["Cedar-Bold"])
        let families = CTFontCollectionCopyFontAttribute(collection, family, [.standardSort, .unique])
        #expect(families as? [String] == ["Harbor", "Cedar"])
        let tokens = CTFontCollectionCopyFontAttribute(collection, token, [.standardSort, .unique])
        #expect(tokens.compactMap { ($0 as? FaceToken)?.index } == [1, 2, 3])
    }
}
