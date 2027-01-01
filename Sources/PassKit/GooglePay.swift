import Contacts
import Foundation
import UIKitPlatform

/// PassKit's payments on the Google Pay API, through AndroidKit's Wallet bridge, the default
/// `PaymentProviders.current`. It takes payments when the app's Gradle dependencies have
/// `com.google.android.gms:play-services-wallet`; otherwise it says payments can't be made, as
/// `UnavailablePaymentProvider` does.
///
/// A `PKPaymentRequest` becomes a Google Pay `PaymentDataRequest`: its networks (those Google Pay has), its summary
/// items (the last is the total), its country and currency, and the contact fields it requires. The payment the
/// delegate gets has Google Pay's tokenization data as `token.paymentData`, the card's description and network, and
/// the contacts Google Pay gave.
///
/// What Apple Pay's merchant ID stands for comes from the `GooglePay` dictionary in the app's Info.plist:
/// `Environment` (`TEST` or `PRODUCTION`), `MerchantName`, `MerchantID` (Google Pay's), and either `Gateway` and
/// `GatewayMerchantID` (a payment processor's tokenization) or `DirectPublicKey` (direct tokenization). Without it
/// the provider uses Google Pay's test environment, whose tokens can't be charged.
@preconcurrency @MainActor public final class GooglePayPaymentProvider: PaymentProvider {
    /// What the app's Info.plist says about its Google Pay merchant.
    public struct Configuration: Equatable, Sendable {
        public enum Environment: Int, Sendable {
            /// `WalletConstants.ENVIRONMENT_PRODUCTION`.
            case production = 1
            /// `WalletConstants.ENVIRONMENT_TEST`.
            case test = 3
        }

        public var environment: Environment
        public var merchantName: String?
        public var merchantID: String?
        public var gateway: String?
        public var gatewayMerchantID: String?
        public var directPublicKey: String?

        public init(environment: Environment = .test, merchantName: String? = nil, merchantID: String? = nil,
                    gateway: String? = nil, gatewayMerchantID: String? = nil, directPublicKey: String? = nil) {
            self.environment = environment
            self.merchantName = merchantName
            self.merchantID = merchantID
            self.gateway = gateway
            self.gatewayMerchantID = gatewayMerchantID
            self.directPublicKey = directPublicKey
        }

