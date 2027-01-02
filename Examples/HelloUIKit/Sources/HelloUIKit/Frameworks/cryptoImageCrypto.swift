import CryptoKit
import UIKit

/// Hashes and an HMAC of a text field's contents, recomputed on every change.
final class CryptoImageHashingViewController: CryptoImageStackViewController {
    private let field = UITextField()
    private let keyField = UITextField()
    private var output: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Hashes and HMAC"
        header("Message")
        for (f, text, placeholder) in [(field, "The quick brown fox", "Message"), (keyField, "secret", "HMAC key")] {
            f.text = text
            f.placeholder = placeholder
            f.borderStyle = .roundedRect
            f.autocapitalizationType = .none
            f.addAction(UIAction { [weak self] _ in self?.update() }, for: .editingChanged)
            stack.addArrangedSubview(f)
        }
        header("Digests")
        output = resultLabel()
        update()
    }

    private func update() {
        let message = Array((field.text ?? "").utf8)
        let key = SymmetricKey(data: Array((keyField.text ?? "").utf8))
        var lines = [
            "SHA-256  " + cryptoImageHex(SHA256.hash(data: message)),
            "SHA-384  " + cryptoImageHex(SHA384.hash(data: message)),
            "SHA-512  " + cryptoImageHex(SHA512.hash(data: message)),
            "SHA3-256 " + cryptoImageHex(SHA3_256.hash(data: message)),
            "SHA-1    " + cryptoImageHex(Insecure.SHA1.hash(data: message)),
            "MD5      " + cryptoImageHex(Insecure.MD5.hash(data: message)),
            "HMAC-SHA256 " + cryptoImageHex(HMAC<SHA256>.authenticationCode(for: message, using: key)),
        ]
        if #available(iOS 27, *) {
            // The span-based API gives the same digest without going through Data.
            let viaSpan = SHA256.hash(bytes: message.span.bytes)
            lines.append("SHA-256 over a RawSpan matches: \(viaSpan == SHA256.hash(data: message) ? "yes" : "no")")
        }
        lines.append("\(message.count) bytes hashed")
        output.text = lines.joined(separator: "\n")
    }
}

/// Encrypts, signs and agrees on keys, showing each step's bytes.
final class CryptoImageCipherViewController: CryptoImageStackViewController {
    private let field = UITextField()
    private var sealLabel: UILabel!
    private var signLabel: UILabel!
    private var agreeLabel: UILabel!
    private var kemLabel: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Encryption and keys"
        field.text = "Meet at noon"
        field.borderStyle = .roundedRect
        stack.addArrangedSubview(field)

        header("AES-GCM")
        _ = button("Seal and open with a new 256-bit key") { [weak self] in self?.seal() }
        sealLabel = resultLabel()
        header("P-256 signature")
        _ = button("Sign, verify, and verify a changed message") { [weak self] in self?.sign() }
        signLabel = resultLabel()
        header("Curve25519 key agreement")
        _ = button("Agree on a key between two parties") { [weak self] in self?.agree() }
        agreeLabel = resultLabel()
        header("ML-KEM-768")
        _ = button("Encapsulate to a one-time key") { [weak self] in self?.encapsulate() }
        kemLabel = resultLabel()
        seal(); sign(); agree(); encapsulate()
    }

    private func seal() {
        let message = Array((field.text ?? "").utf8)
        let key = SymmetricKey(size: .bits256)
        do {
            let box = try AES.GCM.seal(message, using: key)
            let opened = try AES.GCM.open(box, using: key)
            var lines = [
                "nonce      " + cryptoImageHex(box.nonce),
                "ciphertext " + cryptoImageHex(box.ciphertext),
                "tag        " + cryptoImageHex(box.tag),
                "opened     \"" + String(decoding: opened, as: UTF8.self) + "\"",
            ]
            if #available(iOS 27, *) {
                // The same, in place: the buffer is encrypted where it is and the tag written out.
                var buffer = message
                var tag = [UInt8](repeating: 0, count: 16)
                let nonce = AES.GCM.Nonce()
                try encryptInPlace(&buffer, tag: &tag, key: key, nonce: nonce)
                let check = try AES.GCM.open(AES.GCM.SealedBox(nonce: nonce, ciphertext: buffer, tag: tag), using: key)
                lines.append("in place   " + cryptoImageHex(buffer) + (Array(check) == message ? " (opens)" : " (fails)"))
            }
            sealLabel.text = lines.joined(separator: "\n")
        } catch {
            sealLabel.text = "Failed: \(error)"
        }
    }

    @available(iOS 27, *)
    private func encryptInPlace(_ buffer: inout [UInt8], tag: inout [UInt8], key: SymmetricKey, nonce: AES.GCM.Nonce) throws {
        var span = buffer.mutableSpan
        var bytes = span.mutableBytes
        try tag.withUnsafeMutableBytes { raw in
            var output = OutputRawSpan(buffer: raw, initializedCount: 0)
            try AES.GCM.seal(inPlace: &bytes, using: key, nonce: nonce, tag: &output)
            _ = output.finalize(for: raw)
        }
    }

    private func sign() {
        let message = Array((field.text ?? "").utf8)
        let key = P256.Signing.PrivateKey()
        do {
            let signature = try key.signature(for: message)
            let valid = key.publicKey.isValidSignature(signature, for: message)
            let tampered = key.publicKey.isValidSignature(signature, for: message + [0x21])
            signLabel.text = [
                "public key " + cryptoImageHex(key.publicKey.compressedRepresentation),
                "signature  " + cryptoImageHex(signature.derRepresentation),
                "valid: \(valid), changed message valid: \(tampered)",
            ].joined(separator: "\n")
        } catch {
            signLabel.text = "Failed: \(error)"
        }
    }

    private func agree() {
        let alice = Curve25519.KeyAgreement.PrivateKey(), bob = Curve25519.KeyAgreement.PrivateKey()
        do {
            let salt = Array("demo salt".utf8)
            let a = try alice.sharedSecretFromKeyAgreement(with: bob.publicKey)
                .hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt, sharedInfo: [], outputByteCount: 32)
            let b = try bob.sharedSecretFromKeyAgreement(with: alice.publicKey)
                .hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt, sharedInfo: [], outputByteCount: 32)
            agreeLabel.text = [
                "Alice's key " + a.withUnsafeBytes { cryptoImageHex($0) },
                "Bob's key   " + b.withUnsafeBytes { cryptoImageHex($0) },
                a == b ? "Both derived the same key." : "The keys differ.",
            ].joined(separator: "\n")
        } catch {
            agreeLabel.text = "Failed: \(error)"
        }
    }

    private func encapsulate() {
        do {
            if #available(iOS 27, *) {
                let key = try MLKEM768.OneTimePrivateKey()
                let result = try key.publicKey.encapsulate()
                // Decapsulating consumes the one-time key: it can't be used again.
                let secret = try key.decapsulate(result.encapsulated)
                kemLabel.text = [
                    "encapsulated \(result.encapsulated.count) bytes",
                    "sender's secret    " + result.sharedSecret.withUnsafeBytes { cryptoImageHex($0) },
                    "recipient's secret " + secret.withUnsafeBytes { cryptoImageHex($0) },
                    secret == result.sharedSecret ? "The secrets match." : "The secrets differ.",
                ].joined(separator: "\n")
            } else {
                kemLabel.text = "One-time keys need iOS 27."
            }
        } catch {
            kemLabel.text = "Failed: \(error)"
        }
    }
}
