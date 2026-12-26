// Runs the migration over a set of files: index them all, plan, rewrite each, add imports, then rewrite outlets
// as IBCodegen does.
import IBCodegenCore
import SwiftParser
import SwiftSyntax

public struct Migrator {
    public var options: MigrationOptions

    public init(options: MigrationOptions = MigrationOptions()) {
        self.options = options
    }

    /// Migrates the files together: a selector in one file can make a class in another a selector target.
    public func migrate(_ files: [SourceFile]) -> [FileResult] {
        // `canImport(ObjectiveC)` conditions first, so that the rest reads them as `_runtime(_ObjC)`.
        let conditions = files.map { RuntimeConditions.rewrite($0.text) }
        let trees = conditions.map { Parser.parse(source: $0.text) }
        let index = Index()
        for (file, tree) in zip(files, trees) { index.add(tree, path: file.path) }
        let plan = Plan(index: index, options: options)
        return zip(files, zip(trees, conditions)).map { file, rewritten in
            migrate(file, tree: rewritten.0, plan: plan, conditions: rewritten.1.count)
        }
    }

    func migrate(_ file: SourceFile, tree: SourceFileSyntax, plan: Plan, conditions: Int = 0) -> FileResult {
        let state = FileState()
        state.count(.runtimeCondition, conditions)
        let rewriter = Rewriter(plan: plan, options: options, path: file.path, tree: tree, state: state)
        var text = rewriter.rewrite(tree).description
        text = addingImports(to: text, state: state)
        let outlets = OutletStripper.rewrite(text, keepingAttributesIf: options.mode == .shared ? "_runtime(_ObjC)" : nil)
        text = Migrator.trimmingNewTrailingWhitespace(outlets.text, original: file.text)
        state.count(.outlet, outlets.outlets)
        state.count(.action, outlets.actions)
        state.count(.madeInternal, outlets.madeInternal)
        let findings = (state.findings + (plan.findings[file.path] ?? [])).sorted { ($0.line, $0.kind.rawValue) < ($1.line, $1.kind.rawValue) }
        return FileResult(
            path: file.path, original: file.text, migrated: text, changes: state.changes.filter { $0.value > 0 },
            findings: findings
        )
    }

