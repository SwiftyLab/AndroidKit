import Messages
import UIKit

/// Stickers drawn by the app, saved as PNG files and shown in a sticker browser.
final class Small3StickersDemoViewController: MSStickerBrowserViewController {
    private var stickers: [MSSticker] = []
    private var failures: [String] = []

    init() { super.init(stickerSize: .regular) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let colors: [(String, UIColor)] = [("Red", .systemRed), ("Orange", .systemOrange), ("Yellow", .systemYellow),
                                           ("Green", .systemGreen), ("Teal", .systemTeal), ("Blue", .systemBlue),
                                           ("Indigo", .systemIndigo), ("Purple", .systemPurple), ("Pink", .systemPink)]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Stickers")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (index, (name, color)) in colors.enumerated() {
            let url = directory.appendingPathComponent("\(name).png")
            let image = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 120)).image { context in
                color.setFill()
                UIBezierPath(ovalIn: CGRect(x: 6, y: 6, width: 108, height: 108)).fill()
                let text = "\(index + 1)" as NSString
                let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 44), .foregroundColor: UIColor.white]
                let size = text.size(withAttributes: attributes)
                text.draw(at: CGPoint(x: 60 - size.width / 2, y: 60 - size.height / 2), withAttributes: attributes)
            }
            do {
                try image.pngData()?.write(to: url)
                stickers.append(try MSSticker(contentsOfFileURL: url, localizedDescription: "\(name) sticker"))
            } catch {
                failures.append("\(name): \(error.localizedDescription)")
            }
        }
        // A file Messages refuses, to show the error.
        let text = directory.appendingPathComponent("note.txt")
        try? Data("not an image".utf8).write(to: text)
        do {
            _ = try MSSticker(contentsOfFileURL: text, localizedDescription: "Not a sticker")
        } catch {
            let code = (error as NSError).code
            title = "Stickers (a .txt file: error \(code == MSMessageErrorCode.improperFileType.rawValue ? "improperFileType" : String(code)))"
        }
        stickerBrowserView.reloadData()
    }

    override func numberOfStickers(in stickerBrowserView: MSStickerBrowserView) -> Int { stickers.count }

    override func stickerBrowserView(_ stickerBrowserView: MSStickerBrowserView, stickerAt index: Int) -> MSSticker {
        stickers[index]
    }
}

/// Messages' conversation values and critical messaging values.
final class Small3ConversationDemoViewController: Small3StackViewController {
    private let conversation = MSConversation()

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("A conversation exists only inside the Messages app, which Android doesn't have: inserting and sending are unavailable on Android, so this shows the conversation's values.",
                 style: .footnote)
        addLabel("""
            Local participant: \(conversation.localParticipantIdentifier.uuidString.prefix(8))…
            Remote participants: \(conversation.remoteParticipantIdentifiers.count)
            Selected message: \(conversation.selectedMessage == nil ? "none" : "one")
            """, style: .callout)
        let recipient = MSRecipient(phoneNumber: "+15550100")
        let message = MSCriticalMessage(messageText: "Checking in")
        let error = MSCriticalMessagingError.notAuthorized
        addLabel("Critical messaging", style: .headline)
        addLabel("""
            Recipient: \(recipient.phoneNumber), message: \(message.messageText)
            Status raw values: \(MSCriticalMessagingAuthorizationStatus.approved.rawValue) is approved
            \(error.errorDescription ?? ""), code \(error.errorCode)
            """, style: .callout)
    }
}
