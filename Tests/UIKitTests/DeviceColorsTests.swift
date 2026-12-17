import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

/// Which Android resources the Material roles take their colors from.
@Suite struct DeviceColorRolesTests {
    private static let errorRoles: Set<String> = ["error", "onError", "errorContainer", "onErrorContainer"]
    private static let roles: Set<String> = errorRoles.union([
        "primary", "onPrimary", "primaryContainer", "onPrimaryContainer", "secondary", "onSecondary", "secondaryContainer",
        "onSecondaryContainer", "tertiary", "onTertiary", "tertiaryContainer", "onTertiaryContainer", "background",
        "onBackground", "surface", "onSurface", "surfaceVariant", "onSurfaceVariant", "surfaceDim", "surfaceBright",
        "surfaceContainerLowest", "surfaceContainerLow", "surfaceContainer", "surfaceContainerHigh",
        "surfaceContainerHighest", "surfaceTint", "outline", "outlineVariant", "inverseSurface", "inverseOnSurface",
        "inversePrimary", "scrim", "shadow",
    ])

    @Test func android14HasAResourceForEachRole() throws {
        var names: [String] = []
        let colors = try #require(DeviceColorRoles.colors(apiLevel: 34) { names.append($0); return UInt32(names.count) })
        func value(_ name: String) throws -> UInt32 { UInt32(try #require(names.firstIndex(of: name)) + 1) }
        #expect(Set(colors.light.keys) == Self.roles && Set(colors.dark.keys) == Self.roles)
        #expect(try colors.light["onPrimaryContainer"] == value("system_on_primary_container_light"))
        #expect(try colors.dark["surfaceContainerHighest"] == value("system_surface_container_highest_dark"))
        #expect(colors.light["inverseSurface"] == colors.dark["surface"])
        #expect(colors.dark["inversePrimary"] == colors.light["primary"])
        #expect(colors.light["surfaceTint"] == colors.light["primary"])
        #expect(colors.light["scrim"] == 0xFF00_0000)
    }

    @Test func missingResourcesLeaveTheirRolesOut() throws {
        let colors = try #require(DeviceColorRoles.colors(apiLevel: 34) { $0.contains("error") ? nil : 0xFF11_2233 })
        #expect(Set(colors.light.keys) == Self.roles.subtracting(Self.errorRoles))
        #expect(DeviceColorRoles.colors(apiLevel: 34) { _ in nil } == nil)
        #expect(DeviceColorRoles.colors(apiLevel: 30) { _ in 0xFF11_2233 } == nil)
    }

    @Test func android12TakesTonesFromThePalettes() throws {
        // Each shade as a gray of its own, apart from the neutral one that missing tones come from.
        var names: Set<String> = []
        func gray(_ palette: UInt32, _ shade: UInt32) -> UInt32 { 0xFF00_0000 | palette << 16 | shade }
        let colors = try #require(DeviceColorRoles.colors(apiLevel: 31) { name in
            names.insert(name)
            if name == "system_neutral2_600" { return 0xFF5E_5E5E }
            let parts = name.split(separator: "_")
            guard parts.count == 3, let shade = UInt32(parts[2]) else { return nil }
            return gray(UInt32(["accent1", "accent2", "accent3", "neutral2"].firstIndex(of: parts[1]) ?? 9), shade)
        })
        #expect(Set(colors.light.keys) == Self.roles.subtracting(Self.errorRoles))
        #expect(Set(colors.dark.keys) == Set(colors.light.keys))
        #expect(colors.light["primary"] == gray(0, 600) && colors.dark["primary"] == gray(0, 200))
        #expect(colors.light["onSecondary"] == gray(1, 0) && colors.dark["onSecondary"] == gray(1, 800))
        #expect(colors.light["tertiaryContainer"] == gray(2, 100) && colors.dark["tertiaryContainer"] == gray(2, 700))
        #expect(colors.light["inverseOnSurface"] == gray(3, 50) && colors.dark["outline"] == gray(3, 400))
        // L* 94 and 12 in sRGB.
        #expect(colors.light["surfaceContainer"] == 0xFFEE_EEEE && colors.dark["surfaceContainer"] == 0xFF1F_1F1F)
        let shades = ["0", "10", "50", "100", "200", "300", "400", "500", "600", "700", "800", "900", "1000"]
        #expect(names.allSatisfy { shades.contains(String($0.split(separator: "_")[2])) })
    }

