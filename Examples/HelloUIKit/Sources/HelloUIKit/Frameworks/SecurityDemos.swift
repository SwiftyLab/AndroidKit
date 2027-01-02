import Foundation
import Security
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var security: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Keychain passwords", subtitle: "SecItemAdd, SecItemCopyMatching, SecItemUpdate, SecItemDelete") {
                KeychainPasswordDemoViewController()
            },
            FrameworkDemo(title: "Keys and signatures", subtitle: "SecKeyCreateRandomKey, signing, encryption, key exchange") {
                KeyDemoViewController()
            },
            FrameworkDemo(title: "Certificates and trust", subtitle: "SecCertificate, SecPolicy, SecTrustEvaluateWithError") {
                TrustDemoViewController()
            },
            FrameworkDemo(title: "Shared web credentials", subtitle: "SecAddSharedWebCredential and SecRequestSharedWebCredential") {
                SharedWebCredentialDemoViewController()
            },
        ]
    }
}

// MARK: Shared layout

/// A scrolling column of controls with a monospaced output area at the bottom.
@MainActor
private class SecurityDemoViewController: UIViewController {
    let stack = UIStackView()
    let output = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        output.numberOfLines = 0
        output.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        output.textColor = .secondaryLabel
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
        buildControls()
        stack.addArrangedSubview(output)
    }

    func buildControls() {}

    func field(_ placeholder: String, _ text: String) -> UITextField {
        let field = UITextField()
        field.placeholder = placeholder
        field.text = text
        field.borderStyle = .roundedRect
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        return field
    }

    func buttons(_ items: [(String, () -> Void)]) -> UIStackView {
        let row = UIStackView(arrangedSubviews: items.map { title, action in
            UIButton(type: .system, primaryAction: UIAction(title: title) { _ in action() })
        })
        row.distribution = .fillEqually
        row.spacing = 8
        return row
    }

    func caption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .footnote)
        return label
    }

    func show(_ lines: [String]) { output.text = lines.joined(separator: "\n") }

    static func describe(_ status: OSStatus) -> String {
        let message = SecCopyErrorMessageString(status, nil).map { String($0) } ?? ""
        return "OSStatus \(status) \(message)"
    }

    static func hex(_ data: Data, limit: Int = 24) -> String {
        let shown = data.prefix(limit).map { byte -> String in
            let digits = String(byte, radix: 16)
            return digits.count == 1 ? "0" + digits : digits
        }.joined()
        return data.count > limit ? shown + "… (\(data.count) bytes)" : shown
    }

    static func errorText(_ error: Unmanaged<CFError>?) -> String {
        guard let error = error?.takeRetainedValue() else { return "unknown error" }
        return "\(error.code): \(error.localizedDescription)"
    }

    static func milliseconds(since start: Date) -> String {
        "\(Int(Date().timeIntervalSince(start) * 1000)) ms"
    }
}

// MARK: Keychain passwords

/// Saves, reads, changes and deletes a generic password, showing each call's result code.
private final class KeychainPasswordDemoViewController: SecurityDemoViewController {
    private lazy var service = field("Service", "hellouikit.demo")
    private lazy var account = field("Account", "demo-user")
    private lazy var secret = field("Password", "correct horse battery staple")

    override func buildControls() {
        stack.addArrangedSubview(caption("A generic password, kept encrypted in the keychain. Save it, then load it "
            + "back, change it or delete it."))
        [service, account, secret].forEach(stack.addArrangedSubview)
        stack.addArrangedSubview(buttons([("Save", save), ("Load", load), ("Update", update), ("Delete", delete)]))
        load()
    }

