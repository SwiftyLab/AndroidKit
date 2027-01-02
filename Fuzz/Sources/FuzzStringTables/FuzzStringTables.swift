import Foundation
@testable import BundlePackerCore

// Any bytes as a .strings or .stringsdict file, as BundlePacker reads an app's localizations: a table or an error,
// never a crash.
private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("fuzz-strings-\(getpid())")

@_cdecl("LLVMFuzzerTestOneInput")
public func fuzz(_ bytes: UnsafeRawPointer, _ count: Int) -> CInt {
    let data = Data(bytes: bytes, count: count)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let strings = directory.appendingPathComponent("Localizable.strings")
    let rules = directory.appendingPathComponent("Localizable.stringsdict")
    guard (try? data.write(to: strings)) != nil, (try? data.write(to: rules)) != nil else { return 0 }
    _ = try? BundlePacker.readStrings(strings.path)
    var undefined: [String] = []
    _ = try? BundlePacker.flattenStringsdict(rules.path, undefined: &undefined)
    return 0
}
