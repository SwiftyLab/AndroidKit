import Foundation
import Testing
@testable import PassKit

@Suite struct WalletCheckoutJourneyTests {
    @Test func editsPropagateThroughShippingAndMethodUpdates() throws {
        let contact = PKContact()
        contact.emailAddress = "customer@example.org"
        #expect(contact.emailAddress == "customer@example.org")
        let request = PKPaymentRequest()
        request.requiredBillingAddressFields = [.phone, .email]
        request.requiredShippingAddressFields = [.postalAddress]
        #expect(request.requiredBillingAddressFields == [.phone, .email])
        #expect(request.requiredShippingAddressFields == [.postalAddress])
        let capabilities: PKMerchantCapability = [.threeDSecure, .emv, .credit, .debit]
        #expect(capabilities == [.capability3DS, .capabilityEMV, .capabilityCredit, .capabilityDebit])
        #expect(PKShippingContactEditingMode.enabled == .available)
        let total = PKPaymentSummaryItem(label: "Workshop", amount: NSDecimalNumber(string: "12"))
        request.paymentSummaryItems = [total]
        #expect(total.label == "Workshop" && request.paymentSummaryItems.first === total)
        let shipping = PKPaymentRequestShippingContactUpdate(paymentSummaryItems: [total])
        let method = PKPaymentRequestPaymentMethodUpdate(paymentSummaryItems: [total])
        let coupon = PKPaymentRequestCouponCodeUpdate(paymentSummaryItems: [total])
        #expect(coupon.paymentSummaryItems.first === total)
        let error = PKPaymentRequest.paymentShippingAddressInvalidError(withKey: "postalCode", localizedDescription: "Check code")
        shipping.errors = [error]
        method.errors = [PKPaymentError(.billingContactInvalidError)]
        #expect(shipping.errors.first?.localizedDescription == "Check code")
        #expect((method.errors.first as? PKPaymentError)?.code == .billingContactInvalidError)
        #expect(PKPaymentRequestMerchantSessionUpdate().status == .failure)
        let initial = PKPaymentRequestUpdate()
        #expect(initial.paymentSummaryItems.isEmpty && initial.status == .success)
        let from = DateComponents(year: 2030, month: 2, day: 5)
        let until = DateComponents(year: 2030, month: 2, day: 8)
        let window = try #require(PKDateComponentsRange(startDateComponents: from, endDateComponents: until))
        let same = try #require(PKDateComponentsRange(start: from, end: until))
        #expect(Set([window, same]).count == 1)
        let pickup = PKLabeledValue(label: "Pickup", value: "Desk")
        #expect(pickup.label == "Pickup" && pickup.value == "Desk")
    }

    @Test func paymentKeepsMethodAndTransactionDetails() {
        let network = PKPaymentNetwork(rawValue: "Local")
        let paymentMethod = PKPaymentMethod(displayName: "Prepaid", network: network, type: .debit)
        let token = PKPaymentToken(paymentData: Data(), transactionIdentifier: "order-24", paymentMethod: paymentMethod)
        let payment = PKPayment(token: token)
        #expect(paymentMethod.network == network && paymentMethod.paymentPass == nil)
        #expect(token.paymentInstrumentName == "Prepaid" && token.paymentNetwork == "Local")
        #expect(payment.token.transactionIdentifier == "order-24")
        let result = PKPaymentAuthorizationResult()
        #expect(result.status == .success && result.errors.isEmpty)
    }

