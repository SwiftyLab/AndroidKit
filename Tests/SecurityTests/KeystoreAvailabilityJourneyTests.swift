#if os(Android)
import Foundation
import Security
import Testing

@Suite struct KeystoreAvailabilityJourneyTests {
    @Test func standaloneProcessRejectsEmptyStorageBeforeRequiringAnActivity() throws {
        // The command-line test process has no NativeActivity. Never replace an installed VM.
        try #require(AndroidKeystoreCipher.javaVM == nil)
        AndroidKeystoreCipher.javaVM = nil
        let cipher = AndroidKeystoreCipher(alias: "fixture")
        do {
            _ = try cipher.open(Data())
            Issue.record("Empty storage was accepted")
        } catch KeychainStorageError.undecryptable {
            #expect(AndroidKeystoreCipher.javaVM == nil)
        }
    }
}
#endif
