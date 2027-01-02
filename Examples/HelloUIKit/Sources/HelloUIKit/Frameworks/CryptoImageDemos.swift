import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var cryptoImage: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Hashes and HMAC", subtitle: "SHA-2, SHA-3 and HMAC of what you type, live") {
                CryptoImageHashingViewController()
            },
            FrameworkDemo(title: "Encryption, signatures and key exchange", subtitle: "AES-GCM in place, P-256, X25519, ML-KEM") {
                CryptoImageCipherViewController()
            },
            FrameworkDemo(title: "Secure hardware keys", subtitle: "SecureEnclave keys in the Keystore, LAContext policies") {
                CryptoImageSecureEnclaveViewController()
            },
            FrameworkDemo(title: "Biometric prompt", subtitle: "LAContext's prompt: policies, fallback, invalidate, rights, bound keys") {
                CryptoImageLocalAuthenticationViewController()
            },
            FrameworkDemo(title: "Core Image filters and blend modes", subtitle: "Blur, color controls and 40 blend kernels") {
                CryptoImageFiltersViewController()
            },
            FrameworkDemo(title: "Named filter gallery", subtitle: "Color effects, generators, sharpening, blend modes, gain maps") {
                CryptoImageGalleryViewController()
            },
            FrameworkDemo(title: "QR codes", subtitle: "CIQRCodeGenerator from a message, at each correction level") {
                CryptoImageQRCodeViewController()
            },
            FrameworkDemo(title: "Detectors", subtitle: "CIDetector: QR codes in a turned picture, faces in a photo") {
                CryptoImageDetectorViewController()
            },
            FrameworkDemo(title: "Pixel kernels and render destinations", subtitle: "CIImageProcessorKernel on the CPU, Lab, TIFF") {
                CryptoImageKernelViewController()
            },
        ]
    }
}

/// A scrolling column of sections, for this group's demos.
class CryptoImageStackViewController: UIViewController {
    let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .onDrag
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    func header(_ text: String) {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        stack.addArrangedSubview(label)
    }

    /// A multi-line label in a monospaced font, for hex and results.
    func resultLabel() -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        label.textColor = .secondaryLabel
        stack.addArrangedSubview(label)
        return label
    }

    func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction(title: title) { _ in action() })
        button.contentHorizontalAlignment = .leading
        stack.addArrangedSubview(button)
        return button
    }

    func imageView(height: CGFloat) -> UIImageView {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .secondarySystemGroupedBackground
        imageView.layer.cornerRadius = 8
        imageView.clipsToBounds = true
        imageView.heightAnchor.constraint(equalToConstant: height).isActive = true
        stack.addArrangedSubview(imageView)
        return imageView
    }
}

/// Lowercase hex of some bytes.
func cryptoImageHex<S: Sequence>(_ bytes: S, limit: Int = 64) -> String where S.Element == UInt8 {
    let all = bytes.map { String(format: "%02x", $0) }.joined()
    return all.count > limit ? String(all.prefix(limit)) + "…" : all
}
