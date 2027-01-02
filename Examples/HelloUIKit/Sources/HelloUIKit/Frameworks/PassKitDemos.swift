import Contacts
import PassKit
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var passKit: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Payment sheet", subtitle: "PKPaymentRequest, PKPaymentButton, PKPaymentAuthorizationController") {
                PassKitPaymentDemoViewController()
            },
            FrameworkDemo(title: "Payment values and errors", subtitle: "Merchant codes, delivery dates, subscriptions, PKPaymentError") {
                PassKitValuesDemoViewController()
            },
            FrameworkDemo(title: "Wallet pass", subtitle: "PKPass from a .pkpass file, PKAddPassButton, PKAddPassesViewController") {
                PassKitPassDemoViewController()
            },
            FrameworkDemo(title: "Verify with Wallet and payment setup", subtitle: "PKIdentityAuthorizationController, PKIdentityButton, openPaymentSetup") {
                PassKitIdentityDemoViewController()
            },
        ]
    }
}

/// A scrolling column of views, for the PassKit demos.
class PassKitColumnViewController: UIViewController {
    let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    @discardableResult func addLabel(_ text: String, style: UIFont.TextStyle = .body) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = UIFont.preferredFont(forTextStyle: style)
        stack.addArrangedSubview(label)
        return label
    }
}

// MARK: Payment sheet

/// Builds a request with shipping methods and a coupon code, shows what the device can pay with, and presents the
/// payment sheet from a payment button, logging each event the delegate hears.
final class PassKitPaymentDemoViewController: PassKitColumnViewController, PKPaymentAuthorizationControllerDelegate {
    private let log = UILabel()
    private var lines: [String] = []
    private var shippingCost = NSDecimalNumber(string: "4.99")
    private var discount = NSDecimalNumber.zero

    private var items: [PKPaymentSummaryItem] {
        let subtotal = NSDecimalNumber(string: "18.00")
        let total = subtotal.adding(shippingCost).subtracting(discount)
        var items = [PKPaymentSummaryItem(label: "Two tickets", amount: subtotal),
                     PKPaymentSummaryItem(label: "Shipping", amount: shippingCost)]
        if discount != .zero { items.append(PKPaymentSummaryItem(label: "Coupon", amount: discount.multiplying(by: -1))) }
        items.append(PKPaymentSummaryItem(label: "Example Store", amount: total))
        return items
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("Can pay", style: .headline)
        addLabel("canMakePayments(): \(PKPaymentAuthorizationController.canMakePayments())")
        addLabel("Visa or Mastercard: \(PKPaymentAuthorizationController.canMakePayments(usingNetworks: [.visa, .masterCard]))")
        addLabel("Disbursements: \(PKPaymentAuthorizationController.supportsDisbursements())")
        addLabel("Networks: \(PKPaymentRequest.availableNetworks().map(\.rawValue).joined(separator: ", "))", style: .footnote)

        addLabel("Order", style: .headline)
        addLabel(items.map { "\($0.label): \($0.amount)" }.joined(separator: "\n"))

        let button = PKPaymentButton(paymentButtonType: .buy, paymentButtonStyle: .automatic)
        button.addAction(UIAction { [weak self] _ in self?.pay() }, for: .touchUpInside)
        stack.addArrangedSubview(button)
        let other = PKPaymentButton(paymentButtonType: .checkout, paymentButtonStyle: .whiteOutline)
        other.addAction(UIAction { [weak self] _ in self?.payWithViewController() }, for: .touchUpInside)
        stack.addArrangedSubview(other)

        addLabel("Events", style: .headline)
        log.numberOfLines = 0
        log.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        log.text = "Tap a button to show the sheet."
        stack.addArrangedSubview(log)
    }

    private func note(_ line: String) {
        lines.append(line)
        log.text = lines.joined(separator: "\n")
    }

    private func makeRequest() -> PKPaymentRequest {
        let request = PKPaymentRequest()
        request.merchantIdentifier = "merchant.com.example.store"
        request.countryCode = "US"
        request.currencyCode = "USD"
        request.supportedNetworks = [.visa, .masterCard, .amex]
        request.merchantCapabilities = [.threeDSecure, .debit, .credit]
        request.merchantCategoryCode = PKPaymentRequest.MerchantCategoryCode("7922")
        request.requiredShippingContactFields = [.postalAddress, .emailAddress]
        let ground = PKShippingMethod(label: "Ground", amount: NSDecimalNumber(string: "4.99"))
        ground.identifier = "ground"
        ground.detail = "3 to 5 days"
        let express = PKShippingMethod(label: "Express", amount: NSDecimalNumber(string: "12.00"))
        express.identifier = "express"
        express.detail = "Tomorrow"
        request.shippingMethods = [ground, express]
        request.supportsCouponCode = true
        request.paymentSummaryItems = items
        return request
    }

