import Foundation
import UIKitFoundationShims

extension NSString {
    /// The main bundle's localization of `key` (from its `Localizable.strings`), formatted with `arguments` when
    /// there are any. iOS looks the string up when the notification is shown; here it's looked up at once, in the
    /// language the app runs in, which on Android is the same one the notification shows in.
    public class func localizedUserNotificationString(forKey key: String, arguments: [Any]?) -> String {
        let format = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
        guard let arguments, !arguments.isEmpty else { return format }
        // Swift numbers first: on Android and Linux an `Int` also casts to `NSNumber`, which formats as an object.
        let values: [CVarArg] = arguments.map { value in
            switch value {
            case let int as Int: return int
            case let int as Int32: return int
            case let int as Int64: return int
            case let int as UInt: return int
            case let double as Double: return double
            case let float as Float: return Double(float)
            case let bool as Bool: return bool ? 1 : 0
            case let string as String: return NSString(string: string)
            case let number as NSNumber:
                let type = String(cString: number.objCType)
                return type == "d" || type == "f" ? number.doubleValue : number.int64Value
            case let other as CVarArg: return other
            default: return NSString(string: String(describing: value))
            }
        }
        // A `.stringsdict` entry's form for each number, as iOS picks it.
        return _LocalizedPlurals.format(format, locale: nil, arguments: values) ?? String(format: format, arguments: values)
    }
}
