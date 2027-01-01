import DeviceCheck
import Foundation
import Testing
import UIKitPlatform

/// DCDevice's tokens on Google's Play Integrity API.
@Suite struct PlayIntegrityTests {
    private func provider(_ play: FakePlayLibraries?, cloudProject: Int64? = nil) -> PlayIntegrityDeviceCheckProvider {
        PlayIntegrityDeviceCheckProvider(libraries: { play }, cloudProjectNumber: { cloudProject })
    }

    @Test func aTokenIsPlaysIntegrityTokenForAFreshNonce() async throws {
        let play = FakePlayLibraries(available: ["Integrity"])
        play.answer("Integrity", "token", with: .succeeded(["token": "eyJhbGciOiJBMjU2S1cifQ.a.b.c.d"]))
        let device = provider(play, cloudProject: 123_456_789_012)
        #expect(device.isSupported)
        let first = try await device.generateToken()
        _ = try await device.generateToken()
        #expect(String(decoding: first, as: UTF8.self) == "eyJhbGciOiJBMjU2S1cifQ.a.b.c.d")
        let nonces = play.calls.compactMap { $0.arguments["nonce"]?.string }
        #expect(nonces.count == 2 && nonces[0] != nonces[1])
        // Web-safe base64 without padding, in Play Integrity's 16 to 500 characters.
        for nonce in nonces {
            #expect((16...500).contains(nonce.count))
            #expect(nonce.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        }
        #expect(play.calls.first?.arguments["cloudProjectNumber"] == .number(123_456_789_012))
    }

    @Test func withoutACloudProjectNoneIsSent() async throws {
        let play = FakePlayLibraries(available: ["Integrity"])
        play.answer("Integrity", "token", with: .succeeded(["token": "t"]))
        _ = try await provider(play).generateToken()
        #expect(play.calls.first?.arguments["cloudProjectNumber"] == nil)
    }

    @Test func playsErrorsBecomeDeviceCheckErrors() async {
        let play = FakePlayLibraries(available: ["Integrity"])
        let device = provider(play)
        for (code, expected) in [(-3, DCError.Code.serverUnavailable), (-12, .serverUnavailable), (-2, .featureUnsupported),
                                 (-100, .unknownSystemFailure)] {
            play.answer("Integrity", "token", with: .failed(code: code, message: "Play said \(code)"))
            do {
                _ = try await device.generateToken()
                Issue.record("code \(code) gave a token")
            } catch let error as DCError {
                #expect(error.code == expected, "code \(code)")
            } catch {
                Issue.record("not a DCError: \(error)")
            }
        }
    }

    @Test func withoutTheIntegrityLibraryItsUnsupported() async {
        for device in [provider(FakePlayLibraries(available: [])), provider(nil)] {
            #expect(!device.isSupported)
            await #expect(throws: DCError(.featureUnsupported)) { try await device.generateToken() }
        }
    }
}
