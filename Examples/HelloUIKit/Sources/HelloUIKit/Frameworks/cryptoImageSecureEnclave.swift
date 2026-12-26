import CryptoKit
import Foundation
import LocalAuthentication
import UIKit

/// Keys kept in secure hardware, and what the device can authenticate its owner with.
final class CryptoImageSecureEnclaveViewController: CryptoImageStackViewController {
    private var availabilityLabel: UILabel!
    private var signLabel: UILabel!
    private var agreeLabel: UILabel!
    private var authLabel: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Secure hardware keys"
        header("Secure hardware")
        availabilityLabel = resultLabel()
        header("P-256 signing key")
        _ = button("Make a key, sign, and sign again with the restored key") { [weak self] in self?.sign() }
        signLabel = resultLabel()
        header("P-256 key agreement")
        _ = button("Agree on a secret with a software key") { [weak self] in self?.agree() }
        agreeLabel = resultLabel()
        header("LocalAuthentication")
        _ = button("Check the policies") { [weak self] in self?.checkPolicies() }
        authLabel = resultLabel()
        availabilityLabel.text = SecureEnclave.isAvailable
            ? "Keys can be made in secure hardware on this device."
            : "This device has no secure hardware for keys."
        checkPolicies()
    }

    private func sign() {
        guard SecureEnclave.isAvailable else {
            signLabel.text = "Not available on this device."
            return
        }
        let message = Data("Signed in secure hardware".utf8)
        do {
            let key = try SecureEnclave.P256.Signing.PrivateKey()
            let signature = try key.signature(for: message)
            // The key's data is a reference to the key, not the key: it restores the same key on this device.
            let restored = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: key.dataRepresentation)
            let second = try restored.signature(for: message)
            signLabel.text = [
                "public key " + cryptoImageHex(key.publicKey.compressedRepresentation),
                "signature  " + cryptoImageHex(signature.derRepresentation),
                "valid: \(key.publicKey.isValidSignature(signature, for: message))",
                "restored key's signature valid: \(key.publicKey.isValidSignature(second, for: message))",
                "reference \(key.dataRepresentation.count) bytes",
            ].joined(separator: "\n")
        } catch {
            signLabel.text = "Failed: \(error)"
        }
    }

    private func agree() {
        guard SecureEnclave.isAvailable else {
            agreeLabel.text = "Not available on this device."
            return
        }
        do {
            let hardware = try SecureEnclave.P256.KeyAgreement.PrivateKey()
            let software = P256.KeyAgreement.PrivateKey()
            let a = try hardware.sharedSecretFromKeyAgreement(with: software.publicKey)
            let b = try software.sharedSecretFromKeyAgreement(with: hardware.publicKey)
            agreeLabel.text = [
                "hardware side " + a.withUnsafeBytes { cryptoImageHex($0) },
                "software side " + b.withUnsafeBytes { cryptoImageHex($0) },
                a == b ? "Both sides have the same secret." : "The secrets differ.",
            ].joined(separator: "\n")
        } catch {
            agreeLabel.text = "Failed: \(error)"
        }
    }

    private func checkPolicies() {
        let context = LAContext()
        var lines: [String] = []
        for (name, policy) in [("Biometrics", LAPolicy.deviceOwnerAuthenticationWithBiometrics),
                               ("Biometrics or passcode", .deviceOwnerAuthentication)] {
            var error: NSError?
            let can = context.canEvaluatePolicy(policy, error: &error)
            lines.append("\(name): " + (can ? "yes" : "no (\(error.map { "code \($0.code)" } ?? "unknown"))"))
        }
        let biometry: String
        switch context.biometryType {
        case .none: biometry = "none"
        case .touchID: biometry = "fingerprint"
        case .faceID: biometry = "face"
        case .opticID: biometry = "iris"
        }
        lines.append("Biometry: \(biometry)")
        authLabel.text = lines.joined(separator: "\n")
    }
}
