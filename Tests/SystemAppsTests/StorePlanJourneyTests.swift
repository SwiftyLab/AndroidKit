import Foundation
import StoreKit
import Testing

private struct BillingWindow: FormatStyle {
    func format(_ value: Range<Date>) -> Date { value.upperBound }
}

@Suite struct StorePlanJourneyTests {
    typealias Plan = Product.SubscriptionInfo

    @available(*, deprecated)
    @Test func pricingTermsDistinguishCommitmentsFromSeatTiers() throws {
        let recurring = Plan.BillingInfo(price: 10, displayPrice: "$10", period: .monthly)
        let commitment = Plan.CommitmentInfo(price: 60, displayPrice: "$60", period: .everySixMonths)
        let offer = Product.SubscriptionOffer(id: "return", type: .winBack, price: 4, displayPrice: "$4",
                                               period: .everyTwoMonths, periodCount: 1, paymentMode: .payUpFront)
        let terms = Plan.PricingTerms(billingPlanType: .monthly, billingInfo: recurring,
                                      commitmentInfo: commitment, subscriptionOffers: [offer])
        let combined = Plan.PricingTerms.SinglePrice(billingInfo: recurring, commitmentInfo: commitment)
        #expect(terms.pricingModel == .singlePrice(combined))
        #expect(terms[offers: .winBack].first?.id == offer.id && terms[offers: .promotional].isEmpty)
        #expect(offer.type.localizedDescription == "Win-back offer" && offer.paymentMode.localizedDescription == "Pay up front")
        typealias Seats = Plan.PricingTerms.SeatBasedPricing
        let tiered = Seats(priceTiers: [
            Seats.PriceTier(minimumSeats: 1, maximumSeats: 3, billingInfo: recurring),
            Seats.PriceTier(minimumSeats: 4, maximumSeats: nil, billingInfo: .init(price: 8, displayPrice: "$8", period: .monthly))
        ])
        let group = Plan.PricingTerms(billingPlanType: .monthly, pricingModel: .seatBased(tiered))
        #expect(group.billingPrice == 10 && group.billingPeriod == .monthly)
        #expect(group.commitmentInfo.period == recurring.period && terms.commitmentInfo.period == .everySixMonths)
        let bundle = Plan.BundledSubscription(id: "clips", displayName: "Clips", description: "Film library",
            price: 10, displayPrice: "$10", isFamilyShareable: true, subscriptionGroupID: "studio",
            subscriptionGroupLevel: 1, subscriptionGroupDisplayName: "Studio")
        let plan = Plan(subscriptionGroupID: bundle.subscriptionGroupID, subscriptionPeriod: .everyThreeMonths,
                        winBackOffers: [offer], pricingTerms: [terms, group], bundledSubscriptions: [bundle])
        let product = Product(id: "editor", type: .subscriptionBundle, displayName: "Editor", description: "Team plan",
                              price: 30, subscription: plan, supportsMultiSeatPurchase: true)
        #expect(product.type.localizedDescription == "Subscription Bundle")
        #expect(product.subscription?.bundledSubscriptions.first?.id == "clips")
        let quarter = plan.subscriptionPeriod
        #expect(quarter.value == 3 && quarter.unit == .month && quarter.unit.localizedDescription == "Month")
        let start = Date(timeIntervalSince1970: 1_600_000_000)
        #expect(quarter.formatted(BillingWindow(), referenceDate: start) == quarter.dateRange(referenceDate: start).upperBound)
        let style = product.subscriptionPeriodUnitFormatStyle.locale(Locale(identifier: "en_US"))
        let encoded = try JSONEncoder().encode(style)
        let restored = try JSONDecoder().decode(Product.SubscriptionPeriod.Unit.FormatStyle.self, from: encoded)
        #expect(quarter.unit.formatted(restored) == "month")
        typealias Option = Product.PurchaseOption
        let nonce = UUID(), data = Data([5, 6])
        let signature = Product.SubscriptionOffer.Signature(keyID: "local", nonce: nonce, timestamp: 6, signature: data)
        let promo = Option.promotionalOffer(offerID: "intro", signature: signature)
        #expect(promo == .promotionalOffer(offerID: "intro", keyID: "local", nonce: nonce, signature: data, timestamp: 6))
    }

    @Test func renewedSeatQuantitiesKeepTheirTransactionHistory() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let tier = Transaction.MultiSeatInfo.PriceTier(price: 8, quantity: 5)
        let seats = Transaction.MultiSeatInfo(invitationManagement: .init(rawValue: "COMPANY"), priceTiers: [tier],
                                               revokedSeatQuantity: 1)
        let payment = Transaction.CommitmentInfo(billingPeriodNumber: 2, totalBillingPeriods: 6, expirationDate: date, price: 40)
        let purchase = Transaction(id: 7, productID: "teams", productType: .autoRenewable,
            revocationReason: .upgradedToBundle, revocationType: .assignmentRevocation,
            storefront: Storefront(countryCode: "USA"), ownershipType: .assigned, billingPlanType: .monthly,
            commitmentInfo: payment, multiSeatInfo: seats, additionalTransactionReason: .init(rawValue: "UPGRADE"))
        #expect(purchase.multiSeatInfo?.invitationManagement?.rawValue == "COMPANY")
        #expect(purchase.additionalTransactionReason?.rawValue == "UPGRADE" && purchase.ownershipType.localizedDescription == "Assigned")
        #expect(purchase.revocationReason?.localizedDescription == "Upgraded to a bundle")
        #expect(purchase.revocationType?.rawValue == "ASSIGNMENT_REVOKE")
        #expect(Transaction.OfferType.retention.localizedDescription == "Retention offer")
        #expect(Transaction.Offer.PaymentMode.oneTime.rawValue == "ONE_TIME")
        typealias Renewal = Plan.RenewalInfo
        let next = Renewal.CommitmentInfo(autoRenewPreference: "teams", renewalBillingPlanType: .monthly,
                                          renewalDate: date, renewalPrice: 40, willAutoRenew: true)
        let renewal = Renewal(originalTransactionID: purchase.originalID, currentProductID: purchase.productID,
                              willAutoRenew: next.willAutoRenew, priceIncreaseStatus: .pending,
                              recentSubscriptionStartDate: purchase.purchaseDate, commitmentInfo: next,
                              multiSeatInfo: .init(renewalPriceTiers: seats.priceTiers))
        #expect(renewal.multiSeatInfo?.renewalPriceTiers.first?.quantity == 5)
        #expect(renewal.commitmentInfo?.renewalDate == payment.expirationDate)
        #expect(Set([renewal, renewal]).count == 1)
        #expect(renewal.priceIncreaseStatus.localizedDescription == "Price increase pending")
        #expect(Renewal.ExpirationReason.unbundled.localizedDescription == "Left a bundle")
    }

    @Test func errorsDistinguishTemporaryNetworkFailuresAndCancelledPurchases() {
        let invalid = InvalidRequestError(code: 401, message: "Missing account")
        #expect(invalid.code == 401 && invalid.message == "Missing account")
        let errors: [StoreKitError] = [.systemError(invalid), .unknown, .invalidPresentationContext, .notEntitled,
                                       .notAvailableInStorefront, .userCancelled, .networkError(URLError(.timedOut)), .unsupported]
        for problem in errors {
            #expect(problem.errorDescription?.isEmpty == false && problem.failureReason == problem.errorDescription)
        }
        #expect(errors.compactMap(\.recoverySuggestion).count == 2)
        #expect(Product.PurchaseError.invalidQuantity.recoverySuggestion == nil)
        #expect(AppStore.Platform.managed.rawValue == "MANAGED")
    }
}
