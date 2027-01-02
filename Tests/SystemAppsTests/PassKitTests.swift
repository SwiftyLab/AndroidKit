// lint-allow: description: a merchant category code describes itself as four digits, as on iOS.
import Foundation
import Testing
@testable import PassKit
import zlib

// PassKit's errors, requests, updates and passes, which need no platform. The controllers are in UIKitTests
// (SystemAppControllersTests.swift).

/// A zip archive of the files, each stored or deflated, as `.pkpass` files are.
func makeZip(_ files: [(name: String, data: Data)], deflate: Bool = true) -> Data {
    var archive = Data(), directory = Data()
    func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF)] }
    func le32(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 24 & 0xFF)] }
    for file in files {
        let bytes = [UInt8](file.data)
        let crc = bytes.withUnsafeBufferPointer { Int(crc32(0, $0.baseAddress, uInt($0.count))) }
        var stored = bytes
        var method = 0
        if deflate {
            var stream = z_stream()
            deflateInit2_(&stream, 9, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY, zlibVersion(), Int32(MemoryLayout<z_stream>.size))
            var out = [UInt8](repeating: 0, count: bytes.count + 128)
            var input = bytes
            let written = input.withUnsafeMutableBufferPointer { src in
                out.withUnsafeMutableBufferPointer { dst in
                    stream.next_in = src.baseAddress
                    stream.avail_in = uInt(src.count)
                    stream.next_out = dst.baseAddress
                    stream.avail_out = uInt(dst.count)
                    _ = zlib.deflate(&stream, Z_FINISH)
                    return dst.count - Int(stream.avail_out)
                }
            }
            deflateEnd(&stream)
            stored = Array(out[0..<written])
            method = 8
        }
        let name = [UInt8](file.name.utf8)
        let offset = archive.count
        archive.append(contentsOf: le32(0x0403_4B50) + le16(20) + le16(0) + le16(method) + le16(0) + le16(0) + le32(crc)
            + le32(stored.count) + le32(bytes.count) + le16(name.count) + le16(0))
        archive.append(contentsOf: name)
        archive.append(contentsOf: stored)
        directory.append(contentsOf: le32(0x0201_4B50) + le16(20) + le16(20) + le16(0) + le16(method) + le16(0) + le16(0) + le32(crc)
            + le32(stored.count) + le32(bytes.count) + le16(name.count) + le16(0) + le16(0) + le16(0) + le16(0) + le32(0) + le32(offset))
        directory.append(contentsOf: name)
    }
    let start = archive.count
    archive.append(directory)
    archive.append(contentsOf: le32(0x0605_4B50) + le16(0) + le16(0) + le16(files.count) + le16(files.count) + le32(directory.count)
        + le32(start) + le16(0))
    return archive
}

/// A `.pkpass` file with the pass's JSON, other files, and the manifest of their SHA-1 hashes.
func makePass(_ json: [String: Any], files: [(name: String, data: Data)] = [], deflate: Bool = true, brokenManifest: Bool = false) -> Data {
    var all = [(name: "pass.json", data: try! JSONSerialization.data(withJSONObject: json))] + files
    var manifest: [String: String] = [:]
    for file in all { manifest[file.name] = _SHA1.hex(file.data) }
    if brokenManifest { manifest["pass.json"] = String(repeating: "0", count: 40) }
    all.append((name: "manifest.json", data: try! JSONSerialization.data(withJSONObject: manifest)))
    all.append((name: "signature", data: Data([0x30, 0x80])))
    return makeZip(all, deflate: deflate)
}

let boardingPassJSON: [String: Any] = [
    "formatVersion": 1,
    "passTypeIdentifier": "pass.com.example.boarding",
    "serialNumber": "A-100",
    "teamIdentifier": "TEAM123456",
    "organizationName": "ORG_NAME",
    "description": "Flight to Somewhere",
    "webServiceURL": "https://example.com/passes",
    "authenticationToken": "0123456789abcdef",
    "relevantDates": [["startDate": "2026-12-24T10:00:00Z", "endDate": "2026-12-24T12:00:00Z"], ["date": "2026-12-25T08:30-05:00"]],
    "userInfo": ["seat": "12A"],
    "boardingPass": [
        "transitType": "PKTransitTypeAir",
        "primaryFields": [["key": "origin", "label": "From", "value": "SFO"]],
        "secondaryFields": [["key": "gate", "label": "Gate", "value": 42]],
        "auxiliaryFields": [["key": "boards", "label": "Boards", "value": "2026-12-24T09:30:00Z", "timeStyle": "PKDateStyleShort"]],
        "backFields": [["key": "terms", "label": "Terms", "value": "TERMS"]],
    ],
]

