// The migrated copy under --output: what it holds, and what a run writes, keeps and removes.
import Foundation
import ObjCMigrateCore
import Testing

/// A folder of sources in the temporary directory, removed when the test ends.
final class Workspace {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("objc-migrate-tree-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func url(_ path: String) -> URL { root.appendingPathComponent(path) }

    func write(_ path: String, _ text: String) throws {
        let file = url(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    func read(_ path: String) throws -> String { try String(contentsOf: url(path), encoding: .utf8) }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: url(path).path) }

    /// Sets the file's modification date in the past, so a later write shows.
    func age(_ path: String) throws {
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000)], ofItemAtPath: url(path).path)
    }

    func modified(_ path: String) throws -> Date {
        try FileManager.default.attributesOfItem(atPath: url(path).path)[.modificationDate] as! Date
    }

    /// Runs the built tool in the folder, and gives its status and standard error.
    func run(_ arguments: [String]) throws -> (status: Int32, messages: String) {
        let process = Process()
        process.executableURL = CommandTests.tool
        process.arguments = arguments
        process.currentDirectoryURL = root
        let messages = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = messages
        try process.run()
        let data = messages.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}

struct OutputTreeTests {
    /// A view whose action an extension in another file declares: migrating needs both files.
    static let card = """
    import UIKit
    final class Card: UIView {
        @IBOutlet private weak var title: UILabel!
        func setUp() { addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped))) }
    }
    """
    static let cardActions = """
    import UIKit
    extension Card {
        @objc func tapped() {}
    }
    """
    static let plain = """
    struct Model { var name: String }
    """

    static let arguments = ["--mode", "android", "--no-imports", "--output", "out", "--base", "src", "src/App", "src/Kit"]

    func makeSources(in workspace: Workspace) throws {
        try workspace.write("src/App/Card.swift", Self.card)
        try workspace.write("src/App/Extensions/Card+Actions.swift", Self.cardActions)
        try workspace.write("src/Kit/Model.swift", Self.plain)
    }

    /// The copy holds every file, at its path under --base, as an in-place `--mode android` run leaves it.
    @Test(.enabled(if: CommandTests.tool != nil)) func theCopyIsWhatAnInPlaceRunWrites() throws {
        let workspace = try Workspace()
        try makeSources(in: workspace)
        let run = try workspace.run(Self.arguments)
        #expect(run.status == 0, "\(run.messages)")
        #expect(run.messages.contains("wrote 3 of 3 files to out"))
        // The sources are left as they were.
        #expect(try workspace.read("src/App/Card.swift") == Self.card)

        try workspace.write("inplace/App/Card.swift", Self.card)
        try workspace.write("inplace/App/Extensions/Card+Actions.swift", Self.cardActions)
        try workspace.write("inplace/Kit/Model.swift", Self.plain)
        let inPlace = try workspace.run(["--mode", "android", "--no-imports", "inplace/App", "inplace/Kit"])
        #expect(inPlace.status == 0)
        for path in ["App/Card.swift", "App/Extensions/Card+Actions.swift", "Kit/Model.swift"] {
            #expect(try workspace.read("out/" + path) == workspace.read("inplace/" + path), "\(path)")
        }
        let card = try workspace.read("out/App/Card.swift")
        #expect(card.contains("@SelectorTarget"))
        #expect(card.contains("#Selector(tapped)"))
        #expect(!card.contains("@IBOutlet") && !card.contains("#if"))
        #expect(try workspace.read("out/Kit/Model.swift") == Self.plain)
        #expect(workspace.exists("out/" + OutputTree.manifestName))
    }

    /// With nothing changed, a second run migrates nothing and writes nothing, and prints the first run's summary.
    @Test(.enabled(if: CommandTests.tool != nil)) func aRunWithNothingChangedWritesNothing() throws {
        let workspace = try Workspace()
        try makeSources(in: workspace)
        let first = try workspace.run(Self.arguments)
        #expect(first.status == 0)
        try workspace.age("out/App/Card.swift")
        let before = try workspace.modified("out/App/Card.swift")
        let second = try workspace.run(Self.arguments)
        #expect(second.status == 0)
        #expect(second.messages.contains("out is up to date"))
        #expect(second.messages.contains("objc-migrate: 2 of 3 files changed"))
        #expect(try workspace.modified("out/App/Card.swift") == before)

        // Other options migrate again.
        let shared = try workspace.run(["--mode", "shared"] + Self.arguments.dropFirst(2))
        #expect(shared.messages.contains("wrote 2 of 3 files to out"))
        #expect(try workspace.read("out/App/Card.swift").contains("#if _runtime(_ObjC)"))
    }

