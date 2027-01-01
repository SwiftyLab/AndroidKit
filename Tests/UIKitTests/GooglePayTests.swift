import Contacts
import Foundation
import Testing
import UIKitPlatform
@testable import UIKit
@testable import PassKit

/// PassKit's payments on the Google Pay API.
@MainActor @Suite struct GooglePayTests {
    private func request() -> PKPaymentRequest {
        let request = PKPaymentRequest()
        request.merchantIdentifier = "merchant.com.example.shop"
        request.countryCode = "us"
        request.currencyCode = "usd"
        request.supportedNetworks = [.visa, .masterCard, .maestro]
        request.merchantCapabilities = [.threeDSecure, .debit]
        request.paymentSummaryItems = [
            PKPaymentSummaryItem(label: "Lamp", amount: NSDecimalNumber(string: "18.5")),
            PKPaymentSummaryItem(label: "Tax", amount: NSDecimalNumber(string: "1.48"), type: .pending),
            PKPaymentSummaryItem(label: "Example Shop", amount: NSDecimalNumber(string: "19.98")),
        ]
        request.requiredBillingContactFields = [.postalAddress]
        request.requiredShippingContactFields = [.postalAddress, .emailAddress, .phoneNumber]
        request.supportedCountries = ["US", "ca"]
        return request
    }

