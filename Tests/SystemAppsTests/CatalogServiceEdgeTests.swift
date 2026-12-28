// lint-allow: description: a product's description is StoreKit API, read from the configuration.
import Foundation
@testable import StoreKit
import Testing

@Suite struct CatalogServiceEdgeTests {
    @MainActor @Test func duplicateCatalogEntriesAndRemovedProductsPreservePurchaseHistory() async throws {
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: storage) }
        let region = Storefront(countryCode: "zz-invalid")
        #expect(region.countryCode == "ZZ-INVALID")
        let locale = Locale(identifier: "en")
        func make(_ id: String, _ price: Decimal) -> Product {
            Product(id: id, type: .consumable, displayName: id, description: "", price: price, priceLocale: locale)
        }
        let store = LocalStoreProvider(products: [make("ticket", 4), make("badge", 1), make("ticket", 5)],
                                       storefront: region, storageURL: storage)
        store.confirmsPurchases = false
        #expect(store.products.map(\.id) == ["badge", "ticket"])
        let ticket = try #require(store.products.last)
        #expect(ticket.price == 5 && ticket.displayPrice == ticket.price.formatted(ticket.priceFormatStyle))
        guard case .success(let signed) = try await store.purchase(ticket, options: [.quantity(2)], confirmIn: nil) else {
            Issue.record("Local sale did not complete")
            return
        }
        let sale = signed.unsafePayloadValue
        #expect(sale.price == 10 && sale.purchasedQuantity == 2)
        let removed = LocalStoreProvider(products: [], storefront: region, storageURL: storage)
        let history = await removed.transactions()
        let restored = try #require(history.first?.unsafePayloadValue)
        #expect(restored.id == sale.id && restored.productID == ticket.id)
        #expect(restored.productType == .consumable && restored.price == nil)
        #expect(history.first?.jwsRepresentation.isEmpty == false)
    }

    @MainActor @Test func restoredTrialRetainsTheOfferTypeAfterItsPlanIsRemoved() async throws {
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: storage) }
        let configuration = """
        {"settings":{"_locale":"und","_storefront":"US"},"subscriptionGroups":[
          {"name":"Club","subscriptions":[{"productID":"club","recurringSubscriptionPeriod":"P1M",
          "displayPrice":"3","introductoryOffer":{"paymentMode":"free","subscriptionPeriod":"P1W"}}]}]}
        """
        let store = try LocalStoreProvider(configurationData: Data(configuration.utf8), storageURL: storage)
        store.confirmsPurchases = false
        let plan = try #require(store.products.first)
        guard case .success(let signed) = try await store.purchase(plan, options: [], confirmIn: nil) else {
            Issue.record("Trial did not start")
            return
        }
        #expect(signed.unsafePayloadValue.offer?.paymentMode == .freeTrial)
        let archived = LocalStoreProvider(products: [], storageURL: storage)
        let history = await archived.transactions()
        let offer = try #require(history.first?.unsafePayloadValue.offer)
        #expect(offer.type == .introductory && offer.paymentMode == nil)
    }

    @available(*, deprecated)
    @Test func missingPricingTiersAndUnnamedOffersKeepDistinctFallbacks() {
        typealias Plan = Product.SubscriptionInfo
        let empty = Plan.PricingTerms.SeatBasedPricing(priceTiers: [])
        let terms = Plan.PricingTerms(billingPlanType: .monthly, pricingModel: .seatBased(empty))
        #expect(terms.billingPrice == 0 && terms.billingPeriod == .monthly && terms.billingDisplayPrice.isEmpty)
        let offer = Product.SubscriptionOffer(id: nil, type: .winBack, price: 2, displayPrice: "$2",
                                              period: .monthly, periodCount: 1, paymentMode: .payUpFront)
        let options: Set<Product.PurchaseOption> = [.winBackOffer(offer)]
        #expect(options.offerID?.0 == "")
        let unsigned = JSONWebSignature(payloadData: Data([1, 2, 3]))
        #expect(!unsigned.compactRepresentation.isEmpty && unsigned.compactRepresentation.hasPrefix("."))
    }
}

extension CatalogServiceEdgeTests {
    @Test func regionalSettingWithoutALanguageUsesEnglishProductCopy() throws {
        let configuration = """
        {"settings":{"_locale":"_CA","_storefront":"CA"},"products":[
         {"productID":"pass","displayPrice":"2.75","localizations":[
           {"locale":"fr_CA","displayName":"Billet","description":"Une entrée"},
           {"locale":"en_CA","displayName":"Ticket","description":"One admission"}]}]}
        """
        let store = try LocalStoreProvider(configurationData: Data(configuration.utf8))
        let pass = try #require(store.products.first)
        #expect(pass.id == "pass")
        #expect(pass.displayName == "Ticket")
        #expect(pass.description == "One admission")
    }
}
