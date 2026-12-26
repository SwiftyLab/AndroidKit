import CryptoKit
import PassKit
import UIKit
import zlib

/// Builds an event ticket `.pkpass` file in memory (pass.json, an icon, English strings, the manifest of SHA-1
/// hashes and a placeholder signature), reads it back with `PKPass(data:)`, shows its fields, and hands it to the
/// wallet from an add-to-wallet button.
final class PassKitPassDemoViewController: PassKitColumnViewController, PKAddPassesViewControllerDelegate {
    private let status = UILabel()
    private var pass: PKPass?

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("A ticket built on the device", style: .headline)
        let data = Self.makeTicket(serial: "TICKET-\(Int(Date().timeIntervalSince1970) % 100_000)")
        addLabel("\(data.count) bytes of .pkpass archive", style: .footnote)
        do {
            let pass = try PKPass(data: data)
            self.pass = pass
            let icon = UIImageView(image: pass.icon)
            icon.contentMode = .left
            stack.addArrangedSubview(icon)
            addLabel("\(pass.localizedName) from \(pass.organizationName)")
            addLabel(pass.localizedDescription)
            addLabel("Type \(pass.passTypeIdentifier), serial \(pass.serialNumber)", style: .footnote)
            let fields = ["event", "venue", "seat", "doors", "terms"].map { key in
                "\(key): \(pass.localizedValue(forFieldKey: key).map { "\($0)" } ?? "none")"
            }
            addLabel(fields.joined(separator: "\n"))
            if let range = pass.relevantDates.first?.interval { addLabel("Relevant \(range.start) to \(range.end)", style: .footnote) }
            addLabel("Updates from \(pass.webServiceURL?.absoluteString ?? "nowhere")", style: .footnote)
        } catch {
            addLabel("PKPass(data:) threw \(error). On iOS a pass needs Apple's signature, which this one lacks.")
        }

