import StoreKit
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var storeKit: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Products and purchases", subtitle: "Product.products(for:), purchase(), entitlements, restore") {
                StoreProductsDemoViewController()
            },
            FrameworkDemo(title: "Subscriptions", subtitle: "Subscription statuses, renewal info, offers, manage subscriptions") {
                StoreSubscriptionsDemoViewController()
            },
            FrameworkDemo(title: "Transaction updates and StoreKit 1", subtitle: "Transaction.updates, SKPaymentQueue, Ask to Buy, reviews") {
                StoreUpdatesDemoViewController()
            },
        ]
    }
}

/// The store the demos sell from. On Android it's a local store reading the StoreKit configuration below (nothing is
/// charged); on iOS it's the App Store, which has none of these products.
@MainActor enum DemoStore {
    static let productIDs = ["demo.gems.50", "demo.adfree", "demo.premium.monthly", "demo.premium.yearly"]
    static let groupID = "demo.premium"

    static func prepare() {
        #if os(Android)
        guard !(StoreProviders.current is LocalStoreProvider) else { return }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = folder.appendingPathComponent("demo-store.json")
        if let store = try? LocalStoreProvider(configurationData: Data(configuration.utf8), storageURL: url) {
            StoreProviders.current = store
        }
        #endif
    }

    #if os(Android)
    static var local: LocalStoreProvider? { StoreProviders.current as? LocalStoreProvider }
    #endif

    static func describe(_ result: VerificationResult<Transaction>) -> String {
        let transaction = result.unsafePayloadValue
        let check: String
        switch result {
        case .verified: check = "verified"
        case .unverified(_, let error): check = "unverified (\(error))"
        }
        var text = "#\(transaction.id) \(transaction.productID) x\(transaction.purchasedQuantity), \(check)"
        if let expiration = transaction.expirationDate { text += ", until \(expiration.formatted(date: .abbreviated, time: .shortened))" }
        if transaction.revocationDate != nil { text += ", refunded" }
        return text
    }

    static let configuration = """
        {
          "settings": { "_storefront": "USA" },
          "products": [
            { "displayPrice": "0.99", "familyShareable": false, "productID": "demo.gems.50", "referenceName": "Gems",
              "type": "Consumable", "localizations": [ { "description": "A handful of gems", "displayName": "50 Gems", "locale": "en_US" } ] },
            { "displayPrice": "2.99", "familyShareable": true, "productID": "demo.adfree", "referenceName": "Ad-free",
              "type": "NonConsumable", "localizations": [ { "description": "No more banners", "displayName": "Ad-Free", "locale": "en_US" } ] }
          ],
          "subscriptionGroups": [
            { "id": "demo.premium", "name": "Premium", "localizations": [ { "displayName": "Premium", "locale": "en_US" } ],
              "subscriptions": [
                { "displayPrice": "3.99", "groupNumber": 2, "productID": "demo.premium.monthly", "recurringSubscriptionPeriod": "P1M",
                  "referenceName": "Monthly", "subscriptionGroupID": "demo.premium", "type": "RecurringSubscription",
                  "introductoryOffer": { "numberOfPeriods": 1, "paymentMode": "free", "subscriptionPeriod": "P1W" },
                  "localizations": [ { "description": "All features, billed monthly", "displayName": "Premium Monthly", "locale": "en_US" } ] },
                { "displayPrice": "29.99", "groupNumber": 1, "productID": "demo.premium.yearly", "recurringSubscriptionPeriod": "P1Y",
                  "referenceName": "Yearly", "subscriptionGroupID": "demo.premium", "type": "RecurringSubscription",
                  "localizations": [ { "description": "All features, billed yearly", "displayName": "Premium Yearly", "locale": "en_US" } ] }
              ] }
          ]
        }
        """
}

/// A scrolling column of rows, shared by the store demos.
class StoreDemoBaseViewController: UIViewController {
    let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        DemoStore.prepare()
        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    @discardableResult
    func addLabel(_ text: String = "", style: UIFont.TextStyle = .body, color: UIColor = .label) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.textColor = color
        label.numberOfLines = 0
        stack.addArrangedSubview(label)
        return label
    }

    @discardableResult
    func addButton(_ title: String, action: @escaping @MainActor () async -> Void) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        let button = UIButton(configuration: configuration)
        button.addAction(UIAction { _ in Task { await action() } }, for: .touchUpInside)
        stack.addArrangedSubview(button)
        return button
    }

    var windowScene: UIWindowScene? { view.window?.windowScene }
}

