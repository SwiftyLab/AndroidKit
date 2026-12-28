import Foundation
import PassKit
import Testing
import UIKit

private final class CompletionMerchant: PKPaymentAuthorizationControllerDelegate,
                                        PKPaymentAuthorizationViewControllerDelegate {
    var finishes = 0

    func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) { finishes += 1 }
    func paymentAuthorizationViewControllerDidFinish(_ controller: PKPaymentAuthorizationViewController) { finishes += 1 }

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didAuthorizePayment payment: PKPayment,
                                        completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void) {
        completion(.success)
        completion(.failure)
    }

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingContact contact: PKContact,
                                        completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKShippingMethod],
                                                                         [PKPaymentSummaryItem]) -> Void) {
        completion(.success, [PKShippingMethod(label: "Ground", amount: 2)], [PKPaymentSummaryItem(label: "Order", amount: 12)])
    }

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingMethod method: PKShippingMethod,
                                        completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKPaymentSummaryItem]) -> Void) {
        completion(.success, [PKPaymentSummaryItem(label: method.label, amount: method.amount)])
    }

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectPaymentMethod method: PKPaymentMethod,
                                        completion: @escaping @Sendable ([PKPaymentSummaryItem]) -> Void) {
        completion([PKPaymentSummaryItem(label: "Card", amount: 12)])
    }

    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect method: PKPaymentMethod,
                                            completion: @escaping @Sendable ([PKPaymentSummaryItem]) -> Void) {
        completion([PKPaymentSummaryItem(label: "Debit", amount: 10)])
    }

    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect method: PKShippingMethod,
                                            completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKPaymentSummaryItem]) -> Void) {
        completion(.success, [PKPaymentSummaryItem(label: "Delivered", amount: 12)])
    }
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct PaymentAuthorizationCallbackTests {
        private func order() -> PKPaymentRequest {
            let request = PKPaymentRequest()
            request.countryCode = "US"
            request.currencyCode = "USD"
            request.merchantIdentifier = "merchant.example.test"
            request.supportedNetworks = [.visa]
            request.paymentSummaryItems = [PKPaymentSummaryItem(label: "Order", amount: 10)]
            return request
        }

        @Test func legacyCompletionsCarryShippingAndClaimAuthorizationOnlyOnce() async throws {
            let previous = PaymentProviders.current
            let provider = FakePaymentProvider()
            PaymentProviders.current = provider
            defer { PaymentProviders.current = previous }
            let merchant = CompletionMerchant()
            let controller = PKPaymentAuthorizationController(paymentRequest: order())
            controller.delegate = merchant
            try #require(await controller.present())
            let session = try #require(provider.session)
            defer { session.finish() }
            let address = await withCheckedContinuation { answer in
                session.selectShippingContact(PKContact()) { answer.resume(returning: $0) }
            }
            let delivery = try #require(address.shippingMethods.first)
            #expect(delivery.label == "Ground" && address.paymentSummaryItems.first?.amount == 12)
            let quote = await withCheckedContinuation { answer in
                session.selectShippingMethod(delivery) { answer.resume(returning: $0) }
            }
            #expect(quote.paymentSummaryItems.first?.amount == 2)
            let card = PKPaymentMethod(displayName: "Test", network: .visa, type: .debit)
            let selection = await withCheckedContinuation { answer in
                session.selectPaymentMethod(card) { answer.resume(returning: $0) }
            }
            #expect(selection.paymentSummaryItems.first?.label == "Card")
            let token = PKPaymentToken(paymentData: Data([7]), transactionIdentifier: "local", paymentMethod: card)
            var statuses: [PKPaymentAuthorizationStatus] = []
            session.authorize(PKPayment(token: token)) { statuses.append($0.status) }
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            #expect(statuses == [.success])
            session.finish()
            #expect(merchant.finishes == 1)
        }

        @Test func checkoutViewRelaysDeliveryAndCouponChanges() async throws {
            let previous = PaymentProviders.current
            let provider = FakePaymentProvider()
            PaymentProviders.current = provider
            defer { PaymentProviders.current = previous }
            let root = UIViewController()
            let window = UIWindow(frame: UIScreen.main.bounds)
            window.rootViewController = root
            window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            let merchant = CompletionMerchant()
            let sheet = try #require(PKPaymentAuthorizationViewController(paymentRequest: order()))
            sheet.delegate = merchant
            root.present(sheet, animated: false)
            defer { sheet.dismiss(animated: false) }
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            let session = try #require(provider.session)
            defer { session.finish() }
            let quote = await withCheckedContinuation { answer in
                session.selectShippingMethod(PKShippingMethod(label: "Delivery", amount: 2)) { answer.resume(returning: $0) }
            }
            #expect(quote.paymentSummaryItems.first?.label == "Delivered")
            let selection = await withCheckedContinuation { answer in
                session.selectPaymentMethod(PKPaymentMethod()) { answer.resume(returning: $0) }
            }
            #expect(selection.paymentSummaryItems.first?.label == "Debit")
            let discount = await withCheckedContinuation { answer in
                session.changeCouponCode("NONE") { answer.resume(returning: $0) }
            }
            #expect(discount.shippingMethods.isEmpty && discount.paymentSummaryItems == selection.paymentSummaryItems)
        }
    }
}

extension SharedStateTests.PaymentAuthorizationCallbackTests {
    private func verifyUpdatesAfterMerchantDisconnects(_ session: PaymentSession) async {
        let delivery = await withCheckedContinuation { answer in
            session.selectShippingContact(PKContact()) { answer.resume(returning: $0) }
        }
        #expect(delivery.shippingMethods.isEmpty)
        #expect(delivery.paymentSummaryItems.first?.label == "Order")
        let promotion = await withCheckedContinuation { answer in
            session.changeCouponCode("EXPIRED") { answer.resume(returning: $0) }
        }
        #expect(promotion.shippingMethods.isEmpty)
        #expect(promotion.paymentSummaryItems == delivery.paymentSummaryItems)
        #expect(promotion.paymentSummaryItems.first?.amount == 10)
    }

    @Test func authorizationKeepsTheOriginalTotalWhenTheMerchantDisconnects() async throws {
        let previous = PaymentProviders.current
        let provider = FakePaymentProvider()
        PaymentProviders.current = provider
        defer { PaymentProviders.current = previous }
        let merchant = CompletionMerchant()
        let request = order()
        let controller = PKPaymentAuthorizationController(paymentRequest: request)
        controller.delegate = merchant
        try #require(await controller.present())
        let session = try #require(provider.session)
        defer { session.finish() }
        controller.delegate = nil
        await verifyUpdatesAfterMerchantDisconnects(session)
        #expect(request.couponCode == "EXPIRED")
    }

    @Test func presentedCheckoutKeepsTheTotalAfterLosingItsDelegate() async throws {
        let previous = PaymentProviders.current
        let provider = FakePaymentProvider()
        PaymentProviders.current = provider
        defer { PaymentProviders.current = previous }
        let window = UIWindow(frame: UIScreen.main.bounds)
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        let merchant = CompletionMerchant()
        let request = order()
        let sheet = try #require(PKPaymentAuthorizationViewController(paymentRequest: request))
        sheet.delegate = merchant
        root.present(sheet, animated: false)
        defer { sheet.dismiss(animated: false) }
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        let session = try #require(provider.session)
        defer { session.finish() }
        sheet.delegate = nil
        await verifyUpdatesAfterMerchantDisconnects(session)
        #expect(request.couponCode == "EXPIRED")
    }
}
