import Compression
import Foundation
import UIKit

/// Compresses the text the user types with the buffer calls and with the streaming filters, and checks that each
/// round trip gives the text back.
final class Small2CompressionViewController: Small2StackViewController {
    private let input = UITextView()
    private let algorithms: [(String, Algorithm)] = [("zlib", .zlib), ("LZFSE", .lzfse), ("LZ4", .lz4), ("LZMA", .lzma)]
    private let picker = UISegmentedControl(items: ["zlib", "LZFSE", "LZ4", "LZMA"])
    private var output: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("Text to compress (repeat it to see the ratio grow):", style: .footnote, color: .secondaryLabel)
        input.text = String(repeating: "The quick brown fox jumps over the lazy dog. ", count: 20)
        input.font = .preferredFont(forTextStyle: .body)
        input.layer.borderColor = UIColor.separator.cgColor
        input.layer.borderWidth = 1
        input.heightAnchor.constraint(equalToConstant: 120).isActive = true
        stack.addArrangedSubview(input)
        picker.selectedSegmentIndex = 0
        stack.addArrangedSubview(picker)
        addButton("Compress with the buffer calls") { [weak self] in self?.bufferRoundTrip() }
        addButton("Compress with OutputFilter, read back with InputFilter") { [weak self] in self?.filterRoundTrip() }
        addButton("Double the text") { [weak self] in
            guard let self else { return }
            input.text = (input.text ?? "") + (input.text ?? "")
        }
        output = addLabel("Pick an algorithm and compress.", color: .secondaryLabel)
    }

    private var algorithm: (name: String, value: Algorithm) {
        let entry = algorithms[max(picker.selectedSegmentIndex, 0)]
        return (entry.0, entry.1)
    }

    private func bufferRoundTrip() {
        let source = Array((input.text ?? "").utf8)
        guard !source.isEmpty else { return }
        var compressed = [UInt8](repeating: 0, count: source.count + 1024)
        let size = compression_encode_buffer(&compressed, compressed.count, source, source.count, nil, algorithm.value.rawValue)
        guard size > 0 else {
            output.text = "\(algorithm.name): the buffer call returned 0 (this algorithm isn't available here)."
            return
        }
        var decoded = [UInt8](repeating: 0, count: source.count)
        let decodedSize = compression_decode_buffer(&decoded, decoded.count, compressed, size, nil, algorithm.value.rawValue)
        let matches = decodedSize == source.count && decoded == source
        output.text = "\(algorithm.name) buffer: \(source.count) bytes → \(size) bytes (\(percent(size, source.count))).\n"
            + "First bytes: \(hex(compressed.prefix(12)))\nRound trip: \(matches ? "identical" : "different")"
    }

    private func filterRoundTrip() {
        let source = Data((input.text ?? "").utf8)
        do {
            var compressed = Data()
            var chunks = 0
            let writer = try OutputFilter(.compress, using: algorithm.value, bufferCapacity: 256) { chunk in
                if let chunk {
                    compressed.append(chunk)
                    chunks += 1
                }
            }
            // Feed it in pieces, as a stream would arrive.
            var offset = 0
            while offset < source.count {
                let end = min(offset + 100, source.count)
                try writer.write(source[offset..<end])
                offset = end
            }
            try writer.finalize()

            var remaining = compressed
            let reader = try InputFilter<Data>(.decompress, using: algorithm.value, bufferCapacity: 64) { count in
                let piece = remaining.prefix(count)
                remaining.removeFirst(piece.count)
                return piece.isEmpty ? nil : Data(piece)
            }
            var restored = Data()
            while let piece = try reader.readData(ofLength: 500) { restored.append(piece) }
            output.text = "\(algorithm.name) filters: \(source.count) bytes → \(compressed.count) bytes in \(chunks) chunks "
                + "(\(percent(compressed.count, source.count))).\nRound trip: \(restored == source ? "identical" : "different")"
        } catch {
            output.text = "\(algorithm.name) filters: \(error)"
        }
    }

    private func percent(_ part: Int, _ whole: Int) -> String {
        "\(Int((Double(part) / Double(max(whole, 1)) * 100).rounded()))% of the original"
    }

    private func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    }
}
