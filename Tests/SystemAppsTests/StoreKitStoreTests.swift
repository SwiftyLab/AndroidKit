import CryptoKit
import Foundation
import StoreKit
import Testing

// StoreKit's products, transactions and subscriptions over `LocalStoreProvider`, and StoreKit 1 over them. The
// suite is the only one that sets `StoreProviders.current`, and puts the default back after each test.

/// A StoreKit configuration file in Xcode's format, with one product of each kind.
private let configuration = Data("""
{
  "identifier": "TEST",
  "settings": { "_storefront": "FRA", "_locale": "en_US" },
  "products": [
    { "displayPrice": "0.99", "familyShareable": false, "internalID": "1", "productID": "coins.100",
      "referenceName": "Coins", "type": "Consumable",
      "localizations": [ { "description": "A pile of coins", "displayName": "100 Coins", "locale": "en_US" } ] },
    { "displayPrice": "4.99", "familyShareable": true, "internalID": "2", "productID": "theme.dark",
      "referenceName": "Dark theme", "type": "NonConsumable",
      "localizations": [ { "description": "A dark look", "displayName": "Dark Theme", "locale": "en_US" } ] }
  ],
  "nonRenewingSubscriptions": [
    { "displayPrice": "9.99", "familyShareable": false, "internalID": "3", "productID": "season.pass",
      "referenceName": "Season", "type": "NonRenewingSubscription", "localizations": [] }
  ],
  "subscriptionGroups": [
    { "id": "group.pro", "name": "Pro", "localizations": [ { "displayName": "Pro Plans", "locale": "en_US" } ],
      "subscriptions": [
        { "displayPrice": "2.99", "familyShareable": false, "groupNumber": 2, "internalID": "4", "productID": "pro.monthly",
          "recurringSubscriptionPeriod": "P1M", "referenceName": "Monthly", "subscriptionGroupID": "group.pro",
          "type": "RecurringSubscription",
          "introductoryOffer": { "internalID": "5", "numberOfPeriods": 1, "paymentMode": "free", "subscriptionPeriod": "P1W" },
          "adHocOffers": [ { "displayPrice": "0.99", "internalID": "6", "numberOfPeriods": 3, "offerID": "comeback",
                             "paymentMode": "payAsYouGo", "referenceName": "Back", "subscriptionPeriod": "P1M" } ],
          "localizations": [ { "description": "Everything, monthly", "displayName": "Pro Monthly", "locale": "en_US" } ] },
        { "displayPrice": "24.99", "familyShareable": false, "groupNumber": 1, "internalID": "7", "productID": "pro.yearly",
          "recurringSubscriptionPeriod": "P1Y", "referenceName": "Yearly", "subscriptionGroupID": "group.pro",
          "type": "RecurringSubscription", "localizations": [] }
      ] }
  ]
}
""".utf8)

@Suite(.serialized) struct StoreKitStoreTests {
    private func makeStore(storageURL: URL? = nil) throws -> LocalStoreProvider {
        let store = try LocalStoreProvider(configurationData: configuration, storageURL: storageURL)
        store.confirmsPurchases = false
        return store
    }

    private func using<T>(_ store: any StoreProvider, _ body: () async throws -> T) async rethrows -> T {
        let original = StoreProviders.current
        StoreProviders.current = store
        defer { StoreProviders.current = original }
        return try await body()
    }

    private func collect<S: AsyncSequence>(_ sequence: S) async throws -> [S.Element] {
        var elements: [S.Element] = []
        for try await element in sequence { elements.append(element) }
        return elements
    }

    @Test func subscriptionPeriodsReadISO8601AndSpanCalendarDates() throws {
        #expect(Product.SubscriptionPeriod.monthly == Product.SubscriptionPeriod(unit: .month, value: 1))
        #expect(Product.SubscriptionPeriod.everyThreeDays.value == 3)
        #expect(Product.SubscriptionPeriod.Unit.day < .week && Product.SubscriptionPeriod.Unit.month < .year)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let start = try #require(calendar.date(from: DateComponents(year: 2025, month: 1, day: 15)))
        let range = Product.SubscriptionPeriod.monthly.dateRange(referenceDate: start)
        #expect(range.upperBound.timeIntervalSince(start) == 31 * 86_400)
        #expect(DateComponents(subscriptionPeriod: .everyTwoWeeks).weekOfYear == 2)
        #expect(DateComponents(subscriptionPeriod: .yearly).year == 1)
        let seconds = Product.SubscriptionPeriod.weekly.formatted(DurationSeconds(), referenceDate: start)
        #expect(seconds == 604_800)
        #expect(Product.SubscriptionPeriod.Unit.month.formatted(Product.SubscriptionPeriod.Unit.FormatStyle.unitName) == "month")
    }

