// Text: a string (localized, verbatim or attributed) drawn by a UILabel, with SwiftUI's text modifiers.
import UIKit

/// The key of a localized string: a literal, or an interpolation whose values fill in the localized format.
public struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation, Sendable {
    /// The key, with a format specifier for each interpolated value (`%@`, `%lld`, `%lf`).
    let key: String
    let arguments: [String]

    public init(_ value: String) {
        key = value
        arguments = []
    }

    public init(stringLiteral value: String) { self.init(value) }

    public init(stringInterpolation: StringInterpolation) {
        key = stringInterpolation.key
        arguments = stringInterpolation.arguments
    }

    /// Builds a key and its arguments from an interpolated literal.
    public struct StringInterpolation: StringInterpolationProtocol {
        var key = ""
        var arguments: [String] = []

        public init(literalCapacity: Int, interpolationCount: Int) {}

        public mutating func appendLiteral(_ literal: String) { key += literal.replacingOccurrences(of: "%", with: "%%") }

        public mutating func appendInterpolation(_ string: String) {
            key += "%@"
            arguments.append(string)
        }

        public mutating func appendInterpolation<T: StringProtocol>(_ string: T) {
            key += "%@"
            arguments.append(String(string))
        }

        public mutating func appendInterpolation<T: BinaryInteger>(_ value: T) {
            key += "%lld"
            arguments.append("\(value)")
        }

        public mutating func appendInterpolation<T: BinaryFloatingPoint>(_ value: T) {
            key += "%lf"
            arguments.append(String(format: "%f", Double(value)))
        }

        public mutating func appendInterpolation<T>(_ value: T) {
            key += "%@"
            arguments.append(String(describing: value))
        }

        public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatOutput == String {
            key += "%@"
            arguments.append(format.format(input))
        }

        public mutating func appendInterpolation(_ date: Date, style: Text.DateStyle) {
            key += "%@"
            arguments.append(style.format(date))
        }

        public mutating func appendInterpolation(_ text: Text) {
            key += "%@"
            arguments.append(text.plainString(in: EnvironmentValues()))
        }

        public mutating func appendInterpolation(_ attributed: AttributedString) {
            key += "%@"
            arguments.append(String(attributed.characters))
        }

        public mutating func appendInterpolation<Subject: ReferenceConvertible>(_ subject: Subject, formatter: Formatter? = nil) {
            key += "%@"
            arguments.append(formatter?.string(for: subject) ?? "\(subject)")
        }

        public mutating func appendInterpolation<Subject: NSObject>(_ subject: Subject, formatter: Formatter? = nil) {
            key += "%@"
            arguments.append(formatter?.string(for: subject) ?? subject.description)
        }
    }

    /// The localized string: the key looked up in `table` of `bundle`, its arguments filled in.
    func resolve(table: String?, bundle: Bundle?) -> String {
        let bundle = bundle ?? .main
        let format = bundle.localizedString(forKey: key, value: key, table: table)
        // A `.stringsdict` entry's form for each number, as iOS picks it.
        let arguments = arguments
        let plural = _LocalizedPlurals.resolvedFormat(format, bundle: bundle) { $0 < arguments.count ? arguments[$0] : nil }
        return LocalizedStringKey.fill(plural ?? format, arguments)
    }

    /// Replaces the format specifiers in `format` with `arguments`, in order or by position (`%2$@`).
    static func fill(_ format: String, _ arguments: [String]) -> String {
        var result = ""
        var next = 0
        var i = format.startIndex
        while i < format.endIndex {
            let c = format[i]
            guard c == "%" else { result.append(c); i = format.index(after: i); continue }
            var j = format.index(after: i)
            guard j < format.endIndex else { result.append(c); break }
            if format[j] == "%" { result.append("%"); i = format.index(after: j); continue }
            var digits = ""
            var position: Int?
            while j < format.endIndex, format[j].isNumber { digits.append(format[j]); j = format.index(after: j) }
            if j < format.endIndex, format[j] == "$", let n = Int(digits) {
                position = n - 1
                j = format.index(after: j)
            }
            // Skip flags, width, precision and length up to the conversion letter.
            while j < format.endIndex, !"@dDiuUxXoOfFeEgGcCsSpaA".contains(format[j]) { j = format.index(after: j) }
            guard j < format.endIndex else { break }
            let index = position ?? next
            if position == nil { next += 1 }
            result += index < arguments.count ? arguments[index] : ""
            i = format.index(after: j)
        }
        return result
    }
}

