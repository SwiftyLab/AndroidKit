import Foundation
import PassKit
import Testing
import UIKit
import UIKitPlatform

private final class DefaultPaymentHandler: PKPaymentAuthorizationControllerDelegate,
                                           PKPaymentAuthorizationViewControllerDelegate,
                                           PKAddPassesViewControllerDelegate {
    var finishes = 0
    @MainActor func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {
        finishes += 1
    }
    func paymentAuthorizationViewControllerDidFinish(_ controller: PKPaymentAuthorizationViewController) {
        finishes += 1
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct PassAuthorizationJourneyTests {
    private func order() -> PKPaymentRequest {
        let request = PKPaymentRequest()
        request.countryCode = "US"
        request.currencyCode = "USD"
        request.merchantIdentifier = "merchant.example.test"
        request.supportedNetworks = [.visa]
        request.paymentSummaryItems = [PKPaymentSummaryItem(label: "Admission", amount: 12)]
        request.shippingMethods = [PKShippingMethod(label: "Collect", amount: 0)]
        return request
    }

    @Test func changesOnTheSheetPreserveTheTotalUntilTheMerchantAuthorizes() async throws {
        let provider = FakePaymentProvider()
        let original = PaymentProviders.current
        PaymentProviders.current = provider
        defer { PaymentProviders.current = original }
        let request = order()
        let shipping = try #require(request.shippingMethods?.first)
        let total = try #require(request.paymentSummaryItems.first)
        let controller = PKPaymentAuthorizationController(paymentRequest: request)
        let delegate = DefaultPaymentHandler()
        controller.delegate = delegate
        #expect(delegate.presentationWindow(for: controller) == nil)
        #expect(PKPaymentAuthorizationController.canMakePayments(usingNetworks: [.visa], capabilities: .credit))
        #expect(!PKPaymentAuthorizationController.supportsDisbursements(using: [.visa]))
        #expect(!PKPaymentAuthorizationController.supportsDisbursements(using: [.visa], capabilities: .credit))
        try #require(await controller.present())
        let session = try #require(provider.session)
        defer { if !session.isFinished { session.finish() } }
        let selected = await withCheckedContinuation { answer in
            session.selectShippingMethod(shipping) { answer.resume(returning: $0) }
        }
        #expect(selected.paymentSummaryItems.first === total)
        let method = PKPaymentMethod(displayName: "Visa", network: .visa, type: .credit)
        let changed = await withCheckedContinuation { answer in
            session.selectPaymentMethod(method) { answer.resume(returning: $0) }
        }
        #expect(changed.paymentSummaryItems.first === total && changed.errors.isEmpty)
        let promotion = await withCheckedContinuation { answer in
            session.changeCouponCode("NEW") { answer.resume(returning: $0) }
        }
        #expect(promotion.paymentSummaryItems.first === total && promotion.shippingMethods.first === shipping)
        let refresh = await withCheckedContinuation { answer in
            delegate.paymentAuthorizationController(controller, didRequestMerchantSessionUpdate: {
                answer.resume(returning: $0)
            })
        }
        #expect(refresh.status == .failure && refresh.session == nil)
        let token = PKPaymentToken(paymentData: Data([1]), transactionIdentifier: "test", paymentMethod: method)
        let result = await withCheckedContinuation { answer in
            session.authorize(PKPayment(token: token)) { answer.resume(returning: $0) }
        }
        #expect(result.status == .failure && delegate.finishes == 0)
        await controller.dismiss()
        session.finish()
        #expect(delegate.finishes == 1 && session.isFinished)
        let unavailable = UnavailablePaymentProvider()
        #expect(!unavailable.canMakePayments(usingNetworks: [.visa], capabilities: .credit))
        #expect(!unavailable.presentPaymentSheet(for: request, session: session))
    }

    @Test func viewControllerHandlersKeepTheSelectedDeliveryOptions() async throws {
        let original = PaymentProviders.current
        PaymentProviders.current = FakePaymentProvider()
        defer { PaymentProviders.current = original }
        typealias Sheet = PKPaymentAuthorizationViewController
        #expect(Sheet.canMakePayments(usingNetworks: [.visa], capabilities: .credit))
        #expect(!Sheet.supportsDisbursements() && !Sheet.supportsDisbursements(using: [.visa], capabilities: .debit))
        let request = order()
        let controller = try #require(Sheet(paymentRequest: request))
        let delegate = DefaultPaymentHandler()
        controller.delegate = delegate
        let method = try #require(request.shippingMethods?.first)
        let selection = await withCheckedContinuation { answer in
            delegate.paymentAuthorizationViewController(controller, didSelect: method, handler: {
                answer.resume(returning: $0)
            })
        }
        #expect(selection.paymentSummaryItems == request.paymentSummaryItems)
        let contact = await withCheckedContinuation { answer in
            delegate.paymentAuthorizationViewController(controller, didSelectShippingContact: PKContact(), handler: {
                answer.resume(returning: $0)
            })
        }
        #expect(contact.shippingMethods.first === method && contact.paymentSummaryItems == selection.paymentSummaryItems)
        let coupon = await withCheckedContinuation { answer in
            delegate.paymentAuthorizationViewController(controller, didChangeCouponCode: "EARLY", handler: {
                answer.resume(returning: $0)
            })
        }
        #expect(coupon.shippingMethods == contact.shippingMethods && coupon.paymentSummaryItems == contact.paymentSummaryItems)
        let refresh = await withCheckedContinuation { answer in
            delegate.paymentAuthorizationViewController(controller, didRequestMerchantSessionUpdate: {
                answer.resume(returning: $0)
            })
        }
        #expect(refresh.status == .failure && refresh.session == nil)
        let payout = PKDisbursementRequest(merchantIdentifier: request.merchantIdentifier, currency: Locale.Currency("USD"),
            region: Locale.Region("US"), supportedNetworks: [.visa], merchantCapabilities: [.debit],
            summaryItems: [PKDisbursementSummaryItem(label: "Payout", amount: 5)])
        let unsupported = PKPaymentAuthorizationController(disbursementRequest: payout)
        #expect(await unsupported.present() == false)
    }

    @Test func decodedWalletControlsMatchTheirProgrammaticStyles() throws {
        let original = PaymentProviders.current
        PaymentProviders.current = UnavailablePaymentProvider()
        defer { PaymentProviders.current = original }
        let coder = NSCoder()
        let add = try #require(PKAddPassButton(coder: coder))
        let identity = try #require(PKIdentityButton(coder: coder))
        #expect(add.intrinsicContentSize.width >= 140 && add.intrinsicContentSize.height >= 44)
        #expect(identity.intrinsicContentSize.width >= 140 && identity.intrinsicContentSize.height >= 44)
        let decoded = try #require(PKPaymentButton(coder: coder))
        #expect(decoded.paymentButtonType == .plain && decoded.paymentButtonStyle == .automatic)
        let buttons = [PKPaymentButton(type: .book, style: .black), PKPaymentButton(type: .book, style: .black, disableCardArt: false),
                       PKPaymentButton(paymentButtonType: .book, paymentButtonStyle: .black, disableCardArt: true)]
        #expect(buttons.allSatisfy { $0.title(for: .normal) == "Book" && $0.paymentButtonStyle == .black })
        let wallet = try #require(PKAddPassesViewController(coder: coder))
        let checkout = try #require(PKPaymentAuthorizationViewController(coder: coder))
        let delegate = DefaultPaymentHandler()
        wallet.delegate = delegate
        delegate.addPassesViewControllerDidFinish(wallet)
        #expect(wallet.presentingViewController == nil && checkout.delegate == nil)
        if SystemPlatforms.current?.system == nil {
            PKPassLibrary().openPaymentSetup(merchantIdentifier: "merchant.example.test")
            #expect(!PKPaymentAuthorizationController.canMakePayments())
        }
    }
}
}
