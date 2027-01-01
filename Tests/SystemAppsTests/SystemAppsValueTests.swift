import Foundation
import Testing
@_spi(AndroidKit) import Contacts
@_spi(AndroidKit) import EventKit
import PassKit
import StoreKit
import UIKitPlatform

// The frameworks' values and the providers that need no platform. Tests that use `SystemAppServicesOverride` are in
// UIKitTests (SystemAppControllersTests.swift), inside `SharedStateTests`, so they never run at the same time as each other.

@Suite struct PassKitValueTests {
    @Test func paymentRequestKeepsWhatItIsGiven() throws {
        let request = PKPaymentRequest()
        #expect(request.merchantCategoryCode == .none)
        #expect(request.paymentSummaryItems.isEmpty)
        request.merchantIdentifier = "merchant.example"
        request.countryCode = "US"
        request.currencyCode = "USD"
        request.supportedNetworks = [.visa, .masterCard, .amex, .discover]
        request.merchantCapabilities = .threeDSecure
        request.merchantCategoryCode = PKPaymentRequest.MerchantCategoryCode(rawValue: 5812)

        let deferred = PKDeferredPaymentSummaryItem(label: "Later", amount: NSDecimalNumber(string: "12.50"), type: .pending)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        deferred.deferredDate = date
        request.paymentSummaryItems = [PKPaymentSummaryItem(label: "Now", amount: .zero, type: .final), deferred]
        let management = try #require(URL(string: "https://example.com/manage"))
        let plan = PKDeferredPaymentRequest(paymentDescription: "Plan", deferredBilling: deferred, managementURL: management)
        plan.billingAgreement = "Agreed"
        plan.freeCancellationDate = date
        plan.freeCancellationDateTimeZone = TimeZone(identifier: "UTC")
        request.deferredPaymentRequest = plan

        #expect(request.merchantCategoryCode == PKPaymentRequest.MerchantCategoryCode(rawValue: 5812))
        #expect(request.supportedNetworks.map(\.rawValue) == ["Visa", "MasterCard", "AmEx", "Discover"])
        #expect(request.merchantCapabilities.contains(.threeDSecure))
        let last = try #require(request.paymentSummaryItems.last as? PKDeferredPaymentSummaryItem)
        #expect(last.amount.decimalValue == Decimal(string: "12.5"))
        #expect(last.deferredDate == date)
        #expect(last.type == .pending)
        #expect(request.paymentSummaryItems.first?.type == .final)
        #expect(request.deferredPaymentRequest?.billingAgreement == "Agreed")
        #expect(request.deferredPaymentRequest?.managementURL == management)
        #expect(PKPaymentSummaryItem(label: "x", amount: .one).type == .final)
    }

    @Test func paymentCarriesTheProvidersToken() throws {
        let data = Data(#"{"id":"tok"}"#.utf8)
        let payment = PKPayment(token: PKPaymentToken(paymentData: data, transactionIdentifier: "t1",
                                                      paymentMethod: PKPaymentMethod(displayName: "Visa 1234", network: .visa, type: .credit)))
        #expect(payment.token.paymentData == data)
        #expect(payment.token.paymentMethod.network == .visa)
        #expect(PKPayment().token.paymentData.isEmpty)
        let json = try #require(try JSONSerialization.jsonObject(with: payment.token.paymentData) as? [String: String])
        #expect(json["id"] == "tok")
        let result = PKPaymentAuthorizationResult(status: .failure, errors: [CocoaError(.featureUnsupported)])
        #expect(result.errors.count == 1)
        result.errors = nil
        #expect(result.errors.isEmpty)
    }

    @Test func paymentMethodTypesHaveIOSRawValues() {
        let types: [PKPaymentMethodType] = [.unknown, .debit, .credit, .prepaid, .store, .eMoney]
        #expect(types.map(\.rawValue) == [0, 1, 2, 3, 4, 5])
        func describe(_ type: PKPaymentMethodType) -> String {
            switch type {
            case .unknown: return "?"
            case .debit, .credit, .prepaid: return "card"
            case .store, .eMoney: return "other"
            @unknown default: return "?"
            }
        }
        #expect(describe(.prepaid) == "card")
    }

}

@Suite struct ContactsValueTests {
    @Test func postalAddressesBuildCopyAndCompare() throws {
        let address = CNMutablePostalAddress()
        address.street = "1 Main Street"
        address.city = "Anytown"
        address.state = "IL"
        address.postalCode = "62701"
        address.country = "United States"
        address.isoCountryCode = "us"
        let immutable: CNPostalAddress = address
        #expect(immutable.street == "1 Main Street")
        #expect(immutable.isoCountryCode == "us")

        let copy = try #require(address.copy() as? CNPostalAddress)
        #expect(!(copy is CNMutablePostalAddress))
        #expect(copy.isEqual(address))
        #expect(copy.hash == address.hash)
        let mutable = try #require(copy.mutableCopy() as? CNMutablePostalAddress)
        mutable.city = "Othertown"
        #expect(!mutable.isEqual(copy))
        #expect(CNPostalAddress().street.isEmpty)

        #expect(CNPostalAddressFormatter.string(from: address, style: .mailingAddress) ==
            "1 Main Street\nAnytown IL 62701\nUnited States")
        #expect(CNPostalAddress.localizedString(forKey: CNPostalAddressCityKey) == "City")
    }