    @Test func jsonWebSignaturesSignAndVerify() throws {
        let key = P256.Signing.PrivateKey()
        let jws = try JSONWebSignature.es256(payload: Data(#"{"a":1}"#.utf8), privateKey: key, keyID: "k1")
        #expect(jws.isValidSignature(for: key.publicKey))
        #expect(!jws.isValidSignature(for: P256.Signing.PrivateKey().publicKey))
        let parsed = try JSONWebSignature(compactRepresentation: jws.compactRepresentation)
        #expect(parsed == jws)
        let header = try #require(JSONSerialization.jsonObject(with: parsed.headerData) as? [String: String])
        #expect(header["alg"] == "ES256" && header["kid"] == "k1")
        var tampered = parsed
        tampered.payloadData = Data(#"{"a":2}"#.utf8)
        #expect(!tampered.isValidSignature(for: key.publicKey))
        #expect(throws: (any Error).self) { try JSONWebSignature(compactRepresentation: "not.a") }
    }

    @Test func theConfigurationFileBecomesProducts() async throws {
        let store = try makeStore()
        try await using(store) {
            let products = try await Product.products(for: ["coins.100", "theme.dark", "season.pass", "pro.monthly", "missing"])
            #expect(Set(products.map(\.id)) == ["coins.100", "theme.dark", "season.pass", "pro.monthly"])
            let coins = try #require(products.first { $0.id == "coins.100" })
            #expect(coins.type == .consumable && coins.displayName == "100 Coins" && coins.price == Decimal(string: "0.99"))
            #expect(coins.displayPrice.contains("0.99") || coins.displayPrice.contains("0,99"))
            #expect(products.first { $0.id == "theme.dark" }?.isFamilyShareable == true)
            #expect(products.first { $0.id == "season.pass" }?.type == .nonRenewable)
            let pro = try #require(products.first { $0.id == "pro.monthly" })
            let subscription = try #require(pro.subscription)
            #expect(pro.type == .autoRenewable && subscription.subscriptionGroupID == "group.pro")
            #expect(subscription.subscriptionPeriod == .monthly && subscription.groupLevel == 2 && subscription.groupDisplayName == "Pro Plans")
            #expect(subscription.introductoryOffer?.paymentMode == .freeTrial && subscription.introductoryOffer?.period == .weekly)
            #expect(subscription.promotionalOffers.first?.id == "comeback" && subscription.promotionalOffers.first?.periodCount == 3)
            #expect(await Storefront.current?.countryCode == "FRA")
            #expect(await Storefront.current?.currency?.identifier == "EUR")
            #expect(AppStore.canMakePayments)
        }
    }

    @Test @MainActor func consumablesAreBoughtFinishedAndLeaveTheHistory() async throws {
        let store = try makeStore()
        try await using(store) {
            let coins = try #require(try await Product.products(for: ["coins.100"]).first)
            guard case .success(let result) = try await coins.purchase(options: [.quantity(3)]) else {
                Issue.record("not bought")
                return
            }
            guard case .verified(let transaction) = result else {
                Issue.record("unverified")
                return
            }
            #expect(transaction.productID == "coins.100" && transaction.purchasedQuantity == 3 && transaction.environment == .xcode)
            #expect(transaction.price == Decimal(string: "2.97"))
            #expect(try JSONWebSignature(compactRepresentation: result.jwsRepresentation).isValidSignature(for: store.verificationKey))
            let payload = try #require(JSONSerialization.jsonObject(with: result.payloadData) as? [String: Any])
            #expect(payload["productId"] as? String == "coins.100" && payload["quantity"] as? Int == 3)
            #expect(try await collect(Transaction.unfinished).map(\.unsafePayloadValue.id) == [transaction.id])
            #expect(try await collect(Transaction.currentEntitlements).isEmpty)
            await transaction.finish()
            #expect(try await collect(Transaction.unfinished).isEmpty)
            #expect(try await collect(Transaction.all).isEmpty)
        }
    }

    @Test @MainActor func nonConsumablesEntitleOnceAndRejectQuantities() async throws {
        let store = try makeStore()
        try await using(store) {
            let theme = try #require(try await Product.products(for: ["theme.dark"]).first)
            await #expect(throws: Product.PurchaseError.invalidQuantity) { try await theme.purchase(options: [.quantity(2)]) }
            let token = UUID()
            guard case .success(let first) = try await theme.purchase(options: [.appAccountToken(token)]) else {
                Issue.record("not bought")
                return
            }
            #expect(first.unsafePayloadValue.appAccountToken == token)
            guard case .success(let again) = try await theme.purchase() else {
                Issue.record("not bought")
                return
            }
            #expect(again.unsafePayloadValue.id == first.unsafePayloadValue.id)
            #expect(try await collect(Transaction.currentEntitlements(for: "theme.dark")).count == 1)
            #expect(await theme.latestTransaction?.unsafePayloadValue.id == first.unsafePayloadValue.id)
            #expect(try await collect(Transaction.all(for: "theme.dark")).count == 1)
        }
    }

    @Test @MainActor func subscriptionsHaveStatusesRenewalsAndExpiry() async throws {
        let store = try makeStore()
        try await using(store) {
            let monthly = try #require(try await Product.products(for: ["pro.monthly"]).first)
            #expect(await monthly.subscription?.isEligibleForIntroOffer == true)
            guard case .success(.verified(let transaction)) = try await monthly.purchase() else {
                Issue.record("not bought")
                return
            }
            // The free week of the introductory offer comes first.
            #expect(transaction.offer?.type == .introductory && transaction.offer?.paymentMode == .freeTrial)
            let expiration = try #require(transaction.expirationDate)
            #expect(abs(expiration.timeIntervalSince(transaction.purchaseDate) - 7 * 86_400) < 3_700)
            #expect(transaction.subscriptionGroupID == "group.pro")
            #expect(await Product.SubscriptionInfo.isEligibleForIntroOffer(for: "group.pro") == false)

            let statuses = try await Product.SubscriptionInfo.status(for: "group.pro")
            #expect(statuses.count == 1)
            let status = try #require(statuses.first)
            #expect(status.state == .subscribed)
            guard case .verified(let renewal) = status.renewalInfo else {
                Issue.record("unverified renewal info")
                return
            }
            #expect(renewal.willAutoRenew && renewal.currentProductID == "pro.monthly" && renewal.renewalDate == expiration)
            #expect(try JSONWebSignature(compactRepresentation: status.renewalInfo.jwsRepresentation).isValidSignature(for: store.verificationKey))
            #expect(await transaction.subscriptionStatus?.state == .subscribed)
            #expect(try await Product.SubscriptionInfo.status(transactionID: transaction.id)?.state == .subscribed)

            // Two periods later the store renews it twice.
            let renewals = store.renewSubscriptions(asOf: expiration.addingTimeInterval(32 * 86_400))
            #expect(renewals.count == 2)
            #expect(renewals.allSatisfy { $0.unsafePayloadValue.reason == .renewal && $0.unsafePayloadValue.originalID == transaction.id })

            store.expireSubscription(productID: "pro.monthly")
            #expect(try await collect(Transaction.currentEntitlements).isEmpty)
            #expect(try await Product.SubscriptionInfo.status(for: "group.pro").first?.state == .expired)
        }
    }

    @Test @MainActor func aNewPlanInTheGroupUpgradesTheRunningOne() async throws {
        let store = try makeStore()
        try await using(store) {
            let products = try await Product.products(for: ["pro.monthly", "pro.yearly"])
            let monthly = try #require(products.first { $0.id == "pro.monthly" })
            let yearly = try #require(products.first { $0.id == "pro.yearly" })
            guard case .success(let first) = try await monthly.purchase(), case .success(let second) = try await yearly.purchase() else {
                Issue.record("not bought")
                return
            }
            #expect(second.unsafePayloadValue.originalID == first.unsafePayloadValue.originalID)
            #expect(try await collect(Transaction.currentEntitlements).map(\.unsafePayloadValue.productID) == ["pro.yearly"])
        }
    }

    @Test @MainActor func promotionalOffersMustExist() async throws {
        let store = try makeStore()
        try await using(store) {
            let monthly = try #require(try await Product.products(for: ["pro.monthly"]).first)
            await #expect(throws: Product.PurchaseError.invalidOfferIdentifier) {
                try await monthly.purchase(options: Set(Product.PurchaseOption.promotionalOffer("nope", compactJWS: "x")))
            }
            guard case .success(let result) = try await monthly.purchase(options: Set(Product.PurchaseOption.promotionalOffer("comeback", compactJWS: "x"))) else {
                Issue.record("not bought")
                return
            }
            #expect(result.unsafePayloadValue.offer?.type == .promotional && result.unsafePayloadValue.offer?.id == "comeback")
        }
    }

    @Test @MainActor func askToBuyWaitsAndApprovalsComeThroughUpdates() async throws {
        let store = try makeStore()
        store.asksToBuy = true
        try await using(store) {
            let theme = try #require(try await Product.products(for: ["theme.dark"]).first)
            let listener = Task {
                for await update in Transaction.updates { return update.unsafePayloadValue.productID }
                return ""
            }
            guard case .pending = try await theme.purchase() else {
                Issue.record("not pending")
                return
            }
            #expect(store.pendingProductIDs == ["theme.dark"])
            try await waitForListener()
            store.approvePendingPurchases()
            #expect(await listener.value == "theme.dark")
            #expect(store.pendingProductIDs.isEmpty)
        }
    }

    @Test @MainActor func refundsRevokeAndComeThroughUpdates() async throws {
        let store = try makeStore()
        try await using(store) {
            let theme = try #require(try await Product.products(for: ["theme.dark"]).first)
            guard case .success(let result) = try await theme.purchase() else {
                Issue.record("not bought")
                return
            }
            let listener = Task {
                for await update in Transaction.updates { return update.unsafePayloadValue.revocationDate != nil }
                return false
            }
            try await waitForListener()
            store.refund(transactionID: result.unsafePayloadValue.id)
            #expect(await listener.value)
            #expect(try await collect(Transaction.currentEntitlements).isEmpty)
        }
    }

    @Test @MainActor func errorsAndDisallowedPaymentsThrow() async throws {
        let store = try makeStore()
        try await using(store) {
            let theme = try #require(try await Product.products(for: ["theme.dark"]).first)
            store.nextPurchaseError = StoreKitError.networkError(URLError(.notConnectedToInternet))
            await #expect(throws: StoreKitError.self) { try await theme.purchase() }
            store.canMakePayments = false
            #expect(!AppStore.canMakePayments)
            await #expect(throws: Product.PurchaseError.purchaseNotAllowed) { try await theme.purchase() }
        }
    }

    @Test @MainActor func theDefaultProviderIsGooglePlay() {
        #expect(StoreProviders.current is PlayBillingStoreProvider)
    }

    @Test @MainActor func withoutAStoreNothingSells() async throws {
        let original = StoreProviders.current
        StoreProviders.current = UnavailableStoreProvider()
        defer { StoreProviders.current = original }
        #expect(!AppStore.canMakePayments)
        #expect(try await Product.products(for: ["anything"]).isEmpty)
        let product = Product(id: "x", type: .consumable, displayName: "X", description: "", price: 1, priceLocale: Locale(identifier: "en_US"))
        #expect(product.displayPrice == "$1.00")
        await #expect(throws: StoreKitError.self) { try await product.purchase() }
        await #expect(throws: StoreKitError.self) { try await AppStore.sync() }
        #expect(try await collect(Transaction.all).isEmpty)
        // The app transaction comes from the bundle, unsigned.
        guard case .unverified(_, let error) = try await AppTransaction.shared else {
            Issue.record("verified without a store")
            return
        }
        #expect(error == .invalidCertificateChain)
        #expect(AppStore.deviceVerificationID == AppStore.deviceVerificationID)
    }

    @Test func theLocalStoreKeepsItsTransactionsInAFile() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("StoreKitStoreTests-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try makeStore(storageURL: url)
        try await using(store) {
            let theme = try #require(try await Product.products(for: ["theme.dark"]).first)
            _ = try await theme.purchase()
        }
        let reopened = try makeStore(storageURL: url)
        #expect(reopened.verificationKey.rawRepresentation == store.verificationKey.rawRepresentation)
        let history = await reopened.transactions()
        #expect(history.map(\.unsafePayloadValue.productID) == ["theme.dark"])
        #expect(try JSONWebSignature(compactRepresentation: history[0].jwsRepresentation).isValidSignature(for: reopened.verificationKey))
        guard case .verified(let app) = try await reopened.appTransaction(refresh: false) else {
            Issue.record("unverified app transaction")
            return
        }
        #expect(app.environment == .xcode)
    }

    @Test func storefrontsUseAlpha3CountryCodes() {
        #expect(Storefront(countryCode: "us").countryCode == "USA")
        #expect(Storefront(countryCode: "JPN").countryCode == "JPN")
        #expect(Storefront(countryCode: "GB").currency?.identifier == "GBP")
    }

    @Test @MainActor func storeKitOneRequestsProductsAndPays() async throws {
        let store = try makeStore()
        try await using(store) {
            let delegate = ProductsDelegate()
            let request = SKProductsRequest(productIdentifiers: ["pro.monthly", "nope"])
            request.delegate = delegate
            request.start()
            let response = try await delegate.response()
            #expect(response.products.map(\.productIdentifier) == ["pro.monthly"])
            #expect(response.invalidProductIdentifiers == ["nope"])
            let product = try #require(response.products.first)
            #expect(product.subscriptionPeriod?.unit == .month && product.introductoryPrice?.paymentMode == .freeTrial)
            #expect(product.subscriptionGroupIdentifier == "group.pro" && product.discounts.first?.identifier == "comeback")
            #expect(delegate.finished)

            let observer = QueueObserver()
            let queue = SKPaymentQueue.default()
            queue.add(observer)
            defer { queue.remove(observer) }
            queue.add(SKPayment(product: product))
            let states = try await observer.states(until: .purchased)
            #expect(states.first == .purchasing)
            let purchased = try #require(queue.transactions.first { $0.transactionState == .purchased })
            #expect(purchased.transactionIdentifier != nil && purchased.payment.productIdentifier == "pro.monthly")
            queue.finishTransaction(purchased)
            #expect(queue.transactions.allSatisfy { $0 !== purchased })
            try await Task.sleep(for: .milliseconds(100))
            #expect(await store.unfinishedTransactions().isEmpty)
        }
    }

    /// Lets a `Transaction.updates` loop start before something is posted.
    private func waitForListener() async throws {
        try await Task.sleep(for: .milliseconds(200))
    }
}

/// A format style giving a duration's seconds.
private struct DurationSeconds: FormatStyle {
    func format(_ value: Duration) -> Int64 { value.components.seconds }
}

extension Product.SubscriptionPeriod.Unit.FormatStyle {
    fileprivate static var unitName: Self {
        try! JSONDecoder().decode(Self.self, from: Data("{}".utf8))
    }
}

@MainActor private final class ProductsDelegate: NSObject, SKProductsRequestDelegate {
    private(set) var received: SKProductsResponse?
    private(set) var failure: (any Error)?
    private(set) var finished = false

    nonisolated func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        MainActor.assumeIsolated { received = response }
    }

    nonisolated func requestDidFinish(_ request: SKRequest) { MainActor.assumeIsolated { finished = true } }

    nonisolated func request(_ request: SKRequest, didFailWithError error: any Error) {
        MainActor.assumeIsolated { failure = error }
    }

    func response() async throws -> SKProductsResponse {
        for _ in 0..<100 where received == nil && failure == nil { try await Task.sleep(for: .milliseconds(20)) }
        if let failure { throw failure }
        return try #require(received)
    }
}

@MainActor private final class QueueObserver: NSObject, SKPaymentTransactionObserver {
    private(set) var seen: [SKPaymentTransactionState] = []

    nonisolated func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        let states = transactions.map(\.transactionState)
        MainActor.assumeIsolated { seen += states }
    }

    func states(until state: SKPaymentTransactionState) async throws -> [SKPaymentTransactionState] {
        for _ in 0..<100 where !seen.contains(state) { try await Task.sleep(for: .milliseconds(20)) }
        return seen
    }
}
