import _CryptoExtras
import CryptoKit
import Foundation
import StoreKit
import Testing
import UIKitPlatform

/// StoreKit on Google Play Billing: Play's products, purchases and their signatures as StoreKit's values.
@Suite struct PlayBillingTests {
    /// A licensing key like the Play Console's, made for the test.
    static let key = try! _RSA.Signing.PrivateKey(keySize: .bits2048)

    static var info: [String: Any] {
        ["PlayBillingConsumables": ["coins"], "PlayBillingPublicKey": key.publicKey.derRepresentation.base64EncodedString()]
    }

    static func price(_ micros: Int, _ formatted: String) -> PlayJSON {
        ["micros": .number(Double(micros)), "currency": "USD", "formatted": .string(formatted)]
    }

    /// A pricing phase of a subscription offer.
    static func phase(_ period: String, cycles: Int, recurrence: Int, micros: Int, _ formatted: String) -> PlayJSON {
        ["period": .string(period), "cycles": .number(Double(cycles)), "recurrence": .number(Double(recurrence)),
         "micros": .number(Double(micros)), "currency": "USD", "formatted": .string(formatted)]
    }

    static let catalog: PlayJSON = .array([
        ["id": "coins", "type": "inapp", "name": "Coins", "description": "A bag of coins", "price": price(990_000, "$0.99")],
        ["id": "dark_theme", "type": "inapp", "name": "Dark theme", "description": "", "price": price(2_490_000, "$2.49")],
        ["id": "plus", "type": "subs", "name": "Plus", "description": "Everything", "offers": [
            ["basePlanId": "monthly", "offerToken": "token-base", "phases": [
                phase("P1M", cycles: 0, recurrence: 1, micros: 4_990_000, "$4.99"),
            ]],
            ["basePlanId": "monthly", "offerId": "trial", "offerToken": "token-trial", "phases": [
                phase("P1W", cycles: 1, recurrence: 2, micros: 0, "Free"),
                phase("P1M", cycles: 0, recurrence: 1, micros: 4_990_000, "$4.99"),
            ]],
        ]],
    ])

    /// A purchase as the bridge encodes it, signed with the test's key unless `signature` is given.
    static func purchase(_ product: String, token: String, state: Int = 1, acknowledged: Bool = false,
                         account: String? = nil, signature: String? = nil, time: Double = 1_767_225_600_000) -> PlayJSON {
        let original = "{\"productId\":\"\(product)\",\"purchaseToken\":\"\(token)\"}"
        let signed = signature ?? (try! key.signature(for: Insecure.SHA1.hash(data: Data(original.utf8)), padding: .insecurePKCS1v1_5))
            .rawRepresentation.base64EncodedString()
        var fields: [String: PlayJSON] = [
            "products": [.string(product)], "purchaseToken": .string(token), "purchaseTime": .number(time), "state": .number(Double(state)),
            "acknowledged": .bool(acknowledged), "autoRenewing": false, "quantity": 1, "orderId": "GPA.0000-0000",
            "originalJson": .string(original), "signature": .string(signed),
        ]
        if let account { fields["accountId"] = .string(account) }
        return .object(fields)
    }

    static func store(_ configure: (FakePlayLibraries) -> Void = { _ in }, info: [String: Any] = PlayBillingTests.info)
        -> (FakePlayLibraries, PlayBillingStoreProvider) {
        let play = FakePlayLibraries(available: ["Billing"])
        play.answer("Billing", "products", with: .succeeded(["products": catalog]))
        configure(play)
        return (play, PlayBillingStoreProvider(libraries: { play }, infoDictionary: info))
    }

    @Test func productsArePlaysCatalogInTheOrderAsked() async throws {
        let (play, store) = Self.store()
        let products = try await store.products(for: ["plus", "missing", "dark_theme", "coins"])
        #expect(products.map(\.id) == ["plus", "dark_theme", "coins"])
        #expect(play.calls.first?.arguments["ids"] == ["plus", "missing", "dark_theme", "coins"])
        let coins = try #require(products.last)
        // lint-allow: description: Product.description is StoreKit's product description from the store, not debug text.
        #expect(coins.type == .consumable && coins.displayName == "Coins" && coins.description == "A bag of coins")
        #expect(coins.price == Decimal(string: "0.99") && coins.displayPrice == "$0.99")
        #expect(products[1].type == .nonConsumable && products[1].price == Decimal(string: "2.49"))
        let plus = try #require(products.first)
        #expect(plus.type == .autoRenewable && plus.price == Decimal(string: "4.99") && plus.displayPrice == "$4.99")
        let subscription = try #require(plus.subscription)
        #expect(subscription.subscriptionGroupID == "plus" && subscription.subscriptionPeriod == .monthly)
        let trial = try #require(subscription.introductoryOffer)
        #expect(trial.id == "trial" && trial.type == .introductory && trial.paymentMode == .freeTrial)
        #expect(trial.period == .weekly && trial.periodCount == 1 && trial.price == 0)
    }

