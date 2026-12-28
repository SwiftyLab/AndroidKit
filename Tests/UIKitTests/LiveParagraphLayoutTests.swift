import CoreFoundation
import Foundation
import Testing
import UIKit

extension SharedStateTests {
    @Suite struct LiveParagraphLayoutTests {
        private final class Badge: NSTextAttachment {
            override func viewProvider(for parentView: UIView?, location: any NSTextLocation,
                                       textContainer: NSTextContainer?) -> NSTextAttachmentViewProvider? {
                let provider = NSTextAttachmentViewProvider(textAttachment: self, parentView: parentView,
                                                            textLayoutManager: nil, location: location)
                let frame = bounds
                provider.view = MainActor.assumeIsolated { UIView(frame: frame) }
                return provider
            }
        }

        // A live paragraph can invalidate its newly measured lines while the
        // fragment checks their character ranges against the backing store.
        private final class BadgeText: NSMutableAttributedString {
            weak var pending: NSTextLayoutFragment?

            override var length: Int {
                if let fragment = pending, fragment.state == .layoutAvailable {
                    pending = nil
                    fragment.invalidateLayout()
                }
                return super.length
            }
        }

        private final class LiveParagraph: NSTextParagraph {
            let text = BadgeText(string: "Status ")
            override var attributedString: NSAttributedString { text }
        }

        @MainActor @Test func invalidatedAttachmentListRecoversOnTheNextLayout() throws {
            useTestFonts()
            let badge = Badge()
            badge.bounds = CGRect(x: 0, y: 0, width: 18, height: 14)
            let paragraph = LiveParagraph()
            paragraph.text.append(NSAttributedString(attachment: badge))
            let editor = UITextView(frame: CGRect(x: 0, y: 0, width: 260, height: 80))
            editor.attributedText = paragraph.text
            editor.layoutIfNeeded()
            try #require(badge.usesTextAttachmentView)

            let fragment = NSTextLayoutFragment(textElement: paragraph, range: nil)
            paragraph.text.pending = fragment
            #expect(fragment.textAttachmentViewProviders.isEmpty)
            #expect(paragraph.text.pending == nil)
            #expect(fragment.state == .estimatedUsageBounds)
            let provider = try #require(fragment.textAttachmentViewProviders.first)
            #expect(fragment.state == .layoutAvailable)
            #expect(provider.textAttachment === badge)
            #expect(provider.view?.superview === editor)
            editor.text = "Done"
            editor.layoutIfNeeded()
            #expect(fragment.textAttachmentViewProviders.isEmpty)
            #expect(provider.view?.superview == nil)
        }
    }
}