        /// The `GooglePay` dictionary of an Info.plist; the test environment without one.
        public init(infoDictionary: [String: Any]?) {
            let values = infoDictionary?["GooglePay"] as? [String: Any] ?? [:]
            func text(_ key: String) -> String? { (values[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
            self.init(environment: text("Environment")?.uppercased() == "PRODUCTION" ? .production : .test,
                      merchantName: text("MerchantName"), merchantID: text("MerchantID"), gateway: text("Gateway"),
                      gatewayMerchantID: text("GatewayMerchantID"), directPublicKey: text("DirectPublicKey"))
        }
    }

    /// Apple's network names and Google Pay's, for the networks Google Pay takes.
    static let networks: [(PKPaymentNetwork, String)] = [
        (.amex, "AMEX"), (.discover, "DISCOVER"), (.interac, "INTERAC"), (.JCB, "JCB"), (.masterCard, "MASTERCARD"),
        (.visa, "VISA"), (.elo, "ELO"),
    ]

    private let libraries: @Sendable () -> (any PlayLibraryService)?
    public let configuration: Configuration
    /// Google Pay's `isReadyToPay` answers, by request: asked once, then kept.
    private let readiness = ReadinessCache()

    public convenience init() {
        self.init(libraries: { PlayLibraries.current }, configuration: Configuration(infoDictionary: Bundle.main.infoDictionary))
    }

    package init(libraries: @escaping @Sendable () -> (any PlayLibraryService)?, configuration: Configuration) {
        self.libraries = libraries
        self.configuration = configuration
    }

    private var wallet: (any PlayLibraryService)? {
        guard let service = libraries(), service.isAvailable("Wallet") else { return nil }
        return service
    }

    /// Whether Google Pay can pay on this device: the Wallet library is in the app and Google Play services is
    /// installed. Google Pay's sheet lets the user add a card, so no card needs to be in the wallet yet.
    public func canMakePayments() -> Bool {
        wallet != nil
    }

    /// Whether the user has a card on one of the networks in Google Pay. False until Google Pay has answered.
    public func canMakePayments(usingNetworks supportedNetworks: [PKPaymentNetwork], capabilities: PKMerchantCapability) -> Bool {
        let names = Self.googleNetworks(supportedNetworks)
        return !names.isEmpty && ready(networks: names, capabilities: capabilities, existingPaymentMethodRequired: true)
    }

    public func presentPaymentSheet(for request: PKPaymentRequest, session: PaymentSession) -> Bool {
        guard let service = wallet, !Self.googleNetworks(request.supportedNetworks).isEmpty else { return false }
        let json = Self.paymentDataRequest(request, configuration: configuration)
        let environment = PlayJSON.number(Double(configuration.environment.rawValue))
        service.call("Wallet", "pay", arguments: ["request": .string(json.text), "environment": environment]) { outcome in
            Task { @MainActor in
                switch outcome {
                case .succeeded(let answer):
                    guard let text = answer["paymentData"]?.string, let data = PlayJSON(text: text),
                          let payment = Self.payment(from: data) else {
                        session.finish()
                        return
                    }
                    session.authorize(payment) { _ in session.finish() }
                case .cancelled, .failed, .unavailable:
                    if case .failed(let code, let message) = outcome {
                        Platforms.current?.log(.info, "PassKit: Google Pay failed (\(code)): \(message)")
                    }
                    session.finish()
                }
            }
        }
        return true
    }

    public func paymentButtonTitle(for type: PKPaymentButtonType) -> String {
        switch type {
        case .plain, .inStore: return "Google Pay"
        default: return type._defaultTitle + " with Google Pay"
        }
    }

    private func ready(networks: [String], capabilities: PKMerchantCapability, existingPaymentMethodRequired: Bool) -> Bool {
        guard let service = wallet else { return false }
        var request = Self.baseRequest
        request["allowedPaymentMethods"] = [Self.card(networks: networks, capabilities: capabilities, billing: false)]
        if existingPaymentMethodRequired { request["existingPaymentMethodRequired"] = true }
        let text = PlayJSON.object(request).text
        if let known = readiness.answer(for: text) { return known }
        guard readiness.startAsking(text) else { return false }
        let arguments: [String: PlayJSON] = ["request": .string(text), "environment": .number(Double(configuration.environment.rawValue))]
        service.call("Wallet", "isReadyToPay", arguments: arguments) { [readiness] outcome in
            if case .succeeded(let answer) = outcome {
                readiness.record(answer["ready"]?.bool ?? false, for: text)
            } else {
                readiness.record(false, for: text)
            }
        }
        return readiness.answer(for: text) ?? false
    }

    // MARK: Google Pay's JSON

    static let baseRequest: [String: PlayJSON] = ["apiVersion": 2, "apiVersionMinor": 0]

    static func googleNetworks(_ networks: [PKPaymentNetwork]) -> [String] {
        var names: [String] = []
        for network in networks {
            guard let name = Self.networks.first(where: { $0.0 == network })?.1, !names.contains(name) else { continue }
            names.append(name)
        }
        return names
    }

    static func card(networks: [String], capabilities: PKMerchantCapability, billing: Bool, phone: Bool = false) -> PlayJSON {
        var parameters: [String: PlayJSON] = [
            // 3-D Secure cryptograms come from cards on the device; PAN_ONLY from cards in the Google account.
            "allowedAuthMethods": ["PAN_ONLY", "CRYPTOGRAM_3DS"],
            "allowedCardNetworks": .array(networks.map { .string($0) }),
        ]
        if capabilities.contains(.debit), !capabilities.contains(.credit) { parameters["allowCreditCards"] = false }
        if billing {
            parameters["billingAddressRequired"] = true
            parameters["billingAddressParameters"] = ["format": "FULL", "phoneNumberRequired": .bool(phone)]
        }
        return ["type": "CARD", "parameters": .object(parameters)]
    }

    static func tokenization(_ configuration: Configuration, merchantIdentifier: String) -> PlayJSON {
        if let key = configuration.directPublicKey {
            return ["type": "DIRECT", "parameters": ["protocolVersion": "ECv2", "publicKey": .string(key)]]
        }
        let gateway = configuration.gateway ?? "example"
        let merchant = configuration.gatewayMerchantID ?? (merchantIdentifier.isEmpty ? "exampleGatewayMerchantId" : merchantIdentifier)
        return ["type": "PAYMENT_GATEWAY", "parameters": ["gateway": .string(gateway), "gatewayMerchantId": .string(merchant)]]
    }

    /// The Google Pay `PaymentDataRequest` for a PassKit request.
    static func paymentDataRequest(_ request: PKPaymentRequest, configuration: Configuration) -> PlayJSON {
        let billing = request.requiredBillingContactFields
        let shipping = request.requiredShippingContactFields
        var method = card(networks: googleNetworks(request.supportedNetworks), capabilities: request.merchantCapabilities,
                          billing: billing.contains(.postalAddress), phone: billing.contains(.phoneNumber))
        if case .object(var fields) = method {
            fields["tokenizationSpecification"] = tokenization(configuration, merchantIdentifier: request.merchantIdentifier)
            method = .object(fields)
        }
        let items = request.paymentSummaryItems
        let total = items.last
        var transaction: [String: PlayJSON] = [
            "totalPriceStatus": total?.type == .pending ? "ESTIMATED" : "FINAL",
            "totalPrice": .string(amount(total?.amount ?? .zero)),
            "currencyCode": .string(request.currencyCode.uppercased()),
            "countryCode": .string(request.countryCode.uppercased()),
            "checkoutOption": "COMPLETE_IMMEDIATE_PURCHASE",
        ]
        if let label = total?.label, !label.isEmpty { transaction["totalPriceLabel"] = .string(label) }
        let lines = items.dropLast()
        if !lines.isEmpty {
            transaction["displayItems"] = .array(lines.map { item in
                ["label": .string(item.label), "type": "LINE_ITEM", "price": .string(amount(item.amount)),
                 "status": item.type == .pending ? "PENDING" : "FINAL"]
            })
        }
        var merchant: [String: PlayJSON] = [:]
        if let name = configuration.merchantName ?? total?.label, !name.isEmpty { merchant["merchantName"] = .string(name) }
        if let id = configuration.merchantID { merchant["merchantId"] = .string(id) }
        var json = baseRequest
        json["merchantInfo"] = .object(merchant)
        json["allowedPaymentMethods"] = [method]
        json["transactionInfo"] = .object(transaction)
        if billing.contains(.emailAddress) || shipping.contains(.emailAddress) { json["emailRequired"] = true }
        if shipping.contains(.postalAddress) {
            json["shippingAddressRequired"] = true
            var parameters: [String: PlayJSON] = ["phoneNumberRequired": .bool(shipping.contains(.phoneNumber))]
            if let countries = request.supportedCountries, !countries.isEmpty {
                parameters["allowedCountryCodes"] = .array(countries.map { $0.uppercased() }.sorted().map { .string($0) })
            }
            json["shippingAddressParameters"] = .object(parameters)
        }
        return .object(json)
    }

    static func amount(_ value: NSDecimalNumber) -> String {
        let handler = NSDecimalNumberHandler(roundingMode: .plain, scale: 2, raiseOnExactness: false, raiseOnOverflow: false,
                                             raiseOnUnderflow: false, raiseOnDivideByZero: false)
        let rounded = value.rounding(accordingToBehavior: handler)
        let text = rounded.stringValue
        guard let dot = text.firstIndex(of: ".") else { return text + ".00" }
        let decimals = text.distance(from: dot, to: text.endIndex) - 1
        return decimals == 1 ? text + "0" : text
    }

    /// The payment a Google Pay `PaymentData` describes.
    static func payment(from data: PlayJSON) -> PKPayment? {
        guard let method = data["paymentMethodData"], let token = method["tokenizationData"]?["token"]?.string else { return nil }
        let info = method["info"]
        let network = info?["cardNetwork"]?.string.flatMap { name in networks.first { $0.1 == name.uppercased() }?.0 }
        let type: PKPaymentMethodType = switch info?["cardFundingSource"]?.string?.uppercased() {
        case "CREDIT": .credit
        case "DEBIT": .debit
        case "PREPAID": .prepaid
        default: .unknown
        }
        let paymentMethod = PKPaymentMethod(displayName: method["description"]?.string, network: network, type: type)
        let billing = info?["billingAddress"].flatMap { contact(from: $0, email: nil) }
        if let billing, let address = billing.postalAddress {
            let card = CNMutableContact()
            card.postalAddresses = [CNLabeledValue(label: CNLabelHome, value: address)]
            paymentMethod.billingAddress = card
        }
        let email = data["email"]?.string
        let shipping = data["shippingAddress"].flatMap { contact(from: $0, email: email) }
            ?? email.map { address -> PKContact in
                let contact = PKContact()
                contact.emailAddress = address
                return contact
            }
        let paymentToken = PKPaymentToken(paymentData: Data(token.utf8), transactionIdentifier: UUID().uuidString, paymentMethod: paymentMethod)
        return PKPayment(token: paymentToken, billingContact: billing, shippingContact: shipping, shippingMethod: nil)
    }

    static func contact(from address: PlayJSON, email: String?) -> PKContact? {
        guard address.object != nil else { return nil }
        let contact = PKContact()
        if let name = address["name"]?.string, !name.isEmpty {
            var components = PersonNameComponents()
            let words = name.split(separator: " ", maxSplits: 1).map(String.init)
            components.givenName = words.first
            if words.count > 1 { components.familyName = words[1] }
            contact.name = components
        }
        let postal = CNMutablePostalAddress()
        postal.street = ["address1", "address2", "address3"].compactMap { address[$0]?.string }.filter { !$0.isEmpty }.joined(separator: "\n")
        postal.city = address["locality"]?.string ?? ""
        postal.state = address["administrativeArea"]?.string ?? ""
        postal.postalCode = address["postalCode"]?.string ?? ""
        postal.isoCountryCode = address["countryCode"]?.string ?? ""
        contact.postalAddress = postal
        if let phone = address["phoneNumber"]?.string, !phone.isEmpty { contact.phoneNumber = CNPhoneNumber(stringValue: phone) }
        contact.emailAddress = email
        return contact
    }
}

/// Google Pay's readiness answers, kept for the process. Any thread.
final class ReadinessCache: @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [String: Bool] = [:]
    private var asking: Set<String> = []

    func answer(for request: String) -> Bool? { lock.withLock { answers[request] } }

    /// Whether this caller should ask: nobody has yet.
    func startAsking(_ request: String) -> Bool { lock.withLock { asking.insert(request).inserted } }

    func record(_ ready: Bool, for request: String) { lock.withLock { answers[request] = ready } }
}
