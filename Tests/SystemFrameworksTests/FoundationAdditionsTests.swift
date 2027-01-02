import Foundation
import Testing
import UIKit

/// Foundation and Core Graphics API that iOS has and Android's Foundation lacks: geometry comparisons, app group
/// containers, the measurement and name format styles, and AttributedString's ranges and inline intents.
@Suite struct FoundationAdditionsTests {
    // MARK: Geometry

    @Test func geometryEqualTo() {
        #expect(CGSize(width: 2, height: 3).equalTo(CGSize(width: 2, height: 3)))
        #expect(!CGSize(width: 2, height: 3).equalTo(CGSize(width: 3, height: 2)))
        #expect(CGPoint(x: 1, y: 1).equalTo(CGPoint(x: 1, y: 1)))
        #expect(!CGPoint(x: 1, y: 1).equalTo(.zero))
        #expect(CGRect(x: 0, y: 0, width: 4, height: 4).equalTo(CGRect(x: 0, y: 0, width: 4, height: 4)))
        // As CGRectEqualToRect, which standardizes: a negative size covers the same area.
        #expect(CGRect(x: 4, y: 4, width: -4, height: -4).equalTo(CGRect(x: 0, y: 0, width: 4, height: 4)))
        #expect(!CGRect(x: 0, y: 0, width: 4, height: 4).equalTo(CGRect(x: 0, y: 0, width: 4, height: 5)))
    }

    // MARK: App groups

