import Foundation
import IBCodegenCore

// ibcodegen: compiles Interface Builder documents to Swift for AndroidKit, and prepares app source for them.
//
//   ibcodegen generate --output <dir> [--module <name>] [--namespace <name>] [--bundle <expr>] [--import <module>]...
//                      [--swift-sources [<module>=]<path>]... [--framework-sources <module>=<path>]... [--uikit-only]
//                      [--key-value-documents <path>]... <.xib/.storyboard files or folders>...
//   ibcodegen strip-outlets [--check] <.swift files or folders>...
//   ibcodegen coverage [--swift-sources <path>]... <.xib/.storyboard files or folders>...
//
// `generate` writes one Swift file per document and <namespace>.swift, whose `registerAll()` the app calls once at
// launch. `strip-outlets` rewrites Swift files in place so they compile without the ObjC runtime (see
// OutletStripper). `coverage` reports how much of the documents the generator handles.
//
// `--swift-sources` is the Swift of the module being generated, or with `<module>=` of a module it depends on;
// `--framework-sources` a framework's (see SwiftIndex for what the generator does with them).
// `--key-value-documents` are other modules' documents: what they connect to this module's classes is registered
// for key-value coding, so they reach it where they can't name it.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("ibcodegen: \(message)\n".utf8))
    exit(2)
}

var args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
    fail("usage: ibcodegen generate|strip-outlets|coverage [options] <paths>...")
}
args.removeFirst()

var options = GeneratorOptions()
var output: String?
var swiftSources: [(module: String?, path: String)] = []
var frameworkSources: [(module: String, path: String)] = []
/// `<module>=<path>`, or just a path.
func moduleAndPath(_ value: String) -> (String?, String) {
    if let eq = value.firstIndex(of: "="), !value[..<eq].contains("/"), !value[..<eq].isEmpty {
        return (String(value[..<eq]), String(value[value.index(after: eq)...]))
    }
    return (nil, value)
}
var check = false
var keyValueDocuments: [String] = []
var inputs: [String] = []
while !args.isEmpty {
    let arg = args.removeFirst()
    func value() -> String {
        guard !args.isEmpty else { fail("\(arg) needs a value") }
        return args.removeFirst()
    }
    switch arg {
    case "--output": output = value()
    case "--module": options.moduleName = value()
    case "--namespace": options.namespace = value()
    case "--bundle": options.bundleExpression = value()
    case "--import": options.imports.append(value())
    case "--swift-sources": swiftSources.append(moduleAndPath(value()))
    case "--framework-sources":
        let (module, path) = moduleAndPath(value())
        guard let module else { fail("--framework-sources takes <module>=<path>") }
        frameworkSources.append((module, path))
    case "--check": check = true
    case "--key-value-documents": keyValueDocuments.append(value())
    case "--uikit-only": options.uikitOnly = true
    default:
        if arg.hasPrefix("--") { fail("unknown option \(arg)") }
        inputs.append(arg)
    }
}

func loadDocuments(_ paths: [String]? = nil) -> [IBDocument] {
    var seen = Set<String>()
    var docs: [IBDocument] = []
    // A document localized in several .lproj folders is generated once, preferring Base.lproj.
    let files = Workspace.documentFiles(paths ?? inputs).sorted { a, b in
        let aBase = a.contains("Base.lproj"), bBase = b.contains("Base.lproj")
        return aBase != bBase ? aBase : a < b
    }
    for file in files {
        // Localized copies (en.lproj/X.xib next to Base.lproj/X.xib) are the same document.
        let dir = (file as NSString).deletingLastPathComponent
        let folder = dir.hasSuffix(".lproj") ? (dir as NSString).deletingLastPathComponent : dir
        guard seen.insert(folder + "/" + (file as NSString).lastPathComponent).inserted else { continue }
        do {
            docs.append(try IBDocument(contentsOf: URL(fileURLWithPath: file)))
        } catch {
            fail("\(file): \(error)")
        }
    }
    return docs.sorted { $0.path < $1.path }
}

func scanSources() {
    for s in swiftSources { options.scan(swiftSources: [s.path], module: s.module) }
    for s in frameworkSources { options.scan(frameworkSources: [s.path], module: s.module) }
}

switch command {
case "generate":
    guard let output else { fail("generate needs --output <dir>") }
    scanSources()
    if !keyValueDocuments.isEmpty { options.keyValueDocuments = loadDocuments(keyValueDocuments) }
    let files = Generator.generate(loadDocuments(), options: options)
    try? FileManager.default.createDirectory(atPath: output, withIntermediateDirectories: true)
    for f in files {
        let path = (output as NSString).appendingPathComponent(f.fileName)
        let existing = try? String(contentsOfFile: path, encoding: .utf8)
        if existing != f.contents {
            do { try f.contents.write(toFile: path, atomically: true, encoding: .utf8) } catch { fail("\(path): \(error)") }
        }
        for w in f.warnings { FileHandle.standardError.write(Data("warning: \(w)\n".utf8)) }
    }
    print("ibcodegen: wrote \(files.count) files to \(output)")

case "strip-outlets":
    var outlets = 0, madeInternal = 0, actions = 0, changed = 0
    for file in Workspace.swiftFiles(inputs) {
        guard let text = try? String(contentsOfFile: file, encoding: .utf8) else { continue }
        let result = OutletStripper.rewrite(text)
        guard result.changed else { continue }
        outlets += result.outlets
        madeInternal += result.madeInternal
        actions += result.actions
        changed += 1
        if check {
            print(file)
        } else {
            do { try result.text.write(toFile: file, atomically: true, encoding: .utf8) } catch { fail("\(file): \(error)") }
        }
    }
    print("ibcodegen: \(outlets) outlets, \(actions) @IBAction attributes removed, \(madeInternal) declarations made internal, in \(changed) files\(check ? " (not written)" : "")")
    if check && changed > 0 { exit(1) }

case "coverage":
    scanSources()
    let docs = loadDocuments()
    _ = Generator.generate(docs, options: options)
    var coverage = Coverage()
    for d in docs { coverage.add(d) }
    print("\(docs.count) documents")
    print(coverage.report, terminator: "")

default:
    fail("unknown command \(command)")
}
