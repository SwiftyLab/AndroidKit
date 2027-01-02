import DeveloperToolsSupport

// This file imports only DeveloperToolsSupport. iOS's module re-exports no other framework, so only its own types are
// used here. It doesn't import Testing (see ReexportTests.swift).

private struct Snippet {}

private struct Library: LibraryContentProvider {
    var views: [LibraryItem] { [LibraryItem(Snippet(), title: "Snippet", category: .layout)] }
}

/// The module's own types, through `import DeveloperToolsSupport` alone.
func typesThroughDeveloperToolsSupport() -> [String] {
    let layouts: [PreviewLayout] = [.device, .sizeThatFits]
    let _: PreviewArguments<Int>.Type = PreviewArguments<Int>.self
    return [String(Library().views.count), String(layouts.count)]
}
