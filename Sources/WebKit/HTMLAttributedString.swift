// Reading HTML into attributed strings, as WebKit adds to NSAttributedString. iOS lays the page out in a web view
// first; here it goes through UIKit's HTML reader (`NSAttributedString(data:options:documentAttributes:)` with the
// HTML document type), which reads the page's text and its basic formatting without a web engine (see
// docs/frameworks/webkit.md).
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UIKit

extension NSAttributedString.DocumentReadingOptionKey {
    /// The URL a page may load its resources from. Kept for the API: the HTML reader loads no resources.
    public static let readAccessURL = NSAttributedString.DocumentReadingOptionKey(rawValue: "ReadAccessURL")
}

extension NSAttributedString {
    public typealias CompletionHandler = (NSAttributedString?, [NSAttributedString.DocumentAttributeKey: Any]?, (any Error)?) -> Void

    /// The HTML in `data`, in `.characterEncoding` (UTF-8 by default), with its document attributes.
    public class func fromHTML(_ data: Data, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:]) async throws
        -> (NSAttributedString, [NSAttributedString.DocumentAttributeKey: Any]) {
        try _readHTML(data, options: options)
    }

    public class func fromHTML(_ string: String, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:]) async throws
        -> (NSAttributedString, [NSAttributedString.DocumentAttributeKey: Any]) {
        var options = options
        options[.characterEncoding] = String.Encoding.utf8.rawValue
        return try _readHTML(Data(string.utf8), options: options)
    }

    public class func fromHTML(fileURL: URL, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:]) async throws
        -> (NSAttributedString, [NSAttributedString.DocumentAttributeKey: Any]) {
        try _readHTML(Data(contentsOf: fileURL), options: options)
    }

    /// Downloads the page with `URLSession.shared`, then reads it.
    public class func fromHTML(request: URLRequest, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:]) async throws
        -> (NSAttributedString, [NSAttributedString.DocumentAttributeKey: Any]) {
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            URLSession.shared.dataTask(with: request) { data, _, error in
                if let data { continuation.resume(returning: data) } else {
                    continuation.resume(throwing: error ?? URLError(.badServerResponse))
                }
            }.resume()
        }
        return try _readHTML(data, options: options)
    }

    /// Calls `completionHandler` on the main thread, as iOS does.
    public class func loadFromHTML(data: Data, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:],
                                   completionHandler: @escaping @Sendable (NSAttributedString?, [NSAttributedString.DocumentAttributeKey: Any]?, (any Error)?) -> Void) {
        _deliver(Result { try _readHTML(data, options: options) }, completionHandler)
    }

    public class func loadFromHTML(string: String, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:],
                                   completionHandler: @escaping @Sendable (NSAttributedString?, [NSAttributedString.DocumentAttributeKey: Any]?, (any Error)?) -> Void) {
        var options = options
        options[.characterEncoding] = String.Encoding.utf8.rawValue
        _deliver(Result { try _readHTML(Data(string.utf8), options: options) }, completionHandler)
    }

    public class func loadFromHTML(fileURL: URL, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:],
                                   completionHandler: @escaping @Sendable (NSAttributedString?, [NSAttributedString.DocumentAttributeKey: Any]?, (any Error)?) -> Void) {
        _deliver(Result { try _readHTML(Data(contentsOf: fileURL), options: options) }, completionHandler)
    }

    public class func loadFromHTML(request: URLRequest, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:],
                                   completionHandler: @escaping @Sendable (NSAttributedString?, [NSAttributedString.DocumentAttributeKey: Any]?, (any Error)?) -> Void) {
        nonisolated(unsafe) let options = options
        URLSession.shared.dataTask(with: request) { data, _, error in
            guard let data else {
                _deliver(.failure(error ?? URLError(.badServerResponse)), completionHandler)
                return
            }
            _deliver(Result { try _readHTML(data, options: options) }, completionHandler)
        }.resume()
    }

    private static func _readHTML(_ data: Data, options: [NSAttributedString.DocumentReadingOptionKey: Any]) throws
        -> (NSAttributedString, [NSAttributedString.DocumentAttributeKey: Any]) {
        var options = options
        options[.documentType] = NSAttributedString.DocumentType.html
        let string = try NSAttributedString(data: data, options: options, documentAttributes: nil)
        return (string, [.documentType: NSAttributedString.DocumentType.html])
    }

    private static func _deliver(
        _ result: Result<(NSAttributedString, [NSAttributedString.DocumentAttributeKey: Any]), any Error>,
        _ completionHandler: @escaping @Sendable (NSAttributedString?, [NSAttributedString.DocumentAttributeKey: Any]?, (any Error)?) -> Void
    ) {
        nonisolated(unsafe) let result = result
        DispatchQueue.main.async {
            switch result {
            case .success(let (string, attributes)): completionHandler(string, attributes, nil)
            case .failure(let error): completionHandler(nil, nil, error)
            }
        }
    }
}
