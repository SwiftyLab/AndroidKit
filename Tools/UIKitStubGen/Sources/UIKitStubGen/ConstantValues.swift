import Foundation

/// The real values of UIKit's enum cases and constants (`UIControl.Event.allTouchEvents == 0xFFF`,
/// `UIApplication.LaunchOptionsKey.url == "UIApplicationLaunchOptionsURLKey"`), keyed by their ObjC
/// names. `ValueDumper` reads them by running a Mac Catalyst program; without that file the generator
/// falls back to declaration order and the constant's name.
struct ConstantValues {
    var values: [String: Value] = [:]

    enum Value: Decodable {
        case integer(Int64)
        case double(Double)
        case string(String)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let i = try? c.decode(Int64.self) { self = .integer(i) }
            else if let d = try? c.decode(Double.self) { self = .double(d) }
            else { self = .string(try c.decode(String.self)) }
        }
    }

    init() {}
    init(contentsOf url: URL) throws {
        values = try JSONDecoder().decode([String: Value].self, from: Data(contentsOf: url))
    }

    /// The ObjC name a UIKit enum case or constant was imported from, from its USR:
    /// `c:@E@UIControlState@UIControlStateHighlighted` → `UIControlStateHighlighted`,
    /// `c:@UIApplicationLaunchOptionsURLKey` → `UIApplicationLaunchOptionsURLKey`.
    static func objcName(_ usr: String) -> String? {
        guard usr.hasPrefix("c:@") else { return nil }
        let last = usr.split(separator: "@").last.map(String.init)
        guard let last, !last.isEmpty, last.first!.isLetter else { return nil }
        return last
    }

    func enumCaseValue(_ m: Symbol) -> String? {
        guard let name = Self.objcName(m.usr), case .integer(let i)? = values[name] else { return nil }
        return String(i)
    }

    func constantValue(_ m: Symbol, rawType: String, owner: TypeNode) -> String {
        let name = Self.objcName(m.usr) ?? (owner.name + m.name.prefix(1).uppercased() + m.name.dropFirst())
        if let v = values[name] {
            switch v {
            case .integer(let i):
                if isStringType(rawType) { return String(i).swiftStringLiteral }
                // NS_OPTIONS can be unsigned; keep the bit pattern.
                if rawType.hasPrefix("U") && i < 0 { return String(UInt64(bitPattern: i)) }
                return String(i)
            case .double(let d):
                if isStringType(rawType) { return String(d).swiftStringLiteral }
                if ["CGFloat", "Double", "Float"].contains(rawType) { return String(d) }
                // An integer too big for JSON's integers: NSUIntegerMax and the like.
                return d >= 9.2e18 ? "\(rawType).max" : String(Int64(d))
            case .string(let s): return isStringType(rawType) ? s.swiftStringLiteral : "0"
            }
        }
        if isStringType(rawType) { return name.swiftStringLiteral }
        // Unknown integer: a distinct bit per constant, in declaration order.
        let constants = owner.members.filter { $0.kindID == "swift.type.property" }
        let index = constants.firstIndex { $0.usr == m.usr } ?? 0
        return owner.isOptionSet ? "1 << \(index)" : String(index)
    }

    private func isStringType(_ t: String) -> Bool { t == "String" || t == "NSString" || t == "CFString" }

    /// Foundation types that wrap a string constant. UIKit declares constants of these types (and plain
    /// strings) on its own classes and on Foundation's: `UIApplication.didBecomeActiveNotification`,
    /// `NSAttributedString.Key.font`, `UIResponder.keyboardFrameEndUserInfoKey`.
    static let stringWrappers: Set<String> = [
        "String", "NSString", "NSNotification.Name", "Notification.Name", "NSAttributedString.Key",
        "NSAttributedString.DocumentType", "NSAttributedString.DocumentAttributeKey",
        "NSAttributedString.DocumentReadingOptionKey", "NSAttributedString.TextEffectStyle", "RunLoop.Mode",
        "NSExceptionName", "NSErrorDomain",
    ]

    /// Whether a type property is an ObjC string constant this file can give a real value.
    static func isStringConstant(_ m: Symbol) -> Bool {
        guard m.kindID == "swift.type.property", m.usr.hasPrefix("c:@"), !m.usr.hasPrefix("c:@E@"),
              let type = Declaration(m).propertyType else { return false }
        return stringWrappers.contains(type)
    }

    /// `T(rawValue: "…")` (or a plain literal for `String`) for a string constant, if its value was dumped.
    func stringConstantExpression(_ m: Symbol) -> String? {
        guard Self.isStringConstant(m), let name = Self.objcName(m.usr), let type = Declaration(m).propertyType,
              case .string(let v)? = values[name] else { return nil }
        return type == "String" || type == "NSString" ? v.swiftStringLiteral : "\(type)(rawValue: \(v.swiftStringLiteral))"
    }
}