    @Test func anotherToneKeepsTheHue() {
        for color: UInt32 in [0xFF5D_5E66, 0xFF75_565C, 0xFF00_0000, 0xFFFF_FFFF] {
            let light = DeviceColorRoles.withTone(color, 94), dark = DeviceColorRoles.withTone(color, 12)
            #expect(light & 0xFF > dark & 0xFF)
        }
        let blue = DeviceColorRoles.withTone(0xFF5D_5E66, 94)
        #expect(blue & 0xFF > blue >> 16 & 0xFF)
        // The same tone gives the color back.
        #expect(DeviceColorRoles.withTone(0xFF77_7777, 50) == 0xFF77_7777)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct DeviceLookTests {
    /// Runs `body` with a fake platform and system, and forgets what UIKit read from them afterwards.
    private func withSystem(_ body: (HeadlessPlatform, HeadlessSystem) throws -> Void) rethrows {
        let platform = HeadlessPlatform(), system = HeadlessSystem(), previous = Platforms.current
        Platforms.current = platform
        SystemPlatforms.override = system
        _Fonts._collection = nil
        _SystemEnvironment.deviceColorsDidChange()
        defer {
            Platforms.current = previous
            SystemPlatforms.override = nil
            _Fonts._collection = nil
            _SystemEnvironment.deviceColorsDidChange()
        }
        try body(platform, system)
    }

    @Test func deviceColorsFollowTheSystem() throws {
        try withSystem { _, system in
            _UIApplicationRun(delegateType: nil)
            let host = try #require(_AppHost.current)
            #expect(_SystemEnvironment.deviceColor(.primary, isDark: false) == nil)
            let red = DeviceColors(light: ["primary": 0xFFFF_0000], dark: ["primary": 0xFF80_0000])
            system.colors = red
            #expect(_SystemEnvironment.deviceColor(.primary, isDark: false) == nil)
            host.platformSettingsDidChange()
            #expect(_SystemEnvironment.deviceColor(.primary, isDark: false) == 0xFFFF_0000)
            #expect(_SystemEnvironment.deviceColor(.primary, isDark: true) == 0xFF80_0000)
            #expect(_SystemEnvironment.deviceColor(.error, isDark: true) == nil)
            system.colors = nil
            host.platformSettingsDidChange()
            #expect(_SystemEnvironment.deviceColor(.primary, isDark: false) == nil)
        }
    }

    private final class SceneDelegate: NSObject, UIWindowSceneDelegate {
        var previousStyles: [UIUserInterfaceStyle] = []
        func windowScene(_ windowScene: UIWindowScene, didUpdate previousCoordinateSpace: UICoordinateSpace,
                         interfaceOrientation previousInterfaceOrientation: UIInterfaceOrientation,
                         traitCollection previousTraitCollection: UITraitCollection) {
            previousStyles.append(previousTraitCollection.userInterfaceStyle)
        }
    }

    @Test func darkModeReachesTheSceneDelegateWhenTheColorsChangeWithIt() throws {
        try withSystem { _, system in
            _UIApplicationRun(delegateType: nil)
            let host = try #require(_AppHost.current)
            let app = UIApplication.shared, scenes = app._scenes, delegate = SceneDelegate()
            let session = UISceneSession(role: .windowApplication, configuration: UISceneConfiguration(name: nil, sessionRole: .windowApplication))
            let scene = UIWindowScene(session: session, connectionOptions: UIScene.ConnectionOptions())
            scene.delegate = delegate
            app._scenes = [scene]
            defer { app._scenes = scenes }
            _SystemEnvironment.readDeviceColors()
            let changes = _SystemEnvironment.deviceColorChanges
            host.platformSettingsDidChange()
            #expect(_SystemEnvironment.deviceColorChanges == changes && delegate.previousStyles.isEmpty)
            system.appearance.isDark = true
            system.colors = DeviceColors(light: ["primary": 0xFFFF_0000], dark: ["primary": 0xFF80_0000])
            host.platformSettingsDidChange()
            #expect(_SystemEnvironment.deviceColorChanges == changes + 1 && delegate.previousStyles == [.light])
            #expect(UIScreen.main.traitCollection.userInterfaceStyle == .dark)
        }
    }

    @Test func systemFontsUseTheDevicesFont() throws {
        try withSystem { platform, _ in
            #expect(UIFont.systemFont(ofSize: 12)._family == "Roboto")
            _Fonts._collection = nil
            platform.systemFont = FontFile(path: "/system/fonts/MakerSans-Regular.ttf")
            let font = UIFont.systemFont(ofSize: 12, weight: .bold)
            #expect(font._family == "MakerSans" && font._weight == 700)
            #expect(UIFont(descriptor: font.fontDescriptor, size: 0)._isSystem)
            for name in ["Roboto-Bold", "MakerSans-Bold", ".SFUI-Bold"] {
                let archiver = NSKeyedArchiver(requiringSecureCoding: false)
                archiver.encode(name as NSString, forKey: "UIFontName")
                archiver.encode(12.0, forKey: "UIFontPointSize")
                archiver.finishEncoding()
                let coder = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
                coder.requiresSecureCoding = false
                let decoded = try #require(UIFont(coder: coder))
                #expect(decoded._isSystem && decoded._family == "MakerSans" && decoded._weight == 700)
            }
            // It isn't installed here, so text is drawn with the fallback.
            #expect(_Fonts.collection.defaultFamily == "Roboto")
        }
    }
}
}
