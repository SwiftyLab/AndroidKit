// The message type `Logger` takes: a string literal whose interpolated values carry privacy and formatting
// options, kept unevaluated until the message is written.

/// A log message: a string literal, optionally with interpolated values.
///
/// Write messages as literals, e.g. `logger.info("Loaded \(count) items for \(name, privacy: .public)")`.
/// Each interpolated value is an autoclosure, evaluated only when the message is written: not at all when
/// the logger is disabled or the level is below ``OSLogSettings/minimumType``.
///
/// On Apple's platforms the compiler checks and packs messages at build time. Here they're built and
/// rendered at run time, and interpolation also accepts values of any type (written with
/// `String(describing:)`), where Apple's platforms accept only the types they have overloads for.
public struct OSLogMessage: ExpressibleByStringInterpolation, ExpressibleByStringLiteral {
    public typealias StringInterpolation = OSLogInterpolation
    public typealias StringLiteralType = String
    public typealias ExtendedGraphemeClusterLiteralType = String
    public typealias UnicodeScalarLiteralType = String

    public let interpolation: OSLogInterpolation

    /// The bytes the message's arguments take in Apple's log buffer format: two header bytes, then for each
    /// argument two descriptor bytes and its 8-byte value. Nothing here is packed into such a buffer; this is the
    /// size Apple's encoding would use.
    public var bufferSize: Int {
        2 + interpolation.pieces.reduce(0) { size, piece in
            if case .value = piece { return size + 10 }
            return size
        }
    }

    public init(stringInterpolation: OSLogInterpolation) {
        interpolation = stringInterpolation
    }

    public init(stringLiteral value: String) {
        var interpolation = OSLogInterpolation(literalCapacity: value.utf8.count, interpolationCount: 0)
        interpolation.appendLiteral(value)
        self.interpolation = interpolation
    }

    /// The message's text, with hidden values replaced unless `revealingPrivateValues`.
    func render(revealingPrivateValues reveal: Bool) -> String {
        renderParts(revealingPrivateValues: reveal).text
    }

    /// The text, and the format string and its components, as the log store keeps them. Each interpolated
    /// value is evaluated once.
    func renderParts(revealingPrivateValues reveal: Bool) -> _RenderedMessage {
        var message = _RenderedMessage()
        var literal = ""
        for piece in interpolation.pieces {
            switch piece {
            case .literal(let text):
                message.text += text
                message.format += text.replacingPercents()
                literal += text
            case .value(let placeholder, let render):
                let value = render(reveal)
                message.text += value.text
                message.format += placeholder
                message.components.append(_RenderedComponent(formatSubstring: literal, placeholder: placeholder, argument: value.argument))
                literal = ""
            }
        }
        if !literal.isEmpty {
            message.components.append(_RenderedComponent(formatSubstring: literal, placeholder: "", argument: .undefined))
        }
        return message
    }
}

/// A message as written: its text, and its format string with one component per placeholder (and one for text
/// after the last).
struct _RenderedMessage {
    var text = ""
    var format = ""
    var components: [_RenderedComponent] = []
}

struct _RenderedComponent {
    /// The literal text before the placeholder.
    var formatSubstring: String
    var placeholder: String
    var argument: OSLogMessageComponent.Argument
}

extension String {
    /// `%` doubled, for literal text inside a format string.
    func replacingPercents() -> String {
        contains("%") ? String(flatMap { $0 == "%" ? ["%", "%"] : [$0] }) : self
    }
}

/// Builds an ``OSLogMessage`` from a string literal's pieces.
///
/// Every overload takes an `attributes` string, as on Apple's platforms, where it annotates the value for
/// tools that read the log. Logcat has no such annotations, so it's accepted and ignored.
public struct OSLogInterpolation: StringInterpolationProtocol {
    public typealias StringLiteralType = String

    enum Piece {
        case literal(String)
        /// An interpolated value, with its placeholder in the format string: renders it, revealing hidden values if
        /// the argument is true, and gives the argument as the log store keeps it.
        case value(placeholder: String, (Bool) -> (text: String, argument: OSLogMessageComponent.Argument))
    }

    var pieces: [Piece] = []

    public init(literalCapacity: Int, interpolationCount: Int) {
        pieces.reserveCapacity(interpolationCount * 2 + 1)
    }

    public mutating func appendLiteral(_ literal: String) {
        guard !literal.isEmpty else { return }
        pieces.append(.literal(literal))
    }

