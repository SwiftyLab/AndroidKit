import Foundation
import StoreKit
import Testing

@available(*, deprecated)
private final class RestorationListener: NSObject, SKPaymentTransactionObserver {
    let reports = AsyncStream<[SKPaymentTransaction]>.makeStream()

    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {}

    func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue) {
        reports.continuation.yield(queue.transactions.filter { $0.transactionState == .restored })
    }

    func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: any Error) {
        Issue.record(error)
        reports.continuation.finish()
    }
}

@available(*, deprecated)
private final class DefaultStoreObserver: NSObject, SKPaymentTransactionObserver, SKRequestDelegate, SKPaymentQueueDelegate {
    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {}
}

extension StoreKitStoreTests {
    @Suite(.serialized) struct StoreRestoreJourneyTests {
        @available(*, deprecated)
        @MainActor @Test func restoreFiltersByAccountBeforeDeliveringAPurchasedOriginal() async throws {
            let product = Product(id: "archive", type: .nonConsumable, displayName: "Archive", description: "Access", price: 3)
            let store = LocalStoreProvider(products: [product])
            store.confirmsPurchases = false
            let original = StoreProviders.current
            StoreProviders.current = store
            defer { StoreProviders.current = original }
            #expect(SKPaymentQueue.canMakePayments())
            let account = UUID()
            guard case .success(let receipt) = try await product.purchase(options: [.appAccountToken(account)]) else {
                Issue.record("Archive purchase did not finish")
                return
            }
            let sale = receipt.unsafePayloadValue
            await sale.finish()
            let queue = SKPaymentQueue()
            let listener = RestorationListener()
            var reports = listener.reports.stream.makeAsyncIterator()
            queue.add(listener)
            defer {
                queue.remove(listener)
                listener.reports.continuation.finish()
            }
            queue.restoreCompletedTransactions(withApplicationUsername: UUID().uuidString)
            #expect(await reports.next()?.isEmpty == true)
            queue.restoreCompletedTransactions()
            let report = try #require(await reports.next())
            let restored = try #require(report.first)
            let initial = try #require(restored.original)
            #expect(report.count == 1 && restored.error == nil && initial.transactionState == .purchased)
            #expect(restored.transactionDate == sale.purchaseDate && restored.transactionIdentifier == String(sale.id))
            #expect(initial.payment.productIdentifier == product.id && restored.payment.productIdentifier == product.id)
            let fallback = DefaultStoreObserver()
            #expect(fallback.paymentQueue(queue, shouldContinue: restored, in: SKStorefront()))
            #expect(fallback.paymentQueueShouldShowPriceConsent(queue))
            #expect(fallback.paymentQueue(queue, shouldAddStorePayment: restored.payment, for: SKProduct()))
            fallback.paymentQueue(queue, restoreCompletedTransactionsFailedWithError: SKError(.paymentCancelled))
            fallback.paymentQueueRestoreCompletedTransactionsFinished(queue)
            fallback.paymentQueueDidChangeStorefront(queue)
            fallback.paymentQueue(queue, didRevokeEntitlementsForProductIdentifiers: [product.id])
            #expect(queue.transactions.contains { $0 === restored })
        }

        @available(*, deprecated)
        @MainActor @Test func cancelledProductRequestLeavesAnEmptyCatalog() {
            let request = SKProductsRequest(productIdentifiers: ["missing"])
            let delegate = DefaultStoreObserver()
            request.delegate = delegate
            request.cancel()
            delegate.request(request, didFailWithError: SKError(.storeProductNotAvailable))
            delegate.requestDidFinish(request)
            #expect(request.delegate === delegate)
            let response = SKProductsResponse()
            #expect(response.products.isEmpty && response.invalidProductIdentifiers.isEmpty)
            #expect(SKProduct().productIdentifier.isEmpty && SKStorefront().countryCode.isEmpty)
            let period = SKProductSubscriptionPeriod()
            #expect(period.numberOfUnits == 1 && period.unit == .month)
            let discount = SKProductDiscount()
            #expect(discount.identifier == nil && discount.price.intValue == 0)
        }
    }
}
