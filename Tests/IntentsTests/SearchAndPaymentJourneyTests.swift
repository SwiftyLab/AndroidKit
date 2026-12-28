import CoreLocation
import Foundation
import Intents
import Testing

@Suite struct SearchAndPaymentJourneyTests {
    @Test func intentErrorCategoriesAndDetailsSurviveBridging() {
        let codes: [(INIntentError.Code, Int)] = [
            (INIntentError.interactionOperationNotSupported, 1900), (INIntentError.donatingInteraction, 1901),
            (INIntentError.deletingAllInteractions, 1902),
            (INIntentError.deletingInteractionWithIdentifiers, 1903),
            (INIntentError.deletingInteractionWithGroupIdentifier, 1904),
            (INIntentError.intentSupportedByMultipleExtension, 2001),
            (INIntentError.restrictedIntentsNotSupportedByExtension, 2002),
            (INIntentError.noHandlerProvidedForIntent, 2003), (INIntentError.invalidIntentName, 2004),
            (INIntentError.noAppAvailable, 2005), (INIntentError.requestTimedOut, 3001),
            (INIntentError.missingInformation, 3002), (INIntentError.invalidUserVocabularyFileLocation, 4000),
            (INIntentError.extensionLaunchingTimeout, 5000), (INIntentError.extensionBringUpFailed, 5001),
            (INIntentError.imageGeneric, 6000), (INIntentError.imageNoServiceAvailable, 6001),
            (INIntentError.imageStorageFailed, 6002), (INIntentError.imageLoadingFailed, 6003),
            (INIntentError.imageRetrievalFailed, 6004), (INIntentError.imageProxyLoop, 6005),
            (INIntentError.imageProxyInvalid, 6006), (INIntentError.imageProxyTimeout, 6007),
            (INIntentError.imageServiceFailure, 6008), (INIntentError.imageScalingFailed, 6009),
            (INIntentError.permissionDenied, 6010), (INIntentError.voiceShortcutCreationFailed, 7000),
            (INIntentError.voiceShortcutGetFailed, 7001), (INIntentError.voiceShortcutDeleteFailed, 7002),
            (INIntentError.encodingGeneric, 8000), (INIntentError.encodingFailed, 8001),
            (INIntentError.decodingGeneric, 9000), (INIntentError.unableToCreateAppIntentRepresentation, 10000),
            (INIntentError.noAppIntent, 10001),
        ]
        for (code, raw) in codes {
            let failure = INIntentError(code, userInfo: ["request": "local-1"])
            let error = failure as NSError
            #expect(error.domain == INIntentErrorDomain && error.code == raw)
            let restored = INIntentError(_nsError: error)
            #expect(code ~= (restored as any Error))
            #expect(Set([failure, restored]).count == 1 && restored.userInfo["request"] as? String == "local-1")
        }
        let unknown = INIntentError(_nsError: NSError(domain: INIntentErrorDomain, code: -1))
        #expect(unknown.code == .missingInformation)
    }

    @available(*, deprecated)
    @Test func photoSearchPassesItsInclusionsAndExclusionsToPlayback() throws {
        let attributes: [INPhotoAttributeOptions] = [
            .photo, .video, .GIF, .flash, .landscapeOrientation, .portraitOrientation, .favorite, .selfie,
            .frontFacingCamera, .screenshot, .burstPhoto, .hdrPhoto, .squarePhoto, .panoramaPhoto, .timeLapseVideo,
            .slowMotionVideo, .noirFilter, .chromeFilter, .instantFilter, .tonalFilter, .transferFilter, .monoFilter,
            .fadeFilter, .processFilter, .portraitPhoto, .livePhoto, .loopPhoto, .bouncePhoto, .longExposurePhoto,
        ]
        let place = CLPlacemark(location: nil, name: "Harbor")
        let date = INDateComponentsRange(start: DateComponents(year: 2026), end: DateComponents(year: 2027))
        let guest = INRestaurantGuest(nameComponents: nil, phoneNumber: nil, emailAddress: "guest@example.org")
        for (index, attribute) in attributes.enumerated() {
            let excluded = attributes[(index + 1) % attributes.count]
            let search = INSearchForPhotosIntent(dateCreated: date, locationCreated: place, albumName: "Trip",
                searchTerms: ["Sunset"], includedAttributes: attribute, excludedAttributes: excluded, peopleInPhoto: [guest])
            let reply = INSearchForPhotosIntentResponse(code: .continueInApp, userActivity: nil)
            reply.searchResultsCount = 3
            let playback = INStartPhotoPlaybackIntent(dateCreated: search.dateCreated, locationCreated: search.locationCreated,
                albumName: search.albumName, searchTerms: search.searchTerms, includedAttributes: search.includedAttributes,
                excludedAttributes: search.excludedAttributes, peopleInPhoto: search.peopleInPhoto)
            #expect(playback.includedAttributes.rawValue == UInt(1) << index)
            #expect(playback.excludedAttributes == excluded && playback.excludedAttributes.isDisjoint(with: attribute))
            #expect(playback.dateCreated == date && playback.locationCreated == place && playback.albumName == "Trip")
            #expect(playback.searchTerms == ["Sunset"] && playback.searchTermsOperator == search.searchTermsOperator)
            #expect(playback.peopleInPhoto?.first == guest && playback.peopleInPhotoOperator == search.peopleInPhotoOperator)
            let started = INStartPhotoPlaybackIntentResponse(code: .continueInApp, userActivity: nil)
            started.searchResultsCount = reply.searchResultsCount
            let interaction = INInteraction(intent: playback, response: started)
            let count = try #require(INParameter(keyPath: \INStartPhotoPlaybackIntentResponse.searchResultsCount))
            #expect(interaction.parameterValue(for: count) as? Int == 3)
        }
    }