    @Test func appGroupContainerIsAFolderOfTheApp() throws {
        let identifier = "group.example.tests.\(UUID().uuidString)"
        let url = try #require(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier))
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(url.lastPathComponent == identifier)
        #expect(url.path.hasPrefix(NSHomeDirectory()))
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue)
        // The same folder each time, and it holds files.
        #expect(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) == url)
        try Data("hi".utf8).write(to: url.appendingPathComponent("file.txt"))
        #expect(try Data(contentsOf: url.appendingPathComponent("file.txt")) == Data("hi".utf8))
    }

    @Test func appGroupIdentifierMustBeOneComponent() {
        for identifier in ["", ".", "..", "a/b", "../escape"] {
            #expect(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) == nil)
        }
    }

    // MARK: Measurements

    private func road(_ meters: Double, _ locale: String, width: Measurement<UnitLength>.FormatStyle.UnitWidth = .abbreviated) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(Measurement<UnitLength>.FormatStyle(width: width, locale: Locale(identifier: locale), usage: .road))
    }

    @Test func roadDistancesUseTheLocalesUnits() {
        #expect(road(5000, "en_US") == "3.1 mi")
        #expect(road(50, "en_US") == "160 ft")
        #expect(road(400, "en_US") == "1,300 ft")
        #expect(road(120, "en_GB") == "130 yd")
        #expect(road(5000, "en_GB") == "3.1 mi")
        #expect(road(120, "de_DE") == "120 m")
        #expect(road(400, "de_DE") == "400 m")
        #expect(road(12345, "de_DE") == "12,3 km")
        #expect(road(5000, "en_US", width: .wide) == "3.1 miles")
        // Singular for the number shown, 0.9998 mi rounded to 1.
        #expect(road(1609, "en_US", width: .wide) == "1 mile")
        #expect(road(5000, "en_US", width: .narrow) == "3.1mi")
        // Languages without unit names show symbols.
        #expect(road(5000, "fr_FR", width: .wide) == "5 km")
    }

    @Test func generalUsageAndProvidedUnits() {
        let us = Locale(identifier: "en_US")
        let distance = Measurement(value: 10, unit: UnitLength.kilometers)
        #expect(distance.formatted(Measurement<UnitLength>.FormatStyle(width: .abbreviated, locale: us, usage: .asProvided)) == "10 km")
        let general = distance.formatted(Measurement<UnitLength>.FormatStyle(width: .abbreviated, locale: us))
        #expect(general.hasSuffix(" mi") && general.hasPrefix("6.2"))
        let rounded = Measurement<UnitLength>.FormatStyle(
            width: .abbreviated, locale: us, usage: .asProvided,
            numberFormatStyle: .number.precision(.fractionLength(2)))
        #expect(Measurement(value: 1.5, unit: UnitLength.meters).formatted(rounded) == "1.50 m")
        // The static factory and `formatted(_:)` take the style as on iOS.
        _ = distance.formatted(.measurement(width: .abbreviated, usage: .road))
        _ = distance.formatted()
    }

    @Test func temperaturesForTheWeather() {
        let temperature = Measurement(value: 21.5, unit: UnitTemperature.celsius)
        let us = Measurement<UnitTemperature>.FormatStyle(width: .abbreviated, locale: Locale(identifier: "en_US"), usage: .weather)
        #expect(temperature.formatted(us) == "70.7°F")
        let de = Measurement<UnitTemperature>.FormatStyle(width: .abbreviated, locale: Locale(identifier: "de_DE"), usage: .weather)
        #expect(temperature.formatted(de) == "21,5°C")
        let wide = Measurement<UnitTemperature>.FormatStyle(width: .wide, locale: Locale(identifier: "en_US"), usage: .asProvided)
        #expect(temperature.formatted(wide) == "21.5 degrees Celsius")
    }

    // MARK: Names

    @Test func nameStyles() {
        var name = PersonNameComponents()
        name.namePrefix = "Dr."
        name.givenName = "John"
        name.middleName = "Ronald"
        name.familyName = "Appleseed"
        #expect(name.formatted(.name(style: .short)) == "John")
        #expect(name.formatted(.name(style: .medium)) == "John Appleseed")
        #expect(name.formatted(.name(style: .default)) == "John Appleseed")
        #expect(name.formatted() == "John Appleseed")
        #expect(name.formatted(.name(style: .long)) == "Dr. John Ronald Appleseed")
        #expect(name.formatted(.name(style: .abbreviated)) == "JA")
        name.nickname = "Johnny"
        #expect(name.formatted(.name(style: .short)) == "Johnny")

        var familyOnly = PersonNameComponents()
        familyOnly.familyName = "Appleseed"
        #expect(familyOnly.formatted(.name(style: .short)) == "Appleseed")
        #expect(PersonNameComponents().formatted(.name(style: .medium)) == "")
    }

    @Test func eastAsianNamesPutTheFamilyNameFirst() {
        var name = PersonNameComponents()
        name.givenName = "太郎"
        name.familyName = "山田"
        #expect(name.formatted(.name(style: .medium)) == "山田太郎")
        #expect(name.formatted(.name(style: .abbreviated)) == "山")
    }

    // MARK: AttributedString

    @Test func nsRangeOfAnAttributedStringCountsUTF16() throws {
        var text = AttributedString("héllo 👋 world")
        let world = try #require(text.range(of: "world"))
        #expect(NSRange(world, in: text) == NSRange(location: 9, length: 5))
        #expect(NSRange(text.startIndex..<text.endIndex, in: text) == NSRange(location: 0, length: 14))
        #expect(Range(NSRange(location: 9, length: 5), in: text) == world)
        #expect(Range(NSRange(location: 10, length: 5), in: text) == nil)
        #expect(Range(NSRange(location: NSNotFound, length: 0), in: text) == nil)
        text[world].link = URL(string: "https://example.com")
        let ranges = text.runs.map { NSRange($0.range, in: text) }
        #expect(ranges == [NSRange(location: 0, length: 9), NSRange(location: 9, length: 5)])
    }

    @Test func inlinePresentationIntentIsAnAttribute() throws {
        var text = AttributedString("plain bold")
        let bold = try #require(text.range(of: "bold"))
        text[bold].inlinePresentationIntent = .stronglyEmphasized
        let intents = text.runs.map { $0.inlinePresentationIntent }
        #expect(intents == [nil, .stronglyEmphasized])
        #expect(InlinePresentationIntent.stronglyEmphasized.rawValue == 2)
        var container = AttributeContainer()
        container.inlinePresentationIntent = [.emphasized, .code]
        text.mergeAttributes(container)
        #expect(text.runs.allSatisfy { $0.inlinePresentationIntent?.contains(.code) == true })
    }
}
