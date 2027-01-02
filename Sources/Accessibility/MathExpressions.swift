// Math expressions: the structure of a formula an element shows (numbers, operators, fractions, roots, scripts,
// tables), for assistive technologies to speak or show in braille. TalkBack has no math navigation and UIKit
// doesn't ask `AXMathExpressionProvider` for one, so on Android the expressions are the app's own: each one's
// `description` is a linear reading of it ("(a + b) / 2", "√(x)"), which an app can use as an accessibility label.
import Foundation

/// A math expression: one of the `AXMathExpression…` subclasses.
open class AXMathExpression: NSObject, @unchecked Sendable {
    /// The expression written out on one line.
    open override var description: String { "" }
}

/// An object that gives assistive technologies the math expression it shows.
public protocol AXMathExpressionProvider: NSObjectProtocol {
    func accessibilityMathExpression() -> AXMathExpression?
}

func _linear(_ expressions: [AXMathExpression], separator: String = " ") -> String {
    expressions.map(\.description).filter { !$0.isEmpty }.joined(separator: separator)
}

func _grouped(_ expressions: [AXMathExpression]) -> String {
    let text = _linear(expressions)
    return expressions.count > 1 ? "(\(text))" : text
}

func _grouped(_ expression: AXMathExpression) -> String {
    switch expression {
    case is AXMathExpressionNumber, is AXMathExpressionIdentifier, is AXMathExpressionText, is AXMathExpressionFenced:
        return expression.description
    case let row as AXMathExpressionRow where row.expressions.count <= 1:
        return row.description
    default:
        return "(\(expression.description))"
    }
}

/// A number, such as "3.14".
open class AXMathExpressionNumber: AXMathExpression, @unchecked Sendable {
    open var content: String { _content }
    private let _content: String

    public init(content: String) {
        _content = content
        super.init()
    }

    open override var description: String { content }
}

/// A variable or function name, such as "x" or "sin".
open class AXMathExpressionIdentifier: AXMathExpression, @unchecked Sendable {
    open var content: String { _content }
    private let _content: String

    public init(content: String) {
        _content = content
        super.init()
    }

    open override var description: String { content }
}

/// An operator, such as "+" or "=".
open class AXMathExpressionOperator: AXMathExpression, @unchecked Sendable {
    open var content: String { _content }
    private let _content: String

    public init(content: String) {
        _content = content
        super.init()
    }

    open override var description: String { content }
}

/// Text within an expression, such as "if".
open class AXMathExpressionText: AXMathExpression, @unchecked Sendable {
    open var content: String { _content }
    private let _content: String

    public init(content: String) {
        _content = content
        super.init()
    }

    open override var description: String { content }
}

/// Expressions between an opening and a closing fence, such as parentheses.
open class AXMathExpressionFenced: AXMathExpression, @unchecked Sendable {
    open var expressions: [AXMathExpression] { _expressions }
    open var openString: String { _open }
    open var closeString: String { _close }
    private let _expressions: [AXMathExpression]
    private let _open: String
    private let _close: String

    public init(expressions: [AXMathExpression], open openString: String, close closeString: String) {
        _expressions = expressions
        _open = openString
        _close = closeString
        super.init()
    }

    open override var description: String { openString + _linear(expressions, separator: ", ") + closeString }
}

/// Expressions in a row, read one after the other.
open class AXMathExpressionRow: AXMathExpression, @unchecked Sendable {
    open var expressions: [AXMathExpression] { _expressions }
    private let _expressions: [AXMathExpression]

    public init(expressions: [AXMathExpression]) {
        _expressions = expressions
        super.init()
    }

    open override var description: String { _linear(expressions) }
}

/// A table of rows, such as a matrix.
open class AXMathExpressionTable: AXMathExpression, @unchecked Sendable {
    open var expressions: [AXMathExpression] { _expressions }
    private let _expressions: [AXMathExpression]

    public init(expressions: [AXMathExpression]) {
        _expressions = expressions
        super.init()
    }

    open override var description: String { "[" + _linear(expressions, separator: "; ") + "]" }
}

/// A row of a table.
open class AXMathExpressionTableRow: AXMathExpression, @unchecked Sendable {
    open var expressions: [AXMathExpression] { _expressions }
    private let _expressions: [AXMathExpression]

    public init(expressions: [AXMathExpression]) {
        _expressions = expressions
        super.init()
    }

    open override var description: String { _linear(expressions, separator: ", ") }
}

/// A cell of a table row.
open class AXMathExpressionTableCell: AXMathExpression, @unchecked Sendable {
    open var expressions: [AXMathExpression] { _expressions }
    private let _expressions: [AXMathExpression]

