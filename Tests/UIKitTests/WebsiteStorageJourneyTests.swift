import Foundation
import FoundationNetworking
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

private final class WebsiteObserver: NSObject, WKHTTPCookieStoreObserver {}

extension SharedStateTests {
@MainActor @Suite struct WebsiteStorageJourneyTests {
    @Test func aBulkUpdateAndSelectiveRemovalKeepOtherSitesIntact() async throws {
        let data = WKWebsiteDataStore.default()
        let store = data.httpCookieStore
        let initial: WKHTTPCookieStore.CookiePolicy = await withCheckedContinuation { done in
            store.getCookiePolicy { done.resume(returning: $0) }
        }
        let observer = WebsiteObserver()
        store.add(observer)
        defer { store.remove(observer) }
        let domain = UUID().uuidString.lowercased() + ".example.org"
        let a = "a." + domain
        let b = "b." + domain
        let url = try #require(URL(string: "https://\(a)/receipt"))
        let first = try #require(HTTPCookie(properties: [.name: "section", .value: "one", .domain: a, .path: "/"]))
        let second = try #require(HTTPCookie(properties: [.name: "section", .value: "two", .domain: b, .path: "/"]))
        await store.setCookiePolicy(.allow)
        await store.setCookies([first, second])
        let matching: [String] = await withCheckedContinuation { done in
            store.getCookies(for: url) { values in
                done.resume(returning: values.filter { $0.name == "section" }.map(\.value))
            }
        }
        #expect(matching == ["one"])
        let all: [String] = await withCheckedContinuation { done in
            store.getAllCookies { values in
                done.resume(returning: values.filter { $0.domain.hasSuffix(domain) }.map(\.value).sorted())
            }
        }
        #expect(all == ["one", "two"])
        let records = await data.dataRecords(ofTypes: [WKWebsiteDataTypeCookies])
        let one = records.filter { $0.displayName == a }
        let two = records.filter { $0.displayName == b }
        #expect(one.count == 1 && two.count == 1)
        await data.removeData(ofTypes: [WKWebsiteDataTypeCookies], for: one)
        let remaining = await store.allCookies().filter { $0.domain.hasSuffix(domain) }
        #expect(remaining.map(\.value) == ["two"])
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            data.removeData(ofTypes: [WKWebsiteDataTypeCookies], for: two) { done.resume() }
        }
        let final = await store.allCookies().filter { $0.domain.hasSuffix(domain) }
        #expect(final.isEmpty)
        await store.setCookiePolicy(initial)
    }

    @Test func htmlFromDataFileAndLocalRequestProducesEquivalentAttributedContent() async throws {
        let input = Data("Receipt <b>17</b> &amp; <i>18</i>".utf8)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).html")
        try input.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let url = try #require(URL(string: "data:text/html;base64,\(input.base64EncodedString())"))
        let request = URLRequest(url: url)
        let fromBytes: String? = await withCheckedContinuation { done in
            NSAttributedString.loadFromHTML(data: input) { value, _, _ in done.resume(returning: value?.string) }
        }
        let fromFile: String? = await withCheckedContinuation { done in
            NSAttributedString.loadFromHTML(fileURL: file) { value, _, _ in done.resume(returning: value?.string) }
        }
        let fromRequest: String? = await withCheckedContinuation { done in
            NSAttributedString.loadFromHTML(request: request) { value, _, _ in done.resume(returning: value?.string) }
        }
        let (body, metadata) = try await NSAttributedString.fromHTML(request: request)
        #expect(body.string == "Receipt 17 & 18")
        #expect(metadata[.documentType] as? NSAttributedString.DocumentType == .html)
        #expect(fromBytes == body.string && fromFile == body.string && fromRequest == body.string)
        let missing = file.appendingPathExtension("missing")
        let failed: Bool = await withCheckedContinuation { done in
            NSAttributedString.loadFromHTML(fileURL: missing) { value, _, error in
                done.resume(returning: value == nil && error != nil)
            }
        }
        #expect(failed)
    }
}
}
