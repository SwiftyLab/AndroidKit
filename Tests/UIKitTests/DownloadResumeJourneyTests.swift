import Foundation
import FoundationNetworking
import Testing
import WebKit

@MainActor private final class ResumeObserver: NSObject, WKDownloadDelegate {
    let failures = AsyncStream<(Int, Bool)>.makeStream()

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        failures.continuation.yield(((error as NSError).code, resumeData == nil))
        failures.continuation.finish()
    }
}

extension SharedStateTests {
    @MainActor @Suite struct DownloadResumeJourneyTests {
        @Test func invalidResumeDataReturnsIndependentDownloadsAndReportsTheFailure() async throws {
            let page = WKWebView(frame: .zero)
            let invalid = Data("not a download".utf8)
            let observer = ResumeObserver()
            var callback: WKDownload?
            page.resumeDownload(fromResumeData: invalid) { download in
                download.delegate = observer
                callback = download
            }
            let first = try #require(callback)
            #expect(first.webView === page && !first.isUserInitiated)
            #expect(first.originalRequest == nil)
            var failures = observer.failures.stream.makeAsyncIterator()
            let failure = await failures.next()
            #expect(failure?.0 == URLError.cannotDecodeContentData.rawValue && failure?.1 == true)
            #expect(first.delegate === observer)
            let second = await page.resumeDownload(fromResumeData: invalid)
            #expect(second !== first && second.webView === page)
            #expect(second.originalRequest == nil && !second.isUserInitiated)
        }
    }
}
