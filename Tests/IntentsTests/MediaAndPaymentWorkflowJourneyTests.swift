import Foundation
@testable import Intents
import Testing

@Suite struct MediaAndPaymentWorkflowJourneyTests {
    @available(*, deprecated)
    @Test func mediaSearchPreservesOrderWhenAddingPlayingAndRating() throws {
        let search = INMediaSearch(mediaType: .album, sortOrder: .newest, mediaName: "Noon", artistName: "River",
                                   albumName: nil, genreNames: nil, moodNames: nil, releaseDate: nil, reference: .my, mediaIdentifier: nil)
        #expect(search.activityNames == nil)
        let albums = ["Noon", "Dusk"].map { INMediaItem(identifier: $0, title: $0, type: .album, artwork: nil, artist: "River") }
        let query = INSearchForMediaIntent(mediaItems: albums, mediaSearch: search)
        let destination = INMediaDestination.playlist("Drive")
        let reference = INMediaDestinationReference.playlistDestination(withName: "Drive")
        let cloned = try #require(reference.copy(with: nil) as? INMediaDestinationReference)
        #expect(cloned.playlistName == destination.playlistName && Set([destination, .library]).count == 2)
        let accepted = INAddMediaMediaDestinationResolutionResult(mediaDestinationResolutionResult: .success(with: destination))
        #expect(accepted.values.first as? INMediaDestination == destination)
        let addition = INAddMediaIntent(mediaItems: query.mediaItems, mediaSearch: query.mediaSearch, mediaDestination: destination)
        let play = INPlayMediaIntent(mediaItems: addition.mediaItems, mediaContainer: nil, playShuffled: false, playbackRepeatMode: .unknown,
                                     resumePlayback: true, playbackQueueLocation: .next, playbackSpeed: 1.25, mediaSearch: addition.mediaSearch)
        let affinity = INUpdateMediaAffinityIntent(mediaItems: play.mediaItems, mediaSearch: play.mediaSearch, affinityType: .like)
        #expect(addition.mediaDestination == destination && play.playbackQueueLocation == .next)
        #expect(affinity.mediaItems == albums && affinity.mediaSearch === search && affinity.affinityType == .like)
        let speed = INPlayMediaPlaybackSpeedResolutionResult(doubleResolutionResult: .success(with: 1.25))
        #expect(speed.values.first as? Double == play.playbackSpeed)
        let base = INMediaItemResolutionResult.success(with: albums[1])
        let specialized: [INMediaItemResolutionResult] = [
            INSearchForMediaMediaItemResolutionResult(mediaItemResolutionResult: base),
            INAddMediaMediaItemResolutionResult(mediaItemResolutionResult: base),
            INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: base),
            INUpdateMediaAffinityMediaItemResolutionResult(mediaItemResolutionResult: base)
        ]
        for result in specialized {
            #expect(result.outcome == .success && result.values.first as? INMediaItem == albums[1])
        }
        let found: [INSearchForMediaMediaItemResolutionResult] = INSearchForMediaMediaItemResolutionResult.successes(with: albums)
        let added: [INAddMediaMediaItemResolutionResult] = INAddMediaMediaItemResolutionResult.successes(with: albums)
        let played: [INPlayMediaMediaItemResolutionResult] = INPlayMediaMediaItemResolutionResult.successes(with: albums)
        let rated: [INUpdateMediaAffinityMediaItemResolutionResult] = INUpdateMediaAffinityMediaItemResolutionResult.successes(with: albums)
        let batches: [[INMediaItemResolutionResult]] = [found, added, played, rated]
        for batch in batches { #expect(batch.compactMap { $0.values.first as? INMediaItem } == albums) }
        let refused: [INIntentResolutionResult] = [
            INSearchForMediaMediaItemResolutionResult.unsupported(forReason: .loginRequired),
            INAddMediaMediaItemResolutionResult.unsupported(forReason: .subscriptionRequired),
            INPlayMediaMediaItemResolutionResult.unsupported(forReason: .loginRequired),
            INUpdateMediaAffinityMediaItemResolutionResult.unsupported(forReason: .subscriptionRequired),
            INAddMediaMediaDestinationResolutionResult.unsupported(forReason: .playlistNotEditable),
            INPlayMediaPlaybackSpeedResolutionResult.unsupported(forReason: .belowMinimum)
        ]
        #expect(refused.allSatisfy { $0.outcome == .unsupported })
        #expect(refused.compactMap(\.reason) == [1, 2, 1, 2, 2, 1])
    }

    @available(*, deprecated)
    private final class Payments: NSObject, INSendPaymentIntentHandling, INRequestPaymentIntentHandling {
        func handle(intent: INSendPaymentIntent, completion: @escaping @Sendable (INSendPaymentIntentResponse) -> Void) {
            completion(INSendPaymentIntentResponse(code: .success, userActivity: nil))
        }
        func handle(intent: INRequestPaymentIntent, completion: @escaping @Sendable (INRequestPaymentIntentResponse) -> Void) {
            completion(INRequestPaymentIntentResponse(code: .success, userActivity: nil))
        }
    }

