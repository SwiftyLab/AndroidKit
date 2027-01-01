// swift-tools-version: 6.0
// libFuzzer targets for the parsers that read what an app or the network hands them: Interface Builder documents,
// string tables, and Network's addresses and TXT records. `make fuzz` builds them with the fuzzer and address
// sanitizers in the build container and runs each for a while (Scripts/run-fuzzers.sh). Fuzz/Corpus holds the
// starting inputs. Kept out of the main package: it builds only with -sanitize=fuzzer, on Linux.
import PackageDescription

let package = Package(
    name: "Fuzz",
    dependencies: [
        .package(name: "AndroidKit", path: ".."),
        .package(path: "../Tools/IBCodegen"),
        .package(path: "../Tools/BundlePacker"),
    ],
    targets: [
        .executableTarget(name: "FuzzInterfaceBuilder", dependencies: [.product(name: "IBCodegenCore", package: "IBCodegen")],
                          swiftSettings: [.swiftLanguageMode(.v5), .unsafeFlags(["-parse-as-library"])]),
        .executableTarget(name: "FuzzStringTables", dependencies: [.product(name: "BundlePackerCore", package: "BundlePacker")],
                          swiftSettings: [.swiftLanguageMode(.v5), .unsafeFlags(["-parse-as-library"])]),
        .executableTarget(name: "FuzzNetworkParsers", dependencies: [.product(name: "Network", package: "AndroidKit")],
                          swiftSettings: [.swiftLanguageMode(.v5), .unsafeFlags(["-parse-as-library"])]),
    ]
)
