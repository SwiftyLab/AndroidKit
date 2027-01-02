// Shared web credentials, on the platform's password manager: on Android 14 and later `CredentialManager`'s
// password credentials (UIKitPlatform's `CredentialService`), which show the system's sheet over the app.
import Foundation
import UIKitPlatform

/// Asks the user to save a password for `account` in the system's password manager. Android keeps passwords per
/// app, not per website, so `fqdn` isn't stored. A nil password, which deletes the credential on iOS, completes
/// with `errSecUnimplemented`: apps can't delete passwords from Android's password manager. Without one (before
/// Android 14, or no provider set up) the completion gets `errSecNotAvailable`; when the user dismisses the sheet,
/// `errSecUserCanceled`. The completion is called on a background queue.
public func SecAddSharedWebCredential(_ fqdn: CFString, _ account: CFString, _ password: CFString?,
                                      _ completionHandler: @escaping (CFError?) -> Void) {
    let complete = SharedWebCredentialCompletion(completionHandler)
    guard let password else {
        return complete.later(secError(errSecUnimplemented, "Android's password manager can't delete a password."))
    }
    guard !account.isEmpty else { return complete.later(secError(errSecParam, "The account is empty.")) }
    guard let service = DeviceFeatureServices.credentials else {
        return complete.later(secError(errSecNotAvailable, "The device has no password manager the app can use."))
    }
    service.savePassword(PasswordCredential(account: account, password: password)) { outcome in
        switch outcome {
        case .success: complete.now(nil)
        case .failure(let error): complete.now(sharedWebCredentialError(error))
        }
    }
}

/// Asks the user to pick one of the app's saved passwords. The array has one dictionary with `kSecAttrServer` (the
/// `fqdn` asked for, or an empty string), `kSecAttrAccount` and `kSecSharedPassword`. With an `account`, a password
/// the user picks for another account completes with `errSecItemNotFound`, as does having none. Without a password
/// manager the completion gets `errSecNotAvailable`; when the user dismisses the sheet, `errSecUserCanceled`.
public func SecRequestSharedWebCredential(_ fqdn: CFString?, _ account: CFString?,
                                          _ completionHandler: @escaping (CFArray?, CFError?) -> Void) {
    let complete = SharedWebCredentialRequestCompletion(completionHandler)
    guard let service = DeviceFeatureServices.credentials else {
        return complete.later(nil, secError(errSecNotAvailable, "The device has no password manager the app can use."))
    }
    service.requestPassword { outcome in
        switch outcome {
        case .success(let credential):
            if let account, !account.isEmpty, credential.account != account {
                return complete.now(nil, secError(errSecItemNotFound, "No password was found for the account."))
            }
            let entry: [String: Any] = [
                kSecAttrServer: fqdn ?? "",
                kSecAttrAccount: credential.account,
                kSecSharedPassword: credential.password,
            ]
            complete.now([entry], nil)
        case .failure(let error):
            complete.now(nil, sharedWebCredentialError(error))
        }
    }
}

func sharedWebCredentialError(_ error: CredentialServiceError) -> CFError {
    switch error {
    case .unavailable: secError(errSecNotAvailable, "The device has no password manager the app can use.")
    case .canceled: secError(errSecUserCanceled, "Canceled by the user.")
    case .noCredential: secError(errSecItemNotFound, "No password was found.")
    case .failed(let message): secError(errSecInternalComponent, message)
    }
}

/// A completion handler the service calls from another thread.
private struct SharedWebCredentialCompletion: @unchecked Sendable {
    let handler: (CFError?) -> Void
    init(_ handler: @escaping (CFError?) -> Void) { self.handler = handler }
    func now(_ error: CFError?) { handler(error) }
    func later(_ error: CFError?) { DispatchQueue.global().async { handler(error) } }
}

private struct SharedWebCredentialRequestCompletion: @unchecked Sendable {
    let handler: (CFArray?, CFError?) -> Void
    init(_ handler: @escaping (CFArray?, CFError?) -> Void) { self.handler = handler }
    func now(_ array: CFArray?, _ error: CFError?) { handler(array, error) }
    func later(_ array: CFArray?, _ error: CFError?) { DispatchQueue.global().async { handler(array, error) } }
}