    /// Appends a value whose text and stored argument `make` gives. `conversion` is its printf conversion
    /// (`s`, `lld`, `f`, …), for the placeholder.
    mutating func appendValue(privacy: OSLogPrivacy, autoHides: Bool, align: OSLogStringAlignment, conversion: String,
                              _ make: @escaping () -> (String, OSLogMessageComponent.Argument)) {
        let placeholder = "%" + privacy.placeholderKeywords + conversion
        pieces.append(.value(placeholder: placeholder) { reveal in
            var argument = OSLogMessageComponent.Argument.undefined
            let text = align.apply(_applyPrivacy(privacy, autoHides: autoHides, reveal: reveal) {
                let (text, value) = make()
                argument = value
                return text
            })
            let hidden = privacy.hides(autoHides: autoHides) && !reveal
            return (text, hidden ? .undefined : argument)
        })
    }

    /// A value stored as its text.
    mutating func appendValue(privacy: OSLogPrivacy, autoHides: Bool, align: OSLogStringAlignment, _ text: @escaping () -> String) {
        appendValue(privacy: privacy, autoHides: autoHides, align: align, conversion: "s") {
            let value = text()
            return (value, .string(value))
        }
    }

    private mutating func appendSigned<T: BinaryInteger>(_ number: @escaping () -> T, format: OSLogIntegerFormatting, align: OSLogStringAlignment, privacy: OSLogPrivacy) {
        appendValue(privacy: privacy, autoHides: false, align: align, conversion: format.conversion(signed: true)) {
            let value = number()
            return (format.format(value), .signed(Int64(truncatingIfNeeded: value)))
        }
    }

    private mutating func appendUnsigned<T: BinaryInteger>(_ number: @escaping () -> T, format: OSLogIntegerFormatting, align: OSLogStringAlignment, privacy: OSLogPrivacy) {
        appendValue(privacy: privacy, autoHides: false, align: align, conversion: format.conversion(signed: false)) {
            let value = number()
            return (format.format(value), .unsigned(UInt64(truncatingIfNeeded: value)))
        }
    }

    private mutating func appendInteger<T: FixedWidthInteger>(_ number: @escaping () -> T, format: OSLogIntegerFormatting, align: OSLogStringAlignment, privacy: OSLogPrivacy) {
        if T.isSigned { appendSigned(number, format: format, align: align, privacy: privacy) } else { appendUnsigned(number, format: format, align: align, privacy: privacy) }
    }

    private mutating func appendFloat(_ number: @escaping () -> Double, format: OSLogFloatFormatting, align: OSLogStringAlignment, privacy: OSLogPrivacy) {
        appendValue(privacy: privacy, autoHides: false, align: align, conversion: format.conversion) {
            let value = number()
            return (format.format(value), .double(value))
        }
    }

    // MARK: Strings and descriptions (hidden by default)
    //
    // Apple's platforms declare most overloads twice, without `attributes:` and with it (not defaulted). The ones
    // with `attributes:` accept it for the annotations Apple's log tools read; logcat has none, so it's ignored.