/// Lists the products with their prices, buys them, and shows the entitlements and each purchase's outcome.
final class StoreProductsDemoViewController: StoreDemoBaseViewController {
    private let statusLabel = UILabel()
    private let resultLabel = UILabel()
    private let entitlementsLabel = UILabel()
    private let productsStack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Products and purchases"
        addLabel("Products", style: .headline)
        stack.addArrangedSubview(statusLabel)
        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        productsStack.axis = .vertical
        productsStack.spacing = 8
        stack.addArrangedSubview(productsStack)
        addLabel("Last purchase", style: .headline)
        resultLabel.numberOfLines = 0
        resultLabel.text = "Nothing bought yet."
        stack.addArrangedSubview(resultLabel)
        addLabel("Current entitlements", style: .headline)
        entitlementsLabel.numberOfLines = 0
        stack.addArrangedSubview(entitlementsLabel)
        addButton("Restore Purchases") { [weak self] in
            do {
                try await AppStore.sync()
                self?.resultLabel.text = "Restored."
            } catch {
                self?.resultLabel.text = "Restore failed: \(error.localizedDescription)"
            }
            await self?.refreshEntitlements()
        }
        Task { await load() }
    }

    private func load() async {
        let storefront = await Storefront.current
        statusLabel.text = "Can make payments: \(AppStore.canMakePayments). Storefront: \(storefront?.countryCode ?? "none")"
            + " (\(storefront?.currency?.identifier ?? "?"))."
        do {
            let products = try await Product.products(for: DemoStore.productIDs).sorted { $0.price < $1.price }
            if products.isEmpty { productsStack.addArrangedSubview(Self.note("The store has none of the demo's products.")) }
            for product in products { productsStack.addArrangedSubview(row(for: product)) }
        } catch {
            productsStack.addArrangedSubview(Self.note("Couldn't load products: \(error.localizedDescription)"))
        }
        await refreshEntitlements()
    }

    private func row(for product: Product) -> UIView {
        let name = UILabel()
        name.numberOfLines = 0
        var detail = "\(product.displayName) — \(product.displayPrice)\n\(product.description) [\(product.type.localizedDescription)]"
        if let period = product.subscription?.subscriptionPeriod { detail += ", every \(period.debugDescription)" }
        name.text = detail
        var configuration = UIButton.Configuration.tinted()
        configuration.title = "Buy"
        let buy = UIButton(configuration: configuration)
        buy.addAction(UIAction { [weak self] _ in Task { await self?.buy(product) } }, for: .touchUpInside)
        buy.setContentHuggingPriority(.required, for: .horizontal)
        // The label wraps instead: without this a long description squeezes the button.
        buy.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [name, buy])
        row.spacing = 8
        row.alignment = .center
        return row
    }

    private func buy(_ product: Product) async {
        do {
            switch try await product.purchase() {
            case .success(let result):
                resultLabel.text = "Bought: " + DemoStore.describe(result)
                if case .verified(let transaction) = result { await transaction.finish() }
            case .userCancelled:
                resultLabel.text = "Cancelled."
            case .pending:
                resultLabel.text = "Pending approval (Ask to Buy)."
            @unknown default:
                resultLabel.text = "Unknown result."
            }
        } catch {
            resultLabel.text = "Purchase failed: \(error.localizedDescription)"
        }
        await refreshEntitlements()
    }

    private func refreshEntitlements() async {
        var lines: [String] = []
        for await result in Transaction.currentEntitlements { lines.append(DemoStore.describe(result)) }
        entitlementsLabel.text = lines.isEmpty ? "None." : lines.joined(separator: "\n")
    }

    private static func note(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.textColor = .secondaryLabel
        return label
    }
}

/// Subscribes, then shows the group's statuses with their renewal info; on Android the local store can also renew
/// and expire them.
final class StoreSubscriptionsDemoViewController: StoreDemoBaseViewController {
    private let statusLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Subscriptions"
        addLabel("Premium", style: .headline)
        statusLabel.numberOfLines = 0
        stack.addArrangedSubview(statusLabel)
        addButton("Subscribe monthly") { [weak self] in await self?.subscribe("demo.premium.monthly") }
        addButton("Subscribe yearly (upgrade)") { [weak self] in await self?.subscribe("demo.premium.yearly") }
        addButton("Manage subscriptions") { [weak self] in
            guard let scene = self?.windowScene else {
                // HelloUIKit makes its window without a scene, so there may be none to show the page over.
                self?.statusLabel.text = "No window scene: this app makes its window without one."
                return
            }
            do {
                try await AppStore.showManageSubscriptions(in: scene)
            } catch {
                self?.statusLabel.text = "Couldn't show subscriptions: \(error.localizedDescription)"
            }
        }
        #if os(Android)
        addLabel("Local store controls", style: .headline)
        addButton("Renew a month from now") { [weak self] in
            let renewals = DemoStore.local?.renewSubscriptions(asOf: Date().addingTimeInterval(31 * 86_400)) ?? []
            await self?.refresh(note: "\(renewals.count) renewal(s).")
        }
        addButton("Turn off auto-renew") { [weak self] in
            for id in DemoStore.productIDs { DemoStore.local?.setAutoRenew(false, productID: id) }
            await self?.refresh(note: "Auto-renew is off.")
        }
        addButton("Expire now") { [weak self] in
            DemoStore.local?.expireSubscription(productID: "demo.premium.monthly")
            DemoStore.local?.expireSubscription(productID: "demo.premium.yearly")
            await self?.refresh(note: "Expired.")
        }
        #endif
        Task { await refresh(note: nil) }
    }

    private func subscribe(_ id: String) async {
        do {
            guard let product = try await Product.products(for: [id]).first else {
                await refresh(note: "The store doesn't have \(id).")
                return
            }
            let result = try await product.purchase()
            if case .success(.verified(let transaction)) = result { await transaction.finish() }
            await refresh(note: nil)
        } catch {
            await refresh(note: "Failed: \(error.localizedDescription)")
        }
    }

    private func refresh(note: String?) async {
        var lines: [String] = []
        if let note { lines.append(note) }
        let eligible = await Product.SubscriptionInfo.isEligibleForIntroOffer(for: DemoStore.groupID)
        lines.append("Eligible for the free week: \(eligible)")
        do {
            let statuses = try await Product.SubscriptionInfo.status(for: DemoStore.groupID)
            if statuses.isEmpty { lines.append("No subscription yet.") }
            for status in statuses {
                lines.append("State: \(status.state.localizedDescription)")
                lines.append(DemoStore.describe(status.transaction))
                if case .verified(let renewal) = status.renewalInfo {
                    let date = renewal.renewalDate?.formatted(date: .abbreviated, time: .shortened) ?? "—"
                    lines.append("Renews: \(renewal.willAutoRenew) to \(renewal.autoRenewPreference ?? "?") on \(date)")
                } else {
                    lines.append("Renewal info isn't verified.")
                }
            }
        } catch {
            lines.append("Couldn't read statuses: \(error.localizedDescription)")
        }
        statusLabel.text = lines.joined(separator: "\n")
    }
}

