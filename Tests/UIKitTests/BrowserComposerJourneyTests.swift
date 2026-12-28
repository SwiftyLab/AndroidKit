import Foundation
import MessageUI
import SafariServices
import Testing
import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct BrowserComposerJourneyTests {
        private final class DefaultDelegate: NSObject, SFSafariViewControllerDelegate {}

        @Test func defaultBrowserDelegateAddsNoShareActions() throws {
            let page = try #require(URL(string: "https://example.org/guide"))
            let browser = SFSafariViewController(url: page, entersReaderIfAvailable: true)
            let delegate = DefaultDelegate()
            browser.delegate = delegate
            #expect(browser.configuration.entersReaderIfAvailable)
            delegate.safariViewController(browser, initialLoadDidRedirectTo: page)
            delegate.safariViewController(browser, didCompleteInitialLoad: true)
            #expect(delegate.safariViewController(browser, activityItemsFor: page, title: "Guide").isEmpty)
            #expect(delegate.safariViewController(browser, excludedActivityTypesFor: page, title: nil).isEmpty)
            delegate.safariViewControllerWillOpenInBrowser(browser)
            delegate.safariViewControllerDidFinish(browser)
            #expect(browser.delegate === delegate)
        }

        @Test func composeControllersAcceptAnEmptyArchiveButBrowserRequiresAURL() throws {
            let data = try NSKeyedArchiver.archivedData(withRootObject: "draft", requiringSecureCoding: true)
            let decoder = try NSKeyedUnarchiver(forReadingFrom: data)
            defer { decoder.finishDecoding() }
            #expect(MFMailComposeViewController(coder: decoder) != nil)
            #expect(MFMessageComposeViewController(coder: decoder) != nil)
            #expect(SFSafariViewController(coder: decoder) == nil)
            #expect(!MFMessageComposeViewController.canSendSubject())
            #expect(!MFMessageComposeViewController.isSupportedAttachmentUTI("public.png"))
            #expect(MFMailComposeError.errorDomain == MFMailComposeErrorDomain)
            #expect(MFMailComposeError(MFMailComposeError.saveFailed).code.rawValue == 0)
            #expect(MFMailComposeError(MFMailComposeError.sendFailed).code.rawValue == 1)
        }

        @Test func browserErrorBridgesPreserveDetailsAndIdentity() {
            let info = [SFExtensionMessageKey: "Retry"]
            let codes = [SFError.noExtensionFound, SFError.noAttachmentFound, SFError.loadingInterrupted,
                         SFError.internalError, SFError.missingEntitlement, SFError.maximumAttemptsExceeded]
            let errors = codes.map { SFError($0, userInfo: info) }
            #expect(errors.map(\.errorCode) == Array(1...6))
            #expect(Set(errors).count == codes.count)
            for error in errors {
                #expect(error.errorUserInfo[SFExtensionMessageKey] as? String == "Retry")
                #expect(error == SFError(_nsError: error._nsError))
            }
            let reading = SSReadingListError(SSReadingListError.urlSchemeNotAllowed, userInfo: info)
            let auth = SFAuthenticationError(SFAuthenticationError.canceledLogin, userInfo: info)
            #expect(SSReadingListError.errorDomain == SSReadingListErrorDomain)
            #expect(SFAuthenticationError.errorDomain == SFAuthenticationErrorDomain)
            #expect(reading.code == .urlSchemeNotAllowed)
            #expect(auth.code == .canceledLogin)
            #expect(auth.errorCode == 1)
            #expect(reading.userInfo[SFExtensionMessageKey] as? String == "Retry")
            #expect(auth.userInfo[SFExtensionMessageKey] as? String == "Retry")
            #expect(reading.errorUserInfo[SFExtensionMessageKey] as? String == "Retry")
            #expect(auth.errorUserInfo[SFExtensionMessageKey] as? String == "Retry")
            #expect(Set([reading, SSReadingListError(_nsError: reading._nsError)]).count == 1)
            #expect(Set([auth, SFAuthenticationError(_nsError: auth._nsError)]).count == 1)
            #expect(SSReadingListError.urlSchemeNotAllowed ~= (reading as any Error))
            #expect(SFAuthenticationError.canceledLogin ~= (auth as any Error))
            #expect(!(SFAuthenticationError.canceledLogin ~= (reading as any Error)))
        }
    }
}
