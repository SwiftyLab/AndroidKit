// objc-migrate: rewrites an iOS app's Swift so it compiles on Android against AndroidKit's ObjectiveC.
//
//   objc-migrate [--mode shared|android] [--output <dir> [--base <dir>]] [--dry-run] [--check] [--report <file>]
//                [--no-preconcurrency] [--no-imports] <.swift files or folders>...
//
// It rewrites the files in place, or prints a unified diff with --dry-run, or keeps a migrated copy of them under
// --output (with their paths relative to the folder given, or to --base): every file, rewritten or not, written only
// when its text there differs, with a manifest so that a run with nothing changed does nothing, and the copies of
// sources that have gone removed (see OutputTree). It prints what it couldn't migrate, per file, and a summary, on
// standard error. With --no-imports it adds no `import ObjectiveC` to the files, for a target that imports
// the module for all its files with `-Xfrontend -import-module -Xfrontend ObjectiveC`.
import Foundation
import ObjCMigrateCore

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("objc-migrate: \(message)\n".utf8))
    exit(2)
}

var options = MigrationOptions()
var output: String?
var base: String?
var dryRun = false
var check = false
var reportPath: String?
var inputs: [String] = []
var arguments = CommandLine.arguments.dropFirst()
while let argument = arguments.popFirst() {
    switch argument {
    case "--mode":
        guard let value = arguments.popFirst(), let mode = MigrationMode(rawValue: value) else {
            fail("--mode takes shared or android")
        }
        options.mode = mode
    case "--output":
        guard let value = arguments.popFirst() else { fail("--output takes a folder") }
        output = value
    case "--base":
        guard let value = arguments.popFirst() else { fail("--base takes a folder") }
        base = value
    case "--report":
        guard let value = arguments.popFirst() else { fail("--report takes a file") }
        reportPath = value
    case "--dry-run": dryRun = true
    case "--check": check = true
    case "--no-preconcurrency": options.preconcurrencyTargets = false
    case "--no-imports": options.addsImports = false
    case "-h", "--help":
        print("""
        usage: objc-migrate [--mode shared|android] [--output <dir> [--base <dir>]] [--dry-run] [--check]
                            [--report <file>] [--no-preconcurrency] [--no-imports] <paths>...
          --mode shared        keep the iOS forms in #if _runtime(_ObjC) (the default)
          --mode android       write an Android-only copy, with no #if
          --output <dir>       keep a migrated copy of every file under <dir> instead of rewriting them: only
                               files whose copy differs are written, and nothing when nothing changed since the
                               last run; copies of files that have gone are removed (<dir>/.objc-migrate.json
                               records what's there)
          --base <dir>         with --output, place the files by their paths relative to <dir> (by default,
                               relative to the folder each was found in)
          --dry-run            print a unified diff and change nothing
          --check              change nothing; exit 1 if a file would change
          --report <file>      write what changed and what's left, as JSON
          --no-preconcurrency  write @SelectorTarget without preconcurrency: true on main-actor classes
          --no-imports         add no import of ObjectiveC to the files: the target imports it with
                               -Xfrontend -import-module -Xfrontend ObjectiveC (by default each file that
                               needs it gets one)
        """)
        exit(0)
    default:
        if argument.hasPrefix("-") { fail("unknown option \(argument)") }
        inputs.append(argument)
    }
}
guard !inputs.isEmpty else { fail("no files or folders given (see --help)") }

if base != nil && output == nil { fail("--base needs --output") }
if output != nil && (dryRun || check) { fail("--output can't be used with --dry-run or --check") }

/// A path made absolute, with its symbolic links resolved, to compare folders: the part that exists is resolved
/// (`/tmp` is `/private/tmp` on a Mac), and the rest, which a run is yet to make, is added to it.
func standardized(_ path: String) -> String {
    var existing = URL(fileURLWithPath: path).standardizedFileURL
    var rest: [String] = []
    while !FileManager.default.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
        rest.insert(existing.lastPathComponent, at: 0)
        existing.deleteLastPathComponent()
    }
    return rest.reduce(existing.resolvingSymlinksInPath()) { $0.appendingPathComponent($1) }.path
}

/// Each Swift file, with the root it was found under (for --output).
var files: [(root: String, path: String)] = []
let manager = FileManager.default
for input in inputs {
    var isDirectory: ObjCBool = false
    guard manager.fileExists(atPath: input, isDirectory: &isDirectory) else { fail("\(input) doesn't exist") }
    if !isDirectory.boolValue {
        files.append(((input as NSString).deletingLastPathComponent, input))
        continue
    }
    if let output, (standardized(output) + "/").hasPrefix(standardized(input) + "/") {
        fail("--output \(output) is inside \(input), whose files it would then read")
    }
    guard let enumerator = manager.enumerator(atPath: input) else { continue }
    while let relative = enumerator.nextObject() as? String {
        let name = (relative as NSString).lastPathComponent
        if name.hasPrefix(".") || name == "Pods" || name == "Carthage" || name == "DerivedData" {
            enumerator.skipDescendants()
            continue
        }
        if relative.hasSuffix(".swift") { files.append((input, (input as NSString).appendingPathComponent(relative))) }
    }
}
files.sort { $0.path < $1.path }

