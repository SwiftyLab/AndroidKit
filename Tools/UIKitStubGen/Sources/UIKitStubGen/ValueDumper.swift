import Foundation

/// Reads the real values of UIKit's enum and string constants by compiling a small Objective-C program
/// against Mac Catalyst's UIKit (same headers as iOS) and running it on this Mac. Constants Catalyst
/// lacks are dropped from the program, using the compiler's errors, until it builds.
enum ValueDumper {
    static func run(model: Model, output: URL, workDir: URL) throws {
        var names = Set<String>()
        var strings = Set<String>()
        var externs = Set<String>()  // variables (weak-linked: NULL when this macOS lacks them), not enum constants
        for node in model.types.values {
            for m in node.members {
                guard let name = ConstantValues.objcName(m.usr) else { continue }
                if m.usr.hasPrefix("c:@E@") && (m.kindID == "swift.enum.case" || m.kindID == "swift.type.property") {
                    names.insert(name)
                } else if ConstantValues.isStringConstant(m) {
                    strings.insert(name)
                } else if m.kindID == "swift.type.property", node.rawValueType != nil, !m.usr.contains("(") {
                    if node.rawValueType == "String" { strings.insert(name) } else { names.insert(name) }
                    externs.insert(name)
                }
            }
        }
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        var excluded = Set<String>()
        let source = workDir.appendingPathComponent("dump.m")
        let binary = workDir.appendingPathComponent("dump")
        for attempt in 1...12 {
            var body = ""
            for n in names.subtracting(excluded).sorted() {
                body += externs.contains(n) ? "  if (&\(n) != NULL) d[@\"\(n)\"] = @(\(n));\n" : "  d[@\"\(n)\"] = @(\(n));\n"
            }
            for n in strings.subtracting(excluded).sorted() { body += "  if (&\(n) != NULL && \(n)) d[@\"\(n)\"] = (id)\(n);\n" }
            let program = """
            #import <UIKit/UIKit.h>
            #pragma clang diagnostic ignored "-Wunguarded-availability"
            #pragma clang diagnostic ignored "-Wunguarded-availability-new"
            #pragma clang diagnostic ignored "-Wdeprecated-declarations"
            int main(void) { @autoreleasepool {
              NSMutableDictionary *d = [NSMutableDictionary dictionary];
            \(body)  NSData *json = [NSJSONSerialization dataWithJSONObject:d options:NSJSONWritingSortedKeys error:nil];
              fwrite(json.bytes, 1, json.length, stdout);
            } return 0; }
            """
            try program.write(to: source, atomically: true, encoding: .utf8)
            let (status, log) = shell(["xcrun", "clang", "-target", "arm64-apple-ios17.0-macabi", "-fobjc-arc", "-ferror-limit=0",
                                       "-isysroot", sdkPath("macosx"), "-iframework", sdkPath("macosx") + "/System/iOSSupport/System/Library/Frameworks",
                                       "-framework", "UIKit", source.path, "-o", binary.path])
            if status == 0 {
                let (runStatus, out) = shell([binary.path])
                guard runStatus == 0 else { throw DumpError.runFailed(out) }
                try out.write(to: output, atomically: true, encoding: .utf8)
                print("Dumped \(names.count + strings.count - excluded.count) constant values (\(excluded.count) unavailable on Mac Catalyst) to \(output.path)")
                return
            }
            // Drop every constant the compiler complained about.
            let before = excluded.count
            for line in log.split(separator: "\n") where line.contains("error:") {
                for n in names.union(strings) where line.contains("'\(n)'") { excluded.insert(n) }
            }
            if excluded.count == before { throw DumpError.compileFailed(String(log.prefix(4000))) }
            print("attempt \(attempt): leaving out \(excluded.count - before) constants Mac Catalyst lacks")
        }
        throw DumpError.compileFailed("gave up after 12 attempts")
    }

    enum DumpError: Error { case compileFailed(String), runFailed(String) }

    static func sdkPath(_ sdk: String) -> String {
        shell(["xcrun", "--sdk", sdk, "--show-sdk-path"]).1.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    static func shell(_ args: [String]) -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, "\(error)") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