    private var identity: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service.text ?? "",
            kSecAttrAccount as String: account.text ?? "",
        ]
    }

    private func save() {
        var attributes = identity
        attributes[kSecValueData as String] = Data((secret.text ?? "").utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        attributes[kSecAttrLabel as String] = "HelloUIKit demo"
        show(["SecItemAdd → " + Self.describe(SecItemAdd(attributes as CFDictionary, nil))])
    }

    private func load() {
        var query = identity
        query[kSecReturnData as String] = true
        query[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        var lines = ["SecItemCopyMatching → " + Self.describe(status)]
        if let item = result as? [String: Any] {
            if let data = item[kSecValueData as String] as? Data {
                lines.append("password: " + String(decoding: data, as: UTF8.self))
            }
            if let created = item[kSecAttrCreationDate as String] as? Date { lines.append("created: \(created)") }
            if let modified = item[kSecAttrModificationDate as String] as? Date { lines.append("modified: \(modified)") }
            if let level = item[kSecAttrAccessible as String] as? String { lines.append("accessible: \(level)") }
        }
        var all: CFTypeRef?
        let everything: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnAttributes as String: true,
        ]
        if SecItemCopyMatching(everything as CFDictionary, &all) == errSecSuccess, let items = all as? [[String: Any]] {
            lines.append("generic passwords stored: \(items.count)")
        }
        show(lines)
    }

    private func update() {
        let changes = [kSecValueData as String: Data((secret.text ?? "").utf8)]
        show(["SecItemUpdate → " + Self.describe(SecItemUpdate(identity as CFDictionary, changes as CFDictionary))])
    }

    private func delete() {
        show(["SecItemDelete → " + Self.describe(SecItemDelete(identity as CFDictionary))])
    }
}

// MARK: Keys

/// Makes a key, signs and verifies a message, encrypts and decrypts it, and agrees on a secret with a second key.
private final class KeyDemoViewController: SecurityDemoViewController {
    private let kind = UISegmentedControl(items: ["EC P-256", "RSA 2048", "Secure hardware"])
    private lazy var message = field("Message", "Hello from the keychain demo")
    private var key: SecKey?

    override func buildControls() {
        stack.addArrangedSubview(caption("Make a private key, then sign the message and check the signature, encrypt "
            + "the message to the public key and decrypt it, or derive a shared secret with a second key. Secure "
            + "hardware makes a P-256 key whose private part can't be exported."))
        kind.selectedSegmentIndex = 0
        stack.addArrangedSubview(kind)
        stack.addArrangedSubview(message)
        stack.addArrangedSubview(buttons([("Make key", makeKey), ("Sign", sign)]))
        stack.addArrangedSubview(buttons([("Encrypt", encrypt), ("Key exchange", exchange)]))
        show(["No key yet."])
    }

    private var isRSA: Bool { kind.selectedSegmentIndex == 1 }

    private func makeKey() {
        var parameters: [String: Any] = [
            kSecAttrKeyType as String: isRSA ? kSecAttrKeyTypeRSA : kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits as String: isRSA ? 2048 : 256,
        ]
        if kind.selectedSegmentIndex == 2 { parameters[kSecAttrTokenID as String] = kSecAttrTokenIDSecureEnclave }
        var error: Unmanaged<CFError>?
        let started = Date()
        guard let made = SecKeyCreateRandomKey(parameters as CFDictionary, &error) else {
            key = nil
            show(["SecKeyCreateRandomKey failed: " + Self.errorText(error)])
            return
        }
        key = made
        var lines = ["made in " + Self.milliseconds(since: started)]
        if let attributes = SecKeyCopyAttributes(made) as? [String: Any] {
            lines.append("size: \(attributes[kSecAttrKeySizeInBits as String] ?? "?") bits")
            if let label = attributes[kSecAttrApplicationLabel as String] as? Data { lines.append("label: " + Self.hex(label)) }
        }
        if let publicKey = SecKeyCopyPublicKey(made), let data = SecKeyCopyExternalRepresentation(publicKey, nil) as Data? {
            lines.append("public key: " + Self.hex(data))
        }
        lines.append(SecKeyCopyExternalRepresentation(made, nil) == nil ? "private key: can't be exported" : "private key: exportable")
        show(lines)
    }

    private var signing: SecKeyAlgorithm { isRSA ? .rsaSignatureMessagePSSSHA256 : .ecdsaSignatureMessageX962SHA256 }