/// Where each file's copy goes under --output.
var items: [OutputTree.Item] = []
if let output {
    var seen: [String: String] = [:]
    let outputRoot = standardized(output)
    let sourcePaths = Set(files.map { standardized($0.path) })
    for file in files {
        let root = standardized(base ?? (file.root.isEmpty ? "." : file.root))
        let path = standardized(file.path)
        guard path.hasPrefix(root + "/") else { fail("\(file.path) isn't inside --base \(base ?? root)") }
        let relative = String(path.dropFirst(root.count + 1))
        if let other = seen[relative] {
            fail("\(other) and \(file.path) would both be written to \(relative): give --base")
        }
        // `--output` above the sources (`--output . --base .`) would write the copies over them.
        if sourcePaths.contains(outputRoot + "/" + relative) {
            fail("--output \(output) would write the copy of \(file.path) over a source")
        }
        seen[relative] = file.path
        items.append(OutputTree.Item(source: path, relative: relative))
    }
}

var data: [String: Data] = [:]
var sources: [SourceFile] = []
for file in files {
    guard let bytes = manager.contents(atPath: file.path), let text = String(data: bytes, encoding: .utf8) else {
        fail("can't read \(file.path)")
    }
    data[standardized(file.path)] = bytes
    sources.append(SourceFile(path: file.path, text: text))
}

// With --output and nothing changed since the last run, there's nothing to do: print what that run printed.
let tree = output.map { OutputTree(directory: URL(fileURLWithPath: $0)) }
let toolBytes = Bundle.main.executablePath.flatMap { manager.contents(atPath: $0) } ?? Data()
let key = OutputTree.key(options: options, tool: toolBytes)
if let tree, let manifest = tree.upToDate(items, sources: data, key: key) {
    FileHandle.standardError.write(Data((manifest.messages + "objc-migrate: \(output!) is up to date\n").utf8))
    if let reportPath, let report = manifest.report {
        do { try Data(report.utf8).write(to: URL(fileURLWithPath: reportPath)) } catch { fail("\(reportPath): \(error)") }
    }
    exit(0)
}

let results = Migrator(options: options).migrate(sources)

var totals: [Change: Int] = [:]
var findingTotals: [Finding.Kind: Int] = [:]
var changedFiles = 0
/// What's printed on standard error, which the manifest keeps for an up-to-date run to print again.
var messages = ""
for result in results {
    for (change, n) in result.changes { totals[change, default: 0] += n }
    // On standard error, so a --dry-run diff on standard output stays a patch.
    for finding in result.findings {
        findingTotals[finding.kind, default: 0] += 1
        messages += "\(finding)\n"
        FileHandle.standardError.write(Data("\(finding)\n".utf8))
    }
    if result.changed { changedFiles += 1 }
    if dryRun {
        if result.changed { FileHandle.standardOutput.write(Data(result.unifiedDiff().utf8)) }
    } else if check {
        continue
    } else if output != nil {
        continue
    } else if result.changed {
        do { try result.migrated.write(toFile: result.path, atomically: true, encoding: .utf8) } catch { fail("\(result.path): \(error)") }
    }
}

var summary = "objc-migrate: \(changedFiles) of \(results.count) files \(dryRun || check ? "would change" : "changed")"
for change in totals.keys.sorted() { summary += "\n  \(change.rawValue): \(totals[change]!)" }
let left = findingTotals.values.reduce(0, +)
summary += "\n  left to migrate by hand: \(left)"
for kind in Finding.Kind.allCases where findingTotals[kind] != nil { summary += "\n    \(kind.rawValue): \(findingTotals[kind]!)" }
FileHandle.standardError.write(Data((summary + "\n").utf8))
messages += summary + "\n"

var reportText: String?
if reportPath != nil || tree != nil {
    let report: [String: Any] = [
        "mode": options.mode.rawValue,
        "files": results.count,
        "changedFiles": changedFiles,
        "changes": Dictionary(uniqueKeysWithValues: totals.map { ($0.key.rawValue, $0.value) }),
        "findings": results.flatMap(\.findings).map {
            ["kind": $0.kind.rawValue, "path": $0.path, "line": $0.line, "message": $0.message] as [String: Any]
        },
    ]
    do {
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        reportText = String(decoding: data, as: UTF8.self)
        if let reportPath { try data.write(to: URL(fileURLWithPath: reportPath)) }
    } catch {
        fail("\(reportPath ?? "report"): \(error)")
    }
}

if let tree {
    do {
        let changes = try tree.sync(
            items, migrated: results.map(\.migrated), sources: data, key: key, messages: messages, report: reportText
        )
        FileHandle.standardError.write(Data((
            "objc-migrate: wrote \(changes.written.count) of \(items.count) files to \(output!)"
                + (changes.removed.isEmpty ? "" : ", removed \(changes.removed.count)") + "\n"
        ).utf8))
    } catch {
        fail("\(output!): \(error)")
    }
}
if check && changedFiles > 0 { exit(1) }
