import Foundation
import MessageUI
@testable import PassKit
import SafariServices
import Testing
import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct MessageComposerAndBrowserErrorTests {
        @MainActor private final class MessageResult: @preconcurrency MFMessageComposeViewControllerDelegate {
            var results: [MessageComposeResult] = []
            func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
                results.append(result)
            }
        }

        @Test func missingServiceFailsOnceWithoutLeavingTheController() {
            let previous = SystemAppServicesOverride.services
            let platform = Platforms.current
            SystemAppServicesOverride.services = nil
            Platforms.current = HeadlessPlatform(fontDirectories: ["build/fonts"])
            defer {
                Platforms.current = platform
                SystemAppServicesOverride.services = previous
            }
            let recorder = MessageResult()
            let message = MFMessageComposeViewController()
            message.messageComposeDelegate = recorder
            message.loadViewIfNeeded()
            message.viewDidAppear(false)
            message.viewDidAppear(false)
            #expect(recorder.results == [.failed])
            let mail = MFMailComposeViewController()
            mail.loadViewIfNeeded()
            mail.viewDidAppear(false)
            #expect(!MFMailComposeViewController.canSendMail())
            #expect(mail.presentingViewController == nil)
        }

        @Test func recipientResetRemovesAllAddressesBeforeTheDraftIsPresented() throws {
            let previous = SystemAppServicesOverride.services
            let fake = FakeSystemApps()
            SystemAppServicesOverride.services = fake
            defer { SystemAppServicesOverride.services = previous }
            let composer = MFMailComposeViewController()
            composer.setSubject("Notes")
            composer.setToRecipients(["draft"])
            composer.setCcRecipients(["archive"])
            composer.setBccRecipients(["review"])
            composer.setToRecipients(nil)
            composer.setCcRecipients(nil)
            composer.setBccRecipients(nil)
            composer.loadViewIfNeeded()
            composer.viewDidAppear(false)
            let draft = try #require(fake.mails.first)
            #expect(draft.to.isEmpty && draft.cc.isEmpty && draft.bcc.isEmpty)
            #expect(draft.subject == "Notes")
            fake.mailDone?()
            composer.viewDidAppear(false)
            #expect(fake.mails.count == 1)
        }

        @Test func availabilityChangesRejectMissingOrInvalidPayloads() {
            typealias Message = MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage
            #expect(Message.makeMessage(Notification(name: Message.name)) == nil)
            let key = MFMessageComposeViewControllerTextMessageAvailabilityKey
            let invalid = Notification(name: Message.name, object: nil, userInfo: [key: "yes"])
            #expect(Message.makeMessage(invalid) == nil)
            let available = Notification(name: Message.name, object: nil, userInfo: [key: NSNumber(value: 2)])
            #expect(Message.makeMessage(available)?.canSendText == true)
        }

        @Test func unknownBrowserErrorsKeepTheOriginalNumbersAcrossDomainSpecificFallbacks() {
            func next(_ domain: String) -> NSError { NSError(domain: domain, code: 803) }
            let browser = SFError(_nsError: next(SFErrorDomain))
            let reading = SSReadingListError(_nsError: next(SSReadingListErrorDomain))
            let session = SFAuthenticationError(_nsError: next(SFAuthenticationErrorDomain))
            #expect(browser.code == .internalError && browser.errorCode == 803)
            #expect(reading.code == .urlSchemeNotAllowed && reading.errorCode == 803)
            #expect(session.code == .canceledLogin && session.errorCode == 803)
        }
    }
}