    private func sign() {
        guard let key else { return show(["Make a key first."]) }
        let data = Data((message.text ?? "").utf8) as CFData
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(key, signing, data, &error), let publicKey = SecKeyCopyPublicKey(key) else {
            return show(["SecKeyCreateSignature failed: " + Self.errorText(error)])
        }
        let valid = SecKeyVerifySignature(publicKey, signing, data, signature, nil)
        let altered = Data(((message.text ?? "") + "!").utf8) as CFData
        let alteredValid = SecKeyVerifySignature(publicKey, signing, altered, signature, nil)
        show([
            "algorithm: " + signing.rawValue,
            "signature: " + Self.hex(signature as Data),
            "verifies: \(valid)",
            "verifies an altered message: \(alteredValid)",
        ])
    }

    private func encrypt() {
        guard let key, let publicKey = SecKeyCopyPublicKey(key) else { return show(["Make a key first."]) }
        let algorithm: SecKeyAlgorithm = isRSA ? .rsaEncryptionOAEPSHA256 : .eciesEncryptionStandardVariableIVX963SHA256AESGCM
        guard SecKeyIsAlgorithmSupported(key, .decrypt, algorithm) else {
            return show(["\(algorithm.rawValue) isn't supported for this key."])
        }
        var error: Unmanaged<CFError>?
        guard let ciphertext = SecKeyCreateEncryptedData(publicKey, algorithm, Data((message.text ?? "").utf8) as CFData, &error) else {
            return show(["SecKeyCreateEncryptedData failed: " + Self.errorText(error)])
        }
        let plaintext = SecKeyCreateDecryptedData(key, algorithm, ciphertext, &error)
        show([
            "algorithm: " + algorithm.rawValue,
            "ciphertext: " + Self.hex(ciphertext as Data),
            "decrypted: " + (plaintext.map { String(decoding: $0 as Data, as: UTF8.self) } ?? Self.errorText(error)),
        ])
    }

    private func exchange() {
        guard let key, !isRSA else { return show(["Make an EC key first."]) }
        let other = SecKeyCreateRandomKey([
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits as String: 256,
        ] as CFDictionary, nil)
        guard let other, let otherPublic = SecKeyCopyPublicKey(other), let ownPublic = SecKeyCopyPublicKey(key) else { return }
        let parameters = [SecKeyKeyExchangeParameter.requestedSize.rawValue: 32] as CFDictionary
        var error: Unmanaged<CFError>?
        let mine = SecKeyCopyKeyExchangeResult(key, .ecdhKeyExchangeStandardX963SHA256, otherPublic, parameters, &error)
        let theirs = SecKeyCopyKeyExchangeResult(other, .ecdhKeyExchangeStandardX963SHA256, ownPublic, parameters, nil)
        guard let mine else { return show(["SecKeyCopyKeyExchangeResult failed: " + Self.errorText(error)]) }
        show([
            "this key's secret: " + Self.hex(mine as Data),
            "the other key's:   " + Self.hex((theirs as Data?) ?? Data()),
            "the same: \((mine as Data) == (theirs as Data?))",
        ])
    }
}

// MARK: Certificates and trust

/// Reads a sample certificate chain and evaluates it for a host name, with or without trusting its root.
private final class TrustDemoViewController: SecurityDemoViewController {
    private lazy var host = field("Host name", "www.example.test")
    private let trustRoot = UISwitch()

    private lazy var certificates: [SecCertificate] = [SampleChain.leaf, SampleChain.intermediate, SampleChain.root].compactMap {
        Data(base64Encoded: $0).flatMap { SecCertificateCreateWithData(nil, $0 as CFData) }
    }

