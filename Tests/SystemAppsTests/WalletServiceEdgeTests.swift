import Foundation
@testable import PassKit
import Testing

@Suite struct WalletServiceEdgeTests {
    @Test func aSingleRelevanceDateAlsoWorksForPassesWithoutAStyle() throws {
        var fields = boardingPassJSON
        fields["boardingPass"] = nil
        fields["relevantDates"] = nil
        fields["relevantDate"] = "2025-01-01T00:00:00Z"
        let dated = try PKPass(data: makePass(fields))
        let date = try #require(dated.relevantDates.first)
        #expect(date.interval == nil && date.date == Date(timeIntervalSince1970: 1735689600))
        #expect(dated.localizedValue(forFieldKey: "route") == nil)
        fields["relevantDate"] = "invalid"
        let undated = try PKPass(data: makePass(fields))
        #expect(undated.relevantDates.isEmpty)
    }

    @Test func disbursementPreservesAllowedCountriesAndNamedRecipientWhenConvertedForTheProvider() {
        let recipient = PKContact()
        var name = PersonNameComponents()
        name.givenName = "Jo"
        name.familyName = "Moss"
        recipient.name = name
        recipient.emailAddress = "jo@example.org"
        let payout = PKDisbursementRequest(merchantIdentifier: "merchant.example", currency: Locale.Currency("EUR"),
            region: Locale.Region("FR"), supportedNetworks: [.visa], merchantCapabilities: .debit,
            summaryItems: [PKDisbursementSummaryItem(label: "Refund", amount: 17)])
        payout.recipientContact = recipient
        payout.supportedRegions = [Locale.Region("fr"), Locale.Region("de"), Locale.Region("FR")]
        let converted = payout._paymentRequest
        #expect(converted.supportedCountries == Set(["FR", "DE"]))
        #expect(converted.shippingContact?.name == name && converted.shippingContact?.emailAddress == "jo@example.org")
        #expect(converted.paymentSummaryItems.first?.amount.intValue == 17)
        payout.supportedRegions = nil
        #expect(payout._paymentRequest.supportedCountries == nil)
        #expect(converted.supportedCountries?.count == 2)
    }

    @available(*, deprecated)
    @Test func unrecognizedProviderErrorsCanBeClearedWithoutChangingTheTotal() {
        let payment = PKPaymentError(_nsError: NSError(domain: PKPaymentError.errorDomain, code: 910))
        let pass = PKPassKitError(_nsError: NSError(domain: PKPassKitError.errorDomain, code: 911))
        let payout = PKDisbursementError(_nsError: NSError(domain: PKDisbursementError.errorDomain, code: 912))
        #expect(payment.code == .unknownError && payment.errorCode == 910)
        #expect(pass.code == .unknownError && pass.errorCode == 911)
        #expect(payout.code == .unknownError && payout.errorCode == 912)
        let total = PKPaymentSummaryItem(label: "Tickets", amount: 24)
        let contact = PKPaymentRequestShippingContactUpdate(errors: [payment], paymentSummaryItems: [total], shippingMethods: [])
        let card = PKPaymentRequestPaymentMethodUpdate(errors: [payout], paymentSummaryItems: [total])
        #expect(contact.errors.count == 1 && card.errors.count == 1)
        contact.errors = nil
        card.errors = nil
        #expect(contact.errors.isEmpty && card.errors.isEmpty)
        #expect(contact.paymentSummaryItems.first === total && card.paymentSummaryItems.first === total)
        let method = PKPaymentMethod()
        let token = PKPaymentToken(paymentData: Data(), transactionIdentifier: "pending", paymentMethod: method)
        #expect(token.paymentInstrumentName.isEmpty && token.paymentNetwork.isEmpty)
    }
}

extension WalletServiceEdgeTests {
    @Test func localizedPassLabelsSurviveBothByteOrdersAndInvalidLabelsAreIgnored() throws {
        let source = #""gate" = "Entrée";"#
        let little = Data([0xff, 0xfe]) + (try #require(source.data(using: .utf16LittleEndian)))
        let big = Data([0xfe, 0xff]) + (try #require(source.data(using: .utf16BigEndian)))
        for data in [little, big] {
            #expect(_StringsFile.parse(data) == ["gate": "Entrée"])
        }
        #expect(_StringsFile.parse(Data([0xff, 0xfe, 0, 0xd8])).isEmpty)
    }
}