/// Text drawn in the environment's font and color, wrapping onto as many lines as it needs unless limited.
public struct Text: Equatable, View, _PrimitiveView {
    enum Storage: Equatable {
        case verbatim(String)
        case localized(LocalizedStringKey, table: String?, bundle: Bundle?)
        case attributed(AttributedString)
        case concatenated([Text])
        case image(Image)
    }

    /// A change to the text's style, in the order applied.
    enum Modifier: Equatable {
        case font(Font?)
        case weight(Font.Weight?)
        case italic(Bool)
        case color(Color?)
        case style(AnyShapeStyleBox)
        case underline(Bool, Color?)
        case strikethrough(Bool, Color?)
        case kerning(CGFloat)
        case tracking(CGFloat)
        case baselineOffset(CGFloat)
        case monospacedDigit
        case monospaced
        case design(Font.Design?)
        case scale(Scale)
    }

    var storage: Storage
    var modifiers: [Modifier] = []

    public init(verbatim content: String) { storage = .verbatim(content) }

    /// An image laid out as text, to join to other text with `+`: symbols take the font's size and the text color.
    public init(_ image: Image) { storage = .image(image) }

    /// Shows `content` as it is, without localizing it.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ content: S) { storage = .verbatim(String(content)) }

    /// Shows the localized string for `key`.
    public init(_ key: LocalizedStringKey, tableName: String? = nil, bundle: Bundle? = nil, comment: StaticString? = nil) {
        storage = .localized(key, table: tableName, bundle: bundle)
    }

    /// Shows a localized string resource, looked up in its table and bundle.
    @_disfavoredOverload
    public init(_ resource: LocalizedStringResource) { storage = .verbatim(String(localized: resource)) }

    /// Shows attributed text: its fonts, colors, underlines and links.
    public init(_ attributedContent: AttributedString) { storage = .attributed(attributedContent) }

    /// Shows a date in a style.
    public init(_ date: Date, style: DateStyle) { storage = .verbatim(style.format(date)) }

    /// Shows a value formatted by a format style.
    public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatOutput == String {
        storage = .verbatim(format.format(input))
    }

    /// Shows a value formatted by a formatter.
    public init<Subject: ReferenceConvertible>(_ subject: Subject, formatter: Formatter) {
        storage = .verbatim(formatter.string(for: subject) ?? "")
    }

    /// Shows a value formatted by a formatter.
    public init<Subject: NSObject>(_ subject: Subject, formatter: Formatter) {
        storage = .verbatim(formatter.string(for: subject) ?? "")
    }

