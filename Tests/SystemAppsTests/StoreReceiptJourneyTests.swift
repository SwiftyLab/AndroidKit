import CryptoKit
import Foundation
@testable import StoreKit
import Testing

extension StoreKitStoreTests {
    @available(*, deprecated)
    @Test func legacyCatalogAndModernReceiptsAgree() async throws {
        let configuration = Data("""
        {
          "settings": {"_storefront": "USA", "_locale": "en_US"},
          "subscriptionGroups": [{"id": "music", "name": "Audio", "subscriptions": [{
            "productID": "studio", "referenceName": "Studio", "displayPrice": "5.00",
            "groupNumber": 1, "familyShareable": true, "recurringSubscriptionPeriod": "P1M",
            "subscriptionGroupID": "music", "type": "RecurringSubscription",
            "localizations": [{"locale":"en_US", "displayName":"Studio", "description":"Audio editing"}],
            "adHocOffers": [{"offerID":"return", "displayPrice":"2.00", "paymentMode":"payAsYouGo",
                             "numberOfPeriods":2, "subscriptionPeriod":"P1M"}]
          }]}]
        }
        """.utf8)
        let store = try LocalStoreProvider(configurationData: configuration)
        store.confirmsPurchases = false
        let prior = StoreProviders.current
        StoreProviders.current = store
        defer { StoreProviders.current = prior }
        let product = try #require(store.products.first)
        let legacy = SKProduct(product)
        #expect(legacy.productIdentifier == "studio" && legacy.localizedTitle == "Studio")
        #expect(legacy.localizedDescription == "Audio editing" && legacy.isFamilyShareable)
        #expect(legacy.price.decimalValue == product.price && legacy.priceLocale.identifier == "en_US")
        #expect(!legacy.isDownloadable && legacy.downloadContentLengths.isEmpty)
        #expect(legacy.contentVersion.isEmpty && legacy.downloadContentVersion.isEmpty)
        #expect(legacy.subscriptionPeriod?.numberOfUnits == 1 && legacy.subscriptionGroupIdentifier == "music")
        let discount = try #require(legacy.discounts.first)
        #expect(discount.type == .subscription && discount.price.intValue == 2 && discount.priceLocale == legacy.priceLocale)
        #expect(discount.numberOfPeriods == 2 && discount.subscriptionPeriod.unit == .month)
        #expect(product.price.formatted(product.priceFormatStyle) == product.displayPrice)

        store.asksToBuy = true
        guard case .pending = try await product.purchase() else {
            Issue.record("Expected a pending order")
            return
        }
        store.declinePendingPurchases()
        #expect(store.pendingProductIDs.isEmpty)
        store.asksToBuy = false
        let region = Storefront(countryCode: "CA")
        store.setStorefront(region)
        let storefront = SKStorefront(region)
        #expect(storefront.countryCode == "CAN" && storefront.identifier == region.id)
        guard case .success(let receipt) = try await product.purchase() else {
            Issue.record("Expected an approved order")
            return
        }
        let order = try receipt.payloadValue
        let entitlement = await Transaction.currentEntitlement(for: product.id)
        #expect(entitlement?.unsafePayloadValue.id == order.id)
        var ids = [UInt64]()
        for await entry in product.currentEntitlements { ids.append(entry.unsafePayloadValue.id) }
        #expect(ids == [order.id])
        #expect(order.storefrontCountryCode == "CAN" && order.currencyCode == order.currency?.identifier)
        #expect(order.reasonStringRepresentation == order.reason.rawValue)
        #expect(order.environmentStringRepresentation == order.environment.rawValue)
        #expect(order.offerID == nil && order.offerType == nil && order.offerPeriodStringRepresentation == nil)
        #expect(order.offerPaymentModeStringRepresentation == nil && order.revocationTypeStringRepresentation == nil)
        #expect(order.revocationPercentage == nil && order.previousOriginalTransactionID == nil)
        #expect(order.bundleProductID == nil && order.bundleSubscriptionGroupID == nil)
        #expect(order.bundleTransactionID == nil && order.bundleOriginalTransactionID == nil)
        #expect(Set([order, receipt.unsafePayloadValue]).count == 1)

        store.setAutoRenew(false, productID: product.id)
        let statuses = try await Product.SubscriptionInfo.status(for: "music")
        let renewal = try #require(statuses.first?.renewalInfo)
        let info = try renewal.payloadValue
        #expect(!info.willAutoRenew && info.currencyCode == info.currency?.identifier)
        #expect(info.environmentStringRepresentation == info.environment.rawValue)
        #expect(info.offerID == nil && info.offerType == nil && info.offerPaymentModeStringRepresentation == nil)
        #expect(info.offerPeriodStringRepresentation == nil && !info.willUnbundle)
        #expect(info.bundleProductID == nil && info.bundleSubscriptionGroupID == nil && info.bundleOriginalTransactionID == nil)

        let appReceipt = try await AppTransaction.refresh()
        let app = try appReceipt.payloadValue
        #expect(app.originalPlatformStringRepresentation == app.originalPlatform.rawValue)
        #expect(app.storeTypeStringRepresentation == app.storeType.rawValue && app.revocationDate == nil)
        #expect(Set([app, appReceipt.unsafePayloadValue]).count == 1)
        for (compact, header, payload, signature, signed, raw) in [
            (receipt.jwsRepresentation, receipt.headerData, receipt.payloadData, receipt.signatureData,
             receipt.signedData, receipt.signature.rawRepresentation),
            (renewal.jwsRepresentation, renewal.headerData, renewal.payloadData, renewal.signatureData,
             renewal.signedData, renewal.signature.rawRepresentation),
            (appReceipt.jwsRepresentation, appReceipt.headerData, appReceipt.payloadData, appReceipt.signatureData,
             appReceipt.signedData, appReceipt.signature.rawRepresentation)
        ] {
            let parsed = try JSONWebSignature(compactRepresentation: compact)
            #expect(parsed.headerData == header && parsed.payloadData == payload && parsed.signedData == signed)
            #expect(parsed.signatureData == signature && raw == signature)
        }
        #expect(receipt.signedDate == order.signedDate && receipt.deviceVerification == order.deviceVerification)
        #expect(renewal.signedDate == info.signedDate && renewal.deviceVerification == info.deviceVerification)
        #expect(appReceipt.signedDate == app.signedDate && appReceipt.deviceVerification == app.deviceVerification)
        #expect(receipt.deviceVerificationNonce == order.deviceVerificationNonce)
        #expect(renewal.deviceVerificationNonce == info.deviceVerificationNonce)
        #expect(appReceipt.deviceVerificationNonce == app.deviceVerificationNonce)
        store.clearTransactions()
        let history = await store.transactions()
        #expect(history.isEmpty)
    }