    /// After a change, only the copies whose text changed are written: a build sees the others as they were.
    @Test(.enabled(if: CommandTests.tool != nil)) func onlyCopiesThatChangeAreWritten() throws {
        let workspace = try Workspace()
        try makeSources(in: workspace)
        _ = try workspace.run(Self.arguments)
        for path in ["out/App/Card.swift", "out/App/Extensions/Card+Actions.swift", "out/Kit/Model.swift"] {
            try workspace.age(path)
        }
        let old = try workspace.modified("out/App/Card.swift")
        try workspace.write("src/Kit/Model.swift", "struct Model { var name: String; var size: Int }\n")
        let run = try workspace.run(Self.arguments)
        #expect(run.messages.contains("wrote 1 of 3 files to out"), "\(run.messages)")
        #expect(try workspace.read("out/Kit/Model.swift").contains("var size: Int"))
        #expect(try workspace.modified("out/App/Card.swift") == old)
        #expect(try workspace.modified("out/App/Extensions/Card+Actions.swift") == old)

        // A copy edited by hand is written again.
        try workspace.write("out/App/Card.swift", "// edited\n")
        let again = try workspace.run(Self.arguments)
        #expect(again.messages.contains("wrote 1 of 3 files to out"))
        #expect(try workspace.read("out/App/Card.swift").contains("@SelectorTarget"))
    }

    /// A source that's gone takes its copy with it (and the folders it leaves empty); files the tool didn't write
    /// stay.
    @Test(.enabled(if: CommandTests.tool != nil)) func copiesOfRemovedSourcesAreRemoved() throws {
        let workspace = try Workspace()
        try makeSources(in: workspace)
        _ = try workspace.run(Self.arguments)
        try workspace.write("out/App/Notes.txt", "mine\n")
        try FileManager.default.removeItem(at: workspace.url("src/App/Extensions/Card+Actions.swift"))
        try FileManager.default.removeItem(at: workspace.url("src/Kit/Model.swift"))
        let run = try workspace.run(Self.arguments)
        #expect(run.messages.contains("removed 2"), "\(run.messages)")
        #expect(!workspace.exists("out/App/Extensions"))
        #expect(!workspace.exists("out/Kit"))
        #expect(workspace.exists("out/App/Notes.txt"))
        // Without the extension, `tapped` is no method of the app's: the copy of Card changes too.
        #expect(workspace.exists("out/App/Card.swift"))
    }

    /// Two files that would land on one path, an output folder inside the sources, or copies that would overwrite the
    /// sources, are refused.
    @Test(.enabled(if: CommandTests.tool != nil)) func clashingPathsAreRefused() throws {
        let workspace = try Workspace()
        try workspace.write("one/Sources/A.swift", Self.plain)
        try workspace.write("two/Sources/A.swift", Self.plain)
        let clash = try workspace.run(["--mode", "android", "--output", "out", "one/Sources", "two/Sources"])
        #expect(clash.status == 2)
        #expect(clash.messages.contains("give --base"))
        let placed = try workspace.run(["--mode", "android", "--output", "out", "--base", ".", "one/Sources", "two/Sources"])
        #expect(placed.status == 0)
        #expect(workspace.exists("out/one/Sources/A.swift") && workspace.exists("out/two/Sources/A.swift"))
        let inside = try workspace.run(["--mode", "android", "--output", "one/Sources/out", "one/Sources"])
        #expect(inside.status == 2)
        // An output folder whose copies would land on the sources themselves.
        let over = try workspace.run(["--mode", "android", "--output", ".", "--base", ".", "one/Sources"])
        #expect(over.status == 2)
        #expect(over.messages.contains("over a source"))
        #expect(try workspace.read("one/Sources/A.swift") == Self.plain)
    }

    /// The manifest tells a folder that holds this migration from one whose sources, options or copies changed.
    @Test func theManifestTellsWhenTheCopyIsUpToDate() throws {
        let workspace = try Workspace()
        let tree = OutputTree(directory: workspace.url("out"))
        let items = [OutputTree.Item(source: "/src/A.swift", relative: "A.swift")]
        let sources = ["/src/A.swift": Data("let a = 1\n".utf8)]
        let changes = try tree.sync(items, migrated: ["let a = 1\n"], sources: sources, key: "k", messages: "m\n", report: nil)
        #expect(changes.written == ["A.swift"])
        #expect(tree.upToDate(items, sources: sources, key: "k")?.messages == "m\n")
        #expect(tree.upToDate(items, sources: sources, key: "other") == nil)
        #expect(tree.upToDate(items, sources: ["/src/A.swift": Data("let a = 2\n".utf8)], key: "k") == nil)
        try workspace.write("out/A.swift", "let a = 3\n")
        #expect(tree.upToDate(items, sources: sources, key: "k") == nil)
        let again = try tree.sync(items, migrated: ["let a = 1\n"], sources: sources, key: "k", messages: "", report: nil)
        #expect(again.written == ["A.swift"])
        let unchanged = try tree.sync(items, migrated: ["let a = 1\n"], sources: sources, key: "k", messages: "", report: nil)
        #expect(unchanged.written.isEmpty && unchanged.unchanged == ["A.swift"])
    }
}