    @Test func withoutBillingNothingSells() async throws {
        let store = PlayBillingStoreProvider(libraries: { FakePlayLibraries(available: []) }, infoDictionary: Self.info)
        #expect(!store.canMakePayments)
        #expect(try await store.products(for: ["coins"]).isEmpty)
        #expect(await store.transactions().isEmpty)
        let product = Product(id: "coins", type: .consumable, displayName: "Coins", description: "", price: 1)
        await #expect(throws: StoreKitError.self) { try await store.purchase(product, options: [], confirmIn: nil) }
    }

    @Test @MainActor func aSubscriptionIsBoughtOnItsBasePlanForTheAccount() async throws {
        let account = UUID()
        let (play, store) = Self.store { play in
            play.answer("Billing", "purchase") { arguments in
                .succeeded(["purchases": [Self.purchase("plus", token: "t-plus", account: arguments["accountId"]?.string)]])
            }
        }
        #expect(store.canMakePayments)
        let plus = try #require(try await store.products(for: ["plus"]).first)
        let result = try await store.purchase(plus, options: [.appAccountToken(account)], confirmIn: nil)
        let sent = try #require(play.calls.first { $0.operation == "purchase" })
        #expect(sent.arguments["id"] == "plus" && sent.arguments["offerToken"] == "token-base")
        guard case .success(.verified(let transaction)) = result else {
            Issue.record("expected a verified purchase, got \(result)")
            return
        }
        #expect(transaction.productID == "plus" && transaction.productType == .autoRenewable)
        #expect(transaction.subscriptionGroupID == "plus" && transaction.appAccountToken == account)
        #expect(transaction.purchaseDate == Date(timeIntervalSince1970: 1_767_225_600))
        #expect(transaction.price == Decimal(string: "4.99") && transaction.currency == Locale.Currency("USD"))
    }

