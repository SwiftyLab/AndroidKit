// NSLocale's `countryCode`, which Android's Foundation has only as an internal property.
import Foundation

extension NSLocale {
    /// The locale's country or region code, such as "US" for en_US; nil when the locale names none.
    public var countryCode: String? {
        (object(forKey: .countryCode) as? String).flatMap { $0.isEmpty ? nil : $0 }
    }
}