@Suite struct PassKitTests {
    @Test func sha1MatchesKnownDigests() {
        #expect(_SHA1.hex(Data()) == "da39a3ee5e6b4b0d3255bfef95601890afd80709")
        #expect(_SHA1.hex(Data("abc".utf8)) == "a9993e364706816aba3e25717850c26c9cd0d89d")
        #expect(_SHA1.hex(Data(String(repeating: "a", count: 1000).utf8)) == "291e9a6c66994949b57ba5e650361e98fc36b1ba")
    }

    @Test func aPassFileIsRead() throws {
        let strings = Data("/* comment */\n\"ORG_NAME\" = \"Example Air\";\n\"TERMS\" = \"Line one\\nLine two\";\n".utf8)
        for deflate in [true, false] {
            let pass = try PKPass(data: makePass(boardingPassJSON, files: [("en.lproj/pass.strings", strings)], deflate: deflate))
            #expect(pass.passTypeIdentifier == "pass.com.example.boarding")
            #expect(pass.serialNumber == "A-100")
            #expect(pass.organizationName == "Example Air")
            #expect(pass.localizedDescription == "Flight to Somewhere")
            #expect(pass.localizedName == "Boarding Pass")
            #expect(pass.passType == .barcode)
            #expect(pass.secureElementPass == nil)
            #expect(pass.webServiceURL == URL(string: "https://example.com/passes"))
            #expect(pass.authenticationToken == "0123456789abcdef")
            #expect(pass.userInfo?["seat"] as? String == "12A")
            #expect(pass.passURL == nil)
            #expect(!pass.isRemotePass)
            #expect(pass.localizedValue(forFieldKey: "origin") as? String == "SFO")
            #expect((pass.localizedValue(forFieldKey: "gate") as? NSNumber)?.intValue == 42)
            #expect(pass.localizedValue(forFieldKey: "terms") as? String == "Line one\nLine two")
            #expect(pass.localizedValue(forFieldKey: "boards") as? Date == Date(timeIntervalSince1970: 1_798_104_600))
            #expect(pass.localizedValue(forFieldKey: "missing") == nil)
            let dates = pass.relevantDates
            #expect(dates.count == 2)
            #expect(dates.first?.interval?.duration == 7200)
            #expect(dates.last?.date == Date(timeIntervalSince1970: 1_798_205_400))
        }
    }

    @Test func passesWithTheSameTypeAndSerialAreEqual() throws {
        let a = try PKPass(data: makePass(boardingPassJSON))
        var other = boardingPassJSON
        other["description"] = "Changed"
        let b = try PKPass(data: makePass(other))
        #expect(a == b)
        other["serialNumber"] = "A-101"
        #expect(try a != PKPass(data: makePass(other)))
    }

