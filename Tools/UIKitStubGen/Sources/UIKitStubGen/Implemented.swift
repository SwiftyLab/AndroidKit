import Foundation
import SwiftParser
import SwiftSyntax

/// What `Sources/UIKit/Implemented` already declares, so the generator leaves it out.
struct Implemented {
    struct TypeInfo {
        var file: URL
        var isClass: Bool
        /// Member titles in symbol-graph form: `layoutIfNeeded()`, `init(frame:)`, `frame`, `subscript(_:)`.
        var memberTitles: Set<String> = []
        var designatedInits: Set<String> = []
        var hasStubRegion = false
    }

    var types: [String: TypeInfo] = [:]
    /// Members added in extensions of types that aren't themselves hand-written: type path → titles.
    var members: [String: Set<String>] = [:]
    var globals: Set<String> = []

    static let regionBegin = "// MARK: @generated stubs begin"
    static let regionEnd = "// MARK: @generated stubs end"

    static func scan(_ directories: [URL]) throws -> Implemented {
        var result = Implemented()
        for dir in directories {
            guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in e where url.pathExtension == "swift" {
                let source = try String(contentsOf: url, encoding: .utf8)
                let tree = Parser.parse(source: source)
                let visitor = Visitor(file: url, source: source, tree: tree)
                visitor.walk(tree)
                for (path, info) in visitor.types {
                    if var existing = result.types[path] {
                        existing.memberTitles.formUnion(info.memberTitles)
                        existing.designatedInits.formUnion(info.designatedInits)
                        existing.hasStubRegion = existing.hasStubRegion || info.hasStubRegion
                        if info.isClass { existing.file = info.file; existing.isClass = true }
                        result.types[path] = existing
                    } else {
                        result.types[path] = info
                    }
                }
                for (path, titles) in visitor.extensionMembers { result.members[path, default: []].formUnion(titles) }
                result.globals.formUnion(visitor.globals)
            }
        }
        // Extensions of hand-written types count as their members.
        for (path, titles) in result.members where result.types[path] != nil {
            result.types[path]!.memberTitles.formUnion(titles)
        }
        return result
    }

