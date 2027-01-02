import UIKit

/// A finished email: its sender, subject, body and recipients.
open class MFMailDraft: NSObject {
    /// The address it's from, if one was chosen.
    open private(set) var from: String?
    open private(set) var subject: String
    open private(set) var body: NSAttributedString
    open private(set) var to: [String]
    open private(set) var cc: [String]

    public init(subject: String, body: NSAttributedString, from: String, to: [String], cc: [String]) {
        self.subject = subject
        self.body = body
        self.from = from
        self.to = to
        self.cc = cc
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? MFMailDraft else { return false }
        return from == other.from && subject == other.subject && body.isEqual(to: other.body) && to == other.to && cc == other.cc
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(from)
        hasher.combine(subject)
        hasher.combine(body.string)
        hasher.combine(to)
        hasher.combine(cc)
        return hasher.finalize()
    }
}

/// What the mail composer does with content an app inserts later.
public enum MFMailComposeControllerDeferredAction: Int, Sendable {
    case none = 0
    case adjustInsertionPoint = 1
    case addMissingRecipients = 2
}
