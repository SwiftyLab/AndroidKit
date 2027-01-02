import Foundation
import StoreKit
import Testing
import UIKit

private final class MissingCatalog: StoreProvider, @unchecked Sendable {
    let canMakePayments = true
    func products(for identifiers: [String]) async throws -> [Product] { [] }
    func transactions() async -> [VerificationResult<Transaction>] { [] }
    func appTransaction(refresh: Bool) async throws -> VerificationResult<AppTransaction> {
        throw StoreKitError.unsupported
    }

    @MainActor func purchase(_ product: Product, options: Set<Product.PurchaseOption>,
                             confirmIn viewController: UIViewController?) async throws -> Product.PurchaseResult {
        Issue.record("Missing products should never reach purchase")
        throw StoreKitError.unsupported
    }
}

private final class ImportedPayment: SKPayment {
    override var productIdentifier: String { "missing-guide" }
    override func copy(with zone: NSZone? = nil) -> Any { productIdentifier }
}

extension StoreKitStoreTests {
    @Suite(.serialized) struct StoreReceiptRefreshTests {
        @Test func aMissingReceiptProducesAnEmptySnapshotAndExplicitRefreshStillThrows() async {
            let provider = MissingCatalog()
            #expect(await provider.appTransactions().isEmpty)
            await #expect(throws: StoreKitError.self) {
                try await provider.appTransaction(refresh: true)
            }
        }

        @Test @MainActor func paymentQueueHandlesForeignCopyAndMissingProductWithoutLosingIdentity() async throws {
            let previous = StoreProviders.current
            StoreProviders.current = MissingCatalog()
            defer { StoreProviders.current = previous }
            let queue = SKPaymentQueue()
            let payment = ImportedPayment()
            queue.add(payment)
            let transaction = try #require(queue.transactions.first)
            #expect(transaction.payment === payment)
            #expect(transaction.transactionState == .purchasing)
            queue.finishTransaction(transaction)
            #expect(queue.transactions.count == 1)
            // Waits with a deadline: a fixed number of yields can run out on a busy machine.
            let deadline = ContinuousClock.now + .seconds(10)
            while transaction.transactionState == .purchasing, ContinuousClock.now < deadline { await Task.yield() }
            #expect(transaction.transactionState == .failed)
            #expect(transaction.error != nil)
            queue.finishTransaction(transaction)
            #expect(queue.transactions.isEmpty)
        }
    }
}
