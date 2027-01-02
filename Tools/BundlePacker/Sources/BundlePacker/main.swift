// BundlePacker: packs an app's iOS resources into APK assets for AndroidKit (see BundlePackerCore).
// Usage: BundlePacker --assets <folder> [--info-plist <Info.plist>] [--bundle-id <id>] [--version-name <name>]
//                     [--version-code <code>] [--name <label>] <resource>...
import BundlePackerCore
import Foundation

var options = BundlePacker.Options()
var assets: String?
var resources: [String] = []
var arguments = CommandLine.arguments.dropFirst()
func value(_ flag: String) -> String {
    guard let next = arguments.popFirst() else {
        FileHandle.standardError.write(Data("BundlePacker: \(flag) needs a value\n".utf8))
        exit(2)
    }
    return next
}
while let argument = arguments.popFirst() {
    switch argument {
    case "--assets": assets = value(argument)
    case "--info-plist": options.infoPlist = value(argument)
    case "--bundle-id": options.bundleIdentifier = value(argument)
    case "--version-name": options.versionName = value(argument)
    case "--version-code": options.versionCode = value(argument)
    case "--name": options.displayName = value(argument)
    default: resources.append(argument)
    }
}
guard let assets else {
    FileHandle.standardError.write(Data("Usage: BundlePacker --assets <folder> [--info-plist <path>] [--bundle-id <id>] [--version-name <name>] [--version-code <code>] [--name <label>] <resource>...\n".utf8))
    exit(2)
}
var packer = BundlePacker(options: options)
do {
    let summary = try packer.pack(resources: resources, into: assets)
    for warning in packer.warnings { print("warning: \(warning)") }
    print("Bundle: \(summary.files) files, localizations \(summary.localizations.isEmpty ? "none" : summary.localizations.joined(separator: " ")), catalogs \(summary.catalogs.isEmpty ? "none" : summary.catalogs.joined(separator: " "))")
} catch {
    FileHandle.standardError.write(Data("BundlePacker: \(error)\n".utf8))
    exit(1)
}