    @Test func aPaymentRequestBecomesGooglePaysRequest() throws {
        let configuration = GooglePayPaymentProvider.Configuration(environment: .production, merchantName: "Example Shop",
                                                                   merchantID: "BCR2DN4T000000", gateway: "processor",
                                                                   gatewayMerchantID: "shop-42")
        let json = GooglePayPaymentProvider.paymentDataRequest(request(), configuration: configuration)
        #expect(json["apiVersion"] == 2 && json["apiVersionMinor"] == 0)
        #expect(json["merchantInfo"] == ["merchantName": "Example Shop", "merchantId": "BCR2DN4T000000"])
        let card = try #require(json["allowedPaymentMethods"]?.array?.first)
        #expect(card["type"] == "CARD")
        // Maestro isn't a Google Pay network; a debit-only merchant takes no credit cards.
        #expect(card["parameters"]?["allowedCardNetworks"] == ["VISA", "MASTERCARD"])
        #expect(card["parameters"]?["allowCreditCards"] == false)
        #expect(card["parameters"]?["billingAddressRequired"] == true)
        #expect(card["tokenizationSpecification"] == [
            "type": "PAYMENT_GATEWAY", "parameters": ["gateway": "processor", "gatewayMerchantId": "shop-42"],
        ])
        let transaction = try #require(json["transactionInfo"])
        #expect(transaction["totalPrice"] == "19.98" && transaction["totalPriceStatus"] == "FINAL")
        #expect(transaction["currencyCode"] == "USD" && transaction["countryCode"] == "US")
        #expect(transaction["totalPriceLabel"] == "Example Shop")
        #expect(transaction["displayItems"] == [
            ["label": "Lamp", "type": "LINE_ITEM", "price": "18.50", "status": "FINAL"],
            ["label": "Tax", "type": "LINE_ITEM", "price": "1.48", "status": "PENDING"],
        ])
        #expect(json["emailRequired"] == true && json["shippingAddressRequired"] == true)
        #expect(json["shippingAddressParameters"] == ["allowedCountryCodes": ["CA", "US"], "phoneNumberRequired": true])
    }

    @Test func withoutAConfigurationItsGooglePaysTestEnvironment() {
        let configuration = GooglePayPaymentProvider.Configuration(infoDictionary: [:])
        #expect(configuration.environment == .test)
        let json = GooglePayPaymentProvider.paymentDataRequest(request(), configuration: configuration)
        #expect(json["allowedPaymentMethods"]?.array?.first?["tokenizationSpecification"]?["parameters"] ==
                ["gateway": "example", "gatewayMerchantId": "merchant.com.example.shop"])
        // The merchant's name is the total's label, as Apple Pay shows it.
        #expect(json["merchantInfo"] == ["merchantName": "Example Shop"])
    }

    @Test func theInfoPlistNamesTheMerchantAndItsTokenization() {
        let plist: [String: Any] = ["GooglePay": ["Environment": "PRODUCTION", "MerchantName": "Shop", "DirectPublicKey": "BOdoXP+9Aq4="]]
        let configuration = GooglePayPaymentProvider.Configuration(infoDictionary: plist)
        #expect(configuration == .init(environment: .production, merchantName: "Shop", directPublicKey: "BOdoXP+9Aq4="))
        let json = GooglePayPaymentProvider.paymentDataRequest(request(), configuration: configuration)
        #expect(json["allowedPaymentMethods"]?.array?.first?["tokenizationSpecification"] ==
                ["type": "DIRECT", "parameters": ["protocolVersion": "ECv2", "publicKey": "BOdoXP+9Aq4="]])
    }

    @Test func googlePaysPaymentDataBecomesThePayment() throws {
        let data: PlayJSON = [
            "apiVersion": 2, "apiVersionMinor": 0, "email": "buyer@example.com",
            "shippingAddress": ["name": "Sam Lee", "address1": "1 Main St", "address2": "Apt 2", "locality": "Springfield",
                                "administrativeArea": "IL", "postalCode": "62701", "countryCode": "US", "phoneNumber": "+1 555 0100"],
            "paymentMethodData": [
                "type": "CARD", "description": "Visa •••• 1234",
                "info": ["cardNetwork": "VISA", "cardDetails": "1234", "cardFundingSource": "DEBIT",
                         "billingAddress": ["name": "Sam Lee", "address1": "9 Elm Rd", "postalCode": "62702", "countryCode": "US"]],
                "tokenizationData": ["type": "PAYMENT_GATEWAY", "token": "{\"id\":\"tok_123\"}"],
            ],
        ]
        let payment = try #require(GooglePayPaymentProvider.payment(from: data))
        #expect(String(decoding: payment.token.paymentData, as: UTF8.self) == "{\"id\":\"tok_123\"}")
        #expect(payment.token.paymentMethod.displayName == "Visa •••• 1234")
        #expect(payment.token.paymentMethod.network == .visa && payment.token.paymentMethod.type == .debit)
        #expect(payment.token.paymentMethod.billingAddress?.postalAddresses.first?.value.street == "9 Elm Rd")
        let shipping = try #require(payment.shippingContact)
        #expect(shipping.name?.givenName == "Sam" && shipping.name?.familyName == "Lee")
        #expect(shipping.postalAddress?.street == "1 Main St\nApt 2" && shipping.postalAddress?.city == "Springfield")
        #expect(shipping.postalAddress?.state == "IL" && shipping.postalAddress?.isoCountryCode == "US")
        #expect(shipping.emailAddress == "buyer@example.com" && shipping.phoneNumber?.stringValue == "+1 555 0100")
        #expect(payment.billingContact?.postalAddress?.postalCode == "62702")
        #expect(GooglePayPaymentProvider.payment(from: ["paymentMethodData": ["type": "CARD"]]) == nil)
    }

    @Test func readinessIsGooglePaysAnswer() {
        let play = FakePlayLibraries(available: ["Wallet"])
        play.answer("Wallet", "isReadyToPay") { arguments in
            // Ready only for a request that doesn't need a card already in the wallet.
            let request = arguments["request"]?.string.flatMap(PlayJSON.init(text:))
            return .succeeded(["ready": .bool(request?["existingPaymentMethodRequired"] == nil)])
        }
        let provider = GooglePayPaymentProvider(libraries: { play }, configuration: .init())
        // Google Pay being there is enough to pay: its sheet can add a card.
        #expect(provider.canMakePayments())
        #expect(play.calls.isEmpty)
        #expect(!provider.canMakePayments(usingNetworks: [.visa], capabilities: [.threeDSecure]))
        // Asked once per request, then kept.
        _ = provider.canMakePayments(usingNetworks: [.visa], capabilities: [.threeDSecure])
        #expect(play.calls.count == 1)
        #expect(!provider.canMakePayments(usingNetworks: [.maestro], capabilities: []))
        #expect(play.calls.count == 1)
    }

    @Test func withoutGooglePayNothingCanBePaid() {
        let provider = GooglePayPaymentProvider(libraries: { FakePlayLibraries(available: []) }, configuration: .init())
        #expect(!provider.canMakePayments())
        #expect(!provider.canMakePayments(usingNetworks: [.visa], capabilities: []))
    }

    @Test func theButtonSaysGooglePay() {
        let provider = GooglePayPaymentProvider(libraries: { nil }, configuration: .init())
        #expect(provider.paymentButtonTitle(for: .plain) == "Google Pay")
        #expect(provider.paymentButtonTitle(for: .buy) == "Buy with Google Pay")
    }
}

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct GooglePaySheetTests {
        @MainActor final class Log: PKPaymentAuthorizationControllerDelegate {
            var tokens: [String] = []
            var finished = 0
            func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {
                finished += 1
                controller.dismiss()
            }
            func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                didAuthorizePayment payment: PKPayment) async -> PKPaymentAuthorizationResult {
                tokens.append(String(decoding: payment.token.paymentData, as: UTF8.self))
                return PKPaymentAuthorizationResult(status: .success, errors: nil)
            }
        }

        private func present(_ play: FakePlayLibraries) async throws -> (Log, Bool) {
            let original = PaymentProviders.current
            PaymentProviders.current = GooglePayPaymentProvider(libraries: { play }, configuration: .init())
            defer { PaymentProviders.current = original }
            let request = PKPaymentRequest()
            request.merchantIdentifier = "merchant.example"
            request.countryCode = "US"
            request.currencyCode = "USD"
            request.supportedNetworks = [.visa]
            request.paymentSummaryItems = [PKPaymentSummaryItem(label: "Total", amount: NSDecimalNumber(string: "20"))]
            let log = Log()
            let controller = PKPaymentAuthorizationController(paymentRequest: request)
            controller.delegate = log
            let shown = await controller.present()
            let deadline = Date().addingTimeInterval(5)
            while shown, log.finished == 0, Date() < deadline { try await Task.sleep(for: .milliseconds(5)) }
            return (log, shown)
        }

        @Test func anAuthorizedPaymentReachesTheDelegateThenTheSheetFinishes() async throws {
            let play = FakePlayLibraries(available: ["Wallet"])
            let data: PlayJSON = ["paymentMethodData": ["description": "Visa •••• 1234", "info": ["cardNetwork": "VISA"],
                                                        "tokenizationData": ["type": "PAYMENT_GATEWAY", "token": "tok_42"]]]
            play.answer("Wallet", "pay", with: .succeeded(["paymentData": .string(data.text)]))
            let (log, shown) = try await present(play)
            #expect(shown)
            #expect(log.tokens == ["tok_42"] && log.finished == 1)
            let sent = try #require(play.calls.first { $0.operation == "pay" })
            #expect(sent.arguments["environment"] == 3)
            #expect(sent.arguments["request"]?.string.flatMap(PlayJSON.init(text:))?["transactionInfo"]?["totalPrice"] == "20.00")
        }

        @Test func aCancelledSheetOnlyFinishes() async throws {
            let play = FakePlayLibraries(available: ["Wallet"])
            play.answer("Wallet", "pay", with: .cancelled)
            let (log, shown) = try await present(play)
            #expect(shown && log.tokens.isEmpty && log.finished == 1)
        }

        @Test func withoutGooglePayTheSheetDoesntShow() async throws {
            let (log, shown) = try await present(FakePlayLibraries(available: []))
            #expect(!shown && log.finished == 0)
        }

        @Test func theDefaultIsGooglePay() {
            #expect(PaymentProviders.current is GooglePayPaymentProvider)
        }
    }
}