    override func buildControls() {
        stack.addArrangedSubview(caption("A sample chain: a leaf for www.example.test and *.api.example.test, its "
            + "intermediate, and their root. Evaluate it for a host name, with the root as a custom anchor or not."))
        stack.addArrangedSubview(host)
        trustRoot.isOn = true
        let row = UIStackView(arrangedSubviews: [caption("Trust the sample root"), trustRoot])
        row.spacing = 8
        stack.addArrangedSubview(row)
        stack.addArrangedSubview(buttons([("Show certificates", showCertificates), ("Evaluate", evaluate), ("TLS options", tlsOptions)]))
        showCertificates()
    }

    /// TLS options for the host, set through the sec_protocol calls and read back.
    private func tlsOptions() {
        let options = _SecProtocolOptions()
        sec_protocol_options_set_tls_server_name(options, host.text ?? "")
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv13)
        sec_protocol_options_add_tls_application_protocol(options, "h2")
        sec_protocol_options_add_tls_application_protocol(options, "http/1.1")
        sec_protocol_options_append_tls_ciphersuite(options, .CHACHA20_POLY1305_SHA256)
        let session = _SecProtocolMetadata(protocolVersion: options.minVersion, ciphersuite: .CHACHA20_POLY1305_SHA256,
                                           negotiatedProtocol: options.applicationProtocols.first, serverName: options.serverName,
                                           peerCertificates: certificates)
        var chain = 0
        _ = sec_protocol_metadata_access_peer_certificate_chain(session) { _ in chain += 1 }
        show([
            "server name: \(options.serverName ?? "none")",
            "versions: \(String(options.minVersion.rawValue, radix: 16)) to \(String(options.maxVersion.rawValue, radix: 16))",
            "ALPN: " + options.applicationProtocols.joined(separator: ", "),
            "a session over them negotiates \(sec_protocol_metadata_get_negotiated_protocol(session).map { String(cString: $0) } ?? "nothing")"
                + " with \(chain) peer certificates",
        ])
    }

    private func showCertificates() {
        var lines: [String] = []
        for certificate in certificates {
            lines.append(SecCertificateCopySubjectSummary(certificate).map { String($0) } ?? "?")
            if let serial = SecCertificateCopySerialNumberData(certificate, nil) { lines.append("  serial: " + Self.hex(serial as Data)) }
            if let end = SecCertificateCopyNotValidAfterDate(certificate) as Date? { lines.append("  valid until: \(end)") }
            if let key = SecCertificateCopyKey(certificate), let attributes = SecKeyCopyAttributes(key) as? [String: Any] {
                let type = (attributes[kSecAttrKeyType as String] as? String) == (kSecAttrKeyTypeRSA as String) ? "RSA" : "EC"
                lines.append("  key: \(type) \(attributes[kSecAttrKeySizeInBits as String] ?? "?") bits")
            }
            var emails: CFArray?
            if SecCertificateCopyEmailAddresses(certificate, &emails) == errSecSuccess, let list = emails as? [String], !list.isEmpty {
                lines.append("  email: " + list.joined(separator: ", "))
            }
        }
        show(lines)
    }

    private func evaluate() {
        guard certificates.count == 3 else { return show(["The sample certificates didn't load."]) }
        let name = host.text ?? ""
        let policy = SecPolicyCreateSSL(true, name.isEmpty ? nil : name as CFString)
        var trust: SecTrust?
        let status = SecTrustCreateWithCertificates(Array(certificates.prefix(2)) as CFArray, policy, &trust)
        guard status == errSecSuccess, let trust else { return show(["SecTrustCreateWithCertificates → " + Self.describe(status)]) }
        if trustRoot.isOn { _ = SecTrustSetAnchorCertificates(trust, [certificates[2]] as CFArray) }
        var error: CFError?
        let started = Date()
        let trusted = SecTrustEvaluateWithError(trust, &error)
        var lines = ["trusted: \(trusted ? "yes" : "no") (" + Self.milliseconds(since: started) + ")"]
        if let error { lines.append("error \(error.code): \(error.localizedDescription)") }
        if let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate] {
            lines.append("chain: " + chain.compactMap { SecCertificateCopySubjectSummary($0).map { String($0) } }.joined(separator: " → "))
        }
        show(lines)
    }
}

