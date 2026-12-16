import Foundation
import CoreGraphics

// The visual format language of `NSLayoutConstraint.constraints(withVisualFormat:options:metrics:views:)`:
//
//   format     ::= (orientation ':')? (superview connection)? view (connection view)* (connection superview)?
//   orientation ::= 'H' | 'V'
//   superview  ::= '|'
//   view       ::= '[' name predicateListWithParens? ']'
//   connection ::= '' | '-' predicateList '-' | '-'
//   predicateList ::= simplePredicate | predicateListWithParens
//   simplePredicate ::= metricName | positiveNumber
//   predicateListWithParens ::= '(' predicate (',' predicate)* ')'
//   predicate  ::= relation? (constant | viewName) ('@' priority)?
//   relation   ::= '==' | '<=' | '>='
//   constant, priority ::= metricName | number
//
// A bare `-` is the standard spacing: 8 points between views, and to a superview its layout margin (as on
// iOS 8 and later). An empty connection (`[a][b]`) is 0. A view's predicates constrain its width (H) or
// height (V); a predicate naming another view makes the dimensions related. The options' alignment flags
// align every view with the previous one, `spacingBaselineToBaseline` spaces vertical views between
// baselines, and the direction flags pick left/right instead of leading/trailing.

@MainActor struct _VisualFormat {
    struct ParseError: Error {
        var message: String
        var position: Int
    }

    private struct Predicate {
        var relation: NSLayoutConstraint.Relation = .equal
        var constant: CGFloat?
        var view: AnyObject?
        var priority: UILayoutPriority = .required
    }

    /// A connection between two items: nil predicates is the standard spacing.
    private struct Connection {
        var predicates: [Predicate]?
    }

    static let standardSpacing: CGFloat = 8

    let format: [Character]
    let options: NSLayoutConstraint.FormatOptions
    let metrics: [String: Any]
    let views: [String: Any]
    private var i = 0

    init(format: String, options: NSLayoutConstraint.FormatOptions, metrics: [String: Any]?, views: [String: Any]) {
        self.format = Array(format.filter { !$0.isWhitespace })
        self.options = options
        self.metrics = metrics ?? [:]
        self.views = views
    }

