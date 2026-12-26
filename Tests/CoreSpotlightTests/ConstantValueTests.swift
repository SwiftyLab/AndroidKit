// Constants keep iOS's values, which apps may store or compare as strings.

import CoreSpotlight
import Foundation
import Testing

@Suite struct ConstantValueTests {
    @Test func mailboxesAndTheActionKeyHaveIOSValues() {
        #expect(CSMailboxInbox == "mailbox.inbox")
        #expect(CSMailboxArchive == "mailbox.archive")
        #expect(CSActionIdentifier == "CoreSpotlightActionIdentifier")
    }
}

extension ConstantValueTests {
    @Test func apiVersionIsTheSDKs() {
        #expect(CoreSpotlightAPIVersion == 40)
    }
}
