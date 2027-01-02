import Contacts
import EventKit
import Foundation
import Testing

@Suite struct ContactCalendarErrorJourneyTests {
    @Test func cNErrorAliasesPreserveFoundationCodes() {
        let codes: [(CNError.Code, Int)] = [
            (CNError.communicationError, 1),
            (CNError.dataAccessError, 2),
            (CNError.authorizationDenied, 100),
            (CNError.noAccessableWritableContainers, 101),
            (CNError.unauthorizedKeys, 102),
            (CNError.featureDisabledByUser, 103),
            (CNError.featureNotAvailable, 104),
            (CNError.recordDoesNotExist, 200),
            (CNError.insertedRecordAlreadyExists, 201),
            (CNError.containmentCycle, 202),
            (CNError.containmentScope, 203),
            (CNError.parentRecordDoesNotExist, 204),
            (CNError.recordIdentifierInvalid, 205),
            (CNError.recordNotWritable, 206),
            (CNError.parentContainerNotWritable, 207),
            (CNError.validationMultipleErrors, 300),
            (CNError.validationTypeMismatch, 301),
            (CNError.validationConfigurationError, 302),
            (CNError.predicateInvalid, 400),
            (CNError.policyViolation, 500),
            (CNError.clientIdentifierInvalid, 600),
            (CNError.clientIdentifierDoesNotExist, 601),
            (CNError.clientIdentifierCollision, 602),
            (CNError.changeHistoryExpired, 603),
            (CNError.changeHistoryInvalidAnchor, 604),
            (CNError.changeHistoryInvalidFetchRequest, 605),
            (CNError.vCardMalformed, 700),
            (CNError.vCardSummarizationError, 701),
        ]
        var errors = Set<CNError>()
        for (code, number) in codes {
            let error = CNError(code)
            let ns = error as NSError
            #expect(ns.domain == CNErrorDomain && ns.code == number)
            #expect(CNError.Code(rawValue: number) == code)
            let inserted = errors.insert(error).inserted
            #expect(inserted)
        }
        #expect(errors.count == codes.count)
    }

    @Test func eKErrorAliasesPreserveFoundationCodes() {
        let codes: [(EKError.Code, Int)] = [
            (EKError.eventNotMutable, 0),
            (EKError.noCalendar, 1),
            (EKError.noStartDate, 2),
            (EKError.noEndDate, 3),
            (EKError.datesInverted, 4),
            (EKError.internalFailure, 5),
            (EKError.calendarReadOnly, 6),
            (EKError.durationGreaterThanRecurrence, 7),
            (EKError.alarmGreaterThanRecurrence, 8),
            (EKError.startDateTooFarInFuture, 9),
            (EKError.startDateCollidesWithOtherOccurrence, 10),
            (EKError.objectBelongsToDifferentStore, 11),
            (EKError.invitesCannotBeMoved, 12),
            (EKError.invalidSpan, 13),
            (EKError.calendarHasNoSource, 14),
            (EKError.calendarSourceCannotBeModified, 15),
            (EKError.calendarIsImmutable, 16),
            (EKError.sourceDoesNotAllowCalendarAddDelete, 17),
            (EKError.recurringReminderRequiresDueDate, 18),
            (EKError.structuredLocationsNotSupported, 19),
            (EKError.reminderLocationsNotSupported, 20),
            (EKError.alarmProximityNotSupported, 21),
            (EKError.calendarDoesNotAllowEvents, 22),
            (EKError.calendarDoesNotAllowReminders, 23),
            (EKError.sourceDoesNotAllowReminders, 24),
            (EKError.sourceDoesNotAllowEvents, 25),
            (EKError.priorityIsInvalid, 26),
            (EKError.invalidEntityType, 27),
            (EKError.procedureAlarmsNotMutable, 28),
            (EKError.eventStoreNotAuthorized, 29),
            (EKError.osNotSupported, 30),
            (EKError.invalidInviteReplyCalendar, 31),
            (EKError.notificationsCollectionFlagNotSet, 32),
            (EKError.sourceMismatch, 33),
            (EKError.notificationCollectionMismatch, 34),
            (EKError.notificationSavedWithoutCollection, 35),
            (EKError.reminderAlarmContainsEmailOrUrl, 36),
            (EKError.last, 37),
        ]
        var errors = Set<EKError>()
        for (code, number) in codes {
            let error = EKError(code)
            let ns = error as NSError
            #expect(ns.domain == EKErrorDomain && ns.code == number)
            #expect(EKError.Code(rawValue: number) == code)
            let inserted = errors.insert(error).inserted
            #expect(inserted)
        }
        #expect(errors.count == codes.count)
    }

    @Test func invalidContactReportsTheAffectedRecordAndField() {
        let person = CNMutableContact()
        let issue = CNError(.validationTypeMismatch, userInfo: [
            CNErrorUserInfoAffectedRecordsKey: [person],
            CNErrorUserInfoAffectedRecordIdentifiersKey: [person.identifier],
            CNErrorUserInfoKeyPathsKey: [CNContactBirthdayKey],
        ])
        #expect(issue.affectedRecords?.first === person && issue.keyPaths == [CNContactBirthdayKey])
        #expect(issue.affectedRecordIdentifiers == [person.identifier])
        #expect((issue as NSError).userInfo[CNErrorUserInfoKeyPathsKey] as? [String] == [CNContactBirthdayKey])
    }
}
