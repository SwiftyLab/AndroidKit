import Foundation
import MessageUI
import Testing

extension SharedStateTests {
    /// MessageUI's values and typed notification, which don't need the fake mail and SMS apps.
    @MainActor @Suite struct MessageUIValueTests {
        @Test func mailDraftKeepsItsParts() {
            let body = NSAttributedString(string: "See you at noon.")
            let draft = MFMailDraft(subject: "Lunch", body: body, from: "me@example.com", to: ["a@example.com"], cc: ["b@example.com"])
            #expect(draft.subject == "Lunch")
            #expect(draft.body.string == "See you at noon.")
            #expect(draft.from == "me@example.com")
            #expect(draft.to == ["a@example.com"])
            #expect(draft.cc == ["b@example.com"])
            let same = MFMailDraft(subject: "Lunch", body: NSAttributedString(string: "See you at noon."), from: "me@example.com",
                                   to: ["a@example.com"], cc: ["b@example.com"])
            #expect(draft.isEqual(same))
            #expect(draft.hash == same.hash)
            #expect(!draft.isEqual(MFMailDraft(subject: "Dinner", body: body, from: "me@example.com", to: [], cc: [])))
        }

        @Test func deferredActionRawValues() {
            #expect(MFMailComposeControllerDeferredAction(rawValue: 0) == MFMailComposeControllerDeferredAction.none)
            #expect(MFMailComposeControllerDeferredAction.adjustInsertionPoint.rawValue == 1)
            #expect(MFMailComposeControllerDeferredAction.addMissingRecipients.rawValue == 2)
            #expect(MFMailComposeControllerDeferredAction(rawValue: 3) == nil)
        }

        @Test func textAvailabilityMessageConvertsBothWays() {
            let message = MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage(canSendText: true)
            let notification = MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage.makeNotification(message)
            #expect(notification.name == .MFMessageComposeViewControllerTextMessageAvailabilityDidChange)
            #expect((notification.userInfo?[MFMessageComposeViewControllerTextMessageAvailabilityKey] as? NSNumber)?.boolValue == true)
            let back = MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage.makeMessage(
                Notification(name: .MFMessageComposeViewControllerTextMessageAvailabilityDidChange, object: nil,
                             userInfo: [MFMessageComposeViewControllerTextMessageAvailabilityKey: false]))
            #expect(back?.canSendText == false)
            #expect(MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage.makeMessage(
                Notification(name: Notification.Name("other"))) == nil)
            let _: NotificationCenter.BaseMessageIdentifier<MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage> =
                .textMessageAvailabilityDidChange
        }

        @Test func messageComposerHasNoAttachments() {
            let composer = MFMessageComposeViewController()
            #expect(!composer.addAttachmentData(Data([1]), typeIdentifier: "public.png", filename: "a.png"))
            #expect(composer.attachments == nil)
            #expect(MFMessageComposeViewControllerAttachmentURL != MFMessageComposeViewControllerAttachmentAlternateFilename)
        }
    }
}