    /// The constraints `format` describes, or the reason it can't be parsed.
    mutating func constraints() throws -> [NSLayoutConstraint] {
        var horizontal = true
        if format.count >= 2, format[1] == ":", format[0] == "H" || format[0] == "V" {
            horizontal = format[0] == "H"
            i = 2
        }

        var leadingSuperview: Connection?
        var items: [(view: AnyObject, predicates: [Predicate])] = []
        var connections: [Connection] = []
        var trailingSuperview: Connection?

        if peek == "|" {
            i += 1
            leadingSuperview = try connection()
        }
        repeat {
            guard peek == "[" else { throw error(items.isEmpty ? "Expected a view" : "Expected a view or a superview (|)") }
            items.append(try view())
            if i == format.count { break }
            let c = try connection()
            if peek == "|" {
                i += 1
                trailingSuperview = c
                break
            }
            connections.append(c)
        } while i < format.count
        guard i == format.count else { throw error("Unexpected text after the format") }
        if connections.count >= items.count { throw error("Expected a view after the connection") }

        // Attributes for the orientation.
        let direction = options.intersection(.directionMask)
        let rtl = direction == .directionRightToLeft
        let lead: NSLayoutConstraint.Attribute, trail: NSLayoutConstraint.Attribute, dimension: NSLayoutConstraint.Attribute
        if horizontal {
            dimension = .width
            switch direction {
            case .directionLeftToRight: (lead, trail) = (.left, .right)
            case .directionRightToLeft: (lead, trail) = (.right, .left)
            default: (lead, trail) = (.leading, .trailing)
            }
        } else {
            (lead, trail, dimension) = (.top, .bottom, .height)
        }
        let baselineSpacing = !horizontal && options.contains(.spacingBaselineToBaseline)

        var result: [NSLayoutConstraint] = []
        // Predicates on each view's own size.
        for item in items {
            for p in item.predicates {
                if let other = p.view {
                    let c = NSLayoutConstraint(item: item.view, attribute: dimension, relatedBy: p.relation, toItem: other,
                                               attribute: dimension, multiplier: 1, constant: 0)
                    c.priority = p.priority
                    result.append(c)
                } else {
                    let c = NSLayoutConstraint(item: item.view, attribute: dimension, relatedBy: p.relation, toItem: nil,
                                               attribute: .notAnAttribute, multiplier: 1, constant: p.constant ?? 0)
                    c.priority = p.priority
                    result.append(c)
                }
            }
        }

        // `next.lead = previous.trail + spacing`; with right-to-left attributes the spacing runs the other way,
        // so the items swap: `previous.left = next.right + spacing`.
        func space(_ previous: (AnyObject, NSLayoutConstraint.Attribute), _ next: (AnyObject, NSLayoutConstraint.Attribute),
                   _ connection: Connection, standard: CGFloat) throws {
            let predicates = connection.predicates ?? [Predicate(constant: standard)]
            for p in predicates {
                guard p.view == nil else { throw error("A connection's predicate can't name a view") }
                let (first, second) = rtl ? (previous, next) : (next, previous)
                let c = NSLayoutConstraint(item: first.0, attribute: first.1, relatedBy: p.relation, toItem: second.0,
                                           attribute: second.1, multiplier: 1, constant: p.constant ?? 0)
                c.priority = p.priority
                result.append(c)
            }
        }

        for (k, c) in connections.enumerated() {
            let a = items[k].view, b = items[k + 1].view
            if baselineSpacing {
                try space((a, .lastBaseline), (b, .firstBaseline), c, standard: Self.standardSpacing)
            } else {
                try space((a, trail), (b, lead), c, standard: Self.standardSpacing)
            }
        }

        if leadingSuperview != nil || trailingSuperview != nil {
            guard let first = items.first?.view as? UIView, let superview = first.superview else {
                throw error("Unable to interpret '|' character, because the related view doesn't have a superview")
            }
            if let c = leadingSuperview {
                // The standard spacing to a superview is its layout margin.
                let edge: NSLayoutConstraint.Attribute = c.predicates == nil ? Self.margin(lead) : lead
                try space((superview, edge), (first, lead), c, standard: 0)
            }
            if let c = trailingSuperview {
                guard let last = items.last?.view as? UIView, last.superview === superview else {
                    throw error("Unable to interpret '|' character, because the related view doesn't have a superview")
                }
                let edge: NSLayoutConstraint.Attribute = c.predicates == nil ? Self.margin(trail) : trail
                try space((last, trail), (superview, edge), c, standard: 0)
            }
        }

        // Alignment: every view lines up with the previous one along the other axis.
        let alignment = options.intersection(.alignmentMask)
        if !alignment.isEmpty {
            let attributes = Self.alignmentAttributes(alignment)
            let perpendicular: Set<NSLayoutConstraint.Attribute> = horizontal
                ? [.top, .bottom, .centerY, .firstBaseline, .lastBaseline]
                : [.left, .right, .leading, .trailing, .centerX]
            guard attributes.allSatisfy(perpendicular.contains) else {
                throw error("Options mask required views to be aligned on a \(horizontal ? "horizontal" : "vertical") edge, "
                            + "which is not allowed for layout that is also \(horizontal ? "horizontal" : "vertical")")
            }
            for k in items.indices.dropFirst() {
                for attribute in attributes {
                    result.append(NSLayoutConstraint(item: items[k - 1].view, attribute: attribute, relatedBy: .equal,
                                                     toItem: items[k].view, attribute: attribute, multiplier: 1, constant: 0))
                }
            }
        }
        return result
    }

    static func margin(_ a: NSLayoutConstraint.Attribute) -> NSLayoutConstraint.Attribute {
        switch a {
        case .leading: return .leadingMargin
        case .trailing: return .trailingMargin
        case .left: return .leftMargin
        case .right: return .rightMargin
        case .top: return .topMargin
        case .bottom: return .bottomMargin
        default: return a
        }
    }

    static func alignmentAttributes(_ options: NSLayoutConstraint.FormatOptions) -> [NSLayoutConstraint.Attribute] {
        let table: [(NSLayoutConstraint.FormatOptions, NSLayoutConstraint.Attribute)] = [
            (.alignAllLeft, .left), (.alignAllRight, .right), (.alignAllTop, .top), (.alignAllBottom, .bottom),
            (.alignAllLeading, .leading), (.alignAllTrailing, .trailing), (.alignAllCenterX, .centerX),
            (.alignAllCenterY, .centerY), (.alignAllLastBaseline, .lastBaseline), (.alignAllFirstBaseline, .firstBaseline),
        ]
        return table.filter { options.contains($0.0) }.map(\.1)
    }

    // MARK: Grammar

    private var peek: Character? { i < format.count ? format[i] : nil }

    private func error(_ message: String) -> ParseError { ParseError(message: message, position: i) }