    private func pay() {
        let controller = PKPaymentAuthorizationController(paymentRequest: makeRequest())
        controller.delegate = self
        note("present()…")
        Task { @MainActor in
            let shown = await controller.present()
            note(shown ? "The sheet is up." : "No sheet: this device has no wallet that can pay.")
        }
    }

    private func payWithViewController() {
        guard let controller = PKPaymentAuthorizationViewController(paymentRequest: makeRequest()) else {
            note("PKPaymentAuthorizationViewController(paymentRequest:) is nil: no wallet can pay.")
            return
        }
        controller.delegate = sheetDelegate
        present(controller, animated: true)
    }

    private lazy var sheetDelegate = PassKitSheetDelegate { [weak self] line in self?.note(line) }

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                        didSelectShippingMethod shippingMethod: PKShippingMethod) async -> PKPaymentRequestShippingMethodUpdate {
        shippingCost = shippingMethod.amount
        note("Shipping: \(shippingMethod.label)")
        return PKPaymentRequestShippingMethodUpdate(paymentSummaryItems: items)
    }

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                        didChangeCouponCode couponCode: String) async -> PKPaymentRequestCouponCodeUpdate {
        note("Coupon: \(couponCode)")
        guard couponCode.uppercased() == "SAVE5" else {
            discount = .zero
            return PKPaymentRequestCouponCodeUpdate(errors: [PKPaymentRequest.paymentCouponCodeInvalidError(localizedDescription: "Try SAVE5")],
                                                    paymentSummaryItems: items, shippingMethods: [])
        }
        discount = NSDecimalNumber(string: "5")
        return PKPaymentRequestCouponCodeUpdate(errors: nil, paymentSummaryItems: items, shippingMethods: [])
    }

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                        didAuthorizePayment payment: PKPayment) async -> PKPaymentAuthorizationResult {
        note("Authorized \(payment.token.paymentMethod.displayName ?? "a card"), \(payment.token.paymentData.count) bytes of token")
        return PKPaymentAuthorizationResult(status: .success, errors: nil)
    }

    func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {
        note("Finished.")
        controller.dismiss()
    }
}

/// The view controller form's delegate, which isn't isolated to the main actor.
final class PassKitSheetDelegate: NSObject, PKPaymentAuthorizationViewControllerDelegate {
    private let note: @MainActor (String) -> Void

    init(note: @escaping @MainActor (String) -> Void) { self.note = note }

    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didAuthorizePayment payment: PKPayment,
                                            handler completion: @escaping @Sendable (PKPaymentAuthorizationResult) -> Void) {
        let note = note
        Task { @MainActor in note("Authorized through the view controller.") }
        completion(PKPaymentAuthorizationResult(status: .success, errors: nil))
    }

    func paymentAuthorizationViewControllerDidFinish(_ controller: PKPaymentAuthorizationViewController) {
        let note = note
        Task { @MainActor in
            note("The view controller's sheet closed.")
            controller.dismiss(animated: true)
        }
    }
}

// MARK: Values and errors

/// Shows PassKit's values working: merchant category codes, delivery date ranges, subscriptions and the errors
/// the payment sheet shows, as their domain, code and user info.
final class PassKitValuesDemoViewController: PassKitColumnViewController {
    private let codeField = UITextField()
    private let codeResult = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("Merchant category code", style: .headline)
        codeField.borderStyle = .roundedRect
        codeField.placeholder = "Four digits, e.g. 5812"
        codeField.keyboardType = .numberPad
        codeField.addAction(UIAction { [weak self] _ in self?.codeChanged() }, for: .editingChanged)
        stack.addArrangedSubview(codeField)
        codeResult.numberOfLines = 0
        stack.addArrangedSubview(codeResult)
        codeChanged()

        addLabel("Delivery dates", style: .headline)
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.dateComponents([.calendar, .year, .month, .day], from: Date())
        let laterDate = calendar.date(byAdding: .day, value: 5, to: Date()) ?? Date()
        let later = calendar.dateComponents([.calendar, .year, .month, .day], from: laterDate)
        let range = PKDateComponentsRange(start: today, end: later)
        let backwards = PKDateComponentsRange(start: later, end: today)
        addLabel("Today to 5 days on: \(range.map { "day \($0.startDateComponents.day ?? 0) to day \($0.endDateComponents.day ?? 0)" } ?? "nil")")
        addLabel("Backwards range: \(backwards == nil ? "rejected (nil)" : "accepted")")

