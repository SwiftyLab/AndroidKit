import Foundation
@testable import StoreKit
import Testing

@Suite struct StoreErrorJourneyTests {
    @Test func storeErrorsKeepTheirCodesAndUserInfoAcrossFoundation() {
        let codes: [SKError.Code] = [
            SKError.unknown, SKError.clientInvalid, SKError.paymentCancelled, SKError.paymentInvalid,
            SKError.paymentNotAllowed, SKError.storeProductNotAvailable, SKError.cloudServicePermissionDenied,
            SKError.cloudServiceNetworkConnectionFailed, SKError.cloudServiceRevoked,
            SKError.privacyAcknowledgementRequired, SKError.unauthorizedRequestData, SKError.invalidOfferIdentifier,
            SKError.invalidSignature, SKError.missingOfferParams, SKError.invalidOfferPrice, SKError.overlayCancelled,
            SKError.overlayInvalidConfiguration, SKError.overlayTimeout, SKError.ineligibleForOffer,
            SKError.unsupportedPlatform, SKError.overlayPresentedInBackgroundScene,
            SKError.paymentMethodBindingConfigurationRequired
        ]
        for (number, code) in codes.enumerated() {
            let original = SKError(code, userInfo: [NSLocalizedDescriptionKey: "Unable to complete purchase"])
            let error = original as NSError
            #expect(error.domain == SKErrorDomain && error.code == number)
            #expect(error.localizedDescription == original.localizedDescription)
            #expect(code ~= (original as any Error))
            #expect(!SKError(code).localizedDescription.isEmpty && Set([original, SKError(code)]).count == 1)
        }
    }

    @Test func checkoutFailuresCanBeClassifiedByLegacyClients() {
        let translations: [(Product.PurchaseError, SKError.Code)] = [
            (.invalidQuantity, .paymentInvalid), (.productUnavailable, .storeProductNotAvailable),
            (.purchaseNotAllowed, .paymentNotAllowed), (.ineligibleForOffer, .ineligibleForOffer),
            (.invalidOfferIdentifier, .invalidOfferIdentifier), (.invalidOfferPrice, .invalidOfferPrice),
            (.invalidOfferSignature, .invalidSignature), (.missingOfferParameters, .missingOfferParams)
        ]
        for (error, code) in translations {
            #expect(SKError(error).code == code)
            #expect(error.errorDescription != nil && error.failureReason == error.errorDescription)
        }
        let refund = Transaction.RefundRequestError.ineligible
        #expect(refund.errorDescription == refund.failureReason && refund.recoverySuggestion == nil)
        let verification = VerificationResult<Transaction>.VerificationError.invalidEncoding
        #expect(verification.failureReason == verification.errorDescription && verification.recoverySuggestion != nil)
    }
}
