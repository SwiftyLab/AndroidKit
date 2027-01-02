import CryptoKit
import Foundation
import Testing

@Suite struct SpanAdditionalServiceTests {
    private func output(count: Int, write: (inout OutputRawSpan) throws -> Void) rethrows -> [UInt8] {
        try withUnsafeTemporaryAllocation(byteCount: count, alignment: 1) { storage in
            var bytes = OutputRawSpan(buffer: storage, initializedCount: 0)
            try write(&bytes)
            let used = bytes.finalize(for: storage)
            return Array(storage.prefix(used))
        }
    }

    @Test func omittedSaltAndInfoMatchEmptyDataAcrossOutputSizes() {
        let input = SymmetricKey(size: .bits256)
        for count in [16, 32, 48] {
            let result = output(count: count) {
                HKDF<SHA256>.deriveKey(inputKeyMaterial: input, output: &$0)
            }
            let reference = HKDF<SHA256>.deriveKey(inputKeyMaterial: input, salt: Data(), info: Data(), outputByteCount: count)
            #expect(result.count == count)
            #expect(SymmetricKey(data: result) == reference)
        }
    }

    @Test func inPlaceAndBoxedMessagesInteroperateWithoutAssociatedData() throws {
        let key = SymmetricKey(size: .bits256)
        let nonce = AES.GCM.Nonce()
        let message = Data("Reading room reservation".utf8)
        var payload = Array(message)
        let tag: [UInt8]
        do {
            var span = payload.mutableSpan
            var bytes = span.mutableBytes
            tag = try output(count: 16) {
                try AES.GCM.seal(inPlace: &bytes, using: key, nonce: nonce, tag: &$0)
            }
        }
        #expect(tag.count == 16 && payload.count == message.count)
        let boxed = try AES.GCM.SealedBox(nonce: nonce, ciphertext: payload, tag: tag)
        #expect(try AES.GCM.open(boxed, using: key) == message)

        let reply = try AES.GCM.seal(Data("Confirmed".utf8), using: key)
        var response = Array(reply.ciphertext)
        let replyTag = Array(reply.tag)
        do {
            var span = response.mutableSpan
            var bytes = span.mutableBytes
            try AES.GCM.open(inPlace: &bytes, using: key, nonce: reply.nonce, tag: replyTag.span.bytes)
        }
        #expect(String(decoding: response, as: UTF8.self) == "Confirmed")
    }
}
