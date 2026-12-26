import UIKit

// This file imports only UIKit: Foundation's names below come through its re-exports, as on iOS. It doesn't
// import Testing (see ReexportTests.swift).

/// Values built with Foundation's types, through `import UIKit`.
func foundationThroughUIKit() -> [String] {
    let _: UIView.Type = UIView.self
    let _: UIViewController.Type = UIViewController.self
    let _: CLLocationCoordinate2D? = nil
    let _: UNNotificationRequest? = nil
    let _: CIImage? = nil
    let _ = SecRandomCopyBytes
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