    @Test func matchingMediaQueriesAndAlbumsDeduplicate() {
        let range = INDateComponentsRange(start: DateComponents(year: 2025), end: nil)
        func query(_ order: INMediaSortOrder) -> INMediaSearch {
            INMediaSearch(mediaType: .album, sortOrder: order, mediaName: "Night", artistName: "A",
                albumName: "Night", genreNames: ["Folk"], moodNames: ["Calm"], releaseDate: range,
                reference: .my, mediaIdentifier: "album-1")
        }
        let searches = Set([query(.newest), query(.newest), query(.oldest)])
        #expect(searches.count == 2)
        let albums = searches.map { search in
            INMediaItem(identifier: search.mediaIdentifier, title: search.albumName, type: search.mediaType,
                        artwork: nil, artist: search.artistName)
        }
        #expect(Set(albums).count == 1 && albums.first?.title == "Night")
    }

    @available(*, deprecated)
    @Test func anUnpaidBillCanBeScheduledAtItsMinimumAmount() throws {
        let date = DateComponents(year: 2027, month: 4, day: 3)
        let due = INDateComponentsRange(start: date, end: date)
        let name = INSpeakableString(spokenPhrase: "Home")
        let company = INSpeakableString(spokenPhrase: "Electric")
        let recipient = try #require(INBillPayee(nickname: name, number: "01", organizationName: company))
        let search = INSearchForBillsIntent(billPayee: recipient, paymentDateRange: nil, billType: .electricity,
            status: .unpaid, dueDateRange: due)
        func matchedBill() throws -> INBillDetails {
            try #require(INBillDetails(billType: search.billType, paymentStatus: search.status, billPayee: search.billPayee,
                amountDue: INCurrencyAmount(amount: 40, currencyCode: "EUR"),
                minimumDue: INCurrencyAmount(amount: 10, currencyCode: "EUR"),
                lateFee: INCurrencyAmount(amount: 2, currencyCode: "EUR"),
                dueDate: search.dueDateRange?.startDateComponents, paymentDate: search.paymentDateRange?.startDateComponents))
        }
        let found = INSearchForBillsIntentResponse(code: .success, userActivity: nil)
        found.bills = Array(try Set([matchedBill(), matchedBill()]))
        let bill = try #require(found.bills?.first)
        #expect(found.bills?.count == 1 && bill.billType == .electricity && bill.paymentStatus == .unpaid)
        #expect(bill.amountDue?.amount == 40 && bill.minimumDue?.amount == 10 && bill.lateFee?.amount == 2)
        #expect(bill.paymentDate == nil && bill.dueDate == date)
        #expect(bill.billPayee?.accountNumber == "01" && bill.billPayee?.organizationName == company)
        let account = try #require(INPaymentAccount(nickname: name, number: "02", accountType: .checking, organizationName: nil))
        let amount = INPaymentAmount(amountType: .minimumDue, amount: try #require(bill.minimumDue))
        let pay = INPayBillIntent(billPayee: bill.billPayee, from: account, transactionAmount: amount,
            transactionScheduledDate: due, transactionNote: "April", billType: bill.billType, dueDate: search.dueDateRange)
        let result = INPayBillIntentResponse(code: .success, userActivity: nil)
        bill.paymentDate = pay.transactionScheduledDate?.startDateComponents
        bill.paymentStatus = .pending
        result.billDetails = bill
        result.transactionNote = pay.transactionNote
        result.fromAccount = pay.fromAccount
        result.transactionAmount = pay.transactionAmount
        result.transactionScheduledDate = pay.transactionScheduledDate
        #expect(result.billDetails?.paymentStatus == .pending && result.billDetails?.paymentDate == date)
        #expect(result.fromAccount?.accountNumber == "02" && result.transactionAmount?.amount?.amount == 10)
        #expect(result.transactionScheduledDate == pay.dueDate && result.transactionNote == "April")
        #expect(pay.billPayee?.nickname == name && pay.billType == .electricity)
    }
}
