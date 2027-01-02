// LocalizedStringResource and String(localized:), which App Intents' API is written in. They come from
// UIKitFoundationShims, which AppIntents re-exports as Foundation does on iOS.

import AppIntents
import Foundation
import Testing

@Suite struct LocalizedStringResourceTests {
    @Test func literalIsKeyAndValue() {
        let resource: LocalizedStringResource = "Open the catalog"
        #expect(resource.key == "Open the catalog")
        #expect(resource.table == nil)
        #expect(resource.bundle == .main)
        #expect(String(localized: resource) == "Open the catalog")
    }

    @Test func interpolationBecomesFormatSpecifiers() {
        let name = "Gardens"
        let copies = 3
        let resource: LocalizedStringResource = "Hold \(name) × \(copies) at 100% for \(2.5) days"
        #expect(resource.key == "Hold %@ × %lld at 100%% for %lf days")
        #expect(String(localized: resource) == "Hold Gardens × 3 at 100% for 2.500000 days")
    }

    @Test func nestedResourceAndUnsigned() {
        let inner: LocalizedStringResource = "inner \(1)"
        let outer: LocalizedStringResource = "outer \(inner) \(UInt8(7))"
        #expect(outer.key == "outer %@ %llu")
        #expect(String(localized: outer) == "outer inner 1 7")
    }

    @Test func keyWithDefaultValueAndLocale() {
        var resource = LocalizedStringResource("catalog.title", defaultValue: "Catalog", comment: "A screen title.")
        resource.locale = Locale(identifier: "en_US")
        #expect(resource.key == "catalog.title")
        #expect(resource.locale.identifier == "en_US")
        #expect(String(localized: resource) == "Catalog")
        #expect(String(localized: "Plain \(4)") == "Plain 4")
        #expect(String(localized: "greeting.key", defaultValue: "Hello") == "Hello")
    }

    @Test func equalityAndConvertible() {
        let a: LocalizedStringResource = "Same \(1)"
        let b: LocalizedStringResource = "Same \(1)"
        let c: LocalizedStringResource = "Same \(2)"
        #expect(a == b)
        #expect(a != c)
        #expect(Set([a, b, c]).count == 2)
        let convertible: any CustomLocalizedStringResourceConvertible = a
        #expect(convertible.localizedStringResource == a)
    }
}
