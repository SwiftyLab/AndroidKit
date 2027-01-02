import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// An element of an Interface Builder document. It remembers which of its attributes the generator read and
/// whether the generator understood the element itself, for the coverage report.
public final class IBNode {
    public let name: String
    public let attributes: [String: String]
    public internal(set) var children: [IBNode] = []
    public internal(set) weak var parent: IBNode?
    /// Character data directly inside the element (`<string key="text">...</string>`).
    public internal(set) var text = ""

    /// Attributes the generator read.
    var consumed = Set<String>()
    /// Whether the generator turned the element into code (or knowingly needs none for it).
    var handled = false

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    /// Reads an attribute, marking it as used.
    func attr(_ key: String) -> String? {
        consumed.insert(key)
        return attributes[key]
    }

    /// Reads a YES/NO attribute.
    func bool(_ key: String) -> Bool? {
        attr(key).map { $0 == "YES" }
    }

    /// Marks attributes as understood without reading them (ones that need no code).
    func ignore(_ keys: String...) { consumed.formUnion(keys) }

    /// The `key` attribute, which says what an element is to its parent.
    var key: String? { attributes["key"] }

    func children(named name: String) -> [IBNode] { children.filter { $0.name == name } }
    func child(named name: String) -> IBNode? { children.first { $0.name == name } }
    func child(key: String) -> IBNode? { children.first { $0.attributes["key"] == key } }
    func child(named name: String, key: String) -> IBNode? {
        children.first { $0.name == name && $0.attributes["key"] == key }
    }

    /// Every element below this one, depth first.
    var descendants: [IBNode] {
        var out: [IBNode] = []
        func walk(_ n: IBNode) { for c in n.children { out.append(c); walk(c) } }
        walk(self)
        return out
    }

    /// This element and every element below it.
    var subtree: [IBNode] { [self] + descendants }
}

/// Reads an XML file into `IBNode`s with Foundation's `XMLParser` (FoundationXML on Linux).
enum XMLTreeReader {
    struct ParseError: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }

    static func read(_ data: Data) throws -> IBNode {
        // Interface Builder writes UTF-8. Anything else is refused before the parser sees it: Foundation's parser
        // on Linux stops the process at an element name that isn't UTF-8.
        guard String(data: data, encoding: .utf8) != nil else {
            throw ParseError(message: "XML error: the document isn't UTF-8")
        }
        // Interface Builder writes no processing instruction but the XML declaration, and Foundation's parser on
        // Linux crashes on one without data (`<?name?>`): any other is refused.
        let opener = Data("<?".utf8)
        let searchStart = data.starts(with: Data("<?xml ".utf8)) ? data.index(data.startIndex, offsetBy: 2) : data.startIndex
        if let other = data.range(of: opener, in: searchStart..<data.endIndex) {
            let line = data[data.startIndex..<other.lowerBound].reduce(1) { $0 + ($1 == UInt8(ascii: "\n") ? 1 : 0) }
            throw ParseError(message: "XML error at line \(line): processing instructions aren't supported")
        }
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), let root = delegate.root else {
            let line = parser.lineNumber
            throw ParseError(message: "XML error at line \(line): \(parser.parserError.map { "\($0)" } ?? "no root element")")
        }
        return root
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var root: IBNode?
        var stack: [IBNode] = []

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?,
                    attributes attributeDict: [String: String] = [:]) {
            let node = IBNode(name: elementName, attributes: attributeDict)
            if let parent = stack.last {
                node.parent = parent
                parent.children.append(node)
            } else {
                root = node
            }
            stack.append(node)
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            stack.removeLast()
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            stack.last?.text += string
        }
    }
}
