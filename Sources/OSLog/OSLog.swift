// The older logging API: the `OSLog` handle and the `os_log` functions, with printf-style formats.

/// A handle for a subsystem and category, for the `os_log` functions and ``Logger/init(_:)``.
public final class OSLog: Sendable {
    let subsystem: String
    let category: String
    let isEnabled: Bool

    /// A log for `category` within `subsystem`.
    public init(subsystem: String, category: String) {
        self.subsystem = subsystem
        self.category = category
        isEnabled = true
    }

    private init(disabled: Void) {
        subsystem = ""
        category = ""
        isEnabled = false
    }

    /// The log without a subsystem or category, tagged `OSLog` in logcat.
    public static let `default` = OSLog(subsystem: "", category: "")
    /// A log that writes nothing.
    public static let disabled = OSLog(disabled: ())

    /// Whether a message at `type` would be written: false for ``disabled`` and for levels below
    /// ``OSLogSettings/minimumType``.
    public func isEnabled(type: OSLogType) -> Bool {
        isEnabled && type.severity >= OSLogSettings.minimumType.severity
    }

    /// Whether signposts would be recorded: false only for ``disabled``. Signposts go to Android's system trace
    /// and to the process's `OSLogStore`.
    public var signpostsEnabled: Bool { isEnabled }

    /// A category with a special meaning on Apple's platforms, where it routes messages to performance
    /// tools. Here it's an ordinary category named by its raw value.
    public struct Category: Sendable {
        public let rawValue: String

        /// Points of interest, for performance tools.
        public static let pointsOfInterest = Category(rawValue: "PointsOfInterest")
        /// Messages for dynamic tracing tools.
        public static let dynamicTracing = Category(rawValue: "DynamicTracing")
        /// Messages for dynamic tracing tools, with stack traces.
        public static let dynamicStackTracing = Category(rawValue: "DynamicStackTracing")

        init(rawValue: String) { self.rawValue = rawValue }
    }

    /// A log for one of the special categories within `subsystem`, written as an ordinary category.
    public convenience init(subsystem: String, category: Category) {
        self.init(subsystem: subsystem, category: category.rawValue)
    }
}

/// Whether `log` would write a message at `type`.
public func os_log_type_enabled(_ log: OSLog, _ type: OSLogType) -> Bool {
    log.isEnabled(type: type)
}

/// Writes a printf-style message.
///
/// The format takes `%d`, `%i`, `%u`, `%o`, `%x`, `%X`, `%c` (integers), `%f`, `%e`, `%g`, `%a` and
/// their uppercase forms (floating point), `%s`, `%S` and `%@` (strings: a `String`, a C string pointer
/// or any value, written with its description), `%p` and `%%`, with flags, widths, precisions (including
/// `*`) and length modifiers (`hh` and `h` truncate integers to 8 and 16 bits; the others leave them at
/// their width, up to 64 bits). Privacy goes in braces after the `%`: `%{public}@`, `%{private}d`,
/// `%{private, mask.hash}s`, `%{sensitive}@`. Strings are hidden by default and numbers shown, as on
/// Apple's platforms. `%{bool}d` writes `true`/`false` and `%{BOOL}d` `YES`/`NO`; other brace keywords
/// are ignored. A conversion without an argument is written as `<missing>`.
///
/// `dso` is accepted for compatibility and unused.
///
/// `%@` and `%s` with a `String` argument need `String`'s `CVarArg` conformance, which comes from
/// Foundation: import Foundation in the file that makes the call.
public func os_log(_ message: StaticString, dso: UnsafeRawPointer? = #dsohandle, log: OSLog = .default, type: OSLogType = .default, _ args: CVarArg...) {
    _emitFormat(message, log: log, type: type, args)
}

/// Writes a printf-style message at `type`: the same as the form with `type:` after `log:`.
public func os_log(_ type: OSLogType, dso: UnsafeRawPointer = #dsohandle, log: OSLog = .default, _ message: StaticString, _ args: CVarArg...) {
    _emitFormat(message, log: log, type: type, args)
}