    public init(expressions: [AXMathExpression]) {
        _expressions = expressions
        super.init()
    }

    open override var description: String { _linear(expressions) }
}

/// An expression with others under and over it, such as a sum with its limits.
open class AXMathExpressionUnderOver: AXMathExpression, @unchecked Sendable {
    open var baseExpression: AXMathExpression { _base }
    open var underExpression: AXMathExpression { _under }
    open var overExpression: AXMathExpression { _over }
    private let _base: AXMathExpression
    private let _under: AXMathExpression
    private let _over: AXMathExpression

    public init(baseExpression: AXMathExpression, underExpression: AXMathExpression, overExpression: AXMathExpression) {
        _base = baseExpression
        _under = underExpression
        _over = overExpression
        super.init()
    }

    open override var description: String {
        "\(baseExpression.description) from \(underExpression.description) to \(overExpression.description)"
    }
}

/// An expression with subscripts and superscripts, such as x₁².
open class AXMathExpressionSubSuperscript: AXMathExpression, @unchecked Sendable {
    open var baseExpression: AXMathExpression { _base }
    open var subscriptExpressions: [AXMathExpression] { _sub }
    open var superscriptExpressions: [AXMathExpression] { _super }
    private let _base: AXMathExpression
    private let _sub: [AXMathExpression]
    private let _super: [AXMathExpression]

    public init(baseExpression: [AXMathExpression], subscriptExpressions: [AXMathExpression],
                superscriptExpressions: [AXMathExpression]) {
        _base = baseExpression.count == 1 ? baseExpression[0] : AXMathExpressionRow(expressions: baseExpression)
        _sub = subscriptExpressions
        _super = superscriptExpressions
        super.init()
    }

    open override var description: String {
        var text = _grouped(baseExpression)
        if !subscriptExpressions.isEmpty { text += "_" + _grouped(subscriptExpressions) }
        if !superscriptExpressions.isEmpty { text += "^" + _grouped(superscriptExpressions) }
        return text
    }
}

/// A fraction.
open class AXMathExpressionFraction: AXMathExpression, @unchecked Sendable {
    open var numeratorExpression: AXMathExpression { _numerator }
    /// The denominator (iOS spells the name this way).
    open var denimonatorExpression: AXMathExpression { _denominator }
    private let _numerator: AXMathExpression
    private let _denominator: AXMathExpression

    public init(numeratorExpression: AXMathExpression, denimonatorExpression: AXMathExpression) {
        _numerator = numeratorExpression
        _denominator = denimonatorExpression
        super.init()
    }

    open override var description: String { "\(_grouped(numeratorExpression)) / \(_grouped(denimonatorExpression))" }
}

/// An expression with scripts before and after it, such as a tensor.
open class AXMathExpressionMultiscript: AXMathExpression, @unchecked Sendable {
    open var baseExpression: AXMathExpression { _base }
    open var prescriptExpressions: [AXMathExpressionSubSuperscript] { _pre }
    open var postscriptExpressions: [AXMathExpressionSubSuperscript] { _post }
    private let _base: AXMathExpression
    private let _pre: [AXMathExpressionSubSuperscript]
    private let _post: [AXMathExpressionSubSuperscript]

    public init(baseExpression: AXMathExpression, prescriptExpressions: [AXMathExpressionSubSuperscript],
                postscriptExpressions: [AXMathExpressionSubSuperscript]) {
        _base = baseExpression
        _pre = prescriptExpressions
        _post = postscriptExpressions
        super.init()
    }

    open override var description: String {
        func scripts(_ list: [AXMathExpressionSubSuperscript]) -> String {
            list.map { s in
                (s.subscriptExpressions.isEmpty ? "" : "_" + _grouped(s.subscriptExpressions))
                    + (s.superscriptExpressions.isEmpty ? "" : "^" + _grouped(s.superscriptExpressions))
            }.joined()
        }
        return scripts(prescriptExpressions) + _grouped(baseExpression) + scripts(postscriptExpressions)
    }
}

/// A root: square root, or the root its index gives.
open class AXMathExpressionRoot: AXMathExpression, @unchecked Sendable {
    open var radicandExpressions: [AXMathExpression] { _radicand }
    open var rootIndexExpression: AXMathExpression { _index }
    private let _radicand: [AXMathExpression]
    private let _index: AXMathExpression

    public init(radicandExpressions: [AXMathExpression], rootIndexExpression: AXMathExpression) {
        _radicand = radicandExpressions
        _index = rootIndexExpression
        super.init()
    }

    open override var description: String {
        let index = rootIndexExpression.description
        let prefix = index.isEmpty || index == "2" ? "√" : "root \(index) of "
        return prefix + "(" + _linear(radicandExpressions) + ")"
    }
}