    /// Shows the dates between two in a range style.
    public init(_ dates: ClosedRange<Date>) {
        storage = .verbatim(_formattedDateInterval(dates))
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { TextNode() }

    public static func + (lhs: Text, rhs: Text) -> Text { Text(storage: .concatenated([lhs, rhs])) }

    init(storage: Storage) { self.storage = storage }

    private func adding(_ modifier: Modifier) -> Text {
        var text = self
        text.modifiers.append(modifier)
        return text
    }

    public func font(_ font: Font?) -> Text { adding(.font(font)) }
    public func fontWeight(_ weight: Font.Weight?) -> Text { adding(.weight(weight)) }
    public func fontDesign(_ design: Font.Design?) -> Text { adding(.design(design)) }
    public func fontWidth(_ width: Font.Width?) -> Text { self }
    public func bold() -> Text { adding(.weight(.bold)) }
    public func bold(_ isActive: Bool) -> Text { isActive ? bold() : self }
    public func italic() -> Text { adding(.italic(true)) }
    public func italic(_ isActive: Bool) -> Text { adding(.italic(isActive)) }
    public func foregroundColor(_ color: Color?) -> Text { adding(.color(color)) }
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text { adding(.style(AnyShapeStyleBox(AnyShapeStyle(style)))) }
    public func underline(_ isActive: Bool = true, color: Color? = nil) -> Text { adding(.underline(isActive, color)) }
    public func underline(_ isActive: Bool = true, pattern: LineStyle.Pattern, color: Color? = nil) -> Text { adding(.underline(isActive, color)) }
    public func strikethrough(_ isActive: Bool = true, color: Color? = nil) -> Text { adding(.strikethrough(isActive, color)) }
    public func strikethrough(_ isActive: Bool = true, pattern: LineStyle.Pattern, color: Color? = nil) -> Text { adding(.strikethrough(isActive, color)) }
    public func kerning(_ kerning: CGFloat) -> Text { adding(.kerning(kerning)) }
    public func tracking(_ tracking: CGFloat) -> Text { adding(.tracking(tracking)) }
    public func baselineOffset(_ baselineOffset: CGFloat) -> Text { adding(.baselineOffset(baselineOffset)) }
    public func monospacedDigit() -> Text { adding(.monospacedDigit) }
    public func monospaced(_ isActive: Bool = true) -> Text { isActive ? adding(.monospaced) : self }
    /// Draws the text smaller when `scale` is `.secondary`, keeping its line height, as iOS does.
    public func textScale(_ scale: Scale, isEnabled: Bool = true) -> Text { isEnabled ? adding(.scale(scale)) : self }

    /// How truncated text is cut.
    public enum TruncationMode: Hashable, Sendable {
        case head, tail, middle
    }

    /// Upper or lower case, for `textCase(_:)`.
    public enum Case: Hashable, Sendable {
        case uppercase, lowercase
    }

    /// Text scales: `.secondary` draws text smaller, in the same line height.
    public struct Scale: Hashable, Sendable {
        let isSecondary: Bool
        public static let `default` = Scale(isSecondary: false)
        public static let secondary = Scale(isSecondary: true)

        /// The point size `.secondary` draws a font of `size` at, as measured on iOS: about 0.85 of small sizes,
        /// shrinking more as the size grows. Linear between the measured sizes.
        static func secondaryPointSize(for size: CGFloat) -> CGFloat {
            let measured: [(CGFloat, CGFloat)] = [
                (6, 5.25), (8, 6.875), (10, 8.5), (11, 9.25), (12, 10.25), (13, 11), (14, 11.75), (15, 12.75),
                (16, 13.5), (17, 14.25), (18, 15), (20, 16.25), (22, 17.5), (24, 18.875), (26, 20.125), (28, 21.25),
                (30, 22.125), (34, 24.25), (36, 25.125), (40, 26.75), (44, 28.25), (50, 30.25), (60, 32.5),
                (70, 33.375), (80, 38.125), (100, 47.625),
            ]
            guard size > measured[0].0 else { return size * measured[0].1 / measured[0].0 }
            guard let upper = measured.firstIndex(where: { $0.0 >= size }) else {
                return size * measured[measured.count - 1].1 / measured[measured.count - 1].0
            }
            let (x1, y1) = measured[upper], (x0, y0) = measured[upper - 1]
            return y0 + (y1 - y0) * (size - x0) / (x1 - x0)
        }
    }

    /// How a line through or under text looks.
    public struct LineStyle: Hashable, Sendable {
        public enum Pattern: Hashable, Sendable {
            case solid, dot, dash, dashDot, dashDotDot
        }
        public var pattern: Pattern
        public var color: Color?
        public init(pattern: Pattern = .solid, color: Color? = nil) {
            self.pattern = pattern
            self.color = color
        }
        public static let single = LineStyle()
    }

    /// How a date is written.
    public struct DateStyle: Hashable, Sendable {
        let kind: Int
        public static let time = DateStyle(kind: 0)
        public static let date = DateStyle(kind: 1)
        public static let relative = DateStyle(kind: 2)
        public static let offset = DateStyle(kind: 3)
        public static let timer = DateStyle(kind: 4)

        func format(_ date: Date) -> String {
            switch kind {
            case 0: return DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
            case 1: return DateFormatter.localizedString(from: date, dateStyle: .long, timeStyle: .none)
            default:
                let seconds = Int(abs(date.timeIntervalSinceNow))
                let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
                return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
            }
        }
    }
}

/// A shape style in a text modifier, compared by its resolved color.
struct AnyShapeStyleBox: Equatable {
    let style: AnyShapeStyle
    init(_ style: AnyShapeStyle) { self.style = style }
    static func == (lhs: AnyShapeStyleBox, rhs: AnyShapeStyleBox) -> Bool {
        let env = EnvironmentValues()
        return lhs.style._resolve(in: env).color.isEqual(rhs.style._resolve(in: env).color)
    }
}

// MARK: SwiftUI's attributed string scope

extension AttributeScopes {
    /// SwiftUI's attributes for `AttributedString` in `Text`: `font` (a `Font`), `foregroundColor` and
    /// `backgroundColor` (`Color`s), and underline and strikethrough styles.
    public struct SwiftUIAttributes: AttributeScope {
        public let font: AttributeScopes.SwiftUIAttributes.FontAttribute
        public let foregroundColor: AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
        public let backgroundColor: AttributeScopes.SwiftUIAttributes.BackgroundColorAttribute
        public let underlineStyle: AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute
        public let strikethroughStyle: AttributeScopes.SwiftUIAttributes.StrikethroughStyleAttribute
        public let foundation: AttributeScopes.FoundationAttributes
    }