/// Writes an interpolated message at the default level to the default log. Disfavored, as on Apple's
/// platforms, so a plain literal uses the printf-style form.
@_disfavoredOverload
public func os_log(_ message: OSLogMessage) {
    Logger(OSLog.default).log(level: .default, message)
}

/// Writes an interpolated message at `logLevel`, as ``Logger/log(level:_:)`` does. Disfavored, as on
/// Apple's platforms, so a plain literal uses the printf-style form.
@_disfavoredOverload
public func os_log(_ logLevel: OSLogType = .default, log logObject: OSLog = .default, _ message: OSLogMessage) {
    Logger(logObject).log(level: logLevel, message)
}

private func _emitFormat(_ message: StaticString, log: OSLog, type: OSLogType, _ args: [CVarArg]) {
    _emit(type: type, subsystem: log.subsystem, category: log.category, enabled: log.isEnabled) {
        _formatLogMessageParts(message.description, args, revealingPrivateValues: OSLogSettings.revealsPrivateValues)
    }
}

/// Renders an `os_log` format with its arguments.
func _formatLogMessage(_ format: String, _ args: [CVarArg], revealingPrivateValues reveal: Bool) -> String {
    _formatLogMessageParts(format, args, revealingPrivateValues: reveal).text
}

/// Renders an `os_log` format with its arguments, and splits it into components for the log store.
func _formatLogMessageParts(_ format: String, _ args: [CVarArg], revealingPrivateValues reveal: Bool) -> _RenderedMessage {
    var output = ""
    var arguments = args.makeIterator()
    let scalars = Array(format.unicodeScalars)
    var index = 0
    var literal = String.UnicodeScalarView()
    var components: [_RenderedComponent] = []
    // The format's literal text since the last placeholder.
    var pendingLiteral = ""

    func flushLiteral() {
        output += String(literal)
        pendingLiteral += String(literal)
        literal = String.UnicodeScalarView()
    }

    while index < scalars.count {
        let scalar = scalars[index]
        guard scalar == "%" else {
            literal.append(scalar)
            index += 1
            continue
        }
        guard let spec = _FormatSpecifier.parse(scalars, from: index + 1) else {
            // A lone or unrecognised `%`: kept as it is.
            literal.append(scalar)
            index += 1
            continue
        }
        let start = index
        index = spec.end
        if spec.conversion == "%" {
            literal.append("%")
            continue
        }
        flushLiteral()
        let argument = spec.storedArgument(arguments, reveal: reveal)
        output += spec.render(arguments: &arguments, reveal: reveal)
        let placeholder = String(String.UnicodeScalarView(scalars[start..<spec.end]))
        components.append(_RenderedComponent(formatSubstring: pendingLiteral, placeholder: placeholder, argument: argument))
        pendingLiteral = ""
    }
    flushLiteral()
    if !pendingLiteral.isEmpty {
        components.append(_RenderedComponent(formatSubstring: pendingLiteral, placeholder: "", argument: .undefined))
    }
    return _RenderedMessage(text: output, format: format, components: components)
}

/// One `%…` conversion of an `os_log` format.
struct _FormatSpecifier {
    var keywords: [String] = []
    var flags = ""
    var width: Int?
    var widthFromArgument = false
    var precision: Int?
    var precisionFromArgument = false
    /// The bits an integer is truncated to: 8 for `hh`, 16 for `h`, otherwise 64 (no truncation).
    var integerBits = 64
    var conversion: Unicode.Scalar = "%"
    /// The index just past the conversion character.
    var end = 0

