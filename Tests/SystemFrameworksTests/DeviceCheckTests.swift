import DeviceCheck
import Foundation
import Testing

final class FakeAttest: AppAttestProvider, DeviceCheckProvider, @unchecked Sendable {
    var isSupported: Bool { true }
    func generateToken() async throws -> Data { Data([1, 2, 3]) }
    func generateKey() async throws -> String { "key-1" }
    func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data { Data(keyId.utf8) + clientDataHash }
    func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data {
        throw NSError(domain: DCErrorDomain, code: DCError.invalidKey.rawValue)
    }
}

/// Collects a callback's result.
final class Box<T>: @unchecked Sendable {
    var value: T?
}

@Suite(.serialized) struct DeviceCheckTests {
    @Test func unsupportedByDefault() async {
        #expect(!DCDevice.current.isSupported)
        // Qualified with the module, as apps that also declare a protocol of the same name write it.
        #expect(!DeviceCheck.DCAppAttestService.shared.isSupported)
        do {
            _ = try await DCAppAttestService.shared.generateKey()
            Issue.record("generateKey didn't throw")
        } catch let error as DCError {
            #expect(error.code == .featureUnsupported)
            #expect((error as NSError).domain == DCErrorDomain)
        } catch {
            Issue.record("Not a DCError: \(error)")
        }
    }

    @Test func tokenCallbackGetsTheError() async {
        let box = Box<(Data?, (any Error)?)>()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DCDevice.current.generateToken { data, error in
                box.value = (data, error)
                done.resume()
            }
        }
        #expect(box.value?.0 == nil)
        #expect((box.value?.1 as? DCError)?.code.rawValue == DCError.featureUnsupported.rawValue)
    }

    @Test func nsErrorsInTheDomainCastToDCError() {
        let error: any Error = NSError(domain: DCErrorDomain, code: DCError.serverUnavailable.rawValue, userInfo: nil)
        let cast = error as? DCError
        #expect(cast?.code == .serverUnavailable)
        #expect((NSError(domain: "Other", code: 1) as any Error) as? DCError == nil)
        func kind(_ code: DCError.Code) -> String {
            switch code {
            case .invalidKey: return "key"
            case .serverUnavailable: return "server"
            default: return "other"
            }
        }
        #expect(cast.map { kind($0.code) } == "server")
    }

    @Test func aProviderAnswers() async throws {
        let original = DCAppAttestService.provider
        let originalDevice = DCDevice.provider
        defer {
            DCAppAttestService.provider = original
            DCDevice.provider = originalDevice
        }
        let fake = FakeAttest()
        DCAppAttestService.provider = fake
        DCDevice.provider = fake
        #expect(DCAppAttestService.shared.isSupported)
        let key = try await DCAppAttestService.shared.generateKey()
        #expect(key == "key-1")
        let attestation = try await DCAppAttestService.shared.attestKey(key, clientDataHash: Data([9]))
        #expect(attestation == Data("key-1".utf8) + Data([9]))
        #expect(try await DCDevice.current.generateToken() == Data([1, 2, 3]))
        do {
            _ = try await DCAppAttestService.shared.generateAssertion(key, clientDataHash: Data())
            Issue.record("generateAssertion didn't throw")
        } catch let error as DCError {
            #expect(error.code == .invalidKey)
        }
    }
}