    public var swiftUI: AttributeScopes.SwiftUIAttributes.Type { AttributeScopes.SwiftUIAttributes.self }
}

extension AttributeScopes.SwiftUIAttributes {
    public enum FontAttribute: AttributedStringKey {
        public typealias Value = Font
        public static let name = "SwiftUI.Font"
    }
    public enum ForegroundColorAttribute: AttributedStringKey {
        public typealias Value = Color
        public static let name = "SwiftUI.ForegroundColor"
    }
    public enum BackgroundColorAttribute: AttributedStringKey {
        public typealias Value = Color
        public static let name = "SwiftUI.BackgroundColor"
    }
    public enum UnderlineStyleAttribute: AttributedStringKey {
        public typealias Value = Text.LineStyle
        public static let name = "SwiftUI.UnderlineStyle"
    }
    public enum StrikethroughStyleAttribute: AttributedStringKey {
        public typealias Value = Text.LineStyle
        public static let name = "SwiftUI.StrikethroughStyle"
    }
}

extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.SwiftUIAttributes, T>) -> T {
        self[T.self]
    }
}

// MARK: Resolving

extension NSAttributedString.Key {
    /// On text a secondary text scale draws smaller: the line height it had before, which its lines keep.
    static let _unscaledLineHeight = NSAttributedString.Key("SwiftUI.UnscaledLineHeight")
}

/// The text's style as it's built up.
struct TextStyle {
    var font: Font
    var weight: Font.Weight?
    var italic = false
    var color: UIColor
    var underline: UIColor??
    var strikethrough: UIColor??
    var kern: CGFloat = 0
    var baselineOffset: CGFloat = 0
    var monospacedDigit = false
    var monospaced = false
    /// The text scale a `textScale` on the text gives; nil for the environment's.
    var scale: Text.Scale?

    func attributes(_ environment: EnvironmentValues) -> [NSAttributedString.Key: Any] {
        var font = self.font
        if let weight { font = font.weight(weight) }
        if italic { font = font.italic() }
        if monospacedDigit { font = font.monospacedDigit() }
        if monospaced { font = font.monospaced() }
        let uiFont = font.uiFont(compatibleWith: environment.traitCollection)
        var attributes: [NSAttributedString.Key: Any] = [.font: uiFont, .foregroundColor: color]
        if (scale ?? environment._textScale).isSecondary {
            attributes[.font] = uiFont.withSize(Text.Scale.secondaryPointSize(for: uiFont.pointSize))
            attributes[._unscaledLineHeight] = uiFont.lineHeight
        }
        if let underline {
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            if let color = underline { attributes[.underlineColor] = color }
        }
        if let strikethrough {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            if let color = strikethrough { attributes[.strikethroughColor] = color }
        }
        if kern != 0 { attributes[.kern] = kern }
        if baselineOffset != 0 { attributes[.baselineOffset] = baselineOffset }
        return attributes
    }
}

extension Text {
    /// The text as a plain string, localized.
    func plainString(in environment: EnvironmentValues) -> String {
        switch storage {
        case .verbatim(let string): string
        case .localized(let key, let table, let bundle): key.resolve(table: table, bundle: bundle)
        case .attributed(let attributed): String(attributed.characters)
        case .concatenated(let texts): texts.map { $0.plainString(in: environment) }.joined()
        case .image: "\u{FFFC}"
        }
    }

    /// The style text starts from: the environment's font and color, with the underlines, strikethroughs, kerning
    /// and baseline offsets that the view modifiers around it set.
    static func environmentStyle(_ environment: EnvironmentValues) -> TextStyle {
        let root = TextStyle(font: environment.font ?? .body, color: environment.foregroundColor)
        let modifiers = environment._textModifiers
        guard !modifiers.isEmpty else { return root }
        var carrier = Text(verbatim: "")
        carrier.modifiers = modifiers
        return carrier.style(root, environment)
    }