/// A sample chain made for this demo (DER, base64): an EC root, an RSA intermediate and an EC leaf.
private enum SampleChain {
    static let root = "MIIBqDCCAU2gAwIBAgIBATAKBggqhkjOPQQDAjA6MR0wGwYDVQQDDBRBbmRyb2lkS2l0IFRlc3QgUm9vdDEZMBcGA1UECgwQQW5kcm9pZEtpdCBUZXN0czAgFw0yNjEyMjQxMDU5NDFaGA8yMTI2MTEzMDEwNTk0MVowOjEdMBsGA1UEAwwUQW5kcm9pZEtpdCBUZXN0IFJvb3QxGTAXBgNVBAoMEEFuZHJvaWRLaXQgVGVzdHMwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAARAKNGrD4qJjyfLtMTfGRL4gV11rCA53RQVJzdYDjUel9PlHgJAGEwRUuoeW2Xaba66wx4PPQvwVtWsz+jOGlvXo0IwQDAPBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQEAwIBBjAdBgNVHQ4EFgQUx0KiEHl1teZO6181775tlFK4ITMwCgYIKoZIzj0EAwIDSQAwRgIhAIpajuTTOqT+GFn1tz/BS6lI4eR92J1wK+CtrDdgonmqAiEAxf26HWF7ew35rXx5rVw83aOifC5a2+VMbH/5AuSRyoQ="
    static let intermediate = "MIICnjCCAkSgAwIBAgIBAjAKBggqhkjOPQQDAjA6MR0wGwYDVQQDDBRBbmRyb2lkS2l0IFRlc3QgUm9vdDEZMBcGA1UECgwQQW5kcm9pZEtpdCBUZXN0czAgFw0yNjEyMjQxMDU5NDFaGA8yMTI1MDcxODEwNTk0MVowQjElMCMGA1UEAwwcQW5kcm9pZEtpdCBUZXN0IEludGVybWVkaWF0ZTEZMBcGA1UECgwQQW5kcm9pZEtpdCBUZXN0czCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBALs7Ue0lpP5OAg9zXM1VI+JpjcRnjRHiLAjTvDo6Guf4FgacSNWYLmcgrixR3Ce5fMIGtj3L0mJn91YRlldYdYUBOSRHE1kyRs8BDnv6PIw2v8mS1yHn7B5BKPYsO6orxfE0OASixWQoxb5B1p4anDqwjqUdq68KWufRLJR6RG8Yg31T2euXPh6kSGtTaRIkn/iJ+QAQ342qs8Kp7a8x8TnP8FRfOVnPf+pUC3FG0HpoYqP1lCZJpQHcd/7/XrkmBSMWPNbH9QD8k2Ys/z67S8L1Q4xR0CY5iltC9/NdJFCl9kufzsWrG3ky0XMx2CukSux9ssBG34Ke8D6FlOxr/D0CAwEAAaNmMGQwEgYDVR0TAQH/BAgwBgEB/wIBADAOBgNVHQ8BAf8EBAMCAQYwHQYDVR0OBBYEFNn5JQScIji8JUZ+SaPdZ5Ps1/UgMB8GA1UdIwQYMBaAFMdCohB5dbXmTutfNe++bZRSuCEzMAoGCCqGSM49BAMCA0gAMEUCIC5HZyLZo5DuHUvIqCOqxcdtmdVhgeuzUDO684ImZ8QZAiEA6W45lfjHJ0TypC1cagAiC70rGgDNO9oag+on6ARnTYE="
    static let leaf = "MIIC7TCCAdWgAwIBAgIFAQIDBAUwDQYJKoZIhvcNAQELBQAwQjElMCMGA1UEAwwcQW5kcm9pZEtpdCBUZXN0IEludGVybWVkaWF0ZTEZMBcGA1UECgwQQW5kcm9pZEtpdCBUZXN0czAeFw0yNjEyMjQxMDU5NDFaFw0zNjEyMjExMDU5NDFaMDYxGTAXBgNVBAMMEHd3dy5leGFtcGxlLnRlc3QxGTAXBgNVBAoMEEFuZHJvaWRLaXQgVGVzdHMwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAATBhvPUiOcFzYQl+4XTEIZMVdUB9xnIac5LfSYvgSVKOFT7HX6nyZgwToSxsCNNnzrHX8aLRs/NbHLjZDcgPIFao4HAMIG9MAkGA1UdEwQCMAAwDgYDVR0PAQH/BAQDAgeAMBMGA1UdJQQMMAoGCCsGAQUFBwMBMEsGA1UdEQREMEKCEHd3dy5leGFtcGxlLnRlc3SCEiouYXBpLmV4YW1wbGUudGVzdIcEfwAAAYEUc29tZW9uZUBleGFtcGxlLnRlc3QwHQYDVR0OBBYEFBQWilgG5eQ2jSf4ySDz6g7ynvgfMB8GA1UdIwQYMBaAFNn5JQScIji8JUZ+SaPdZ5Ps1/UgMA0GCSqGSIb3DQEBCwUAA4IBAQANpDs7NPJa1cJ4EGFC3ji4R4wzjY0OWLHpn6FJEwyMIAMcLGN4IHvROOmoPzS4winhT3Uv+BUzvZ6i76VVcROx7REEV6ZIXz4snj7xQ9TItqJKdhUDcSZeoCz3pIjgEiB7WNgy5PbJyrCK8R4wn/Yxe3nqMQAL5O59lYUihD0Gi/amisjYw1LHDe1hdvHjIitgt2HUKLn3qaQG5QhltuOEYQ0/eS8xEF8sHnI8hhYaEEy3SYEwnwZRXGnEiH318Do1gPcX68QdKhrwbfSWjdwkcxMRUbkd33D6DQbETaLMMh7vGcJLbiZ3qhEF2KniKn1iZphvUUHMiLPiJ/TTcbUe"
}