    @Test func aPickedContactBecomesAContact() throws {
        let picked = PickedContact(
            identifier: "lookup-1", displayName: "Ada Lovelace", givenName: "Ada", familyName: "Lovelace", organizationName: "Engines",
            phoneNumbers: [LabeledContactValue(label: "mobile", value: "+1 555 0100"), LabeledContactValue(label: "Boat", value: "555")],
            emailAddresses: [LabeledContactValue(label: "work", value: "ada@example.com")],
            postalAddresses: [LabeledContactValue(label: "home", value: ContactPostalAddress(street: "2 Side Road", city: "London",
                                                                                            postalCode: "N1", country: "UK"))],
            urlAddresses: [LabeledContactValue(label: "homePage", value: "https://example.com"),
                           LabeledContactValue(label: "home", value: "https://example.org")])
        let contact = CNContact(picked: picked)
        #expect(contact.identifier == "lookup-1")
        #expect(contact.givenName == "Ada")
        #expect(contact.familyName == "Lovelace")
        #expect(contact.organizationName == "Engines")
        #expect(contact.phoneNumbers.map(\.value.stringValue) == ["+1 555 0100", "555"])
        #expect(contact.phoneNumbers.map(\.label) == [CNLabelPhoneNumberMobile, "Boat"])
        #expect(contact.emailAddresses.first?.value == "ada@example.com")
        #expect(contact.emailAddresses.first?.label == CNLabelWork)
        let address = try #require(contact.postalAddresses.first)
        #expect(address.label == CNLabelHome)
        #expect(address.value.city == "London")
        #expect(contact.urlAddresses.map(\.label) == [CNLabelURLAddressHomePage, CNLabelHome])
        #expect(CNLabeledValue<CNPhoneNumber>.localizedString(forLabel: CNLabelPhoneNumberMobile) == "mobile")
        #expect(CNPhoneNumber.new()?.stringValue == "")

        let mutable = try #require(contact.mutableCopy() as? CNMutableContact)
        mutable.givenName = "Augusta"
        #expect(mutable.identifier == contact.identifier)
        #expect(contact.givenName == "Ada")
    }

    @Test func aContactWithOnlyItsNameIsSplit() {
        let contact = CNContact(picked: PickedContact(identifier: "k", displayName: "Grace Brewster Hopper", hasDetails: false))
        #expect(contact.givenName == "Grace Brewster")
        #expect(contact.familyName == "Hopper")
        #expect(contact.phoneNumbers.isEmpty)
        #expect(CNContact(picked: PickedContact(identifier: "k", displayName: "Cher", hasDetails: false)).givenName == "Cher")
    }

}

