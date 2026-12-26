import Foundation
import Testing
#if canImport(Android)
import Android
#endif

/// The rebuilt libFoundationEssentials.so (Docker/foundation, `make foundation`) makes `Locale.current` the locale of
/// the device's language tag, in the forms Darwin keeps AppleLocale and AppleLanguages in. These are the values iOS
/// gives for a device set to each tag.
@Suite struct DeviceLocaleTests {
    struct Expected: Sendable, CustomTestStringConvertible {
        let tag: String
        let identifier: String
        let measurementSystem: Locale.MeasurementSystem
        let firstWeekday: Int
        var testDescription: String { tag }
    }

    static let devices: [Expected] = [
        Expected(tag: "en-US", identifier: "en_US", measurementSystem: .us, firstWeekday: 1),
        Expected(tag: "en-GB", identifier: "en_GB", measurementSystem: .uk, firstWeekday: 2),
        Expected(tag: "fr-CA", identifier: "fr_CA", measurementSystem: .metric, firstWeekday: 1),
        Expected(tag: "de-DE", identifier: "de_DE", measurementSystem: .metric, firstWeekday: 2),
        Expected(tag: "sr-Latn-RS", identifier: "sr_Latn_RS", measurementSystem: .metric, firstWeekday: 2),
        Expected(tag: "zh-Hant-TW", identifier: "zh_Hant_TW", measurementSystem: .metric, firstWeekday: 1),
    ]

    @Test(arguments: devices) func localeOfTheDeviceTag(_ expected: Expected) {
        let locale = Locale(identifier: expected.tag)
        #expect(locale.identifier(.icu) == expected.identifier)
        #expect(locale.identifier(.bcp47) == expected.tag)
        let current = Locale(identifier: locale.identifier(.icu))
        #expect(current.measurementSystem == expected.measurementSystem)
        #expect(current.usesMetricSystem == (expected.measurementSystem == .metric || expected.measurementSystem == .uk))
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = current
        #expect(calendar.firstWeekday == expected.firstWeekday)
    }

    #if os(Android)
    /// On a device, with the rebuilt library: Locale.current is the locale of persist.sys.locale (set on every
    /// device since Android 7), not en_001.
    @Test func currentIsTheDevicesLocale() throws {
        typealias Getter = @convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<CChar>) -> Int32
        let symbol = try #require(dlopen("libc.so", RTLD_NOW).flatMap { dlsym($0, "__system_property_get") })
        var value = [CChar](repeating: 0, count: 92)
        let length = unsafeBitCast(symbol, to: Getter.self)("persist.sys.locale", &value)
        try #require(length > 0)
        let tag = String(cString: value)
        #expect(Locale.current.identifier == Locale(identifier: tag).identifier(.icu))
        #expect(Locale.preferredLanguages == [Locale(identifier: tag).identifier(.bcp47)])
        #expect(Locale.current.region != .world)
    }
    #endif
}
