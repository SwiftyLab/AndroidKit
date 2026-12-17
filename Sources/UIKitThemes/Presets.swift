import UIKit

// Themes after the looks of phone makers' Android versions. They're approximations made from public sources, which each
// preset names, and aren't affiliated with or endorsed by the makers. They have no fonts, icons or artwork of theirs.
//
// Every preset follows the device's own colors (Android 12 and later) where there are any, as `.material` does, and has
// the colors here elsewhere, or with `withoutDeviceColors()`. Google names Samsung, OnePlus, OPPO, vivo, realme and Xiaomi
// as makers of phones with dynamic color:
// https://android-developers.googleblog.com/2022/02/material-you-coming-to-more-android.html
// What each maker's own apps do with those colors isn't published in detail.
//
// Controls are Material's, except for the measurements that a preset's source has.
//
// "Ours" marks values with no source. Links are the accent made darker (in light) or lighter (in dark), until they have a
// contrast of 4.5 with every background of the theme; these shades are ours too. So are the roles that aren't listed,
// which are Material's for the accent.

extension UITheme {
    /// Samsung's One UI.
    ///
    /// - The accent is from Samsung's One UI guidelines (https://developer.samsung.com/one-ui/color/system.html): "primary
    ///   dark", for contained buttons and colored text, #0072DE in light and #3E91FF in dark.
    /// - Greys and text sizes are from the resources of SESL, Samsung's versions of androidx, as republished by a
    ///   community project and not by Samsung (https://github.com/tribalfs/sesl-androidx, appcompat's colors.xml and
    ///   dimens.xml). Where they go among Material's roles is ours.
    public static let oneUI: UITheme = {
        var theme = brand("One UI", accent: (0x0072DE, 0x3E91FF), link: (0x0065C6, 0x65A7FF), Neutrals(
            surface: (0xFCFCFF, 0x010102),            // sesl_background_color_light, basic_token_sys_background_dark
            containerLowest: (0xFCFCFF, 0x010102),
            containerLow: (0xF6F6F8, 0x17171A),       // sesl_gray_L2, sesl_background_color_dark
            container: (0xF3F3F5, 0x17171A),          // basic_token_sys_background_light, sesl_background_color_dark
            containerHigh: (0xE9E9EC, 0x252528),      // basic_token_gray_10, _90
            containerHighest: (0xE4E4E7, 0x3A3A3D),   // basic_token_gray_15, _80
            text: (0x010102, 0xFCFCFF),               // basic_token_sys_on_surface_container_highest
            secondaryText: (0x636368, 0xB7B7BB),      // basic_token_sys_on_surface_container_low
            outline: (0x848487, 0xA3A3A7),            // basic_token_sys_outline_high
            divider: (0xE4E4E7, 0x3A3A3D)             // basic_token_sys_outline_low
        ))
        theme.typography[.largeTitle] = .init(size: 34)                     // sesl_appbar_extended_title_text_size
        theme.typography[.headline] = .init(size: 17, weight: .semibold)    // sesl_dialog_title_text_size; the weight is ours
        theme.typography[.body] = .init(size: 17)                           // sesl_list_primary_text_size
        theme.typography[.callout] = .init(size: 16)                        // sesl_popup_menu_item_text_size
        theme.typography[.subheadline] = .init(size: 14)                    // sesl_description_text_size
        theme.typography[.footnote] = .init(size: 13)                       // sesl_list_subheader_text_size
        theme.typography[.caption1] = .init(size: 12)                       // sesl_list_secondary_text_size
        theme.typography[.caption2] = .init(size: 11)                       // sesl_menu_item_badge_text_size
        theme.controls.button.mini.corner = .radius(16)                     // sesl_button_small_corner_radius
        theme.controls.button.small.corner = .radius(16)
        theme.controls.button.medium.corner = .radius(18)                   // sesl_button_corner_radius
        return theme
    }()