    @Test func copiedPaymentKeepsItsOptionsAfterEditingTheOriginal() throws {
        let draft = SKMutablePayment()
        let token = UUID()
        draft.productIdentifier = "studio"
        draft.requestData = Data([1, 2])
        draft.quantity = 2
        draft.applicationUsername = token.uuidString
        draft.simulatesAskToBuyInSandbox = true
        draft.paymentDiscount = SKPaymentDiscount(identifier: "return", keyIdentifier: "local", nonce: UUID(),
                                                   signature: "sample", timestamp: 42)
        let payment = try #require(draft.copy() as? SKPayment)
        let edited = try #require(payment.mutableCopy() as? SKMutablePayment)
        edited.quantity = 3
        #expect(payment.quantity == 2 && edited.quantity == 3 && edited.productIdentifier == "studio")
        #expect(edited.requestData == payment.requestData && edited.applicationUsername == token.uuidString)
        #expect(edited.simulatesAskToBuyInSandbox && edited.paymentDiscount?.identifier == "return")
        #expect(edited.paymentDiscount?.copy() as? SKPaymentDiscount == payment.paymentDiscount)
        let options = edited.purchaseOptions
        #expect(options.contains(.quantity(3)) && options.contains(.appAccountToken(token)))
        #expect(options.contains(.simulatesAskToBuyInSandbox(true)))
        typealias Option = Product.PurchaseOption
        #expect(Option.custom(key: "notes", value: "local").stringValue == "local")
        #expect(Option.custom(key: "weight", value: 0.5).doubleValue == 0.5)
        #expect(Option.custom(key: "draft", value: true).boolValue == true)
        #expect(Option.custom(key: "data", value: Data([1, 2])).dataValue == edited.requestData)
        #expect(Option.seats(3).doubleValue == 3 && Option.billingPlanType(.monthly).stringValue == "MONTHLY")
        #expect(Option.multiSeatInvitationSheetSuppressed(true).boolValue == true)
        let change = Option.onStorefrontChange { $0.countryCode == "USA" }
        let decide = try #require(change.shouldContinuePurchase)
        #expect(decide(Storefront(countryCode: "US")) && !decide(Storefront(countryCode: "CA")))
    }
}
