import Foundation
import StoreKit
import Testing
import UIKit
import UIKitPlatform

// The enclosing suite serializes StoreProviders.current. A window also needs UIKit's cross-target lock.
private struct StoreWindowScope: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        guard testCase != nil else { return try await function() }
        try await _SharedStateLock.run(function)
    }
}

private final class RedemptionStore: StoreProvider, @unchecked Sendable {
    let canMakePayments = true
    let sale = Transaction(id: 17, productID: "pass", productType: .nonConsumable, storefront: Storefront(countryCode: "USA"))
    @MainActor var groups: [String?] = []
    @MainActor var presenters: [UIViewController?] = []

    func products(for identifiers: [String]) async throws -> [Product] { [] }
    func transactions() async -> [VerificationResult<Transaction>] { [.verified(sale)] }
    @MainActor func purchase(_ product: Product, options: Set<Product.PurchaseOption>,
                             confirmIn viewController: UIViewController?) async throws -> Product.PurchaseResult {
        throw StoreKitError.unsupported
    }

    @MainActor func showManageSubscriptions(in scene: UIWindowScene, subscriptionGroupID: String?) async throws {
        groups.append(subscriptionGroupID)
    }

    @MainActor func presentOfferCodeRedeemSheet(from viewController: UIViewController?,
                                                options: Set<RedeemOption>) async throws -> VerificationResult<Transaction> {
        presenters.append(viewController)
        return .verified(sale)
    }
}

extension StoreKitStoreTests {
    @Suite(.serialized, StoreWindowScope()) @MainActor struct StoreProviderJourneyTests {
        @available(*, deprecated)
        @Test func subscriptionCanBePurchasedObservedAndRefunded() async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".storekit")
            let catalog = """
            {"subscriptionGroups":[{"id":"library","name":"Library","subscriptions":[{
                "productID":"shelf","referenceName":"Shelf","displayPrice":"3.00","groupNumber":1,
                "subscriptionGroupID":"library","type":"RecurringSubscription","recurringSubscriptionPeriod":"P1M",
                "familyShareable":false,"localizations":[]
            }]}]}
            """
            try Data(catalog.utf8).write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            let store = try LocalStoreProvider(configurationURL: url)
            let prior = StoreProviders.current
            StoreProviders.current = store
            defer { StoreProviders.current = prior }
            #expect(store.confirmsPurchases && !store.asksToBuy && store.nextPurchaseError == nil)
            store.confirmsPurchases = false
            let product = try #require(store.products.first)
            let plan = try #require(product.subscription)
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let window = UIWindow(windowScene: scene)
            defer { window.windowScene = nil }
            let controller = UIViewController()
            store.nextPurchaseError = Product.PurchaseError.invalidQuantity
            await #expect(throws: Product.PurchaseError.invalidQuantity) { try await product.purchase(confirmIn: controller) }
            #expect(store.nextPurchaseError == nil)
            guard case .success(let receipt) = try await product.purchase(confirmIn: scene) else {
                Issue.record("The local store did not complete the sale")
                return
            }
            let sale = receipt.unsafePayloadValue
            #expect(await product.currentEntitlement?.unsafePayloadValue.id == sale.id)
            let statuses = try await plan.status
            let status = try #require(statuses.first)
            #expect(status.state.localizedDescription == "Subscribed")
            var changes = Product.SubscriptionInfo.Status.updates.makeAsyncIterator()
            StoreProviders.post(status)
            #expect(await changes.next() == status)
            var all = Product.SubscriptionInfo.Status.all.makeAsyncIterator()
            let group = try #require(await all.next())
            #expect(group.groupID == plan.subscriptionGroupID && group.statuses.first?.transaction.unsafePayloadValue.id == sale.id)
            #expect(await all.next() == nil)
            #expect(try await sale.beginRefundRequest(in: scene) == .success)
            await #expect(throws: Transaction.RefundRequestError.duplicateRequest) {
                try await Transaction.beginRefundRequest(for: sale.id, in: scene)
            }
            #expect(await product.currentEntitlement == nil)
            #expect(try await plan.status.first?.state == .revoked)
        }

        @available(*, deprecated)
        @Test func sceneRoutesMessagesAndRedemptionsThroughTheInstalledProvider() async throws {
            let original = StoreProviders.current
            defer { StoreProviders.current = original }
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let window = UIWindow(windowScene: scene)
            defer { window.windowScene = nil }
            let provider = RedemptionStore()
            StoreProviders.current = provider
            try await AppStore.showManageSubscriptions(in: scene)
            try await AppStore.showManageSubscriptions(in: scene, subscriptionGroupID: "library")
            #expect(provider.groups == [nil, "library"])
            try await AppStore.presentOfferCodeRedeemSheet(in: scene)
            let controller = UIViewController()
            let redeemed = try await AppStore.presentOfferCodeRedeemSheet(from: controller)
            #expect(provider.presenters.count == 2 && provider.presenters[1] === controller)
            #expect(redeemed.unsafePayloadValue.id == provider.sale.id)
            await redeemed.unsafePayloadValue.finish()
            try await AppStore.sync()
            #expect(await provider.unfinishedTransactions().isEmpty)
            #expect(try await provider.subscriptionStatuses(subscriptionGroupID: "library").isEmpty)
            #expect(await AppStore.ageRatingCode == nil)
            var history = AppTransaction.all.makeAsyncIterator()
            let app = try #require(await history.next())
            #expect(!app.unsafePayloadValue.appTransactionID.isEmpty)
            #expect(await history.next() == nil)
            let reviews = NoReviewProvider()
            let originalReviews = ReviewProviders.current
            ReviewProviders.current = reviews
            SKStoreReviewController.requestReview()
            SKStoreReviewController.requestReview(in: scene)
            AppStore.requestReview(in: scene)
            ReviewProviders.current = originalReviews
            #expect(reviews.requestCount == 3)
            let listing = StoreListingReviewProvider(packageName: "example.store", minimumInterval: 86_400)
            #expect(listing.packageName == "example.store" && listing.minimumInterval == 86_400)
            var messages = StoreKit.Message.messages.makeAsyncIterator()
            let message = StoreKit.Message(reason: .init(rawValue: 2))
            StoreProviders.post(message)
            let received = try #require(await messages.next())
            #expect(received.reason == .billingIssue && received.reason.localizedDescription.contains("payment"))
            #expect(Set([received, message, StoreKit.Message(reason: .billingIssue)]).count == 2)
            #expect(throws: StoreKitError.self) { try received.display(in: scene) }
            StoreProviders.current = UnavailableStoreProvider()
            await #expect(throws: Transaction.RefundRequestError.failed) { try await provider.sale.beginRefundRequest(in: scene) }
            await #expect(throws: StoreKitError.self) { try await AppStore.presentOfferCodeRedeemSheet(from: controller) }
            let storefront = await Storefront.current
            #expect(storefront?.countryCode == SKPaymentQueue().storefront?.countryCode)
        }
    }
}