// MARK: Shared web credentials

/// Saving a password to, and picking one from, the system's password manager (on Android 14 and later,
/// Credential Manager's sheet).
private final class SharedWebCredentialDemoViewController: SecurityDemoViewController {
    private lazy var domain = field("Website", "example.com")
    private lazy var account = field("Account", "demo-user")
    private lazy var password = field("Password", SecCreateSharedWebCredentialPassword().map { String($0) } ?? "")

    override func buildControls() {
        stack.addArrangedSubview(caption("Save the password to the password manager, or ask for one the app saved. Android keeps "
            + "passwords per app, not per website, and needs Android 14 and a password manager set up."))
        [domain, account, password].forEach(stack.addArrangedSubview)
        stack.addArrangedSubview(buttons([("Suggest", suggest), ("Save", save), ("Request", request)]))
    }

    private func suggest() {
        password.text = SecCreateSharedWebCredentialPassword().map { String($0) }
    }

    private func save() {
        show(["Saving…"])
        SecAddSharedWebCredential((domain.text ?? "") as CFString, (account.text ?? "") as CFString, (password.text ?? "") as CFString) { error in
            let line = error.map { "SecAddSharedWebCredential → " + Self.describe(OSStatus(($0 as Error as NSError).code)) }
                ?? "SecAddSharedWebCredential → saved"
            DispatchQueue.main.async { [weak self] in self?.show([line]) }
        }
    }

    private func request() {
        show(["Asking…"])
        SecRequestSharedWebCredential((domain.text ?? "") as CFString, nil) { credentials, error in
            var lines: [String] = []
            if let error {
                lines.append("SecRequestSharedWebCredential → " + Self.describe(OSStatus((error as Error as NSError).code)))
            }
            for entry in (credentials as? [[String: Any]]) ?? [] {
                let account = entry[kSecAttrAccount as String] as? String ?? "?"
                let secret = entry[kSecSharedPassword as String] as? String ?? ""
                lines.append("\(account): \(String(repeating: "•", count: secret.count))")
            }
            DispatchQueue.main.async { [weak self] in self?.show(lines) }
        }
    }
}