    func style(_ base: TextStyle, _ environment: EnvironmentValues) -> TextStyle {
        var style = base
        for modifier in modifiers {
            switch modifier {
            case .font(let font): if let font { style.font = font }
            case .weight(let weight): style.weight = weight
            case .italic(let on): style.italic = on
            case .color(let color): if let color { style.color = color.resolved(in: environment) }
            case .style(let box): style.color = box.style._resolve(in: environment.withoutForegroundStyle).color
            case .underline(let on, let color): style.underline = on ? .some(color?.resolved(in: environment)) : nil
            case .strikethrough(let on, let color): style.strikethrough = on ? .some(color?.resolved(in: environment)) : nil
            case .kerning(let k), .tracking(let k): style.kern = k
            case .baselineOffset(let offset): style.baselineOffset = offset
            case .monospacedDigit: style.monospacedDigit = true
            case .monospaced: style.monospaced = true
            case .design(let design): if design == .monospaced { style.monospaced = true }
            case .scale(let scale): style.scale = scale
            }
        }
        return style
    }

    /// The attributed string the label draws.
    func attributedString(in environment: EnvironmentValues, base: TextStyle? = nil) -> NSAttributedString {
        let base = base ?? Text.environmentStyle(environment)
        let style = style(base, environment)
        let result = NSMutableAttributedString(string: "")
        switch storage {
        case .concatenated(let texts):
            for text in texts { result.append(text.attributedString(in: environment, base: style)) }
        case .attributed(let attributed):
            result.append(Text.convert(attributed, style: style, environment: environment))
        case .image(let image):
            // An image in text: an attachment, sized by the font like a symbol, and tinted like the text when it's
            // a symbol or a template.
            var imageEnvironment = environment
            imageEnvironment.font = style.font
            guard var uiImage = image.uiImage(in: imageEnvironment) else { break }
            if image.renderingMode == .template || image.renderingMode == nil && image.isSymbol {
                uiImage = uiImage.withTintColor(style.color, renderingMode: .alwaysOriginal)
            }
            let attachment = NSTextAttachment(image: uiImage)
            let font = style.font.uiFont(compatibleWith: environment.traitCollection)
            if image.isSymbol {
                attachment.bounds = CGRect(x: 0, y: font.descender, width: uiImage.size.width, height: uiImage.size.height)
            }
            result.append(NSAttributedString(attachment: attachment, attributes: style.attributes(environment)))
        default:
            var string = plainString(in: environment)
            switch environment.textCase {
            case .uppercase?: string = string.uppercased(with: environment.locale)
            case .lowercase?: string = string.lowercased(with: environment.locale)
            case nil: break
            }
            result.append(NSAttributedString(string: string, attributes: style.attributes(environment)))
        }
        return result
    }

    /// An `AttributedString`'s runs, styled by its SwiftUI and UIKit attributes and Markdown's inline intents over
    /// `style`.
    static func convert(_ attributed: AttributedString, style: TextStyle, environment: EnvironmentValues) -> NSAttributedString {
        typealias S = AttributeScopes.SwiftUIAttributes
        typealias U = AttributeScopes.UIKitAttributes
        let result = NSMutableAttributedString(string: "")
        for run in attributed.runs {
            var runStyle = style
            if let font = run[S.FontAttribute.self] { runStyle.font = font }
            if let font = run[U.FontAttribute.self] { runStyle.font = Font(font) }
            if let color = run[S.ForegroundColorAttribute.self] { runStyle.color = color.resolved(in: environment) }
            if let color = run[U.ForegroundColorAttribute.self] { runStyle.color = color.resolvedColor(with: environment.traitCollection) }
            if let underline = run[S.UnderlineStyleAttribute.self] { runStyle.underline = .some(underline.color?.resolved(in: environment)) }
            if let strike = run[S.StrikethroughStyleAttribute.self] { runStyle.strikethrough = .some(strike.color?.resolved(in: environment)) }
            if run[U.UnderlineStyleAttribute.self] != nil { runStyle.underline = .some(run[U.UnderlineColorAttribute.self]) }
            if run[U.StrikethroughStyleAttribute.self] != nil { runStyle.strikethrough = .some(run[U.StrikethroughColorAttribute.self]) }
            // Markdown's emphasis, as iOS draws it.
            if let intent = run[AttributeScopes.FoundationAttributes.InlinePresentationIntentAttribute.self] {
                if intent.contains(.stronglyEmphasized) { runStyle.weight = .bold }
                if intent.contains(.emphasized) { runStyle.italic = true }
                if intent.contains(.code) { runStyle.monospaced = true }
                if intent.contains(.strikethrough), runStyle.strikethrough == nil { runStyle.strikethrough = .some(nil) }
            }
            if run.link != nil { runStyle.color = environment.tintColor }
            var attributes = runStyle.attributes(environment)
            if let kern = run[U.KernAttribute.self] { attributes[.kern] = kern }
            if let background = run[U.BackgroundColorAttribute.self] { attributes[.backgroundColor] = background }
            if let background = run[S.BackgroundColorAttribute.self] { attributes[.backgroundColor] = background.resolved(in: environment) }
            if let link = run.link { attributes[.link] = link }
            result.append(NSAttributedString(string: String(attributed[run.range].characters), attributes: attributes))
        }
        return result
    }
}