    /// Replaces the stub region of each hand-written type with the generated members.
    static func splice(regions: [String: String], into implemented: Implemented, imports: [String] = []) throws -> [String: String] {
        var leftovers: [String: String] = [:]
        var byFile: [URL: [(String, String)]] = [:]
        // Sorted, so the files are rewritten the same way on every run.
        for (path, body) in regions.sorted(by: { $0.key < $1.key }) {
            guard let info = implemented.types[path] else { continue }
            if info.hasStubRegion { byFile[info.file, default: []].append((path, body)) } else { leftovers[path] = body }
        }
        for (file, entries) in byFile {
            var text = try String(contentsOf: file, encoding: .utf8)
            for (path, body) in entries {
                // Each type's region is named: `// MARK: @generated stubs begin UIView`. The name must end the
                // line: `begin UIGraphicsImageRenderer` is a prefix of `begin UIGraphicsImageRendererFormat`.
                guard let b = regionMarker(for: path, in: text), let lineEnd = text[b.upperBound...].firstIndex(of: "\n"),
                      let e = text.range(of: regionEnd, range: lineEnd..<text.endIndex) else { continue }
                // Keep the end marker's indentation.
                let lineStart = text[..<e.lowerBound].lastIndex(of: "\n").map { text.index(after: $0) } ?? e.lowerBound
                text.replaceSubrange(text.index(after: lineEnd)..<lineStart, with: body)
            }
            // The stubs may name types from any module the generated files import: add the missing imports
            // after the file's last one.
            let lines = text.components(separatedBy: "\n")
            let present = Set(lines.compactMap { $0.hasPrefix("import ") ? String($0.dropFirst(7)).trimmingCharacters(in: .whitespaces) : nil })
            let missing = imports.filter { !present.contains($0) }
            if !missing.isEmpty {
                var out = lines
                let at = (lines.lastIndex { $0.hasPrefix("import ") }).map { $0 + 1 } ?? 0
                out.insert(contentsOf: missing.map { "import \($0)" }, at: at)
                text = out.joined(separator: "\n")
            }
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        return leftovers
    }

    /// The range of `path`'s region marker in `text`: the whole name, followed by the end of the line.
    static func regionMarker(for path: String, in text: String) -> Range<String.Index>? {
        let begin = regionBegin + " " + path
        var from = text.startIndex
        while let r = text.range(of: begin, range: from..<text.endIndex) {
            if r.upperBound == text.endIndex || text[r.upperBound].isNewline || text[r.upperBound] == " " { return r }
            from = r.upperBound
        }
        return nil
    }

    private final class Visitor: SyntaxVisitor {
        let file: URL
        let converter: SourceLocationConverter
        var regions: [(begin: Int, end: Int)] = []
        var stack: [String] = []
        var types: [String: TypeInfo] = [:]
        var extensionMembers: [String: Set<String>] = [:]
        var globals: Set<String> = []
        /// Type path for each scope on the stack, and whether the scope is an extension.
        var scopes: [(path: String, isExtension: Bool)] = []
        /// The `where` clause (spaces removed) of each extension scope that has one.
        var clauses: [String?] = []

        init(file: URL, source: String, tree: SourceFileSyntax) {
            self.file = file
            converter = SourceLocationConverter(fileName: file.path, tree: tree)
            var begin: Int?
            for (i, line) in source.components(separatedBy: "\n").enumerated() {
                if line.contains(Implemented.regionBegin) { begin = i + 1 }
                if line.contains(Implemented.regionEnd), let b = begin { regions.append((b, i + 1)); begin = nil }
            }
            super.init(viewMode: .sourceAccurate)
        }

        private func inStubRegion(_ node: some SyntaxProtocol) -> Bool {
            let line = node.startLocation(converter: converter).line
            return regions.contains { line > $0.begin && line < $0.end }
        }

        private func enterType(_ name: String, isClass: Bool, node: some SyntaxProtocol) {
            let path = (scopes.last.map { $0.path + "." } ?? "") + name
            scopes.append((path, false))
            if types[path] == nil { types[path] = TypeInfo(file: file, isClass: isClass) }
            if isClass { types[path]!.isClass = true; types[path]!.file = file }
            let text = node.description
            if Implemented.regionMarker(for: path, in: text) != nil { types[path]!.hasStubRegion = true }
        }

        private func record(_ title: String, designatedInit: Bool = false, node: some SyntaxProtocol) {
            guard !inStubRegion(node) else { return }
            let title = title.replacingOccurrences(of: "`", with: "")
            guard let scope = scopes.last else { globals.insert(title); return }
            if scope.isExtension {
                extensionMembers[scope.path, default: []].insert(title)
                // Members of a constrained extension also count under `<path> where <clause>`.
                if let clause = clauses.last ?? nil { extensionMembers[scope.path + " where " + clause, default: []].insert(title) }
            } else {
                types[scope.path]?.memberTitles.insert(title)
                if designatedInit { types[scope.path]?.designatedInits.insert(title) }
            }
        }

        override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.text, isClass: true, node: node); return .visitChildren
        }
        override func visitPost(_ node: ClassDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.text, isClass: false, node: node); return .visitChildren
        }
        override func visitPost(_ node: StructDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.text, isClass: false, node: node); return .visitChildren
        }
        override func visitPost(_ node: EnumDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
            enterType(node.name.text, isClass: false, node: node); return .visitChildren
        }
        override func visitPost(_ node: ProtocolDeclSyntax) { scopes.removeLast() }
        override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
            let path = (scopes.last.map { $0.path + "." } ?? "") + node.name.text
            if !inStubRegion(node) { types[path] = types[path] ?? TypeInfo(file: file, isClass: false) }
            return .skipChildren
        }
        override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
            let name = node.extendedType.trimmedDescription.replacingOccurrences(of: " ", with: "")
            let base = name.components(separatedBy: "<").first ?? name
            scopes.append((base, true))
            clauses.append(node.genericWhereClause.map { $0.requirements.trimmedDescription.replacingOccurrences(of: " ", with: "") })
            return .visitChildren
        }
        override func visitPost(_ node: ExtensionDeclSyntax) {
            scopes.removeLast()
            clauses.removeLast()
        }

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            let name = node.name.text
            // Operators' parameters have no argument labels: symbol graphs title them `<(_:_:)`.
            let isOperator = name.first.map { !($0.isLetter || $0 == "_" || $0 == "`") } ?? false
            let params = node.signature.parameterClause.parameters
            record(name + (isOperator ? "(" + String(repeating: "_:", count: params.count) + ")" : Self.labels(params)), node: node)
            return .skipChildren
        }
        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            let convenience = node.modifiers.contains { $0.name.text == "convenience" }
            record("init" + Self.labels(node.signature.parameterClause.parameters), designatedInit: !convenience, node: node)
            return .skipChildren
        }
        override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
            let labels = node.parameterClause.parameters.map { p in
                p.secondName != nil ? p.firstName.text + ":" : "_:"
            }
            record("subscript(" + labels.joined() + ")", node: node)
            return .skipChildren
        }
        override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
            for binding in node.bindings {
                if let id = binding.pattern.as(IdentifierPatternSyntax.self) { record(id.identifier.text, node: node) }
            }
            return .skipChildren
        }
        override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind {
            for element in node.elements {
                var title = element.name.text
                if let params = element.parameterClause?.parameters {
                    title += "(" + params.map { ($0.firstName?.text ?? "_") + ":" }.joined() + ")"
                }
                record(title, node: node)
            }
            return .skipChildren
        }

        static func labels(_ params: FunctionParameterListSyntax) -> String {
            "(" + params.map { $0.firstName.text + ":" }.joined() + ")"
        }
    }
}
