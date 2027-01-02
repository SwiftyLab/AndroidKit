import Foundation
import Security
import Testing
import UIKitPlatform

final class FakeCredentials: CredentialService, @unchecked Sendable {
    var saved: [PasswordCredential] = []
    var saveResult: Result<Void, CredentialServiceError> = .success(())
    var requestResult: Result<PasswordCredential, CredentialServiceError> = .failure(.noCredential)

    func savePassword(_ credential: PasswordCredential, completion: @escaping @Sendable (Result<Void, CredentialServiceError>) -> Void) {
        if case .success = saveResult { saved.append(credential) }
        let result = saveResult
        DispatchQueue.global().async { completion(result) }
    }

    func requestPassword(completion: @escaping @Sendable (Result<PasswordCredential, CredentialServiceError>) -> Void) {
        let result = requestResult
        DispatchQueue.global().async { completion(result) }
    }
}

/// The OSStatus a shared web credential call completed with, 0 for none.
private func added(_ fqdn: String, _ account: String, _ password: String?) async -> Int {
    await withCheckedContinuation { continuation in
        SecAddSharedWebCredential(fqdn as CFString, account as CFString, password as CFString?) { error in
            continuation.resume(returning: error.map { ($0 as Error as NSError).code } ?? 0)
        }
    }
}

private func requested(_ fqdn: String?, _ account: String?) async -> (credentials: [[String: String]], status: Int) {
    await withCheckedContinuation { continuation in
        SecRequestSharedWebCredential(fqdn as CFString?, account as CFString?) { array, error in
            let credentials = ((array as? [[String: Any]]) ?? []).map { $0.compactMapValues { $0 as? String } }
            continuation.resume(returning: (credentials, error.map { ($0 as Error as NSError).code } ?? 0))
        }
    }
}

@Suite(.serialized) struct SharedWebCredentialTests {
    @Test func savingAndRequestingGoThroughThePasswordManager() async {
        let service = FakeCredentials()
        DeviceFeatureServices.credentialsOverride = service
        defer { DeviceFeatureServices.credentialsOverride = nil }

        #expect(await added("example.com", "user@example.com", "secret") == 0)
        #expect(service.saved == [PasswordCredential(account: "user@example.com", password: "secret")])
        #expect(await added("example.com", "user@example.com", nil) == Int(errSecUnimplemented))

        service.requestResult = .success(PasswordCredential(account: "user@example.com", password: "secret"))
        let (credentials, status) = await requested("example.com", nil)
        #expect(status == 0)
        #expect(credentials.count == 1)
        #expect(credentials.first?[kSecAttrServer as String] == "example.com")
        #expect(credentials.first?[kSecAttrAccount as String] == "user@example.com")
        #expect(credentials.first?[kSecSharedPassword as String] == "secret")
        let (unscoped, unscopedStatus) = await requested(nil, "user@example.com")
        #expect(unscopedStatus == 0 && unscoped.first?[kSecAttrServer as String] == "")
        #expect(await requested("example.com", "other@example.com").status == Int(errSecItemNotFound))
    }

    @Test func failuresHaveTheKeychainCodes() async {
        let service = FakeCredentials()
        DeviceFeatureServices.credentialsOverride = service
        defer { DeviceFeatureServices.credentialsOverride = nil }
        service.saveResult = .failure(.canceled)
        #expect(await added("example.com", "a", "b") == Int(errSecUserCanceled))
        service.requestResult = .failure(.noCredential)
        #expect(await requested(nil, nil).status == Int(errSecItemNotFound))
        service.requestResult = .failure(.unavailable)
        #expect(await requested(nil, nil).status == Int(errSecNotAvailable))

        DeviceFeatureServices.credentialsOverride = nil
        #expect(await added("example.com", "a", "b") == Int(errSecNotAvailable))
        #expect(await requested(nil, nil).status == Int(errSecNotAvailable))
    }
}