    static func parse(_ scalars: [Unicode.Scalar], from start: Int) -> _FormatSpecifier? {
        var spec = _FormatSpecifier()
        var index = start
        func peek() -> Unicode.Scalar? { index < scalars.count ? scalars[index] : nil }

        if peek() == "{" {
            guard let close = scalars[index...].firstIndex(of: "}") else { return nil }
            let inside = String(String.UnicodeScalarView(scalars[(index + 1)..<close]))
            spec.keywords = inside.split(separator: ",").map { $0.trimmingSpaces() }.filter { !$0.isEmpty }
            index = close + 1
        }
        while let c = peek(), "-+ #0'".unicodeScalars.contains(c) {
            spec.flags.unicodeScalars.append(c)
            index += 1
        }
        if peek() == "*" {
            spec.widthFromArgument = true
            index += 1
        } else {
            var digits = ""
            while let c = peek(), c.properties.numericType == .decimal, c.isASCII {
                digits.unicodeScalars.append(c)
                index += 1
            }
            if !digits.isEmpty { spec.width = Int(digits) }
        }
        if peek() == "." {
            index += 1
            if peek() == "*" {
                spec.precisionFromArgument = true
                index += 1
            } else {
                var digits = ""
                while let c = peek(), c.properties.numericType == .decimal, c.isASCII {
                    digits.unicodeScalars.append(c)
                    index += 1
                }
                spec.precision = Int(digits) ?? 0
            }
        }
        // Arguments are Swift values, converted to 64 bits; only `hh` and `h` change the value, by
        // truncating it as printf does.
        var modifier = ""
        while let c = peek(), "hlqjztL".unicodeScalars.contains(c) {
            modifier.unicodeScalars.append(c)
            index += 1
        }
        switch modifier {
        case "hh": spec.integerBits = 8
        case "h": spec.integerBits = 16
        default: break
        }
        guard let conversion = peek(), "diuoxXcCfFeEgGaAsS@pPn%".unicodeScalars.contains(conversion) else { return nil }
        spec.conversion = conversion
        spec.end = index + 1
        return spec
    }

    private var privacy: OSLogPrivacy {
        let mask: OSLogPrivacy.Mask = keywords.contains("mask.hash") ? .hash : .none
        if keywords.contains("public") { return .public }
        if keywords.contains("sensitive") { return .sensitive(mask: mask) }
        if keywords.contains("private") { return .private(mask: mask) }
        return .auto(mask: mask)
    }

    /// The argument this conversion takes, as the log store keeps it (`.undefined` when it's hidden), without
    /// consuming it.
    func storedArgument(_ arguments: IndexingIterator<[CVarArg]>, reveal: Bool) -> OSLogMessageComponent.Argument {
        var arguments = arguments
        if widthFromArgument { _ = arguments.next() }
        if precisionFromArgument { _ = arguments.next() }
        guard conversion != "n", let argument = arguments.next() else { return .undefined }
        let isString = "sS@".unicodeScalars.contains(conversion)
        if privacy.hides(autoHides: isString) && !reveal { return .undefined }
        switch conversion {
        case "d", "i":
            return _integerValue(argument).map { .signed(truncated($0, signed: true)) } ?? .string(_describe(argument))
        case "u", "o", "x", "X", "c", "C":
            return _integerValue(argument).map { .unsigned(UInt64(bitPattern: truncated($0, signed: false))) } ?? .string(_describe(argument))
        case "p", "P":
            return (_integerValue(argument).map { UInt64(bitPattern: $0) } ?? _pointerAddress(argument)).map { .unsigned($0) } ?? .undefined
        case "f", "F", "e", "E", "g", "G", "a", "A":
            return _floatingValue(argument).map { .double($0) } ?? .string(_describe(argument))
        default:
            return .string(_describe(argument))
        }
    }

    func render(arguments: inout IndexingIterator<[CVarArg]>, reveal: Bool) -> String {
        var width = self.width
        var precision = self.precision
        if widthFromArgument { width = arguments.next().flatMap(_integerValue).map { Int(truncatingIfNeeded: $0) } }
        if precisionFromArgument { precision = arguments.next().flatMap(_integerValue).map { Int(truncatingIfNeeded: $0) } }
        if conversion == "n" {
            _ = arguments.next()
            return ""
        }
        guard let argument = arguments.next() else { return "<missing>" }

        let isString = "sS@".unicodeScalars.contains(conversion)
        let text = _applyPrivacy(privacy, autoHides: isString, reveal: reveal) {
            self.format(argument, width: width, precision: precision)
        }
        // Hidden values still take their field width, so columns line up.
        let hidden = privacy.hides(autoHides: isString) && !reveal
        return hidden ? pad(text, width: width ?? 0) : text
    }