        addLabel("Wallet", style: .headline)
        addLabel("Library available: \(PKPassLibrary.isPassLibraryAvailable())")
        addLabel("Can add passes: \(PKAddPassesViewController.canAddPasses())")
        addLabel("Background adding: \(PKPassLibrary().authorizationStatus(for: .backgroundAddPasses).rawValue)")
        let button = PKAddPassButton(addPassButtonStyle: .black)
        button.addAction(UIAction { [weak self] _ in self?.addPass() }, for: .touchUpInside)
        stack.addArrangedSubview(button)
        let library = UIButton(type: .system)
        library.setTitle("Add through PKPassLibrary", for: .normal)
        library.addAction(UIAction { [weak self] _ in self?.addThroughLibrary() }, for: .touchUpInside)
        stack.addArrangedSubview(library)
        status.numberOfLines = 0
        status.text = "Tap to hand the ticket to the wallet app."
        stack.addArrangedSubview(status)
    }

    private func addPass() {
        guard let pass, let controller = PKAddPassesViewController(pass: pass) else {
            status.text = "PKAddPassesViewController is nil: nothing on this device takes passes."
            return
        }
        controller.delegate = self
        present(controller, animated: true)
    }

    private func addThroughLibrary() {
        guard let pass else { return }
        Task { @MainActor in
            let result = await PKPassLibrary().addPasses([pass])
            switch result {
            case .didAddPasses: status.text = "Added."
            case .shouldReviewPasses: status.text = "The wallet app shows the ticket to add."
            case .didCancelAddPasses: status.text = "Not added: no wallet app took it."
            @unknown default: status.text = "Status \(result.rawValue)"
            }
        }
    }

    nonisolated func addPassesViewControllerDidFinish(_ controller: PKAddPassesViewController) {
        Task { @MainActor in
            status.text = "Back from the wallet."
            controller.dismiss(animated: true)
        }
    }

    // MARK: Building the file

    static func makeTicket(serial: String) -> Data {
        let start = Date().addingTimeInterval(86_400)
        let iso = ISO8601DateFormatter()
        let json: [String: Any] = [
            "formatVersion": 1,
            "passTypeIdentifier": "pass.com.example.ticket",
            "serialNumber": serial,
            "teamIdentifier": "EXAMPLE123",
            "organizationName": "ORGANIZER",
            "description": "Concert ticket",
            "webServiceURL": "https://example.com/passes",
            "authenticationToken": "abcdefghijklmnop",
            "foregroundColor": "rgb(255, 255, 255)",
            "backgroundColor": "rgb(60, 60, 120)",
            "relevantDates": [["startDate": iso.string(from: start), "endDate": iso.string(from: start.addingTimeInterval(10_800))]],
            "barcodes": [["format": "PKBarcodeFormatQR", "message": serial, "messageEncoding": "iso-8859-1"]],
            "eventTicket": [
                "primaryFields": [["key": "event", "label": "EVENT", "value": "EVENT_NAME"]],
                "secondaryFields": [["key": "venue", "label": "VENUE", "value": "Main Hall"]],
                "auxiliaryFields": [["key": "seat", "label": "SEAT", "value": 42],
                                    ["key": "doors", "label": "DOORS", "value": iso.string(from: start), "timeStyle": "PKDateStyleShort"]],
                "backFields": [["key": "terms", "label": "TERMS", "value": "TERMS_TEXT"]],
            ],
        ]
        let strings = """
        /* English strings of the ticket. */
        "ORGANIZER" = "Example Events";
        "EVENT_NAME" = "Evening Concert";
        "TERMS_TEXT" = "No refunds.\\nDoors close at the start.";
        """
        var files: [(String, Data)] = [
            ("pass.json", (try? JSONSerialization.data(withJSONObject: json)) ?? Data()),
            ("en.lproj/pass.strings", Data(strings.utf8)),
        ]
        if let icon = UIGraphicsImageRenderer(size: CGSize(width: 29, height: 29)).image(actions: { context in
            UIColor.systemIndigo.setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 29, height: 29), cornerRadius: 6).fill()
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: 9, y: 9, width: 11, height: 11)).fill()
            _ = context
        }).pngData() {
            files.append(("icon.png", icon))
        }
        var manifest: [String: String] = [:]
        for (name, data) in files {
            manifest[name] = Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }
        files.append(("manifest.json", (try? JSONSerialization.data(withJSONObject: manifest)) ?? Data()))
        files.append(("signature", Data([0x30, 0x80, 0x00, 0x00])))
        return storedZip(files)
    }

    /// A zip archive with each file stored uncompressed.
    static func storedZip(_ files: [(String, Data)]) -> Data {
        func le(_ value: Int, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } }
        var archive = Data(), directory = Data()
        for (name, data) in files {
            let bytes = [UInt8](data)
            let crc = bytes.withUnsafeBufferPointer { Int(crc32(0, $0.baseAddress, uInt($0.count))) }
            let nameBytes = Array(name.utf8)
            let offset = archive.count
            archive.append(contentsOf: le(0x0403_4B50, 4) + le(20, 2) + le(0, 2) + le(0, 2) + le(0, 4) + le(crc, 4) + le(bytes.count, 4)
                + le(bytes.count, 4) + le(nameBytes.count, 2) + le(0, 2) + nameBytes)
            archive.append(contentsOf: bytes)
            directory.append(contentsOf: le(0x0201_4B50, 4) + le(20, 2) + le(20, 2) + le(0, 2) + le(0, 2) + le(0, 4) + le(crc, 4)
                + le(bytes.count, 4) + le(bytes.count, 4) + le(nameBytes.count, 2) + le(0, 2) + le(0, 2) + le(0, 2) + le(0, 2)
                + le(0, 4) + le(offset, 4) + nameBytes)
        }
        let start = archive.count
        archive.append(directory)
        archive.append(contentsOf: le(0x0605_4B50, 4) + le(0, 2) + le(0, 2) + le(files.count, 2) + le(files.count, 2)
            + le(directory.count, 4) + le(start, 4) + le(0, 2))
        return archive
    }
}
