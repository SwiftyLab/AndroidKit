// `import WebKit` brings UIKit along on iOS, so code that only imports WebKit still sees UIKit's types. On Android
// `URLRequest` and `URLResponse` are in FoundationNetworking rather than Foundation, so that comes too.
@_exported import UIKit
@_exported import FoundationNetworking