/// Draws a `Text`: a UILabel that doesn't take touches.
@MainActor final class _TextLabel: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        // On iOS a Text isn't a label, so an app's `UILabel.appearance()` doesn't restyle it (nor change its font
        // after it was measured).
        _ignoresAppearanceProxies = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

@MainActor final class TextNode: ViewNode {
    let label = _TextLabel()
    private var text: Text?
    private var lastEnvironment: EnvironmentValues?

    override func update(_ view: any View) {
        let text = view as! Text
        if text == self.text, lastEnvironment?.isIdentical(to: environment) == true { return }
        self.text = text
        lastEnvironment = environment
        let alignment: NSTextAlignment = switch environment.multilineTextAlignment {
        case .leading: .natural
        case .center: .center
        case .trailing: environment.layoutDirection == .rightToLeft ? .left : .right
        }
        let mode: NSLineBreakMode = switch environment.truncationMode {
        case .head: .byTruncatingHead
        case .middle: .byTruncatingMiddle
        case .tail: .byTruncatingTail
        }
        var attributed = text.attributedString(in: environment)
        let keptLineHeight = Self.unscaledLineHeight(attributed)
        if environment.lineSpacing != 0 || environment._lineHeightMultiple > 0 || keptLineHeight > 0 {
            attributed = Self.spacingLines(
                attributed, lineSpacing: environment.lineSpacing, lineHeightMultiple: environment._lineHeightMultiple,
                minimumLineHeight: keptLineHeight, alignment: alignment, lineBreakMode: mode)
        }
        if label.attributedText?.isEqual(attributed) != true { label.attributedText = attributed }
        let lines = environment.lineLimit ?? 0
        if label.numberOfLines != lines { label.numberOfLines = lines }
        if label.textAlignment != alignment { label.textAlignment = alignment }
        if label.lineBreakMode != mode { label.lineBreakMode = mode }
        label.adjustsFontSizeToFitWidth = environment.minimumScaleFactor < 1
        label.minimumScaleFactor = environment.minimumScaleFactor
        label.allowsDefaultTighteningForTruncation = environment.allowsTightening
        label.accessibilityLabel = label.attributedText?.string
        updateSelection(environment._textSelectable)
    }

    /// Lets a long press on selectable text show a menu with Copy, which copies the whole text.
    private var selection: _TextSelectionMenu?

    private func updateSelection(_ selectable: Bool) {
        if selectable, selection == nil {
            selection = _TextSelectionMenu(label: label)
        } else if !selectable, let selection {
            selection.remove()
            self.selection = nil
        }
    }

    /// The tallest line height text drawn at `Text.Scale.secondary` had before it was scaled; 0 if none was.
    static func unscaledLineHeight(_ text: NSAttributedString) -> CGFloat {
        var tallest: CGFloat = 0
        text.enumerateAttribute(._unscaledLineHeight, in: NSRange(location: 0, length: text.length), options: []) { value, _, _ in
            if let height = value as? CGFloat { tallest = max(tallest, height) }
        }
        return tallest
    }

