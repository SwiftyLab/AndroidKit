import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform
@testable import UIKitThemes

extension SharedStateTests {
@MainActor @Suite struct ThemePresetTests {
    private static let presets: [UITheme] = [.oneUI, .hyperOS, .colorOS, .oxygenOS, .originOS, .nothingOS]

    @Test(arguments: [
        ("samsung", "One UI"), ("Xiaomi", "HyperOS"), ("Redmi", "HyperOS"), ("POCO", "HyperOS"), ("OPPO", "ColorOS"),
        ("realme", "ColorOS"), ("OnePlus", "OxygenOS"), ("vivo", "OriginOS"), ("iQOO", "OriginOS"), ("Nothing", "Nothing OS"),
        ("CMF", "Nothing OS"), ("Google", "Material"), ("", "Material"),
    ])
    func matchingDeviceGoesByManufacturer(manufacturer: String, theme: String) {
        let system = HeadlessSystem()
        system.device = DeviceDetails(name: "Phone", model: "Phone", manufacturer: manufacturer, systemVersion: "15", apiLevel: 35)
        SystemPlatforms.override = system
        defer { SystemPlatforms.override = nil }
        #expect(UITheme.matchingDevice.name == theme)
    }

    @Test func namesResolve() {
        func named(_ name: String) -> UITheme? { UITheme._preset(named: name) { _themeNamed($0, $1) } }
        for (name, theme) in [("oneUI", UITheme.oneUI), ("hyperos", .hyperOS), ("ColorOS", .colorOS), ("oxygenOS", .oxygenOS),
                              ("originOS", .originOS), ("nothingOS", .nothingOS), ("MatchingDevice", .matchingDevice)] {
            #expect(named(name) == theme)
        }
        for theme in Self.presets { #expect(named(theme.name) == theme) }
        #expect(named("twoUI") == nil)
    }

    @Test func textIsReadableInEveryPreset() {
        func luminance(_ color: UIColor) -> CGFloat {
            func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(color._r) + 0.7152 * linear(color._g) + 0.0722 * linear(color._b)
        }
        let backgrounds: [KeyPath<UITheme.Colors, UITheme.Color>] = [
            \.systemBackground, \.secondarySystemBackground, \.tertiarySystemBackground,
            \.systemGroupedBackground, \.secondarySystemGroupedBackground, \.tertiarySystemGroupedBackground,
        ]
        for theme in Self.presets {
            let colors = theme.withoutDeviceColors().colors
            for (style, level) in [(UIUserInterfaceStyle.light, UIUserInterfaceLevel.base), (.dark, .base), (.dark, .elevated)] {
                let traits = UITraitCollection { $0.userInterfaceStyle = style; $0.userInterfaceLevel = level }
                for text in [\UITheme.Colors.label, \.secondaryLabel, \.link] {
                    for background in backgrounds {
                        let front = colors[keyPath: text].resolved(with: traits), back = colors[keyPath: background].resolved(with: traits)
                        #expect(front._a == 1 && back._a == 1)
                        let (a, b) = (luminance(front), luminance(back))
                        let contrast = (max(a, b) + 0.05) / (min(a, b) + 0.05)
                        #expect(contrast >= 4.5, "\(theme.name) \(text) on \(background), \(style) \(level): \(contrast)")
                    }
                }
            }
        }
    }

    @Test func filledButtonsPairTheThemesTintWithItsOnPrimary() {
        defer { UITheme.current = .iOSCompatible }
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        var filled = UIButton.Configuration.filled()
        func title(tint: UIColor) -> UIColor { filled._foregroundColor(tint: tint).resolvedColor(with: dark) }
        let white = UIColor(red: 1, green: 1, blue: 1, alpha: 1), black = UIColor(red: 0, green: 0, blue: 0, alpha: 1)
        #expect(title(tint: .tintColor).resolvedColor(with: UITraitCollection { $0.userInterfaceStyle = .dark; $0.theme = .iOS }) == white)
        UITheme.current = .nothingOS.withoutDeviceColors()
        #expect(title(tint: .tintColor) == black)
        #expect(title(tint: .systemRed) == .white)
        filled.baseBackgroundColor = .systemRed
        #expect(title(tint: .tintColor) == .white)
    }

    @Test func presetsFollowTheDeviceUnlessToldNotTo() {
        let system = HeadlessSystem()
        system.colors = DeviceColors(light: ["primary": 0xFF11_2233], dark: [:])
        SystemPlatforms.override = system
        _SystemEnvironment.deviceColorsDidChange()
        defer {
            SystemPlatforms.override = nil
            _SystemEnvironment.deviceColorsDidChange()
        }
        let light = UITraitCollection(userInterfaceStyle: .light), device = UIColor(red: 0x11 / 255, green: 0x22 / 255, blue: 0x33 / 255, alpha: 1)
        for theme in Self.presets + [.material] {
            #expect(theme.colors._followsDevice)
            #expect(theme.colors.primary.resolved(with: light) == device && theme.colors.link.resolved(with: light) == device)
            let own = theme.withoutDeviceColors()
            #expect(!own.colors._followsDevice && own.name == theme.name && own.typography == theme.typography)
            #expect(own.colors.primary.resolved(with: light) != device)
        }
        #expect(UITheme.iOS.withoutDeviceColors() == .iOS)
    }
}
}
