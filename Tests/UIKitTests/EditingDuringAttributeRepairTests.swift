import CoreFoundation
import Foundation
import Testing
import UIKit

extension SharedStateTests {
    @Suite struct EditingDuringAttributeRepairTests {
        // Text storage can apply a pending edit when the editor asks for
        // its current length. The requested caret range may then be stale.
        private final class DeferredDeletion: NSMutableAttributedString {
            var readsUntilEdit = 0

            override var length: Int {
                let count = super.length
                guard readsUntilEdit > 0 else { return count }
                readsUntilEdit -= 1
                if readsUntilEdit == 0 {
                    deleteCharacters(in: NSRange(location: 0, length: count))
                }
                return count
            }
        }

        @Test func deletingTheLastParagraphDuringCaretRepairLeavesEmptyStorage() {
            let text = DeferredDeletion(string: "Draft")
            // Measure the intersection, then clear the text when validating the range.
            text.readsUntilEdit = 2
            text.fixAttributes(in: NSRange(location: 5, length: 0))
            #expect(text.readsUntilEdit == 0)
            #expect(text.string.isEmpty)
            text.append(NSAttributedString(string: "Next"))
            text.fixAttributes(in: NSRange(location: 0, length: text.length))
            #expect(text.string == "Next")
        }
    }
}