@Suite struct EventKitValueTests {
    @Test func eventsKeepTheirFieldsForTheProvider() throws {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        #expect(event.eventIdentifier == nil)
        #expect(event.startDate == nil)
        event.title = "Meeting"
        event.startDate = Date(timeIntervalSince1970: 1_000)
        event.endDate = event.startDate.addingTimeInterval(7200)
        event.location = "1 Main Street, Anytown"
        event.notes = "Notes"
        event.url = URL(string: "https://example.com/event")
        event.timeZone = TimeZone(identifier: "Europe/Paris")
        let draft = event._draft
        #expect(draft == CalendarEventDraft(title: "Meeting", start: 1_000, end: 8_200, timeZone: "Europe/Paris",
                                            location: "1 Main Street, Anytown", notes: "Notes",
                                            url: "https://example.com/event"))
        #expect(event.hasNotes)
        #expect(EKAuthorizationStatus.authorized == .fullAccess)
    }

    @Test func savingNeedsDatesInOrder() {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        #expect(throws: EKError(.noStartDate)) { try store.save(event, span: .thisEvent) }
        event.startDate = Date(timeIntervalSince1970: 100)
        #expect(throws: EKError(.noEndDate)) { try store.save(event, span: .thisEvent) }
        event.endDate = Date(timeIntervalSince1970: 50)
        #expect(throws: EKError(.datesInverted)) { try store.save(event, span: .thisEvent) }
        event.endDate = Date(timeIntervalSince1970: 150)
        // Saved by the calendar app's editor: nothing to do.
        event._savedInSystemEditor(identifier: "9")
        #expect(throws: Never.self) { try store.save(event, span: .thisEvent) }
        #expect(event.eventIdentifier == "9")
    }

}

/// The only tests that set `ReviewProviders.current`.
@MainActor @Suite(.serialized) struct StoreKitValueTests {
    final class Opener {
        var opened: [URL] = []
        var handles: (URL) -> Bool = { _ in true }
        func open(_ url: URL) -> Bool {
            guard handles(url) else { return false }
            opened.append(url)
            return true
        }
    }

    @Test func theDefaultProviderAsksPlay() {
        #expect(ReviewProviders.current is PlayReviewProvider)
    }

    @Test func showingNothingCountsTheRequest() {
        let provider = NoReviewProvider()
        provider.requestReview(in: nil)
        #expect(provider.requestCount == 1)
    }

    @Test func theStoreListingOpensAtMostOnceAnInterval() throws {
        let defaults = try #require(UserDefaults(suiteName: "StoreKitValueTests-\(UUID().uuidString)"))
        let opener = Opener()
        let provider = StoreListingReviewProvider(packageName: "com.example.app", minimumInterval: 3600, defaults: defaults, open: opener.open)
        let original = ReviewProviders.current
        ReviewProviders.current = provider
        defer { ReviewProviders.current = original }
        ReviewProviders.current.requestReview(in: nil)
        #expect(opener.opened.map(\.absoluteString) == ["market://details?id=com.example.app"])
        ReviewProviders.current.requestReview(in: nil)
        #expect(opener.opened.count == 1)

        // No store app: the web page.
        let web = Opener()
        web.handles = { $0.scheme == "https" }
        let other = try #require(UserDefaults(suiteName: "StoreKitValueTests-\(UUID().uuidString)"))
        StoreListingReviewProvider(packageName: "com.example.app", minimumInterval: 0, defaults: other, open: web.open).requestReview(in: nil)
        #expect(web.opened.map(\.absoluteString) == ["https://play.google.com/store/apps/details?id=com.example.app"])
    }
}

/// StoreKit's review request on Google Play's In-App Review flow.
@MainActor @Suite struct PlayReviewTests {
    /// Waits for the provider's main-actor bookkeeping after the bridge answered.
    private func settle(_ done: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !done(), Date() < deadline { try await Task.sleep(for: .milliseconds(5)) }
    }

    @Test func aReviewRequestRunsPlaysFlow() async throws {
        let play = FakePlayLibraries(available: ["Review"])
        play.answer("Review", "request", with: .succeeded([:]))
        let provider = PlayReviewProvider(libraries: { play })
        provider.requestReview(in: nil)
        try await settle { provider.completedCount == 1 }
        #expect(play.calls == [.init(bridge: "Review", operation: "request", arguments: [:])])
        #expect(provider.completedCount == 1 && provider.failedCount == 0)
    }

    @Test func aFlowPlayCouldntStartShowsNothing() async throws {
        let play = FakePlayLibraries(available: ["Review"])
        play.answer("Review", "request", with: .failed(code: -1, message: "no Play Store"))
        let provider = PlayReviewProvider(libraries: { play })
        provider.requestReview(in: nil)
        try await settle { provider.failedCount == 1 }
        #expect(provider.completedCount == 0 && provider.failedCount == 1)
    }

    @Test func withoutTheReviewLibraryNothingIsAsked() {
        let play = FakePlayLibraries(available: [])
        let provider = PlayReviewProvider(libraries: { play })
        provider.requestReview(in: nil)
        PlayReviewProvider(libraries: { nil }).requestReview(in: nil)
        #expect(play.calls.isEmpty)
        #expect(provider.completedCount == 0 && provider.failedCount == 0)
    }
}

