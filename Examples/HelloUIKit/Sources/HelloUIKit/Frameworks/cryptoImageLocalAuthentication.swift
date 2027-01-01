import CryptoKit
import Foundation
import LocalAuthentication
import Security
import UIKit

/// LocalAuthentication's prompt: checking the policies, evaluating them, dismissing a prompt from the app, a right,
/// and a Secure Enclave key bound to biometrics.
final class CryptoImageLocalAuthenticationViewController: CryptoImageStackViewController {
    private var checkLabel: UILabel!
    private var resultLabel: UILabel!
    private var context: LAContext?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Biometric prompt"
        header("What the device can do")
        _ = button("canEvaluatePolicy") { [weak self] in self?.check() }
        checkLabel = resultLabel()
        header("Evaluate")
        _ = button("Biometrics only (fallback \"Use PIN\")") { [weak self] in
            self?.evaluate(.deviceOwnerAuthenticationWithBiometrics, fallback: "Use PIN")
        }
        _ = button("Biometrics only, no fallback button") { [weak self] in
            self?.evaluate(.deviceOwnerAuthenticationWithBiometrics, fallback: "")
        }
        _ = button("Biometrics or passcode") { [weak self] in self?.evaluate(.deviceOwnerAuthentication, fallback: nil) }
        _ = button("Prompt, then invalidate after 3 seconds") { [weak self] in self?.invalidateInFlight() }
        _ = button("Reuse a biometric unlock of the last 5 minutes") { [weak self] in self?.reuse() }
        _ = button("Authorize an LARight") { [weak self] in self?.authorizeRight() }
        _ = button("Sign with a key that needs biometrics") { [weak self] in self?.signWithBoundKey() }
        resultLabel = resultLabel()
        check()
    }

    private func show(_ text: String) {
        DispatchQueue.main.async { [weak self] in self?.resultLabel.text = text }
    }

    private static func describe(_ error: (any Error)?) -> String {
        guard let error else { return "success" }
        if let error = error as? LAError {
            let names: [LAError.Code: String] = [
                .authenticationFailed: "authenticationFailed", .userCancel: "userCancel", .userFallback: "userFallback",
                .systemCancel: "systemCancel", .passcodeNotSet: "passcodeNotSet", .biometryNotAvailable: "biometryNotAvailable",
                .biometryNotEnrolled: "biometryNotEnrolled", .biometryLockout: "biometryLockout", .appCancel: "appCancel",
                .invalidContext: "invalidContext", .notInteractive: "notInteractive",
            ]
            return "LAError.\(names[error.code] ?? "code") (\(error.code.rawValue))"
        }
        let other = error as NSError
        return "\(other.domain) \(other.code)"
    }

    private func check() {
        let context = LAContext()
        var lines: [String] = []
        for (name, policy) in [("Biometrics", LAPolicy.deviceOwnerAuthenticationWithBiometrics),
                               ("Biometrics or passcode", .deviceOwnerAuthentication)] {
            var error: NSError?
            let can = context.canEvaluatePolicy(policy, error: &error)
            lines.append("\(name): " + (can ? "yes" : "no, " + Self.describe(error.map { LAError(LAError.Code(rawValue: $0.code) ?? .authenticationFailed) })))
        }
        let names: [LABiometryType: String] = [.none: "none", .touchID: "touchID (fingerprint)", .faceID: "faceID (face)", .opticID: "opticID (iris)"]
        lines.append("biometryType: \(names[context.biometryType] ?? "?")")
        let hash = context.domainState.biometry.stateHash
        lines.append("domain state: " + (hash.map { cryptoImageHex($0, limit: 16) } ?? "nil"))
        checkLabel.text = lines.joined(separator: "\n")
    }

    private func evaluate(_ policy: LAPolicy, fallback: String?) {
        let context = LAContext()
        context.localizedFallbackTitle = fallback
        context.localizedCancelTitle = "Not now"
        self.context = context
        show("Waiting for the prompt…")
        context.evaluatePolicy(policy, localizedReason: "Show the demo's secret") { [weak self] success, error in
            let thread = Thread.isMainThread ? "main thread" : "background queue"
            self?.show("\(success ? "Authenticated" : "Not authenticated"): \(Self.describe(error)) (reply on the \(thread))")
        }
    }

    private func invalidateInFlight() {
        let context = LAContext()
        self.context = context
        show("Prompt showing; the app dismisses it in 3 seconds…")
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "This prompt goes away by itself") { [weak self] _, error in
            self?.show("Ended: \(Self.describe(error))")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { context.invalidate() }
    }

    private func reuse() {
        let context = LAContext()
        context.touchIDAuthenticationAllowableReuseDuration = LATouchIDAuthenticationMaximumAllowableReuseDuration
        self.context = context
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Only if not unlocked recently") { [weak self] _, error in
            self?.show("Reuse: \(Self.describe(error))")
        }
    }

    private func authorizeRight() {
        let right = LARight(requirement: .biometry(fallback: .devicePasscode))
        Task { [weak self] in
            do {
                try await right.authorize(localizedReason: "Authorize the demo right")
                self?.show("Right state: \(right.state == .authorized ? "authorized" : "\(right.state.rawValue)")")
            } catch {
                self?.show("Right: \(Self.describe(error))")
            }
        }
    }

    private func signWithBoundKey() {
        guard let control = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                                                            [.privateKeyUsage, .biometryAny], nil) else { return show("No access control") }
        let context = LAContext()
        context.localizedReason = "Sign with the bound key"
        show("Making a key bound to biometrics…")
        // Off the main thread: using the key shows the prompt and waits for it.
        DispatchQueue.global().async { [weak self] in
            do {
                let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: control, authenticationContext: context)
                let message = Data("bound".utf8)
                let signature = try key.signature(for: message)
                self?.show("Signed after the prompt; valid: \(key.publicKey.isValidSignature(signature, for: message))")
            } catch {
                self?.show("Bound key: \(error)")
            }
        }
    }
}