    /// Xiaomi's HyperOS (Xiaomi, Redmi and POCO phones).
    ///
    /// We found no values published by Xiaomi. Colors and text sizes are from Miuix, a community project that recreates
    /// HyperOS's look (https://github.com/compose-miuix-ui/miuix, Colors.kt and TextStyles.kt). Its translucent greys are
    /// opaque here, as they look on the background.
    public static let hyperOS: UITheme = {
        var theme = brand("HyperOS", accent: (0x3482FF, 0x277AF7), link: (0x2A68CC, 0x5893FF), Neutrals(
            surface: (0xFFFFFF, 0x000000),            // background in light, surface in dark
            containerLowest: (0xFFFFFF, 0x000000),
            containerLow: (0xF7F7F7, 0x242424),
            container: (0xF7F7F7, 0x242424),          // surface in light, surfaceContainer in dark
            containerHigh: (0xF0F0F0, 0x292929),      // surfaceContainerHigh
            containerHighest: (0xE8E8E8, 0x2D2D2D),   // surfaceContainerHighest
            text: (0x000000, 0xF2F2F2),               // onSurface
            secondaryText: (0x666666, 0x999999),      // onSurfaceVariantSummary; the dark one is #919191 there, ours has more contrast
            outline: (0x999999, 0x666666),            // onSurfaceVariantActions
            divider: (0xE0E0E0, 0x393939)             // dividerLine
        ), more: [
            .tertiaryContainer: (0xEAF2FF, 0x2B3B54),
            .onTertiaryContainer: (0x3482FF, 0x4788FF),
            .error: (0xE94634, 0xF12522),
            .onError: (0xFFFFFF, 0xFFFFFF),
        ])
        theme.typography[.largeTitle] = .init(size: 32)                     // title1
        theme.typography[.title2] = .init(size: 24)                         // title2
        theme.typography[.title3] = .init(size: 20)                         // title3
        theme.typography[.headline] = .init(size: 17, weight: .medium)      // headline1; the weight is ours
        theme.typography[.body] = .init(size: 17)                           // main
        theme.typography[.callout] = .init(size: 16)                        // body1
        theme.typography[.subheadline] = .init(size: 14)                    // body2
        theme.typography[.footnote] = .init(size: 13)                       // footnote1
        theme.typography[.caption2] = .init(size: 11)                       // footnote2
        theme.controls.button.medium.corner = .radius(16)                   // CornerRadius in Button.kt
        theme.controls.textField.corner = .radius(16)                       // CornerRadius in TextField.kt
        theme.controls.switch.size = CGSize(width: 49, height: 28)          // Switch.kt, and the thumb's 20 points
        theme.controls.switch.onThumbSize = CGSize(width: 20, height: 20)
        theme.controls.switch.offThumbSize = CGSize(width: 20, height: 20)
        theme.controls.switch.pressedThumbSize = CGSize(width: 22.5, height: 22.5) // 20 × 1.127
        return theme
    }()

    /// OPPO's ColorOS (OPPO and realme phones).
    ///
    /// We found no values published by OPPO. Colors are from COUI-Kit, a community project that recreates ColorOS 17's look
    /// (https://github.com/ItosEO/COUI-Kit, CouiColor.kt and CouiTheme.kt), with its translucent greys made opaque. Its text
    /// sizes (16, 14 and 12) are Material's too, so text is as in `.material`.
    public static let colorOS = colorOS(named: "ColorOS")

    /// OnePlus's OxygenOS: `.colorOS` under another name, which is our approximation. We found no values published for
    /// OxygenOS.
    public static let oxygenOS = colorOS(named: "OxygenOS")

    private static func colorOS(named name: String) -> UITheme {
        var theme = brand(name, accent: (0x0080FF, 0x1A8CFF), link: (0x0064C7, 0x5C9DFF), Neutrals( // BLUE; the dark link is accentOnSurface
            surface: (0xFFFFFF, 0x000000),            // surface in light, background in dark
            containerLowest: (0xFFFFFF, 0x000000),
            containerLow: (0xF7F8F8, 0x1E1E1E),       // ours in light, surface in dark
            container: (0xF0F1F2, 0x1A1A1A),          // background in light, card in dark
            containerHigh: (0xE6E7E8, 0x2A2A2A),      // ours
            containerHighest: (0xDDDEE0, 0x333333),   // ours in light, container in dark
            text: (0x1A1A1A, 0xE6E6E6),               // onSurface
            secondaryText: (0x666666, 0xA0A0A0),      // onSurfaceVariant is #757575 and #8A8A8A; ours has more contrast
            outline: (0x999999, 0x808080),            // ours
            divider: (0xE0E0E0, 0x333333)             // outlineVariant
        ), more: [
            .error: (0xEB3B2F, 0xEB493D),             // RED
            .onError: (0xFFFFFF, 0xFFFFFF),           // ours
        ])
        theme.controls.button.medium.height = 44                            // minHeight in CouiButtonDefaults.kt
        theme.controls.button.medium.horizontalPadding = 12                 // horizontalPadding
        return theme
    }

