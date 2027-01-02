// Constants keep iOS's values, which apps may store or compare as strings.

import Foundation
import Security
import Testing

@Suite struct SecurityConstantValueTests {
    @Test func importOptionsHaveIOSValues() {
        #expect(kSecImportToMemoryOnly as String == "memory")
    }
}