        addLabel("Subscription", style: .headline)
        let monthly = PKRecurringPaymentSummaryItem(label: "Monthly plan", amount: NSDecimalNumber(string: "9.99"))
        monthly.intervalUnit = .month
        monthly.intervalCount = 1
        monthly.startDate = Date()
        let plan = PKRecurringPaymentRequest(paymentDescription: "Example plan", regularBilling: monthly,
                                             managementURL: URL(string: "https://example.com/account")!)
        plan.trialBilling = PKRecurringPaymentSummaryItem(label: "Free week", amount: .zero)
        addLabel("\(plan.paymentDescription): \(plan.regularBilling.amount) every \(monthly.intervalCount) month, trial: \(plan.trialBilling?.label ?? "none")")

        addLabel("Errors for the sheet", style: .headline)
        let errors: [(String, any Error)] = [
            ("Bad email", PKPaymentRequest.paymentContactInvalidError(withContactField: .emailAddress, localizedDescription: "Check the email")),
            ("Bad street", PKPaymentRequest.paymentShippingAddressInvalidError(withKey: CNPostalAddressStreetKey, localizedDescription: nil)),
            ("No delivery", PKPaymentRequest.paymentShippingAddressUnserviceableError(withLocalizedDescription: "We don't ship there")),
            ("Coupon", PKPaymentRequest.paymentCouponCodeExpiredError()),
            ("Payout card", PKDisbursementRequest.disbursementCardUnsupportedError()),
        ]
        for (title, error) in errors {
            let ns = error as NSError
            var line = "\(title): \(ns.domain) \(ns.code)"
            if let field = ns.userInfo[PKPaymentErrorKey.contactFieldUserInfoKey.rawValue] as? String { line += ", field \(field)" }
            if let payment = error as? PKPaymentError { line += ", \(payment.code)" }
            addLabel(line, style: .footnote)
        }
        do {
            throw PKPassKitError(.invalidDataError)
        } catch PKPassKitError.invalidDataError {
            addLabel("catch PKPassKitError.invalidDataError matched", style: .footnote)
        } catch {
            addLabel("Unexpected \(error)", style: .footnote)
        }
    }

    private func codeChanged() {
        let text = codeField.text ?? ""
        if let code = PKPaymentRequest.MerchantCategoryCode(text) {
            let json = (try? JSONEncoder().encode(code)).map { String(decoding: $0, as: UTF8.self) } ?? "?"
            codeResult.text = "Code \(code.description), raw \(code.rawValue), JSON \(json)"
        } else {
            codeResult.text = text.isEmpty ? "Type a code." : "\"\(text)\" isn't a merchant category code."
        }
    }
}

// MARK: Identity and payment setup

/// Asks for a driver's license's name and age through the identity provider, and opens the system's payment setup.
final class PassKitIdentityDemoViewController: PassKitColumnViewController {
    private let controller = PKIdentityAuthorizationController()
    private var status: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Verify with Wallet"
        addLabel("The documents come from Credential Manager when the app depends on androidx.credentials; without it, none can be requested.",
                 style: .footnote)
        let button = PKIdentityButton(label: .verifyAge, style: .black)
        button.addAction(UIAction { [weak self] _ in self?.verify() }, for: .touchUpInside)
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        stack.addArrangedSubview(button)
        status = addLabel("", style: .callout)
        let setup = UIButton(type: .system)
        setup.setTitle("Set up contactless payments", for: .normal)
        setup.addAction(UIAction { _ in PKPassLibrary().openPaymentSetup() }, for: .touchUpInside)
        stack.addArrangedSubview(setup)
        Task { @MainActor in
            let can = await controller.canRequestDocument(descriptor())
            status.text = can ? "A driver's license can be requested." : "No driver's license can be requested on this device."
        }
    }

    private func descriptor() -> PKIdentityDriversLicenseDescriptor {
        let license = PKIdentityDriversLicenseDescriptor()
        license.addElements([.givenName, .familyName], intentToStore: .willNotStore)
        license.addElements([.age(atLeast: 18)], intentToStore: .mayStore(days: 30))
        return license
    }

    private func verify() {
        let request = PKIdentityRequest()
        request.descriptor = descriptor()
        request.nonce = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        request.merchantIdentifier = "merchant.com.example.demo"
        Task { @MainActor in
            do {
                let document = try await controller.requestDocument(request)
                status.text = "Received \(document.encryptedData.count) encrypted bytes."
            } catch {
                status.text = "Request failed: \(error.localizedDescription)"
            }
        }
    }
}