    @Test func errorsRetainDomainCodeAndContextAcrossBridging() {
        let info = ["draft": "pickup"]
        let payments = [PKPaymentError.unknownError, PKPaymentError.shippingContactInvalidError,
                        PKPaymentError.billingContactInvalidError, PKPaymentError.shippingAddressUnserviceableError,
                        PKPaymentError.couponCodeInvalidError, PKPaymentError.couponCodeExpiredError]
            .map { PKPaymentError($0, userInfo: info) }
        #expect(payments.map(\.errorCode) == [-1, 1, 2, 3, 4, 5])
        #expect(Set(payments + payments).count == 6)
        let passes = [PKPassKitError.unknownError, PKPassKitError.invalidDataError,
                      PKPassKitError.unsupportedVersionError, PKPassKitError.notEntitledError]
            .map { PKPassKitError($0, userInfo: info) }
        #expect(passes.map(\.errorCode) == [-1, 1, 2, 4])
        #expect(Set(passes).count == 4 && PKPassKitError.errorDomain == PKPassKitErrorDomain)
        for error in passes {
            #expect(error.userInfo["draft"] as? String == "pickup")
            #expect(error.errorUserInfo["draft"] as? String == "pickup")
        }
        let disbursements = [PKDisbursementError.unknownError, PKDisbursementError.unsupportedCardError,
                             PKDisbursementError.recipientContactInvalidError].map { PKDisbursementError($0) }
        #expect(Set(disbursements + disbursements).count == 3)
        #expect(PKDisbursementError.unsupportedCardError ~= (disbursements[1] as any Error))
        let identities = [PKIdentityError.unknown, PKIdentityError.notSupported, PKIdentityError.cancelled,
                          PKIdentityError.networkUnavailable, PKIdentityError.noElementsRequested,
                          PKIdentityError.requestAlreadyInProgress, PKIdentityError.invalidNonce,
                          PKIdentityError.invalidElement, PKIdentityError.regionNotSupported]
            .map { PKIdentityError($0, userInfo: info) }
        #expect(identities.map(\.errorCode) == Array(0...8))
        #expect(Set(identities).count == 9 && identities[0].userInfo["draft"] as? String == "pickup")
    }

    @Test func alternativeDocumentsReceiveTheSameRetentionPolicy() {
        let photo = PKIdentityPhotoIDDescriptor()
        let card = PKIdentityNationalIDCardDescriptor()
        let either = PKIdentityAnyOfDescriptor(descriptors: [photo, card])
        let fields: [PKIdentityElement] = [
            .name, .dateOfBirth, .age, .sex, .nationality, .placeOfBirth, .height, .weight,
            .eyeColor, .hairColor, .organDonorStatus, .veteranStatus, .signatureUsualMark, .documentNumber,
            .documentIssueDate, .documentExpirationDate, .issuingAuthority, .drivingPrivileges,
            .documentDHSComplianceStatus, .dhsTemporaryLawfulStatus
        ]
        #expect(Set(fields).count == fields.count)
        let policy = PKIdentityIntentToStore.willNotStore
        either.addElements(fields, intentToStore: policy)
        for descriptor in [either as any PKIdentityDocumentDescriptor, photo, card] {
            #expect(Set(descriptor.elements) == Set(fields))
            for field in fields {
                #expect(descriptor.intentToStore(element: field) == policy)
                #expect(field.copy() as? PKIdentityElement == field)
            }
        }
    }
}

extension PassKitIdentityTests {
    @Test func unavailableIdentityProviderCallbackJourneyTests() async {
        let provider = UnavailableIdentityDocumentProvider()
        let previous = IdentityDocumentProviders.current
        IdentityDocumentProviders.current = provider
        defer { IdentityDocumentProviders.current = previous }
        let controller = PKIdentityAuthorizationController()
        let descriptor = PKIdentityPhotoIDDescriptor()
        descriptor.addElements([.age(atLeast: 21)], intentToStore: .willNotStore)
        let available = await withCheckedContinuation { reply in
            controller.checkCanRequestDocument(descriptor) { reply.resume(returning: $0) }
        }
        #expect(!available)
        let request = PKIdentityRequest()
        request.descriptor = descriptor
        let failure: PKIdentityError.Code? = await withCheckedContinuation { reply in
            controller.requestDocument(request) { document, error in
                reply.resume(returning: document == nil ? (error as? PKIdentityError)?.code : nil)
            }
        }
        #expect(failure == .notSupported)
        controller.cancelRequest()
        provider.cancelRequest()
    }
}