    /// Removes the spaces a rewrite leaves at the end of a line it made (`{ ` before a statement moved to a line
    /// of its own). Lines the file already had are kept as they were.
    static func trimmingNewTrailingWhitespace(_ text: String, original: String) -> String {
        let existing = Set(original.split(separator: "\n", omittingEmptySubsequences: false))
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
            guard line.last == " " || line.last == "\t", !existing.contains(line) else { return line }
            var line = line
            while line.last == " " || line.last == "\t" { line.removeLast() }
            return line
        }.joined(separator: "\n")
    }

    /// Adds `import ObjectiveC` (unless `addsImports` is off) and `Foundation` (where a protocol's defaults
    /// need it) after the file's last import, unless they're there.
    func addingImports(to text: String, state: FileState) -> String {
        let tree = Parser.parse(source: text)
        var imported: Set<String> = []
        var lastImportEnd: AbsolutePosition?
        for item in tree.statements {
            collectImports(item, into: &imported, end: &lastImportEnd)
        }
        var needed: [String] = []
        if state.needsFoundation && imported.isDisjoint(with: ["Foundation", "UIKit", "SwiftUI"]) { needed.append("Foundation") }
        let needsObjectiveC = state.needsObjectiveC
            || state.needsKeyValueObservers && imported.isDisjoint(with: ["UIKit", "SwiftUI"])
        if options.addsImports && needsObjectiveC && !imported.contains("ObjectiveC") {
            needed.append("ObjectiveC")
        }
        guard !needed.isEmpty else { return text }
        // Plain imports in shared code too: iOS has an `ObjectiveC` module as well, Apple's.
        let lines = needed.map { "import \($0)" }
        if needed.contains("ObjectiveC") { state.count(.importAdded) }
        var bytes = Array(text.utf8)
        if let end = lastImportEnd {
            let insertion = Array(("\n" + lines.joined(separator: "\n")).utf8)
            bytes.insert(contentsOf: insertion, at: end.utf8Offset)
        } else {
            // Before the first declaration, after the comments that head the file.
            let start = tree.statements.first?.positionAfterSkippingLeadingTrivia.utf8Offset ?? bytes.count
            let insertion = Array((lines.joined(separator: "\n") + "\n\n").utf8)
            bytes.insert(contentsOf: insertion, at: start)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private func collectImports(_ item: CodeBlockItemSyntax, into imported: inout Set<String>, end: inout AbsolutePosition?) {
        if let decl = item.item.as(ImportDeclSyntax.self) {
            if let module = decl.path.first?.name.text { imported.insert(module) }
            end = decl.endPositionBeforeTrailingTrivia
        } else if let ifConfig = item.item.as(IfConfigDeclSyntax.self) {
            var hasImport = false
            for clause in ifConfig.clauses {
                guard case .statements(let statements)? = clause.elements else { continue }
                for nested in statements {
                    if let decl = nested.item.as(ImportDeclSyntax.self) {
                        hasImport = true
                        if let module = decl.path.first?.name.text { imported.insert(module) }
                    }
                }
            }
            if hasImport { end = ifConfig.endPositionBeforeTrailingTrivia }
        }
    }
}

extension FileResult {
    /// The change as a unified diff, with three lines of context, that `git apply` and `patch` take.
    public func unifiedDiff() -> String {
        /// The lines, and whether the last one ends with a newline.
        func lines(_ text: String) -> ([String], Bool) {
            var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            let endsWithNewline = text.hasSuffix("\n") || text.isEmpty
            if lines.last == "" { lines.removeLast() }
            return (lines, endsWithNewline)
        }
        let (old, oldEndsLine) = lines(original)
        let (new, newEndsLine) = lines(migrated)
        let difference = new.difference(from: old)
        guard !difference.isEmpty || oldEndsLine != newEndsLine else { return "" }
        // Line by line: removed lines of `old`, inserted lines of `new`.
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        // The last line changes when only its newline does.
        if oldEndsLine != newEndsLine, let last = old.indices.last, let newLast = new.indices.last,
           !removed.contains(last), !inserted.contains(newLast) {
            removed.insert(last)
            inserted.insert(newLast)
        }
        struct Row { var kind: Character; var text: String; var old: Int; var new: Int }
        // Walk both, pairing unchanged lines; `old` and `new` are the line indexes the row is at.
        var rows: [Row] = []
        var i = 0, j = 0
        while i < old.count || j < new.count {
            if i < old.count, removed.contains(i) {
                rows.append(Row(kind: "-", text: old[i], old: i, new: j)); i += 1
            } else if j < new.count, inserted.contains(j) {
                rows.append(Row(kind: "+", text: new[j], old: i, new: j)); j += 1
            } else {
                rows.append(Row(kind: " ", text: old[i], old: i, new: j)); i += 1; j += 1
            }
        }
        var out = "--- a/\(path)\n+++ b/\(path)\n"
        var k = 0
        while k < rows.count {
            guard rows[k].kind != " " else { k += 1; continue }
            let start = max(0, k - 3)
            var end = k
            // Extend the hunk while changes are within six lines of each other.
            while end < rows.count {
                if rows[end].kind != " " { end += 1; continue }
                var next = end
                while next < rows.count, rows[next].kind == " ", next - end < 6 { next += 1 }
                if next < rows.count, rows[next].kind != " ", next - end < 6 { end = next } else { break }
            }
            let stop = min(rows.count, end + 3)
            let hunk = rows[start..<stop]
            let oldCount = hunk.filter { $0.kind != "+" }.count, newCount = hunk.filter { $0.kind != "-" }.count
            // An empty side starts at the line before it.
            let oldStart = hunk.first!.old + (oldCount == 0 ? 0 : 1), newStart = hunk.first!.new + (newCount == 0 ? 0 : 1)
            out += "@@ -\(oldStart),\(oldCount) +\(newStart),\(newCount) @@\n"
            for row in hunk {
                out += "\(row.kind)\(row.text)\n"
                let lastOld = row.kind != "+" && row.old == old.count - 1 && !oldEndsLine
                let lastNew = row.kind != "-" && row.new == new.count - 1 && !newEndsLine
                if (row.kind == "-" && lastOld) || (row.kind == "+" && lastNew) || (row.kind == " " && (lastOld || lastNew)) {
                    out += "\\ No newline at end of file\n"
                }
            }
            k = stop
        }
        return out
    }
}