    @Test func badPassFilesThrowPassKitErrors() throws {
        #expect(throws: PKPassKitError(.invalidDataError)) { try PKPass(data: Data("not a zip".utf8)) }
        var missing = boardingPassJSON
        missing["serialNumber"] = nil
        #expect(throws: PKPassKitError(.invalidDataError)) { try PKPass(data: makePass(missing)) }
        var version = boardingPassJSON
        version["formatVersion"] = 2
        #expect(throws: PKPassKitError(.unsupportedVersionError)) { try PKPass(data: makePass(version)) }
        #expect(throws: PKPassKitError(.invalidSignature)) { try PKPass(data: makePass(boardingPassJSON, brokenManifest: true)) }
        let unsigned = makeZip([("pass.json", try JSONSerialization.data(withJSONObject: boardingPassJSON))])
        do {
            _ = try PKPass(data: unsigned)
            Issue.record("an unsigned pass was read")
        } catch PKPassKitError.invalidSignature {
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    @Test func aPassesArchiveHoldsPasses() throws {
        var second = boardingPassJSON
        second["serialNumber"] = "A-200"
        let archive = makeZip([("one.pkpass", makePass(boardingPassJSON)), ("two.pkpass", makePass(second))], deflate: false)
        let passes = try #require(PKPass._passes(inArchive: archive))
        #expect(passes.map(\.serialNumber) == ["A-100", "A-200"])
        #expect(PKPass._passes(inArchive: makeZip([("readme.txt", Data("x".utf8))])) == nil)
    }

    @Test func errorsCastBackFromNSError() throws {
        let error = PKPaymentRequest.paymentContactInvalidError(withContactField: .emailAddress, localizedDescription: "Bad email")
        let ns = error as NSError
        #expect(ns.domain == PKPaymentErrorDomain)
        #expect(ns.code == PKPaymentError.Code.shippingContactInvalidError.rawValue)
        #expect(ns.localizedDescription == "Bad email")
        let payment = try #require(error as? PKPaymentError)
        #expect(payment.code == .shippingContactInvalidError)
        #expect(payment.userInfo[PKPaymentErrorKey.contactFieldUserInfoKey.rawValue] as? String == PKContactField.emailAddress.rawValue)
        #expect(PKPaymentError.Code.shippingContactInvalidError ~= error)

        let address = PKPaymentRequest.paymentBillingAddressInvalidError(withKey: CNPostalAddressStreetKey, localizedDescription: nil)
        #expect((address as? PKPaymentError)?.code == .billingContactInvalidError)
        #expect((address as NSError).userInfo[PKPaymentErrorKey.postalAddressUserInfoKey.rawValue] as? String == CNPostalAddressStreetKey)
        #expect((PKPaymentRequest.paymentShippingAddressUnserviceableError(withLocalizedDescription: nil) as? PKPaymentError)?.code
            == .shippingAddressUnserviceableError)
        #expect((PKPaymentRequest.paymentCouponCodeInvalidError() as? PKPaymentError)?.code == .couponCodeInvalidError)
        #expect((PKPaymentRequest.paymentCouponCodeExpiredError(localizedDescription: "Old") as NSError).localizedDescription == "Old")

        let card = PKDisbursementRequest.disbursementCardUnsupportedError()
        #expect((card as NSError).domain == PKDisbursementErrorDomain)
        #expect((card as? PKDisbursementError)?.code == .unsupportedCardError)
        let recipient = PKDisbursementRequest.disbursementContactInvalidError(withContactField: .name, localizedDescription: nil)
        #expect((recipient as? PKDisbursementError)?.userInfo[PKDisbursementErrorKey.contactFieldUserInfoKey.rawValue] as? String == "name")
        #expect(NSError(domain: "other", code: 1) as Error as? PKPassKitError == nil)
        #expect(NSError(domain: PKPassKitErrorDomain, code: 3) as Error as? PKPassKitError == PKPassKitError(.invalidSignature))
    }

    @Test func merchantCategoryCodesReadAndWriteTheirDigits() throws {
        let code = try #require(PKPaymentRequest.MerchantCategoryCode("5812"))
        #expect(code.rawValue == 5812)
        #expect(PKPaymentRequest.MerchantCategoryCode(rawValue: 742).description == "0742")
        #expect(PKPaymentRequest.MerchantCategoryCode("12345") == nil)
        #expect(PKPaymentRequest.MerchantCategoryCode("food") == nil)
        let data = try JSONEncoder().encode([code])
        #expect(String(decoding: data, as: UTF8.self) == "[5812]")
        #expect(try JSONDecoder().decode([PKPaymentRequest.MerchantCategoryCode].self, from: data) == [code])
        #expect(PKPaymentRequest().merchantCategoryCode == nil)
    }

    @Test func dateRangesMustRunForward() throws {
        let start = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 24)
        let end = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 28)
        let range = try #require(PKDateComponentsRange(start: start, end: end))
        #expect(range.startDateComponents == start)
        #expect(range.copy() as? PKDateComponentsRange == range)
        #expect(PKDateComponentsRange(start: end, end: start) == nil)
        let method = PKShippingMethod(label: "Ground", amount: NSDecimalNumber(string: "4.99"))
        method.identifier = "ground"
        method.detail = "3 to 5 days"
        method.dateComponentsRange = range
        #expect(method.type == .final)
        #expect(method.dateComponentsRange?.endDateComponents.day == 28)
    }

    @Test func requestsHoldEveryKindOfPayment() throws {
        let request = PKPaymentRequest()
        let monthly = PKRecurringPaymentSummaryItem(label: "Monthly", amount: NSDecimalNumber(string: "9.99"))
        monthly.intervalUnit = .month
        monthly.intervalCount = 1
        let management = try #require(URL(string: "https://example.com/manage"))
        let recurring = PKRecurringPaymentRequest(paymentDescription: "Plan", regularBilling: monthly, managementURL: management)
        recurring.trialBilling = PKRecurringPaymentSummaryItem(label: "Trial", amount: .zero)
        request.recurringPaymentRequest = recurring
        let reload = PKAutomaticReloadPaymentSummaryItem(label: "Top up", amount: NSDecimalNumber(string: "20"))
        reload.thresholdAmount = NSDecimalNumber(string: "5")
        request.automaticReloadPaymentRequest = PKAutomaticReloadPaymentRequest(paymentDescription: "Card", automaticReloadBilling: reload,
                                                                                managementURL: management)
        request.multiTokenContexts = [PKPaymentTokenContext(merchantIdentifier: "merchant.a", externalIdentifier: "a", merchantName: "A",
                                                            merchantDomain: nil, amount: NSDecimalNumber(string: "1"))]
        request.supportsCouponCode = true
        request.couponCode = "SAVE"
        request.shippingContactEditingMode = .storePickup
        let contact = PKContact()
        contact.emailAddress = "someone@example.com"
        contact.phoneNumber = CNPhoneNumber(stringValue: "+1 555 0100")
        request.shippingContact = contact
        #expect(request.recurringPaymentRequest?.trialBilling?.label == "Trial")
        #expect(request.automaticReloadPaymentRequest?.automaticReloadBilling.thresholdAmount == NSDecimalNumber(string: "5"))
        #expect(request.multiTokenContexts.first?.merchantName == "A")
        #expect(request.shippingContact?.phoneNumber?.stringValue == "+1 555 0100")
        #expect(request.applePayLaterAvailability == .available)
        request.applePayLaterAvailability = .unavailable(.recurringTransaction)
        #expect(request.applePayLaterAvailability == .unavailable(.recurringTransaction))
        #expect(PKPaymentRequest.availableNetworks().contains(.visa))
        #expect(PKMerchantCapability.instantFundsOut.rawValue == 128)
    }

    @available(*, deprecated)
    @Test func olderAddressFieldsMapToContactFields() {
        let request = PKPaymentRequest()
        request.requiredShippingAddressFields = [.postalAddress, .email]
        #expect(request.requiredShippingContactFields == [.postalAddress, .emailAddress])
        request.requiredBillingContactFields = [.name, .phoneNumber]
        #expect(request.requiredBillingAddressFields == [.name, .phone])
        #expect(PKAddressField.all.contains(.phone))
    }

    @Test func updatesKeepTheirErrors() {
        let items = [PKPaymentSummaryItem(label: "Total", amount: NSDecimalNumber(string: "10"))]
        let coupon = PKPaymentRequestCouponCodeUpdate(errors: [PKPaymentRequest.paymentCouponCodeInvalidError()], paymentSummaryItems: items,
                                                      shippingMethods: [])
        #expect(coupon.errors.count == 1)
        coupon.errors = nil
        #expect(coupon.errors.isEmpty)
        let contact = PKPaymentRequestShippingContactUpdate(errors: nil, paymentSummaryItems: items, shippingMethods: [PKShippingMethod()])
        #expect(contact.shippingMethods.count == 1)
        #expect(contact.status == .success)
        let method = PKPaymentRequestPaymentMethodUpdate(errors: nil, paymentSummaryItems: items)
        #expect(method.paymentSummaryItems.first?.label == "Total")
        let session = PKPaymentRequestMerchantSessionUpdate(status: .success, merchantSession: PKPaymentMerchantSession(dictionary: ["k": 1]))
        #expect(session.session != nil)
        let result = PKPaymentAuthorizationResult(status: .success, errors: nil)
        result.orderDetails = PKPaymentOrderDetails(orderTypeIdentifier: "order.example", orderIdentifier: "1",
                                                    webServiceURL: URL(string: "https://example.com/orders")!, authenticationToken: "t")
        #expect(result.orderDetails?.orderIdentifier == "1")
    }

    @Test func aDisbursementBecomesAPaymentRequestForProviders() {
        let disbursement = PKDisbursementRequest(merchantIdentifier: "merchant.example", currency: Locale.Currency("usd"),
                                                 region: Locale.Region("us"), supportedNetworks: [.visa],
                                                 merchantCapabilities: [.instantFundsOut],
                                                 summaryItems: [PKDisbursementSummaryItem(label: "Payout", amount: NSDecimalNumber(string: "50"))])
        disbursement.requiredRecipientContactFields = [.name]
        let request = disbursement._paymentRequest
        #expect(request.currencyCode == "USD")
        #expect(request.countryCode == "US")
        #expect(request.merchantCapabilities == .instantFundsOut)
        #expect(request.requiredShippingContactFields == [.name])
        #expect(request.paymentSummaryItems.first is PKDisbursementSummaryItem)
    }

    @Test func thePassLibraryAnswersWithoutAWallet() {
        let library = PKPassLibrary()
        #expect(library.authorizationStatus(for: .backgroundAddPasses) == .restricted)
        var result: PKAutomaticPassPresentationSuppressionResult?
        let token = PKPassLibrary.requestAutomaticPassPresentationSuppression { result = $0 }
        #expect(result == .notSupported)
        PKPassLibrary.endAutomaticPassPresentationSuppression(withRequestToken: token)
        #expect(!PKPassLibrary.isSuppressingAutomaticPassPresentation())
        #expect(PKPassLibraryNotificationName.PKPassLibraryDidChange.rawValue == "PKPassLibraryDidChangeNotification")
        #expect(PKPassType.any.rawValue == UInt.max)
    }
}