    /// A string, hidden unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ argumentString: @autoclosure @escaping () -> String, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendValue(privacy: privacy, autoHides: true, align: align, argumentString)
    }

    /// A string, as above, with annotations for Apple's log tools (ignored).
    public mutating func appendInterpolation(_ argumentString: @autoclosure @escaping () -> String, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendValue(privacy: privacy, autoHides: true, align: align, argumentString)
    }

    /// A value's `description`, hidden unless `privacy` says otherwise. Disfavored, as on Apple's
    /// platforms, so integers of any `FixedWidthInteger` type (including `Int128` and an app's own) use the
    /// integer overload and are shown.
    @_disfavoredOverload
    public mutating func appendInterpolation<T>(_ value: @autoclosure @escaping () -> T, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) where T: CustomStringConvertible {
        appendValue(privacy: privacy, autoHides: true, align: align) { value().description }
    }

    /// A value's `description`, as above, with annotations for Apple's log tools (ignored).
    @_disfavoredOverload
    public mutating func appendInterpolation<T>(_ value: @autoclosure @escaping () -> T, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto, attributes: String) where T: CustomStringConvertible {
        appendValue(privacy: privacy, autoHides: true, align: align) { value().description }
    }

    /// An object's description, hidden unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ argumentObject: @autoclosure @escaping () -> NSObject, privacy: OSLogPrivacy = .auto) {
        appendValue(privacy: privacy, autoHides: true, align: .none, conversion: "@") {
            let text = argumentObject().description
            return (text, .string(text))
        }
    }

    /// An object's description, as above, with annotations for Apple's log tools (ignored).
    public mutating func appendInterpolation(_ argumentObject: @autoclosure @escaping () -> NSObject, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendInterpolation(argumentObject(), privacy: privacy)
    }

    /// An optional object's description, or `(null)`, hidden unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ object: @autoclosure @escaping () -> NSObject?, privacy: OSLogPrivacy = .auto, attributes: String = "") {
        appendValue(privacy: privacy, autoHides: true, align: .none, conversion: "@") {
            let text = object()?.description ?? "(null)"
            return (text, .string(text))
        }
    }

    /// An error, written with `String(describing:)`, hidden unless `privacy` says otherwise.
    ///
    /// Apple's platforms log errors as the `NSError` they bridge to. There's no such bridge here, so this
    /// overload takes any error.
    public mutating func appendInterpolation(_ error: @autoclosure @escaping () -> any Error, privacy: OSLogPrivacy = .auto, attributes: String = "") {
        appendValue(privacy: privacy, autoHides: true, align: .none, conversion: "@") {
            let text = String(describing: error())
            return (text, .string(text))
        }
    }

    /// An error, as above, padded to `align`. AndroidKit only: Apple's platforms take no alignment for errors.
    public mutating func appendInterpolation(_ error: @autoclosure @escaping () -> any Error, align: OSLogStringAlignment, privacy: OSLogPrivacy = .auto, attributes: String = "") {
        appendValue(privacy: privacy, autoHides: true, align: align, conversion: "@") {
            let text = String(describing: error())
            return (text, .string(text))
        }
    }

    /// An optional error: the error as above, or `(null)` when there's none, hidden unless `privacy` says
    /// otherwise.
    public mutating func appendInterpolation(_ error: @autoclosure @escaping () -> (any Error)?, privacy: OSLogPrivacy = .auto, attributes: String = "") {
        appendValue(privacy: privacy, autoHides: true, align: .none, conversion: "@") {
            let text = error().map { String(describing: $0) } ?? "(null)"
            return (text, .string(text))
        }
    }

    /// A type's name, e.g. `\(Self.self)`, hidden unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ value: @autoclosure @escaping () -> any Any.Type, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendValue(privacy: privacy, autoHides: true, align: align) { String(describing: value()) }
    }

    /// A type's name, as above, with annotations for Apple's log tools (ignored).
    public mutating func appendInterpolation(_ value: @autoclosure @escaping () -> any Any.Type, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendValue(privacy: privacy, autoHides: true, align: align) { String(describing: value()) }
    }

    /// Any other value, written with `String(describing:)` (so an optional reads `Optional(…)` or `nil`),
    /// hidden unless `privacy` says otherwise. Apple's platforms don't accept these. Disfavored, so values
    /// of the types above always use their own overload.
    @_disfavoredOverload
    public mutating func appendInterpolation<T>(_ value: @autoclosure @escaping () -> T, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto, attributes: String = "") {
        appendValue(privacy: privacy, autoHides: true, align: align) { String(describing: value()) }
    }

    // MARK: Numbers and Booleans (shown by default)

    /// An integer of another fixed-width type, shown unless `privacy` says otherwise. (Apple's platforms take
    /// `attributes:` without a default here; it's defaulted so that other integer types work without it.)
    public mutating func appendInterpolation<T>(_ number: @autoclosure @escaping () -> T, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto, attributes: String = "") where T: FixedWidthInteger {
        appendInteger(number, format: format, align: align, privacy: privacy)
    }

    // One overload per standard integer type, as on Apple's platforms, so that an integer literal such as
    // `\(5)` is an `Int` rather than a `Double`. With `attributes:`, the generic overload above takes them.

    /// An `Int`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Int, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendSigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `Int8`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Int8, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendSigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `Int16`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Int16, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendSigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `Int32`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Int32, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendSigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `Int64`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Int64, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendSigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `UInt`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> UInt, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendUnsigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `UInt8`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> UInt8, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendUnsigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `UInt16`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> UInt16, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendUnsigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `UInt32`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> UInt32, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendUnsigned(number, format: format, align: align, privacy: privacy)
    }

    /// An `UInt64`, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> UInt64, format: OSLogIntegerFormatting = .decimal, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendUnsigned(number, format: format, align: align, privacy: privacy)
    }

    /// A `Double`, shown unless `privacy` says otherwise. The default format has six decimal places.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Double, format: OSLogFloatFormatting = .fixed, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendFloat(number, format: format, align: align, privacy: privacy)
    }

    /// A `Double`, as above, with annotations for Apple's log tools (ignored).
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Double, format: OSLogFloatFormatting = .fixed, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendFloat(number, format: format, align: align, privacy: privacy)
    }

    /// A `Float`, shown unless `privacy` says otherwise. The default format has six decimal places.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Float, format: OSLogFloatFormatting = .fixed, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto) {
        appendFloat({ Double(number()) }, format: format, align: align, privacy: privacy)
    }

    /// A `Float`, as above, with annotations for Apple's log tools (ignored).
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Float, format: OSLogFloatFormatting = .fixed, align: OSLogStringAlignment = .none, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendFloat({ Double(number()) }, format: format, align: align, privacy: privacy)
    }

    /// A Boolean, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ boolean: @autoclosure @escaping () -> Bool, format: OSLogBoolFormat = .truth, privacy: OSLogPrivacy = .auto) {
        appendValue(privacy: privacy, autoHides: false, align: .none, conversion: format == .answer ? "{BOOL}d" : "{bool}d") {
            let value = boolean()
            return (value ? format.words.yes : format.words.no, .signed(value ? 1 : 0))
        }
    }

    /// A Boolean, as above, with annotations for Apple's log tools (ignored). AndroidKit only: Apple's platforms
    /// have no `attributes:` form for Booleans.
    public mutating func appendInterpolation(_ boolean: @autoclosure @escaping () -> Bool, format: OSLogBoolFormat = .truth, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendInterpolation(boolean(), format: format, privacy: privacy)
    }

    // MARK: Extended formats and raw bytes

    /// An `Int32` written in one of the extended formats (an address, a time, an errno, a byte count…),
    /// shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Int32, format: OSLogInt32ExtendedFormat, privacy: OSLogPrivacy = .auto) {
        appendValue(privacy: privacy, autoHides: false, align: .none, conversion: "d") {
            let value = number()
            return (format.format(value), .signed(Int64(value)))
        }
    }

    /// An extended-format `Int32`, as above, with annotations for Apple's log tools (ignored).
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Int32, format: OSLogInt32ExtendedFormat, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendInterpolation(number(), format: format, privacy: privacy)
    }

    /// An `Int` written as a byte count, a bit rate or a time, shown unless `privacy` says otherwise.
    public mutating func appendInterpolation(_ number: @autoclosure @escaping () -> Int, format: OSLogIntExtendedFormat, privacy: OSLogPrivacy = .auto, attributes: String = "") {
        appendValue(privacy: privacy, autoHides: false, align: .none, conversion: "ld") {
            let value = number()
            return (format.format(value), .signed(Int64(value)))
        }
    }

    /// The bytes of a buffer, written as `format` says (hexadecimal by default), hidden unless `privacy`
    /// says otherwise. The bytes are read when the message is written, which happens during the logging
    /// call, so the buffer only has to stay valid until it returns.
    public mutating func appendInterpolation(_ pointer: @autoclosure @escaping () -> UnsafeRawBufferPointer, format: OSLogPointerFormat = .none, privacy: OSLogPrivacy = .auto) {
        appendValue(privacy: privacy, autoHides: true, align: .none, conversion: ".*P") {
            let buffer = pointer()
            return (format.format(buffer), .data(Data(buffer)))
        }
    }

    /// The bytes of a buffer, as above, with annotations for Apple's log tools (ignored).
    public mutating func appendInterpolation(_ pointer: @autoclosure @escaping () -> UnsafeRawBufferPointer, format: OSLogPointerFormat = .none, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendInterpolation(pointer(), format: format, privacy: privacy)
    }

    /// `bytes` bytes starting at `pointer`, as for a buffer.
    public mutating func appendInterpolation(_ pointer: @autoclosure @escaping () -> UnsafeRawPointer, bytes: @autoclosure @escaping () -> Int, format: OSLogPointerFormat = .none, privacy: OSLogPrivacy = .auto) {
        appendInterpolation(UnsafeRawBufferPointer(start: pointer(), count: max(bytes(), 0)), format: format, privacy: privacy)
    }

    /// `bytes` bytes at `pointer`, as above, with annotations for Apple's log tools (ignored).
    public mutating func appendInterpolation(_ pointer: @autoclosure @escaping () -> UnsafeRawPointer, bytes: @autoclosure @escaping () -> Int, format: OSLogPointerFormat = .none, privacy: OSLogPrivacy = .auto, attributes: String) {
        appendInterpolation(UnsafeRawBufferPointer(start: pointer(), count: max(bytes(), 0)), format: format, privacy: privacy)
    }
}