    /// `text` with `lineSpacing(_:)`, `_lineHeightMultiple` and a minimum line height (that of text a secondary
    /// text scale made smaller) applied, in a paragraph style that keeps the alignment and line breaking the label
    /// is given (a paragraph style's override the label's).
    static func spacingLines(
        _ text: NSAttributedString, lineSpacing: CGFloat, lineHeightMultiple: CGFloat, minimumLineHeight: CGFloat = 0,
        alignment: NSTextAlignment, lineBreakMode: NSLineBreakMode
    ) -> NSAttributedString {
        guard text.length > 0 else { return text }
        let result = NSMutableAttributedString(attributedString: text)
        let full = NSRange(location: 0, length: result.length)
        result.enumerateAttribute(.paragraphStyle, in: full, options: []) { value, range, _ in
            let style = NSMutableParagraphStyle()
            if let existing = value as? NSParagraphStyle {
                style.setParagraphStyle(existing)
            } else {
                style.alignment = alignment
                style.lineBreakMode = lineBreakMode
            }
            style.lineSpacing = lineSpacing
            if lineHeightMultiple > 0 { style.lineHeightMultiple = lineHeightMultiple }
            if minimumLineHeight > style.minimumLineHeight { style.minimumLineHeight = minimumLineHeight }
            result.addAttribute(.paragraphStyle, value: style, range: range)
        }
        return result
    }

    /// The height of one line, as the label lays it out: with the line height a paragraph style gives it.
    private var singleLineHeight: CGFloat {
        guard let text = label.attributedText, text.length > 0 else { return 0 }
        let unbounded = CGRect(x: 0, y: 0, width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        return ceil(label.textRect(forBounds: unbounded, limitedToNumberOfLines: 1).height)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        guard let text = label.attributedText, text.length > 0 else { return .zero }
        let width = proposal.width ?? .greatestFiniteMagnitude
        if width <= 0 { return CGSize(width: 0, height: singleLineHeight) }
        let fitted = label.sizeThatFits(CGSize(width: width.isFinite ? width : .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        var size = CGSize(width: min(fitted.width, width), height: fitted.height)
        if let height = proposal.height, height < size.height, label.numberOfLines == 0 {
            size.height = max(height, singleLineHeight)
        }
        return size
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        // A line height multiple below 1 makes the lines shorter than their glyphs. iOS draws a Text's glyphs past
        // its frame; the label draws only inside its bounds, so it gets the overflow above and below (its lines stay
        // centered, so where they're drawn doesn't change).
        let overflow = glyphOverflow
        attach(label, to: container, rect: overflow > 0 ? rect.insetBy(dx: 0, dy: -overflow) : rect)
    }

    /// How far the glyphs of a line reach past the line, with a line height multiple below 1.
    private var glyphOverflow: CGFloat {
        guard let multiple = lastEnvironment?._lineHeightMultiple, multiple > 0, multiple < 1,
              let text = label.attributedText, text.length > 0 else { return 0 }
        var tallest: CGFloat = 0
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length), options: []) { value, _, _ in
            if let font = value as? UIFont { tallest = max(tallest, font.lineHeight) }
        }
        return ceil(tallest * (1 - multiple))
    }

    override func removeViews() { label.removeFromSuperview() }

    override func firstBaseline(size: CGSize) -> CGFloat? {
        guard let text = label.attributedText, text.length > 0, let font = text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont else { return nil }
        return font.ascender
    }

    override func lastBaseline(size: CGSize) -> CGFloat? {
        guard let text = label.attributedText, text.length > 0, let font = text.attribute(.font, at: text.length - 1, effectiveRange: nil) as? UIFont else { return nil }
        return size.height + font.descender
    }
}

/// The menu of selectable text: a long press shows Copy above the text.
@MainActor final class _TextSelectionMenu: NSObject, UIEditMenuInteractionDelegate {
    private weak var label: UILabel?
    private var interaction: UIEditMenuInteraction!
    private let press = UILongPressGestureRecognizer()

    init(label: UILabel) {
        self.label = label
        super.init()
        interaction = UIEditMenuInteraction(delegate: self)
        press.addTarget { [weak self] recognizer in
            guard recognizer.state == .began, let self, let label = self.label else { return }
            self.showMenu(at: recognizer.location(in: label))
        }
        label.addInteraction(interaction)
        label.addGestureRecognizer(press)
        label.isUserInteractionEnabled = true
    }

    func remove() {
        label?.removeInteraction(interaction)
        label?.removeGestureRecognizer(press)
        label?.isUserInteractionEnabled = false
    }

    /// Shows the menu pointing at `point` in the label.
    func showMenu(at point: CGPoint) {
        interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point))
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                             suggestedActions: [UIMenuElement]) -> UIMenu? {
        let text = label?.attributedText?.string ?? label?.text ?? ""
        return UIMenu(children: [UIAction(title: "Copy") { _ in UIPasteboard.general.string = text }])
    }
}
