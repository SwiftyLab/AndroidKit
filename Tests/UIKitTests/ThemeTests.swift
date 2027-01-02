import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

extension SharedStateTests {
@MainActor @Suite struct ThemeTests {
    private static var green: UITheme {
        var theme = UITheme.iOS
        theme.name = "Green"
        theme.colors.primary = UITheme.Color(light: .green, dark: .yellow)
        theme.colors.label = UITheme.Color(.brown)
        theme.typography[.body] = .init(size: 30, weight: .bold)
        return theme
    }

    private func withApp(_ body: (UIWindow, UIViewController) throws -> Void) rethrows {
        defer { UITheme.current = .iOSCompatible }
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        defer { app._windows = windows; UIApplication._shared = savedShared }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800)), vc = UIViewController()
        window.rootViewController = vc
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        _TraitChanges.updateAll(fallback: nil)
        try body(window, vc)
    }

    @Test func iOSColorsAndFontsAreUnchanged() {
        let light = UITraitCollection(userInterfaceStyle: .light), dark = UITraitCollection(userInterfaceStyle: .dark)
        let elevated = UITraitCollection { $0.userInterfaceStyle = .dark; $0.userInterfaceLevel = .elevated }
        #expect(UIColor.tintColor.resolvedColor(with: light) == UIColor.systemBlue.resolvedColor(with: light))
        #expect(UIColor.tintColor.resolvedColor(with: dark) == UIColor.systemBlue.resolvedColor(with: dark))
        #expect(UIColor.label.resolvedColor(with: light) == UIColor(red: 0, green: 0, blue: 0, alpha: 1))
        #expect(UIColor.secondaryLabel.resolvedColor(with: dark) == UIColor(red: 235 / 255, green: 235 / 255, blue: 245 / 255, alpha: 0.6))
        #expect(UIColor.systemBackground.resolvedColor(with: dark) == UIColor(red: 0, green: 0, blue: 0, alpha: 1))
        #expect(UIColor.systemBackground.resolvedColor(with: elevated) == UIColor(red: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1))
        let large = UITraitCollection(preferredContentSizeCategory: .large)
        let headline = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: large)
        #expect(headline.pointSize == 17 && headline._weight == 600)
        #expect(UIFont.preferredFont(forTextStyle: .largeTitle, compatibleWith: large).pointSize == 34)
    }

    @Test func settingCurrentRestylesTheScreen() {
        withApp { window, vc in
            let label = UILabel(), view = UIView()
            label.font = .preferredFont(forTextStyle: .body)
            label.adjustsFontForContentSizeCategory = true
            view.backgroundColor = .label
            vc.view.addSubview(label)
            vc.view.addSubview(view)
            _TraitChanges.updateAll(fallback: nil)
            var heard = 0
            view.registerForTraitChanges([UITraitTheme.self]) { (_: UIView, _) in heard += 1 }

            UITheme.current = Self.green
            #expect(heard == 1)
            #expect(view.traitCollection.theme == Self.green)
            #expect(label.font.pointSize == 30 && label.font._weight == 700)
            #expect(view.tintColor.resolvedColor(with: view.traitCollection) == .green)
            #expect(view.layer.backgroundColor == UIColor.brown.cgColor)

            UITheme.current = Self.green // the same look: nothing to tell
            #expect(heard == 1)
            UITheme.current = .iOSCompatible
            #expect(heard == 2)
            #expect(label.font.pointSize == 17)
        }
    }

    @Test func aViewCanHaveItsOwnTheme() {
        withApp { window, vc in
            let outer = UIView(), inner = UILabel(), other = UILabel()
            for label in [inner, other] {
                label.font = .preferredFont(forTextStyle: .body)
                label.adjustsFontForContentSizeCategory = true
            }
            outer.addSubview(inner)
            vc.view.addSubview(outer)
            vc.view.addSubview(other)
            _TraitChanges.updateAll(fallback: nil)

            outer.traitOverrides.theme = Self.green
            outer.updateTraitsIfNeeded()
            #expect(inner.font.pointSize == 30)
            #expect(other.font.pointSize == 17)
            #expect(inner.textColor.resolvedColor(with: inner.traitCollection) == .brown)
            #expect(other.textColor.resolvedColor(with: other.traitCollection) != .brown)

            outer.traitOverrides.remove(UITraitTheme.self)
            outer.updateTraitsIfNeeded()
            #expect(inner.font.pointSize == 17)
        }
    }

    @Test func whatTheAppSetsWins() {
        withApp { window, vc in
            let view = UIView()
            view.tintColor = .red
            view.backgroundColor = .blue
            vc.view.addSubview(view)
            UITheme.current = Self.green
            #expect(view.tintColor == .red)
            #expect(view.layer.backgroundColor == UIColor.blue.cgColor)
            #expect(UIColor.systemBlue.resolvedColor(with: view.traitCollection) == UIColor.systemBlue.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)))
        }
    }

    @Test func themesAreValuesThatSurviveJSON() throws {
        let theme = Self.green
        #expect(theme != .iOS && UITheme.iOS.name == "iOS")
        let decoded = try JSONDecoder().decode(UITheme.self, from: JSONEncoder().encode(theme))
        #expect(decoded == theme && decoded.hashValue == theme.hashValue)
        #expect(UITheme.Color(.systemBackground) == UITheme.iOS.colors.systemBackground)
    }

    // MARK: Material

    private static let light = UITraitCollection(userInterfaceStyle: .light)
    private static let dark = UITraitCollection(userInterfaceStyle: .dark)
    private static let elevated = UITraitCollection { $0.userInterfaceStyle = .dark; $0.userInterfaceLevel = .elevated }

    private func hex(_ color: UITheme.Color, _ traits: UITraitCollection) -> UInt32 {
        let color = color.resolved(with: traits)
        func channel(_ value: CGFloat) -> UInt32 { UInt32((value * 255).rounded()) }
        return channel(color._r) << 16 | channel(color._g) << 8 | channel(color._b)
    }

    /// Runs `body` on a device with these colors.
    private func withDevice(_ colors: DeviceColors?, _ body: (HeadlessSystem) throws -> Void) rethrows {
        let system = HeadlessSystem()
        system.colors = colors
        SystemPlatforms.override = system
        _SystemEnvironment.deviceColorsDidChange()
        defer {
            SystemPlatforms.override = nil
            _SystemEnvironment.deviceColorsDidChange()
        }
        try body(system)
    }

    @Test func materialHasTheBaselineScheme() {
        withDevice(nil) { _ in
            let colors = UITheme.material.colors
            let expected: [(UITheme.Color, UInt32, UInt32)] = [
                (colors.primary, 0x6750A4, 0xD0BCFF), (colors.onPrimary, 0xFFFFFF, 0x381E72),
                (colors.primaryContainer, 0xEADDFF, 0x4F378B), (colors.onPrimaryContainer, 0x21005D, 0xEADDFF),
                (colors.secondaryContainer, 0xE8DEF8, 0x4A4458), (colors.tertiary, 0x7D5260, 0xEFB8C8),
                (colors.error, 0xB3261E, 0xF2B8B5), (colors.surface, 0xFEF7FF, 0x141218),
                (colors.onSurface, 0x1D1B20, 0xE6E0E9), (colors.onSurfaceVariant, 0x49454F, 0xCAC4D0),
                (colors.surfaceContainerLowest, 0xFFFFFF, 0x0F0D13), (colors.surfaceContainer, 0xF3EDF7, 0x211F26),
                (colors.surfaceContainerHighest, 0xE6E0E9, 0x36343B), (colors.outline, 0x79747E, 0x938F99),
                (colors.outlineVariant, 0xCAC4D0, 0x49454F), (colors.inverseSurface, 0x322F35, 0xE6E0E9),
                (colors.inversePrimary, 0xD0BCFF, 0x6750A4), (colors.shadow, 0, 0),
                (colors.label, 0x1D1B20, 0xE6E0E9), (colors.separator, 0xCAC4D0, 0x49454F),
            ]
            for (color, light, dark) in expected {
                #expect(hex(color, Self.light) == light)
                #expect(hex(color, Self.dark) == dark)
            }
            #expect(hex(colors.systemBackground, Self.elevated) == 0x1D1B20)
            #expect(colors.systemFill.resolved(with: Self.light)._a == 0.16)
        }
    }

    @Test func materialTextStylesKeepTheirOrder() {
        let styles: [UIFont.TextStyle] = [
            .extraLargeTitle, .largeTitle, .extraLargeTitle2, .title1, .title2, .title3, .headline, .body, .callout, .subheadline,
            .footnote, .caption1, .caption2,
        ]
        let sizes = styles.map { UITheme.material.typography[$0].size }
        #expect(sizes == sizes.sorted(by: >))
        #expect(UITheme.material.typography[.body] == .init(size: 16))
        #expect(UITheme.material.typography[.headline] == .init(size: 16, weight: .medium))
    }

    @Test func materialTakesTheDevicesColors() {
        var theme = UITheme.material
        theme.colors.secondary = UITheme.Color(.brown)
        let device = DeviceColors(
            light: ["primary": 0xFF11_2233, "secondary": 0xFF44_5566, "onSurface": 0xFF01_0203, "surface": 0xFFF0_F1F2],
            dark: ["primary": 0xFF99_AABB, "surfaceContainerLow": 0xFF20_2122])
        withDevice(device) { _ in
            let colors = theme.colors
            #expect(hex(colors.primary, Self.light) == 0x112233 && hex(colors.primary, Self.dark) == 0x99AABB)
            #expect(hex(colors.link, Self.dark) == 0x99AABB)
            #expect(hex(colors.systemBackground, Self.light) == 0xF0F1F2 && hex(colors.systemBackground, Self.elevated) == 0x202122)
            #expect(hex(colors.systemFill, Self.light) == 0x010203)
            #expect(colors.systemFill.resolved(with: Self.light)._a == 0.16)
            // A role the device lacks has the baseline color, and what the app changed stays.
            #expect(hex(colors.error, Self.light) == 0xB3261E && hex(colors.surface, Self.dark) == 0x141218)
            #expect(colors.secondary.resolved(with: Self.light) == .brown)
            // Other themes don't follow the device.
            #expect(UITheme.iOS.colors.primary.resolved(with: Self.light) == UIColor.systemBlue.resolvedColor(with: Self.light))
            #expect(hex(UITheme.material(seed: .blue).colors.primary, Self.light) == 0x555992)
            #expect(!UITheme.iOS.colors._followsDevice && !UITheme.material(seed: .blue).colors._followsDevice && colors._followsDevice)
        }
    }

    @Test func newDeviceColorsReachTheScreen() throws {
        try withDevice(DeviceColors(light: ["primary": 0xFFFF_0000])) { system in
            try withApp { _, vc in
                let plain = UIView(), material = UIView(), inner = UIView()
                for view in [plain, inner] { view.backgroundColor = .tintColor }
                material.addSubview(inner)
                vc.view.addSubview(plain)
                vc.view.addSubview(material)
                material.traitOverrides.theme = .material
                _TraitChanges.updateAll(fallback: nil)
                #expect(inner.layer.backgroundColor == UIColor(red: 1, green: 0, blue: 0, alpha: 1).cgColor)
                let blue = try #require(plain.layer.backgroundColor)

                system.colors = DeviceColors(light: ["primary": 0xFF00_FF00])
                _SystemEnvironment.checkDeviceColors()
                #expect(inner.layer.backgroundColor == UIColor(red: 0, green: 1, blue: 0, alpha: 1).cgColor)
                #expect(plain.layer.backgroundColor == blue)

                UITheme.current = .material
                #expect(plain.layer.backgroundColor == UIColor(red: 0, green: 1, blue: 0, alpha: 1).cgColor)
                system.colors = nil
                _SystemEnvironment.checkDeviceColors()
                #expect(plain.layer.backgroundColor == UITheme.material.colors.primary.resolved(with: Self.light).cgColor)
            }
        }
    }

    @Test func materialThemesSurviveJSON() throws {
        var theme = UITheme.material
        theme.colors.link = UITheme.Color(light: .red, dark: .orange)
        let decoded = try JSONDecoder().decode(UITheme.self, from: JSONEncoder().encode(theme))
        #expect(decoded == theme)
        withDevice(DeviceColors(light: ["primary": 0xFF11_2233])) { _ in
            #expect(hex(decoded.colors.primary, Self.light) == 0x112233)
            #expect(decoded.colors.link.resolved(with: Self.light) == .red)
        }
    }

    /// The values of material-color-utilities' SchemeTonalSpotTests and TonalPalettesTests.
    @Test func seedColorsMatchTheReference() {
        func check(_ seed: UInt32, _ expected: [String: (light: UInt32, dark: UInt32)]) {
            let colors = _TonalSpotScheme.colors(source: seed)
            #expect(Set(colors.keys) == Set(UITheme.Role.allCases.map(\.name)))
            for (role, value) in expected {
                #expect(colors[role]?.light == value.light, "\(role)")
                #expect(colors[role]?.dark == value.dark, "\(role)")
            }
        }
        check(0xFF00_00FF, ["primary": (0xFF55_5992, 0xFFBE_C2FF)])
        check(0xFF67_50A4, [
            "primary": (0xFF65_558F, 0xFFCF_BDFE), "secondary": (0xFF62_5B71, 0xFFCB_C2DB), "tertiary": (0xFF7E_5260, 0xFFEF_B8C8),
            "surface": (0xFFFD_F7FF, 0xFF14_1218), "onSurface": (0xFF1D_1B20, 0xFFE6_E0E9),
        ])
        check(0xFFFA_2BEC, [
            "primary": (0xFF81_4C77, 0xFFF3_B2E4), "onPrimary": (0xFFFF_FFFF, 0xFF4D_1F47),
            "primaryContainer": (0xFFFF_D7F3, 0xFF67_355E), "onPrimaryContainer": (0xFF67_355E, 0xFFFF_D7F3),
            "secondary": (0xFF6E_5868, 0xFFDB_BED1), "onSecondary": (0xFFFF_FFFF, 0xFF3E_2A39),
            "secondaryContainer": (0xFFF8_DAEE, 0xFF55_4050), "onSecondaryContainer": (0xFF55_4050, 0xFFF8_DAEE),
            "tertiary": (0xFF81_5343, 0xFFF5_B9A5), "onTertiary": (0xFFFF_FFFF, 0xFF4C_2619),
            "tertiaryContainer": (0xFFFF_DBD0, 0xFF66_3C2D), "onTertiaryContainer": (0xFF66_3C2D, 0xFFFF_DBD0),
            "error": (0xFFBA_1A1A, 0xFFFF_B4AB), "onError": (0xFFFF_FFFF, 0xFF69_0005),
            "errorContainer": (0xFFFF_DAD6, 0xFF93_000A), "onErrorContainer": (0xFF93_000A, 0xFFFF_DAD6),
            "background": (0xFFFF_F7F9, 0xFF18_1216), "onBackground": (0xFF20_1A1E, 0xFFEC_DFE5),
            "surfaceVariant": (0xFFEE_DEE7, 0xFF4E_444B), "onSurfaceVariant": (0xFF4E_444B, 0xFFD2_C2CB),
            "outline": (0xFF80_747B, 0xFF9A_8D95), "outlineVariant": (0xFFD2_C2CB, 0xFF4E_444B), "shadow": (0xFF00_0000, 0xFF00_0000),
        ])
        // Pure blue's own palette, at tones where sRGB has its chroma and where it doesn't.
        let hue = _HCT.hue(of: 0xFF00_00FF)
        for (tone, color) in [(10.0, 0xFF00_006E), (40, 0xFF34_3DFF), (80, 0xFFBE_C2FF), (95, 0xFFF1_EFFF)] as [(Double, UInt32)] {
            #expect(_HCT.color(hue: hue, chroma: 87.23, tone: tone) == color)
        }
    }

    @Test func materialTextIsReadable() {
        func luminance(_ color: UIColor) -> CGFloat {
            func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(color._r) + 0.7152 * linear(color._g) + 0.0722 * linear(color._b)
        }
        withDevice(nil) { _ in
            let seeds: [UIColor] = [.systemBlue, .systemGreen, .systemYellow, .systemRed, .black, .white]
            for theme in [.material] + seeds.map({ UITheme.material(seed: $0) }) {
                let colors = theme.colors
                let backgrounds = [
                    colors.systemBackground, colors.secondarySystemBackground, colors.tertiarySystemBackground,
                    colors.systemGroupedBackground, colors.secondarySystemGroupedBackground, colors.tertiarySystemGroupedBackground,
                ]
                for traits in [Self.light, Self.dark, Self.elevated] {
                    for text in [colors.label, colors.secondaryLabel, colors.link] {
                        for background in backgrounds {
                            let a = luminance(text.resolved(with: traits)), b = luminance(background.resolved(with: traits))
                            #expect((max(a, b) + 0.05) / (min(a, b) + 0.05) >= 4.5, "\(theme)")
                        }
                    }
                }
            }
        }
    }
}
}
