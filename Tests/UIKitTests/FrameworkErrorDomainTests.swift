import Foundation
@testable import PassKit
import SafariServices
import Testing

@Suite struct FrameworkErrorDomainTests {
    private func verify<E: CustomNSError & _ObjectiveCBridgeable>(_ error: E, fallback: E) throws
    where E._ObjectiveCType == NSError {
        let original = error._bridgeToObjectiveC()
        #expect(original.domain == E.errorDomain && original.code == error.errorCode)
        var result: E?
        E._forceBridgeFromObjectiveC(original, result: &result)
        #expect(result?.errorUserInfo["step"] as? Int == 4)
        let wrong = NSError(domain: "sample.invalid", code: original.code)
        #expect(!E._conditionallyBridgeFromObjectiveC(wrong, result: &result))
        #expect(result == nil)
        #expect(E._conditionallyBridgeFromObjectiveC(original, result: &result))
        let restored = try #require(result)
        #expect(restored.errorCode == error.errorCode)
        #expect(E._unconditionallyBridgeFromObjectiveC(original).errorUserInfo["step"] as? Int == 4)
        #expect(E._unconditionallyBridgeFromObjectiveC(nil).errorCode == fallback.errorCode)
        #expect(E._unconditionallyBridgeFromObjectiveC(wrong).errorCode == fallback.errorCode)
    }

    @Test func paymentAndPassErrorsKeepTheirDomainsAcrossFoundationCallbacks() throws {
        let details = ["step": 4]
        try verify(PKPaymentError(.couponCodeExpiredError, userInfo: details), fallback: .init(.unknownError))
        try verify(PKPassKitError(.invalidDataError, userInfo: details), fallback: .init(.unknownError))
        try verify(PKDisbursementError(.recipientContactInvalidError, userInfo: details), fallback: .init(.unknownError))
        let unknown = NSError(domain: PKIdentityErrorDomain, code: 3000, userInfo: details)
        let identity = PKIdentityError(_nsError: unknown)
        #expect(identity.code == .unknown && identity.errorCode == 3000)
        #expect(identity.errorUserInfo["step"] as? Int == 4)
        let metadata = PKIdentityDocumentMetadata(credentialIdentifier: "card", sharingInstanceIdentifier: "share",
                                                 cardTemplateIdentifier: "basic", cardConfigurationIdentifier: "local",
                                                 issuingCountryCode: "CA")
        metadata.serverEnvironmentIdentifier = "preview"
        #expect(metadata.issuingCountryCode == "CA" && metadata.sharingInstanceIdentifier == "share")
        #expect(metadata.serverEnvironmentIdentifier == "preview" && metadata.credentialIdentifier == "card")
    }

    @Test func browserErrorsWithTheSameRawCodeRemainDistinct() throws {
        let details = ["step": 4]
        try verify(SFError(.noExtensionFound, userInfo: details), fallback: .init(.internalError))
        try verify(SSReadingListError(.urlSchemeNotAllowed, userInfo: details), fallback: .init(.urlSchemeNotAllowed))
        try verify(SFAuthenticationError(.canceledLogin, userInfo: details), fallback: .init(.canceledLogin))
    }
}
