import Foundation
@testable import StoreKit
import Testing
@testable import UIKit
import UIKitPlatform

private final class ListingApplication: UIApplication {
    nonisolated let inspected = AsyncStream<URL>.makeStream()
    private(set) var opened: [URL] = []

    nonisolated override func canOpenURL(_ url: URL) -> Bool {
        inspected.continuation.yield(url)
        return url.scheme == "https"
    }

    override func open(_ url: URL, options: [UIApplication.OpenExternalURLOptionsKey: Any] = [:],
                       completionHandler completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        opened.append(url)
        completion?(true)
    }
}

@MainActor private final class DecliningStorePresenter: UIViewController {
    var prompts = 0
    override func present(_ viewControllerToPresent: UIViewController, animated flag: Bool, completion: (() -> Void)? = nil) {
        guard let prompt = viewControllerToPresent as? UIAlertController,
              let cancel = prompt.actions.first(where: { $0.style == .cancel }) else {
            Issue.record("A purchase confirmation needs a cancel action")
            return
        }
        prompts += 1
        cancel._handler?(cancel)
        completion?()
    }
}

extension StoreKitStoreTests {
    @Suite struct StoreListingFallbackTests {
        @Test func listingAndPurchaseFallbacksStayInsideTheTestApplication() async throws {
            try await _SharedStateLock.run { try await checkRoutes() }
        }

        @MainActor private func checkRoutes() async throws {
            let oldApp = UIApplication._shared
            let app = ListingApplication()
            UIApplication._shared = app
            let defaults = UserDefaults.standard
            let key = StoreListingReviewProvider.lastOpenedKey
            let saved = defaults.object(forKey: key)
            defaults.removeObject(forKey: key)
            defer {
                defaults.removeObject(forKey: key)
                if let saved { defaults.set(saved, forKey: key) }
                UIApplication._shared = oldApp
            }
            let listing = StoreListingReviewProvider(packageName: "org.example.paints")
            listing.requestReview(in: nil)
            listing.requestReview(in: nil)
            app.inspected.continuation.finish()
            var checks: [URL] = []
            for await url in app.inspected.stream { checks.append(url) }
            #expect(checks.compactMap(\.scheme) == ["market", "https"])
            #expect(app.opened.map(\.host) == ["play.google.com"])
            #expect(app.opened.first?.query == "id=org.example.paints")

            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let window = UIWindow(windowScene: scene)
            let presenter = DecliningStorePresenter()
            window.rootViewController = presenter
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.windowScene = nil }
            let emptyScene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            try #require(StoreUI.topViewController(in: emptyScene) === presenter)
            let item = Product(id: "blue", type: .consumable, displayName: "Blue", description: "Pigment", price: 1)
            let provider = LocalStoreProvider(products: [item])
            let result = try await provider.purchase(item, options: [], confirmIn: nil)
            if case .userCancelled = result {} else { Issue.record("Expected local cancellation") }
            #expect(presenter.prompts == 1)
            #expect(await provider.transactions().isEmpty)
        }

        @Test @MainActor func partialSubscriptionHistorySurvivesAPlanChange() async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: url) }
            let date = Date(timeIntervalSince1970: 1_700_000_000)
            let prior = StoredTransaction(id: 19, originalID: 10, productID: "starter", purchaseDate: date,
                expirationDate: nil, quantity: 1, reason: "PURCHASE", appAccountToken: nil,
                isConsumable: false, offerID: nil, offerType: nil)
            var history = StoredState()
            history.records = [prior]
            try JSONEncoder().encode(history).write(to: url)
            let group = Product.SubscriptionInfo(subscriptionGroupID: "tools", subscriptionPeriod: .monthly)
            let items = ["starter", "studio"].map {
                Product(id: $0, type: .autoRenewable, displayName: $0, description: "Drawing tools",
                        price: 5, subscription: group)
            }
            let provider = LocalStoreProvider(products: items, storageURL: url)
            provider.confirmsPurchases = false
            let initial = try #require(await provider.transactions().first?.unsafePayloadValue)
            #expect(initial.originalID == 10 && initial.originalPurchaseDate == date)
            let result = try await provider.purchase(items[1], options: [], confirmIn: nil)
            guard case .success(let upgrade) = result else {
                Issue.record("Local subscription upgrade failed")
                return
            }
            #expect(upgrade.unsafePayloadValue.originalID == 10)
            #expect(upgrade.unsafePayloadValue.expirationDate != nil)
            let restored = LocalStoreProvider(products: items, storageURL: url)
            let records = await restored.transactions().map(\.unsafePayloadValue)
            #expect(records.count == 2)
            #expect(records.first(where: { $0.id == 19 })?.isUpgraded == true)
        }

        @Test func invalidVendorPriceCannotGenerateMalformedProductJSON() throws {
            let invalid = Product(id: "retired", type: .consumable, displayName: "Old",
                                  description: "", price: .nan, displayPrice: "Unavailable")
            #expect(invalid.jsonRepresentation.isEmpty)
            let valid = Product(id: "new", type: .consumable, displayName: "New", description: "", price: 2)
            let object = try #require(try JSONSerialization.jsonObject(with: valid.jsonRepresentation) as? [String: Any])
            #expect(object["price"] as? Int == 2)
        }
    }
}