    @available(*, deprecated)
    @Test func accountAndBillResolutionKeepTheRequestedAmountAndParties() throws {
        let name = INSpeakableString(spokenPhrase: "Utilities")
        let query = INSearchForAccountsIntent(accountNickname: name, accountType: .checking, organizationName: nil, requestedBalanceType: .points)
        let account = try #require(INPaymentAccount(nickname: name, number: "01", accountType: query.accountType, organizationName: nil))
        let other = try #require(INPaymentAccount(nickname: name, number: "01", accountType: .checking, organizationName: nil))
        #expect(account.isEqual(other) && account.hash == other.hash && query.accountNickname == name)
        let confirmation = INPaymentAccountResolutionResult.confirmationRequired(with: account)
        let chosen = try #require(confirmation.values.first as? INPaymentAccount)
        #expect(INPaymentAccountResolutionResult.success(with: chosen).values.first as? INPaymentAccount == other)
        let balance = INBalanceAmount(amount: 75, currencyCode: "EUR")
        let copy = INBalanceAmount(amount: 75, currencyCode: "EUR")
        #expect(balance.isEqual(copy) && balance.hash == copy.hash)
        let seller = try #require(INBillPayee(nickname: name, number: "01", organizationName: nil))
        let bill = try #require(INBillDetails(billType: .unknown, paymentStatus: .unpaid, billPayee: nil, amountDue: nil, minimumDue: nil,
                                              lateFee: nil, dueDate: nil, paymentDate: nil))
        bill.billType = .electricity
        bill.billPayee = seller
        bill.amountDue = INCurrencyAmount(amount: 42, currencyCode: "EUR")
        bill.minimumDue = INCurrencyAmount(amount: 15, currencyCode: "EUR")
        bill.lateFee = INCurrencyAmount(amount: 3, currencyCode: "EUR")
        bill.dueDate = DateComponents(year: 2027, month: 2, day: 1)
        #expect(bill.billType == .electricity && bill.billPayee?.hash == seller.hash && bill.dueDate?.month == 2)
        #expect(bill.lateFee?.amount == 3 && bill.amountDue?.currencyCode == "EUR")
        let minimum = try #require(bill.minimumDue)
        let amount = INPaymentAmount(amountType: .minimumDue, amount: minimum)
        #expect(amount.hash == INPaymentAmount(amountType: .minimumDue, amount: minimum).hash)
        let payer = INPerson(handle: "one", displayName: "Alex", contactIdentifier: nil)
        let payee = INPerson(handle: "two", displayName: "River", contactIdentifier: nil)
        let request = INRequestPaymentIntent(payer: payer, currencyAmount: minimum, note: "Share")
        let payment = INSendPaymentIntent(payee: payee, currencyAmount: request.currencyAmount, note: request.note)
        let method = INPaymentMethod(type: .debit, name: "Daily", identificationHint: "01", icon: nil)
        let handler = Payments()
        handler.resolvePayer(for: request) { (result: INPersonResolutionResult) in #expect(result.outcome == .notRequired) }
        handler.resolvePayee(for: payment) { (result: INPersonResolutionResult) in #expect(result.outcome == .notRequired) }
        handler.resolveCurrencyAmount(for: request) { (result: INCurrencyAmountResolutionResult) in #expect(result.outcome == .notRequired) }
        handler.resolveCurrencyAmount(for: payment) { (result: INCurrencyAmountResolutionResult) in #expect(result.outcome == .notRequired) }
        let incoming = INRequestPaymentPayerResolutionResult(personResolutionResult: .success(with: payer))
        let outgoing = INSendPaymentPayeeResolutionResult(personResolutionResult: .success(with: payee))
        let agreed = INSendPaymentCurrencyAmountResolutionResult(currencyAmountResolutionResult: .success(with: minimum))
        #expect(incoming.values.first as? INPerson == payer && outgoing.values.first as? INPerson == payee)
        #expect(agreed.values.first as? INCurrencyAmount == minimum)
        #expect(INSendPaymentCurrencyAmountResolutionResult.unsupported(forReason: .paymentsAmountBelowMinimum).reason == 1)
        #expect(INRequestPaymentPayerResolutionResult.unsupported(forReason: .noAccount).reason == 2)
        func record() throws -> INPaymentRecord {
            try #require(INPaymentRecord(payee: payment.payee, payer: request.payer, currencyAmount: payment.currencyAmount,
                                         paymentMethod: method, note: payment.note, status: .pending))
        }
        let first = try record(), duplicate = try record()
        #expect(first.isEqual(duplicate) && first.hash == duplicate.hash && first.paymentMethod?.hash == method.hash)
    }
}
