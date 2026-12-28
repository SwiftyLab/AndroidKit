import Foundation
@testable import StoreKit
import Testing
@testable import UIKit
import UIKitPlatform

@Suite struct StoreOfferConfigurationTests {
    @Test func malformedOffersAreSkippedAndFallbacksPreserveTheValidPlan() throws {
        let json = """
        {"products":[{"productID":"brush","displayPrice":"n/a"},{}],
         "subscriptionGroups":[{},{"name":"Tools","subscriptions":[
          {"productID":"missing.period"},
          {"productID":"tools.monthly","recurringSubscriptionPeriod":"P1M","displayPrice":4,
           "winbackOffers":[{},{"internalID":"return","subscriptionPeriod":"P1W","displayPrice":"1.50"}]}
         ]}]}
        """
        let catalog = try StoreConfiguration(data: Data(json.utf8))
        #expect(catalog.products.map(\.id) == ["brush", "tools.monthly"])
        let brush = try #require(catalog.products.first)
        #expect(brush.displayName == "brush" && brush.price == 0 && !brush.isFamilyShareable)
        let plan = try #require(catalog.products.last?.subscription)
        #expect(plan.subscriptionGroupID == "Tools")
        #expect(plan.winBackOffers.count == 1)
        let offer = try #require(plan.winBackOffers.first)
        #expect(offer.id == "return" && offer.periodCount == 1)
        #expect(offer.price == Decimal(1.5) && offer.paymentMode == .payAsYouGo)
        let empty = try StoreConfiguration(data: Data("{}".utf8))
        #expect(empty.products.isEmpty)
    }

    @Test func storefrontCallbacksAreIdentifiedByRegistration() {
        let first = Product.PurchaseOption.onStorefrontChange { $0.countryCode == "USA" }
        let second = Product.PurchaseOption.onStorefrontChange { $0.countryCode == "USA" }
        #expect(Set([first, first, second]).count == 2)
        #expect(first.shouldContinuePurchase?(Storefront(countryCode: "USA")) == true)
        #expect(first.shouldContinuePurchase?(Storefront(countryCode: "CAN")) == false)
    }

    @Test func verificationErrorsSurviveConversionAcrossStorePayloadTypes() {
        typealias Source = VerificationResult<Data>.VerificationError
        typealias Target = VerificationResult<Product>.VerificationError
        let errors: [Source] = [.revokedCertificate, .invalidCertificateChain, .invalidDeviceVerification,
                                .invalidEncoding, .invalidSignature, .missingRequiredProperties]
        for error in errors {
            let target = Target(error)
            #expect(Source(target) == error)
        }
    }

    @Test func onlyTheFirstSubscriberReceivesPendingStoreMessages() async {
        let hub = StoreBroadcast<Int>(holdsUntilListened: true)
        hub.send(1)
        #expect(hub.listenerCount == 0)
        var first = hub.stream().makeAsyncIterator()
        var second = hub.stream().makeAsyncIterator()
        #expect(hub.listenerCount == 2)
        hub.send(2)
        #expect(await first.next() == 1)
        #expect(await first.next() == 2)
        #expect(await second.next() == 2)
    }

    private final class Completion: NSObject, SKRequestDelegate {
        let events = AsyncStream<Bool>.makeStream()
        func requestDidFinish(_ request: SKRequest) { events.continuation.yield(true) }
        func request(_ request: SKRequest, didFailWithError error: any Error) { events.continuation.yield(false) }
    }

    @MainActor @Test func baseRequestReportsCompletionToTheDelegate() async {
        let delegate = Completion()
        let request = SKRequest()
        request.delegate = delegate
        var events = delegate.events.stream.makeAsyncIterator()
        request.start()
        #expect(await events.next() == true)
        delegate.events.continuation.finish()
    }
}

@MainActor private final class PurchasePresenter: UIViewController {
    var choice = 0
    var choices: [String] = []

    override func present(_ viewControllerToPresent: UIViewController, animated flag: Bool, completion: (() -> Void)? = nil) {
        guard let alert = viewControllerToPresent as? UIAlertController else {
            Issue.record("Expected a purchase confirmation")
            return
        }
        let action = alert.actions[choice]
        choices.append(action.title ?? "")
        action._handler?(action)
        completion?()
    }
}

extension StoreKitStoreTests {
    @Suite struct StoreMessageDeliveryTests {
        private final class Sales: NSObject, SKPaymentTransactionObserver {
            let quantities = AsyncStream<Int>.makeStream()
            func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
                for sale in transactions where sale.payment.productIdentifier == "ink" {
                    quantities.continuation.yield(sale.payment.quantity)
                }
            }
        }

        @Test func decliningThenAcceptingAQuantityCreatesOnlyOneSale() async throws {
            try await _SharedStateLock.run { try await confirm() }
        }

        @MainActor private func confirm() async throws {
            let saved = UIApplication._shared
            UIApplication._shared = UIApplication()
            defer { UIApplication._shared = saved }
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let window = UIWindow(windowScene: scene)
            let presenter = PurchasePresenter()
            window.rootViewController = presenter
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.windowScene = nil }
            try #require(presenter.view.window != nil)
            let product = Product(id: "ink", type: .consumable, displayName: "Ink", description: "Blue ink", price: 3)
            let store = LocalStoreProvider(products: [product])
            let declined = try await store.purchase(product, options: [.quantity(2)], confirmIn: presenter)
            if case .userCancelled = declined {} else { Issue.record("Expected cancellation") }
            #expect(await store.transactions().isEmpty)
            presenter.choice = 1
            let purchase = try await store.purchase(product, options: [.quantity(2)], confirmIn: presenter)
            guard case .success(let receipt) = purchase else { Issue.record("Expected purchase"); return }
            #expect(receipt.unsafePayloadValue.purchasedQuantity == 2)
            #expect(await store.transactions().count == 1)
            #expect(presenter.choices == ["Cancel", "Buy"])

            let previous = StoreProviders.current
            StoreProviders.current = store
            defer { StoreProviders.current = previous }
            let queue = SKPaymentQueue()
            let observer = Sales()
            var sales = observer.quantities.stream.makeAsyncIterator()
            defer { queue.remove(observer); observer.quantities.continuation.finish() }
            queue.add(observer)
            #expect(await sales.next() == 2)
            #expect(queue.transactions.first?.transactionState == .purchased)
        }
    }
}
