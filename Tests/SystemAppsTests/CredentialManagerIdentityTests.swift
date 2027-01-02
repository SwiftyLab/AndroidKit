import Foundation
import PassKit
import Testing
import UIKitPlatform

/// Identity documents from Credential Manager: PassKit's requests as the Digital Credentials API's, and its answers.
@Suite struct CredentialManagerIdentityTests {
    static func license() -> PKIdentityDriversLicenseDescriptor {
        let license = PKIdentityDriversLicenseDescriptor()
        license.addElements([.givenName, .age(atLeast: 21)], intentToStore: .willNotStore)
        license.addElements([.documentDHSComplianceStatus], intentToStore: .mayStore(days: 30))
        return license
    }

    static func request(_ descriptor: any PKIdentityDocumentDescriptor, nonce: Data? = Data([0xfb, 0xff, 0x01])) -> PKIdentityRequest {
        let request = PKIdentityRequest()
        request.descriptor = descriptor
        request.nonce = nonce
        return request
    }

    /// The request JSON the bridge was asked to show.
    static func sent(_ play: FakePlayLibraries) throws -> PlayJSON {
        let call = try #require(play.calls.first { $0.operation == "request" })
        return try #require(call.arguments["request"]?.string.flatMap(PlayJSON.init(text:)))
    }

    @Test func aLicenseIsAskedForAsAnMDL() async throws {
        let play = FakePlayLibraries(available: ["Credentials"])
        let response = #"{"protocol":"openid4vp-v1-unsigned","data":{"vp_token":{"document0":["o2d2ZXJzaW9u"]}}}"#
        play.answer("Credentials", "request", with: .succeeded(["response": .string(response)]))
        let provider = CredentialManagerIdentityProvider(libraries: { play })
        #expect(await provider.canRequestDocument(Self.license()))
        let document = try await provider.requestDocument(Self.request(Self.license()))
        #expect(document.encryptedData == Data(response.utf8))

        let request = try Self.sent(play)["requests"]?.array?.first
        #expect(request?["protocol"] == "openid4vp-v1-unsigned")
        let data = try #require(request?["data"])
        #expect(data["response_mode"] == "dc_api" && data["nonce"] == "-_8B")
        let credential = try #require(data["dcql_query"]?["credentials"]?.array?.first)
        #expect(credential["format"] == "mso_mdoc" && credential["meta"]?["doctype_value"] == "org.iso.18013.5.1.mDL")
        #expect(credential["claims"] == [
            ["path": ["org.iso.18013.5.1", "given_name"], "intent_to_retain": false],
            ["path": ["org.iso.18013.5.1", "age_over_21"], "intent_to_retain": false],
            ["path": ["org.iso.18013.5.1.aamva", "DHS_compliance"], "intent_to_retain": true],
        ])
    }

    @Test func anyOfSeveralDocumentsIsOneChoice() async throws {
        let play = FakePlayLibraries(available: ["Credentials"])
        play.answer("Credentials", "request", with: .succeeded(["response": "{}"]))
        let either = PKIdentityAnyOfDescriptor(descriptors: [PKIdentityDriversLicenseDescriptor(), PKIdentityNationalIDCardDescriptor()])
        either.addElements([.familyName], intentToStore: .willNotStore)
        _ = try await CredentialManagerIdentityProvider(libraries: { play }).requestDocument(Self.request(either))
        let query = try #require(try Self.sent(play)["requests"]?.array?.first?["data"]?["dcql_query"])
        #expect(query["credentials"]?.array?.compactMap { $0["meta"]?["doctype_value"]?.string }
            == ["org.iso.18013.5.1.mDL", "eu.europa.ec.eudi.pid.1"])
        #expect(query["credential_sets"] == [["options": [["document0"], ["document1"]]]])
    }

    @Test func requestsEndAsCredentialManagerEndsThem() async throws {
        let play = FakePlayLibraries(available: ["Credentials"])
        let provider = CredentialManagerIdentityProvider(libraries: { play })
        play.answer("Credentials", "request", with: .cancelled)
        await #expect(throws: PKIdentityError(.cancelled)) { try await provider.requestDocument(Self.request(Self.license())) }
        play.answer("Credentials", "request", with: .failed(code: 1, message: "no document"))
        // No wallet app has such a document.
        do {
            _ = try await provider.requestDocument(Self.request(Self.license()))
            Issue.record("a document came without a wallet that has one")
        } catch let error as PKIdentityError {
            #expect(error.code == .notSupported)
        }
        await #expect(throws: PKIdentityError(.invalidNonce)) { try await provider.requestDocument(Self.request(Self.license(), nonce: nil)) }
        play.answer("Credentials", "cancel", with: .succeeded([:]))
        provider.cancelRequest()
        #expect(play.calls.last?.operation == "cancel")
    }

    @Test func withoutCredentialManagerNothingCanBeRequested() async throws {
        let provider = CredentialManagerIdentityProvider(libraries: { FakePlayLibraries(available: []) })
        #expect(await provider.canRequestDocument(Self.license()) == false)
        await #expect(throws: PKIdentityError(.notSupported)) { try await provider.requestDocument(Self.request(Self.license())) }
    }

    @Test func theDefaultIsCredentialManager() {
        #expect(IdentityDocumentProviders.current is CredentialManagerIdentityProvider)
    }
}
