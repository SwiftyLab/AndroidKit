import CoreText
import Foundation
import Testing
import UIKit

extension SharedStateTests {
    @MainActor @Suite struct FontCollectionQueryTests {
        init() { useTestFonts() }

        @Test func customSortAndDistinctAttributesAgreeWithTheAvailableFaces() throws {
            let collection = CTFontCollectionCreateFromAvailableFonts(nil)
            let alphabetic = CTFontCollectionCopyFontAttribute(collection, kCTFontNameAttribute, [.standardSort, .unique])
            let names = alphabetic.compactMap { $0 as? String }
            #expect(names == names.sorted() && !names.isEmpty)
            func name(_ descriptor: CTFontDescriptor) -> String {
                CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String ?? ""
            }
            let sorted = CTFontCollectionCreateMatchingFontDescriptorsSortedWithCallback(collection, { first, second, _ in
                if name(first) == name(second) { return .compareEqualTo }
                return name(first) > name(second) ? .compareLessThan : .compareGreaterThan
            }, nil)
            let descriptors = try #require(sorted as? [CTFontDescriptor])
            #expect(descriptors.map(name) == Array(names.reversed()))
            #expect(Set(names).count == names.count)
            let familyKey = kCTFontFamilyNameAttribute as String
            let nameKey = kCTFontNameAttribute as String
            let keys = NSSet(array: [familyKey, nameKey])
            let rows = try #require(CTFontCollectionCopyFontAttributes(collection, keys, .unique) as? [[String: String]])
            #expect(rows.compactMap { $0[nameKey] }.sorted() == names)
            let families = rows.compactMap { $0[familyKey] }
            #expect(families.count == names.count)
            let unique = try #require(CTFontCollectionCopyFontAttribute(collection, kCTFontFamilyNameAttribute, .unique) as? [String])
            #expect(unique.sorted() == Set(families).sorted())

            // Installed descriptors can carry a file URL. Match the advertised family without
            // reopening the file, whose internal PostScript name can differ from its catalog name.
            let family = try #require(unique.contains("Roboto") ? "Roboto" : unique.sorted().first)
            let selected = CTFontDescriptorCreateWithAttributes([familyKey: family])
            let expected = rows.filter { $0[familyKey] == family }.compactMap { $0[nameKey] }.sorted()
            try #require(!expected.isEmpty)
            let original = CTFontCollectionCreateWithFontDescriptors(nil, ["source": "empty"])
            #expect(CTFontCollectionCreateMatchingFontDescriptors(original) == nil)
            let all = CTFontCollectionCreateCopyWithFontDescriptors(original, [CTFontDescriptorCreateWithAttributes([:])], nil)
            let query = CTFontCollectionCreateCopyWithFontDescriptors(all, [selected, selected], ["source": "family"])
            let matches = CTFontCollectionCopyFontAttribute(query, kCTFontNameAttribute, .standardSort)
            #expect(matches.compactMap { $0 as? String } == expected)
            let unchanged = CTFontCollectionCopyFontAttribute(all, kCTFontNameAttribute, .standardSort)
            #expect(unchanged.compactMap { $0 as? String } == names)
        }

        @Test func sortingWithoutACallbackOrdersDescriptorsByFamily() throws {
            let all = CTFontCollectionCreateFromAvailableFonts(nil)
            let sorted = try #require(CTFontCollectionCreateMatchingFontDescriptorsSortedWithCallback(all, nil, nil) as? [CTFontDescriptor])
            let names = sorted.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }
            #expect(!names.isEmpty && names == names.sorted())
        }

        @Test func changingFeaturesReplacesOnlyTheMatchingSelector() throws {
            let font = CTFontCreateWithName("Roboto", 16, nil)
            let base = CTFontCopyFontDescriptor(font)
            let first = CTFontDescriptorCreateCopyWithFeature(base, 1, 2)
            let second = CTFontDescriptorCreateCopyWithFeature(first, 3, 4)
            let changed = CTFontDescriptorCreateCopyWithFeature(second, 1, 5)
            let copy = CTFontCreateCopyWithAttributes(font, 22, nil, changed)
            #expect(CTFontGetSize(copy) == 22 && CTFontGetSize(font) == 16)
            #expect(CTFontCopyFeatureSettings(copy)?.count == 2)
            #expect(CTFontCopyFeatureSettings(font) == nil)
            let features = CTFontCopyAttribute(copy, kCTFontFeaturesAttribute) as? NSArray
            #expect(features?.count == CTFontCopyFeatures(copy)?.count)
            let axes = CTFontCopyAttribute(copy, kCTFontVariationAxesAttribute) as? NSArray
            #expect(axes?.count == CTFontCopyVariationAxes(copy)?.count)
        }
    }
}