    /// `value` cut to ``integerBits``, read back as signed or unsigned.
    private func truncated(_ value: Int64, signed: Bool) -> Int64 {
        switch (integerBits, signed) {
        case (8, true): Int64(Int8(truncatingIfNeeded: value))
        case (8, false): Int64(UInt8(truncatingIfNeeded: value))
        case (16, true): Int64(Int16(truncatingIfNeeded: value))
        case (16, false): Int64(UInt16(truncatingIfNeeded: value))
        default: value
        }
    }

    private func pad(_ text: String, width: Int) -> String {
        let columns = abs(width)
        guard columns > text.count else { return text }
        let padding = String(repeating: " ", count: columns - text.count)
        return flags.contains("-") || width < 0 ? text + padding : padding + text
    }

    private func format(_ argument: CVarArg, width: Int?, precision: Int?) -> String {
        var spec = "%" + flags.filter { $0 != "'" }
        if let width { spec += String(width) }
        if let precision { spec += "." + String(max(precision, 0)) }

        switch conversion {
        case "d", "i", "u", "o", "x", "X":
            if keywords.contains("bool") || keywords.contains("BOOL") {
                let truth = (_integerValue(argument) ?? 0) != 0
                let word = keywords.contains("BOOL") ? (truth ? "YES" : "NO") : (truth ? "true" : "false")
                return pad(word, width: width ?? 0)
            }
            guard let value = _integerValue(argument) else { return pad(_describe(argument), width: width ?? 0) }
            return _cFormat(spec + "ll" + String(conversion), truncated(value, signed: conversion == "d" || conversion == "i"))
        case "c", "C":
            guard let value = _integerValue(argument), let scalar = Unicode.Scalar(UInt32(truncatingIfNeeded: value)) else {
                return pad(_describe(argument), width: width ?? 0)
            }
            return pad(String(Character(scalar)), width: width ?? 0)
        case "f", "F", "e", "E", "g", "G", "a", "A":
            guard let value = _floatingValue(argument) else { return pad(_describe(argument), width: width ?? 0) }
            return _cFormat(spec + String(conversion), value)
        case "p", "P":
            let address = _integerValue(argument).map { UInt64(bitPattern: $0) } ?? _pointerAddress(argument)
            guard let address else { return pad(_describe(argument), width: width ?? 0) }
            return pad("0x" + String(address, radix: 16), width: width ?? 0)
        default:
            var text = _describe(argument)
            if let precision, precision < text.count { text = String(text.prefix(precision)) }
            return pad(text, width: width ?? 0)
        }
    }
}

extension Substring {
    func trimmingSpaces() -> String {
        String(drop { $0 == " " }.reversed().drop { $0 == " " }.reversed())
    }
}

/// The value of an integer argument of any width, as 64 bits.
func _integerValue(_ argument: CVarArg) -> Int64? {
    if let value = argument as? any BinaryInteger { return Int64(truncatingIfNeeded: value) }
    return nil
}

/// The value of a floating-point (or integer) argument as a `Double`.
func _floatingValue(_ argument: CVarArg) -> Double? {
    func convert<T: BinaryFloatingPoint>(_ value: T) -> Double { Double(value) }
    if let value = argument as? any BinaryFloatingPoint { return convert(value) }
    if let value = argument as? any BinaryInteger { return Double(Int64(truncatingIfNeeded: value)) }
    return nil
}

/// The address a pointer argument holds.
func _pointerAddress(_ argument: CVarArg) -> UInt64? {
    // Through `Any`: which types conform to `CVarArg` depends on the imports at the call site.
    switch argument as Any {
    case let pointer as UnsafeRawPointer: UInt64(UInt(bitPattern: pointer))
    case let pointer as UnsafeMutableRawPointer: UInt64(UInt(bitPattern: pointer))
    case let pointer as OpaquePointer: UInt64(UInt(bitPattern: Int(bitPattern: UnsafeRawPointer(pointer))))
    default: nil
    }
}

/// The text of a string argument: a `String`, a C string, or any value's description.
func _describe(_ argument: CVarArg) -> String {
    switch argument as Any {
    case let string as String: string
    case let pointer as UnsafePointer<CChar>: String(cString: pointer)
    case let pointer as UnsafeMutablePointer<CChar>: String(cString: pointer)
    case let value as CustomStringConvertible: value.description
    default: String(describing: argument)
    }
}
