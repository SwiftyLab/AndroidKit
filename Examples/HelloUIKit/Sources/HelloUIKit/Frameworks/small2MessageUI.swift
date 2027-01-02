import MessageUI
import UIKit

/// Composes an email (with a text attachment) or a text message in the device's mail or SMS app, and shows how the
/// composer ended.
final class Small2MessageUIViewController: Small2StackViewController, MFMailComposeViewControllerDelegate,
    MFMessageComposeViewControllerDelegate {
    private var recipient: UITextField!
    private var subject: UITextField!
    private var body: UITextField!
    private var phone: UITextField!
    private var attach = UISwitch()
    private var status: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("Email", style: .headline)
        addLabel("Can send mail: \(MFMailComposeViewController.canSendMail())", style: .footnote, color: .secondaryLabel)
        recipient = addField("To", text: "friend@example.com")
        subject = addField("Subject", text: "Hello from the demo")
        body = addField("Body", text: "This message was composed with MFMailComposeViewController.")
        let attachRow = UIStackView(arrangedSubviews: [UILabel(), attach])
        (attachRow.arrangedSubviews[0] as? UILabel)?.text = "Attach notes.txt"
        stack.addArrangedSubview(attachRow)
        addButton("Compose email") { [weak self] in self?.composeMail() }
        addSeparator()

        addLabel("Text message", style: .headline)
        addLabel("Can send text: \(MFMessageComposeViewController.canSendText()), subjects: "
            + "\(MFMessageComposeViewController.canSendSubject()), attachments: \(MFMessageComposeViewController.canSendAttachments())",
            style: .footnote, color: .secondaryLabel)
        phone = addField("Phone number", text: "5550100")
        addButton("Compose text") { [weak self] in self?.composeText() }
        addSeparator()
        status = addLabel("Nothing composed yet.", color: .secondaryLabel)
    }

    private func composeMail() {
        guard MFMailComposeViewController.canSendMail() else {
            status.text = "No mail app can compose here."
            return
        }
        let composer = MFMailComposeViewController()
        composer.mailComposeDelegate = self
        composer.setToRecipients([recipient.text ?? ""])
        composer.setSubject(subject.text ?? "")
        composer.setMessageBody(body.text ?? "", isHTML: false)
        if attach.isOn {
            composer.addAttachmentData(Data("Notes written on \(Date())".utf8), mimeType: "text/plain", fileName: "notes.txt")
        }
        present(composer, animated: true)
    }

    private func composeText() {
        guard MFMessageComposeViewController.canSendText() else {
            status.text = "No SMS app can compose here."
            return
        }
        let composer = MFMessageComposeViewController()
        composer.messageComposeDelegate = self
        composer.recipients = [phone.text ?? ""]
        composer.body = body.text
        present(composer, animated: true)
    }

    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: (any Error)?) {
        let names: [MFMailComposeResult: String] = [.cancelled: "cancelled", .saved: "saved", .sent: "sent", .failed: "failed"]
        status.text = "Mail composer ended: \(names[result] ?? "unknown")" + (error.map { " (\($0.localizedDescription))" } ?? "")
        controller.dismiss(animated: true)
    }

    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        let names: [MessageComposeResult: String] = [.cancelled: "cancelled", .sent: "sent", .failed: "failed"]
        status.text = "Message composer ended: \(names[result] ?? "unknown")"
        controller.dismiss(animated: true)
    }
}
