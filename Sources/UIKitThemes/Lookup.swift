import UIKit

extension UITheme {
    /// The preset for the phone's maker, or `.material` for Pixels and phones of other makers. Read it on the main thread.
    public static var matchingDevice: UITheme { _matching(manufacturer: _deviceManufacturer) }

    /// `manufacturer` is `Build.MANUFACTURER`, in any case.
    static func _matching(manufacturer: String) -> UITheme {
        switch manufacturer.lowercased() {
        case "samsung": return .oneUI
        case "xiaomi", "redmi", "poco": return .hyperOS
        case "oppo", "realme": return .colorOS
        case "oneplus": return .oxygenOS
        case "vivo", "iqoo": return .originOS
        case "nothing", "cmf": return .nothingOS
        default: return .material
        }
    }

    /// The preset with this name, in any case and with or without spaces: `oneUI` or `One UI`.
    static func _preset(_ name: String) -> UITheme? {
        func key(_ name: String) -> String { name.lowercased().filter { $0 != " " } }
        let name = key(name)
        if name == "matchingdevice" { return matchingDevice }
        return [oneUI, hyperOS, colorOS, oxygenOS, originOS, nothingOS].first { key($0.name) == name }
    }
}

/// How `UITheme.named(_:)`, and so `make apk THEME=oneUI`, finds the presets. UIKit documents it at `_PresetLookup`.
@_cdecl("androidkit_theme_named")
public func _themeNamed(_ name: UnsafePointer<CChar>, _ theme: UnsafeMutableRawPointer) -> Bool {
    guard let found = UITheme._preset(String(cString: name)) else { return false }
    theme.initializeMemory(as: UITheme.self, to: found)
    return true
}