    /// vivo's OriginOS (vivo and iQOO phones).
    ///
    /// Only the light accent has a source: vivo's brand blue, #415FFF, which Simple Icons lists from https://www.vivo.com
    /// (https://github.com/simple-icons/simple-icons). That OriginOS uses it as its accent is our guess, and everything else
    /// is ours: we found no values published for OriginOS. Text is as in `.material`.
    public static let originOS = brand("OriginOS", accent: (0x415FFF, 0x5B76FF), link: (0x3C57EB, 0x7A8FFF), Neutrals(
        surface: (0xFFFFFF, 0x000000),
        containerLowest: (0xFFFFFF, 0x000000),
        containerLow: (0xF8F9FB, 0x1A1A1D),
        container: (0xF3F4F7, 0x1C1C1F),
        containerHigh: (0xE8E9ED, 0x26262A),
        containerHighest: (0xDFE0E5, 0x2E2E33),
        text: (0x0D0D0F, 0xF2F2F5),
        secondaryText: (0x5F6066, 0xA2A3AA),
        outline: (0x909198, 0x7A7B82),
        divider: (0xE2E3E8, 0x333338)
    ))

    /// Nothing OS (Nothing and CMF phones): black and white with a red accent on links, errors and the tertiary role.
    ///
    /// Nothing doesn't publish its colors. The red, #D71921, and its darker shade for links, #B01319, are a design site's
    /// approximations (https://madegooddesigns.com/nothing-brand-guidelines/), as is the black and white scheme. The other greys
    /// are ours. Text is as in `.material`.
    public static let nothingOS = brand("Nothing OS", accent: (0x000000, 0xFFFFFF), link: (0xB01319, 0xF08A8E), Neutrals(
        surface: (0xFFFFFF, 0x000000),
        containerLowest: (0xFFFFFF, 0x000000),
        containerLow: (0xF7F7F7, 0x161616),
        container: (0xF2F2F2, 0x1B1B1B),
        containerHigh: (0xE6E6E6, 0x252525),
        containerHighest: (0xDCDCDC, 0x2E2E2E),
        text: (0x000000, 0xFFFFFF),
        secondaryText: (0x5C5C5C, 0xA6A6A6),
        outline: (0x8A8A8E, 0x8A8A8E),                // the site's "cool grey"
        divider: (0xDCDCDC, 0x333333)
    ), more: [
        .onPrimary: (0xFFFFFF, 0x000000),
        .primaryContainer: (0xE6E6E6, 0x333333),
        .onPrimaryContainer: (0x000000, 0xFFFFFF),
        .secondary: (0x5C5C5C, 0xC8C8C8),
        .onSecondary: (0xFFFFFF, 0x000000),
        .secondaryContainer: (0xE6E6E6, 0x333333),
        .onSecondaryContainer: (0x000000, 0xFFFFFF),
        .tertiary: (0xD71921, 0xD71921),
        .onTertiary: (0xFFFFFF, 0xFFFFFF),
        .error: (0xD71921, 0xD71921),
        .onError: (0xFFFFFF, 0xFFFFFF),
        .inversePrimary: (0xFFFFFF, 0x000000),
    ])
}

// MARK: - Making presets

/// Colors as 0xRRGGBB for light and dark.
private typealias Pair = (light: UInt32, dark: UInt32)

private struct Neutrals {
    var surface, containerLowest, containerLow, container, containerHigh, containerHighest: Pair
    var text, secondaryText, outline, divider: Pair
}

private func brand(_ name: String, accent: Pair, link: Pair, _ neutrals: Neutrals, more: [UITheme.Role: Pair] = [:]) -> UITheme {
    let n = neutrals
    let colors: [UITheme.Role: Pair] = [
        .primary: accent, .onPrimary: (0xFFFFFF, 0xFFFFFF), .surfaceTint: accent,
        .background: n.surface, .onBackground: n.text,
        .surface: n.surface, .onSurface: n.text,
        .surfaceVariant: n.containerHighest, .onSurfaceVariant: n.secondaryText,
        .surfaceDim: (n.containerHighest.light, n.surface.dark), .surfaceBright: (n.surface.light, n.containerHighest.dark),
        .surfaceContainerLowest: n.containerLowest, .surfaceContainerLow: n.containerLow, .surfaceContainer: n.container,
        .surfaceContainerHigh: n.containerHigh, .surfaceContainerHighest: n.containerHighest,
        .outline: n.outline, .outlineVariant: n.divider,
        .inverseSurface: (n.containerHighest.dark, n.containerHighest.light), .inverseOnSurface: (n.text.dark, n.text.light),
    ]
    var theme = UITheme._preset(name: name, seed: accent.light, colors: colors.merging(more) { $1 })
    theme.colors.link = theme.colors.link._withBaseline(light: link.light, dark: link.dark)
    return theme
}