/// Logs `Transaction.updates` and StoreKit 1's queue while buying through `SKPaymentQueue`, with Ask to Buy on Android,
/// and asks for a review.
final class StoreUpdatesDemoViewController: StoreDemoBaseViewController, SKPaymentTransactionObserver {
    private let logLabel = UILabel()
    private var lines: [String] = []
    private var updates: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Updates and StoreKit 1"
        addButton("Buy gems with SKPaymentQueue") { [weak self] in await self?.buyWithStoreKit1() }
        #if os(Android)
        let askToBuy = UISwitch()
        askToBuy.isOn = DemoStore.local?.asksToBuy ?? false
        askToBuy.addAction(UIAction { _ in DemoStore.local?.asksToBuy = askToBuy.isOn }, for: .valueChanged)
        let askLabel = UILabel()
        askLabel.text = "Ask to Buy"
        let askRow = UIStackView(arrangedSubviews: [askLabel, askToBuy])
        askRow.spacing = 8
        stack.addArrangedSubview(askRow)
        addButton("Approve pending purchases") { [weak self] in
            self?.log("Approving \(DemoStore.local?.pendingProductIDs.count ?? 0) pending purchase(s)")
            DemoStore.local?.approvePendingPurchases()
        }
        #endif
        addButton("Request a review") { [weak self] in
            guard let scene = self?.windowScene else {
                self?.log("No window scene to ask for a review in: this app makes its window without one.")
                return
            }
            AppStore.requestReview(in: scene)
            self?.log("Asked for a review (the store decides whether to show it).")
        }
        addLabel("Log", style: .headline)
        logLabel.numberOfLines = 0
        logLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        stack.addArrangedSubview(logLabel)
        SKPaymentQueue.default().add(self)
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                self?.log("Transaction.updates: " + DemoStore.describe(update))
                if case .verified(let transaction) = update { await transaction.finish() }
            }
        }
        log("Listening; can make payments: \(SKPaymentQueue.canMakePayments())")
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent {
            updates?.cancel()
            SKPaymentQueue.default().remove(self)
        }
    }

    private func buyWithStoreKit1() async {
        guard let product = try? await Product.products(for: ["demo.gems.50"]).first else {
            log("The store doesn't have the gems.")
            return
        }
        let payment = SKMutablePayment()
        payment.productIdentifier = product.id
        payment.quantity = 2
        SKPaymentQueue.default().add(payment)
        log("Added a payment for 2 x \(product.displayName)")
    }

    private func log(_ line: String) {
        lines.insert("\(Date().formatted(date: .omitted, time: .standard))  \(line)", at: 0)
        logLabel.text = lines.prefix(30).joined(separator: "\n")
    }

    nonisolated func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        let summary = transactions.map { "\($0.payment.productIdentifier): \(Self.name($0.transactionState))" }
        let finished = transactions.filter { $0.transactionState == .purchased || $0.transactionState == .failed || $0.transactionState == .restored }
        MainActor.assumeIsolated {
            for line in summary { log("SKPaymentQueue: " + line) }
        }
        for transaction in finished { queue.finishTransaction(transaction) }
    }

    nonisolated func paymentQueue(_ queue: SKPaymentQueue, removedTransactions transactions: [SKPaymentTransaction]) {
        let count = transactions.count
        MainActor.assumeIsolated { log("SKPaymentQueue: finished \(count)") }
    }

    private nonisolated static func name(_ state: SKPaymentTransactionState) -> String {
        switch state {
        case .purchasing: "purchasing"
        case .purchased: "purchased"
        case .failed: "failed"
        case .restored: "restored"
        case .deferred: "deferred"
        @unknown default: "unknown"
        }
    }
}
