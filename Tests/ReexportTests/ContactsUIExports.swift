import ContactsUI

// This file imports only ContactsUI: Foundation's names below come through its re-exports, as on iOS. It doesn't
// import Testing (see ReexportTests.swift).

/// Values built with Foundation's types, through `import ContactsUI`.
func foundationThroughContactsUI() -> [String] {
    let _: CNContactPickerViewController.Type = CNContactPickerViewController.self
    let _: UIViewController.Type = UIViewController.self
    let _: CNContactStore? = nil
    var values = [
        String(describing: Date(timeIntervalSince1970: 0).timeIntervalSince1970),
        URL(string: "https://example.com/a")!.lastPathComponent,
        NSLocalizedString("greeting", value: "Hello", comment: ""),
        String(Data([1, 2, 3]).count),
        String(UUID(uuidString: "00000000-0000-0000-0000-000000000000") != nil),
    ]
    values.append(URLRequest(url: URL(string: "https://example.com")!).httpMethod ?? "")
    values.append(String(describing: URLSession.self))
    values.append(NSStringFromSelector(Selector("tapped:")))
    return values
}
