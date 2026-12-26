import Foundation

/// How much of a set of documents the generator turns into code: the elements it understood and the
/// attributes it read, leaving out what only Interface Builder's canvas uses.
public struct Coverage {
    public var elements = 0
    public var handledElements = 0
    public var attributes = 0
    public var handledAttributes = 0
    /// Elements left out, by name.
    public var unhandledElements: [String: Int] = [:]
    /// Attributes left out, as "element.attribute".
    public var unhandledAttributes: [String: Int] = [:]

    public init() {}

    /// Counts a document the generator has already run on.
    public mutating func add(_ doc: IBDocument) {
        func walk(_ n: IBNode, designTime: Bool) {
            let dt = designTime || DocumentGenerator.isDesignTime(n)
            if !dt {
                elements += 1
                if n.handled { handledElements += 1 } else { unhandledElements[n.name, default: 0] += 1 }
                for key in n.attributes.keys where !DocumentGenerator.designTimeAttributes.contains(key) {
                    attributes += 1
                    if n.handled && n.consumed.contains(key) {
                        handledAttributes += 1
                    } else {
                        unhandledAttributes["\(n.name).\(key)", default: 0] += 1
                    }
                }
            }
            for c in n.children { walk(c, designTime: dt) }
        }
        walk(doc.root, designTime: false)
    }

    public var report: String {
        func pct(_ a: Int, _ b: Int) -> String { b == 0 ? "-" : String(format: "%.1f%%", Double(a) * 100 / Double(b)) }
        var out = "Elements: \(handledElements) of \(elements) (\(pct(handledElements, elements)))\n"
        out += "Attributes: \(handledAttributes) of \(attributes) (\(pct(handledAttributes, attributes)))\n"
        out += "\nElements left out:\n"
        for (k, v) in unhandledElements.sorted(by: { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }).prefix(40) {
            out += "  \(v)\t\(k)\n"
        }
        out += "\nAttributes left out:\n"
        for (k, v) in unhandledAttributes.sorted(by: { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }).prefix(60) {
            out += "  \(v)\t\(k)\n"
        }
        return out
    }
}
