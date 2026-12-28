import Foundation
import PassKit
import Testing
import UIKit

private final class PickupHandler: PKPaymentAuthorizationControllerDelegate, PKPaymentAuthorizationViewControllerDelegate {
    @MainActor func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {}
    func paymentAuthorizationViewControllerDidFinish(_ controller: PKPaymentAuthorizationViewController) {}
}

extension SharedStateTests {
    @MainActor @Suite struct CheckoutServiceEdgeTests {
        @available(*, deprecated)
        @Test func pickupOnlyRequestsReturnTheSameTotalThroughCurrentAndLegacyDelegateMethods() async throws {
            let original = PaymentProviders.current
            PaymentProviders.current = FakePaymentProvider()
            defer { PaymentProviders.current = original }
            let enabled = await Task.detached { PKPaymentAuthorizationController.canMakePayments() }.value
            #expect(enabled)
            let request = PKPaymentRequest()
            request.countryCode = "US"
            request.currencyCode = "USD"
            request.merchantIdentifier = "merchant.example"
            request.supportedNetworks = [.visa]
            request.paymentSummaryItems = [PKPaymentSummaryItem(label: "Pickup", amount: 19)]
            request.shippingMethods = nil
            let controller = PKPaymentAuthorizationController(paymentRequest: request)
            let sheet = try #require(PKPaymentAuthorizationViewController(paymentRequest: request))
            let handler = PickupHandler()
            let contact = PKContact()
            let changed = await handler.paymentAuthorizationController(controller, didSelectShippingContact: contact)
            #expect(changed.shippingMethods.isEmpty && changed.paymentSummaryItems == request.paymentSummaryItems)
            let coupon = await handler.paymentAuthorizationController(controller, didChangeCouponCode: "LOCAL")
            #expect(coupon.shippingMethods.isEmpty && coupon.paymentSummaryItems == request.paymentSummaryItems)
            let modern = await withCheckedContinuation { continuation in
                handler.paymentAuthorizationViewController(sheet, didSelectShippingContact: contact, handler: { update in
                    continuation.resume(returning: update.shippingMethods.isEmpty && update.paymentSummaryItems.first?.label == "Pickup")
                })
            }
            #expect(modern)
            let answer = await withCheckedContinuation { continuation in
                handler.paymentAuthorizationViewController(sheet, didSelectShippingContact: contact, completion: { status, methods, items in
                    continuation.resume(returning: status == .success && methods.isEmpty && items.first?.label == "Pickup")
                })
            }
            #expect(answer)
            let other = await withCheckedContinuation { continuation in
                handler.paymentAuthorizationController(controller, didSelectShippingContact: contact, completion: { status, methods, items in
                    continuation.resume(returning: status == .success && methods.isEmpty && items.first?.label == "Pickup")
                })
            }
            #expect(other)
            let delivery = await withCheckedContinuation { continuation in
                handler.paymentAuthorizationViewController(sheet, didSelect: PKShippingMethod(label: "Collect", amount: 0),
                    completion: { status, items in continuation.resume(returning: status == .success && items.first?.label == "Pickup") })
            }
            #expect(delivery)
            let card = await withCheckedContinuation { continuation in
                handler.paymentAuthorizationViewController(sheet, didSelect: PKPaymentMethod(), completion: { items in
                    continuation.resume(returning: items.first?.label == "Pickup")
                })
            }
            #expect(card)
            let button = PKPaymentButton(paymentButtonType: .buy, paymentButtonStyle: .automatic)
            let title = try #require(button.titleColor(for: .normal))
            #expect(title.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)) == .white)
            #expect(title.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)) == .black)
        }
    }
}