    @Test @MainActor func aPromotionalOfferIsBoughtWithItsToken() async throws {
        let (play, store) = Self.store { $0.answer("Billing", "purchase", with: .succeeded(["purchases": [Self.purchase("plus", token: "t")]])) }
        let plus = try #require(try await store.products(for: ["plus"]).first)
        _ = try await store.purchase(plus, options: Set(Product.PurchaseOption.promotionalOffer("trial", compactJWS: "jws")), confirmIn: nil)
        #expect(play.calls.last?.arguments["offerToken"] == "token-trial")
        await #expect(throws: Product.PurchaseError.invalidOfferIdentifier) {
            try await store.purchase(plus, options: Set(Product.PurchaseOption.promotionalOffer("nope", compactJWS: "jws")), confirmIn: nil)
        }
    }

    @Test @MainActor func purchasesEndAsPlayEndsThem() async throws {
        let (play, store) = Self.store()
        let coins = try #require(try await store.products(for: ["coins"]).first)
        play.answer("Billing", "purchase", with: .cancelled)
        guard case .userCancelled = try await store.purchase(coins, options: [], confirmIn: nil) else {
            Issue.record("a cancelled sheet didn't end userCancelled")
            return
        }
        play.answer("Billing", "purchase", with: .succeeded(["purchases": [Self.purchase("coins", token: "t", state: 2)]]))
        guard case .pending = try await store.purchase(coins, options: [], confirmIn: nil) else {
            Issue.record("a purchase waiting for payment didn't end pending")
            return
        }
        play.answer("Billing", "purchase", with: .failed(code: 7, message: "owned"))
        await #expect(throws: Product.PurchaseError.purchaseNotAllowed) { try await store.purchase(coins, options: [], confirmIn: nil) }
        play.answer("Billing", "purchase", with: .failed(code: 12, message: "offline"))
        await #expect(throws: StoreKitError.self) { try await store.purchase(coins, options: [], confirmIn: nil) }
    }

    @Test func transactionsAreTheUsersPurchasesNewestFirst() async throws {
        let (_, store) = Self.store { play in
            play.answer("Billing", "purchases", with: .succeeded(["purchases": [
                Self.purchase("dark_theme", token: "old", acknowledged: true, time: 1_000_000),
                Self.purchase("coins", token: "new", time: 2_000_000),
                Self.purchase("coins", token: "waiting", state: 2, time: 3_000_000),
            ]]))
        }
        let all = await store.transactions().map(\.unsafePayloadValue)
        #expect(all.map(\.productID) == ["coins", "dark_theme"])
        #expect(all.map(\.productType) == [.consumable, .nonConsumable])
        #expect(await store.unfinishedTransactions().map(\.unsafePayloadValue.productID) == ["coins"])
        // A purchase keeps its ID from one launch to the next.
        let (_, relaunched) = Self.store { $0.answer("Billing", "purchases", with: .succeeded(["purchases": [Self.purchase("coins", token: "new")]])) }
        #expect(await relaunched.transactions().map(\.unsafePayloadValue.id) == [all[0].id])
        #expect(all[0].id != all[1].id)
    }

    @Test func finishingConsumesConsumablesAndAcknowledgesTheRest() async throws {
        let (play, store) = Self.store { play in
            play.answer("Billing", "purchases", with: .succeeded(["purchases": [
                Self.purchase("coins", token: "t-coins"), Self.purchase("dark_theme", token: "t-theme"),
            ]]))
            play.answer("Billing", "consume", with: .succeeded([:]))
            play.answer("Billing", "acknowledge", with: .succeeded([:]))
        }
        for result in await store.unfinishedTransactions() { await store.finish(result.unsafePayloadValue) }
        let finishing = play.calls.filter { $0.operation == "consume" || $0.operation == "acknowledge" }
            .map { "\($0.operation) \($0.arguments["purchaseToken"]?.string ?? "")" }
        #expect(finishing.sorted() == ["acknowledge t-theme", "consume t-coins"])
    }

    /// The one transaction Play has, as a store with `info` reads it.
    private func only(_ purchase: PlayJSON, info: [String: Any] = PlayBillingTests.info) async throws -> VerificationResult<Transaction> {
        let (_, store) = Self.store({ $0.answer("Billing", "purchases", with: .succeeded(["purchases": [purchase]])) }, info: info)
        return try #require(await store.transactions().first)
    }

    @Test func onlyPlaysSignatureVerifies() async throws {
        let forged = Self.purchase("coins", token: "t", signature: Data(repeating: 7, count: 256).base64EncodedString())
        guard case .unverified(_, .invalidSignature) = try await only(forged) else {
            Issue.record("a forged signature verified")
            return
        }
        guard case .unverified(_, .invalidCertificateChain) = try await only(Self.purchase("coins", token: "t"), info: [:]) else {
            Issue.record("verified without the app's key")
            return
        }
        guard case .verified = try await only(Self.purchase("coins", token: "t")) else {
            Issue.record("Play's signature didn't verify")
            return
        }
    }

    @Test func whenPlayRefusesBillingNothingCanBePaid() async throws {
        let (play, store) = Self.store()
        #expect(store.canMakePayments)
        play.answer("Billing", "products", with: .failed(code: 3, message: "billing unavailable"))
        await #expect(throws: StoreKitError.self) { try await store.products(for: ["coins"]) }
        #expect(!store.canMakePayments)
        play.answer("Billing", "products", with: .succeeded(["products": Self.catalog]))
        #expect(try await store.products(for: ["coins"]).count == 1)
        #expect(store.canMakePayments)
    }

    @Test func theStorefrontIsPlaysBillingCountry() async {
        let (_, store) = Self.store { $0.answer("Billing", "country", with: .succeeded(["countryCode": "CA"])) }
        #expect(await store.storefront()?.countryCode == "CAN")
    }

    @Test func purchasesMadeOutsideTheAppReachTransactionUpdates() async throws {
        let (play, store) = Self.store()
        #expect(store.canMakePayments)
        var updates = Transaction.updates.makeAsyncIterator()
        // A product ID no other test posts, as other suites' transactions reach the same stream.
        let product = "gift-" + UUID().uuidString
        play.send("Billing", ["type": "purchases", "purchases": [Self.purchase(product, token: "t-gift")]])
        var received: Transaction?
        while let update = await updates.next() {
            if update.unsafePayloadValue.productID == product { received = update.unsafePayloadValue; break }
        }
        #expect(received?.productType == .nonConsumable)
    }
}