    private mutating func expect(_ c: Character) throws {
        guard peek == c else { throw error("Expected '\(c)'") }
        i += 1
    }

    /// `[name(predicates)]`
    private mutating func view() throws -> (view: AnyObject, predicates: [Predicate]) {
        try expect("[")
        let name = try identifier()
        guard let view = views[name] else { throw error("\(name) is not a key in the views dictionary") }
        var predicates: [Predicate] = []
        if peek == "(" { predicates = try predicateList() }
        try expect("]")
        return (view as AnyObject, predicates)
    }

    /// A connection after an item: nothing (flush), `-` (standard) or `-predicates-`.
    private mutating func connection() throws -> Connection {
        guard peek == "-" else { return Connection(predicates: [Predicate(constant: 0)]) }
        i += 1
        if peek == "[" || peek == "|" { return Connection(predicates: nil) }
        let predicates: [Predicate]
        if peek == "(" {
            predicates = try predicateList()
        } else {
            predicates = [Predicate(constant: try constant())]
        }
        try expect("-")
        return Connection(predicates: predicates)
    }

    /// `(predicate, predicate…)`
    private mutating func predicateList() throws -> [Predicate] {
        try expect("(")
        var list = [try predicate()]
        while peek == "," {
            i += 1
            list.append(try predicate())
        }
        try expect(")")
        return list
    }

    private mutating func predicate() throws -> Predicate {
        var p = Predicate()
        if i + 1 < format.count, format[i + 1] == "=", let r = format[i] == "=" ? NSLayoutConstraint.Relation.equal
            : format[i] == "<" ? .lessThanOrEqual : format[i] == ">" ? .greaterThanOrEqual : nil {
            p.relation = r
            i += 2
        }
        if let c = peek, c.isLetter || c == "_" {
            let name = try identifier()
            if let value = metrics[name] {
                guard let number = Self.number(value) else { throw error("Metric \(name) isn't a number") }
                p.constant = number
            } else if let view = views[name] {
                p.view = view as AnyObject
            } else {
                throw error("\(name) is not a key in the views or metrics dictionaries")
            }
        } else {
            p.constant = try number()
        }
        if peek == "@" {
            i += 1
            p.priority = UILayoutPriority(Float(try constant()))
        }
        return p
    }

    /// A metric name or a number.
    private mutating func constant() throws -> CGFloat {
        if let c = peek, c.isLetter || c == "_" {
            let name = try identifier()
            guard let value = metrics[name] else { throw error("\(name) is not a key in the metrics dictionary") }
            guard let number = Self.number(value) else { throw error("Metric \(name) isn't a number") }
            return number
        }
        return try number()
    }

    private mutating func identifier() throws -> String {
        let start = i
        while let c = peek, c.isLetter || c.isNumber || c == "_" { i += 1 }
        guard i > start, !(format[start].isNumber) else { throw error("Expected a name") }
        return String(format[start..<i])
    }

    private mutating func number() throws -> CGFloat {
        let start = i
        if peek == "-" || peek == "+" { i += 1 }
        while let c = peek, c.isNumber || c == "." { i += 1 }
        if peek == "e" || peek == "E" {
            let mark = i
            i += 1
            if peek == "-" || peek == "+" { i += 1 }
            let digits = i
            while let c = peek, c.isNumber { i += 1 }
            if i == digits { i = mark }
        }
        guard i > start, let value = Double(String(format[start..<i])) else {
            i = start
            throw error("Expected a number or a metric name")
        }
        return CGFloat(value)
    }

    static func number(_ value: Any) -> CGFloat? {
        switch value {
        case let v as CGFloat: return v
        case let v as Double: return CGFloat(v)
        case let v as Float: return CGFloat(v)
        case let v as Int: return CGFloat(v)
        case let v as NSNumber: return CGFloat(v.doubleValue)
        default: return nil
        }
    }
}

extension NSLayoutConstraint {
    /// Parses `format` (see `_VisualFormat`). iOS raises an exception for a format it can't parse; here the
    /// error is logged, with the format and where parsing stopped, and no constraints are returned.
    static func _constraints(withVisualFormat format: String, options: NSLayoutConstraint.FormatOptions,
                             metrics: [String: Any]?, views: [String: Any]) -> [NSLayoutConstraint] {
        var parser = _VisualFormat(format: format, options: options, metrics: metrics, views: views)
        do {
            return try parser.constraints()
        } catch let e as _VisualFormat.ParseError {
            _AutoLayout.log("Unable to parse constraint format: \(e.message)\n\(format)")
            return []
        } catch {
            return []
        }
    }
}
