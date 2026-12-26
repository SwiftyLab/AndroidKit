import CoreGraphics

// This file imports only CoreGraphics: Foundation's names below come through its re-export. (iOS's CoreGraphics
// re-exports only part of Foundation; this one has all of it, but not FoundationNetworking.) It doesn't
// import Testing (see ReexportTests.swift).

/// Values built with Foundation's types, through `import CoreGraphics`.
func foundationThroughCoreGraphics() -> [String] {
    let _: CGPoint.Type = CGPoint.self
    let values = [
        String(describing: Date(timeIntervalSince1970: 0).timeIntervalSince1970),
        URL(string: "https://example.com/a")!.lastPathComponent,
        NSLocalizedString("greeting", value: "Hello", comment: ""),
        String(Data([1, 2, 3]).count),
        String(UUID(uuidString: "00000000-0000-0000-0000-000000000000") != nil),
    ]
    return values
}
