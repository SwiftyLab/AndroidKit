import Contacts
import Testing
import UIKitPlatform

extension ContactsStoreTests {
    @Suite struct ContactsAdditionalServiceTests {
        @Test func defaultContainerFallsBackToLocalWithoutAProvider() async {
            await _SharedStateLock.run {
                let provider = ContactsProviderOverride.provider
                let platform = Platforms.current
                ContactsProviderOverride.provider = nil
                Platforms.current = HeadlessPlatform()
                defer {
                    Platforms.current = platform
                    ContactsProviderOverride.provider = provider
                }
                #expect(CNContactStore().defaultContainerIdentifier() == "local")
            }
        }
    }
}
