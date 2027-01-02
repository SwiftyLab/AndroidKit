import Foundation
@testable import Intents
import Testing

private final class ConversationHandler: NSObject, INSendMessageIntentHandling, INSearchForMessagesIntentHandling {
    func handle(intent: INSendMessageIntent, completion: @escaping @Sendable (INSendMessageIntentResponse) -> Void) {
        let response = INSendMessageIntentResponse(code: .success, userActivity: nil)
        response.sentMessages = [INMessage(identifier: "m1", conversationIdentifier: intent.conversationIdentifier, content: intent.content,
            dateSent: nil, sender: intent.sender, recipients: intent.recipients, groupName: intent.speakableGroupName,
            messageType: .text, serviceName: intent.serviceName)]
        completion(response)
    }

    func handle(intent: INSearchForMessagesIntent, completion: @escaping @Sendable (INSearchForMessagesIntentResponse) -> Void) {
        completion(INSearchForMessagesIntentResponse(code: .success, userActivity: nil))
    }
}

@Suite struct ConversationWorkflowJourneyTests {
    @available(*, deprecated)
    @Test func contactAliasesRemainSelectableAcrossCallsAndMessages() throws {
        var name = PersonNameComponents()
        name.givenName = "Marin"
        let avatarURL = URL(fileURLWithPath: "/avatars/blue.png")
        let image = try #require(INImage(url: avatarURL))
        let other = try #require(INImage(url: avatarURL))
        #expect(image == other && image.hash == other.hash)
        let handle = INPersonHandle(value: "marin@example.org", type: .emailAddress, label: INPersonHandleLabel(rawValue: INPersonHandleLabel.home.rawValue))
        let alias = INPersonHandle(value: "desk@example.org", type: .emailAddress)
        #expect(Set([handle, alias]).count == 2 && handle.label == .home)
        let owner = INPerson(personHandle: handle, nameComponents: name, displayName: nil, image: image, contactIdentifier: "p1",
                             customIdentifier: "owner", isMe: true, suggestionType: .none)
        let suggested = INPerson(personHandle: alias, nameComponents: name, displayName: "Desk", image: nil, contactIdentifier: nil,
                                 customIdentifier: nil, isContactSuggestion: true, suggestionType: .instantMessageAddress)
        let merged = INPerson(personHandle: handle, nameComponents: name, displayName: "Marin", image: image,
                              contactIdentifier: "p1", customIdentifier: "owner", aliases: [alias], suggestionType: .socialProfile)
        #expect(owner.isMe && suggested.isContactSuggestion && merged.aliases?.first == suggested.personHandle)
        let spoken: any INSpeakable = owner
        #expect(spoken.identifier == "owner" && owner.vocabularyIdentifier == spoken.identifier)
        #expect(owner.pronunciationHint == nil && owner.alternativeSpeakableMatches == nil)
        #expect(merged.displayName == "Marin" && merged.handle == handle.value)
        let byName = INPerson(handle: "marin", nameComponents: name, contactIdentifier: "p1")
        let byDisplay = INPerson(handle: "marin", displayName: "Marin", contactIdentifier: "p1")
        let byImage = INPerson(handle: "marin", nameComponents: name, displayName: "Marin", image: image, contactIdentifier: "p1")
        #expect(byName.handle == byDisplay.handle && byImage.image == image)
    }

    @available(*, deprecated)
    @Test func missedCallsResolveToARedialAndHangup() throws {
        let contact = INPerson(handle: "desk", displayName: "Desk", contactIdentifier: "p1")
        let group = INCallGroup(groupName: "Dispatch", groupId: "g1")
        let same = INCallGroup(groupName: group.groupName, groupId: group.groupId)
        #expect(group.isEqual(same) && same.hash == group.hash)
        let states: INCallRecordTypeOptions = [.outgoing, .received, .latest, .ringing, .inProgress, .onHold]
        let filter = INCallRecordFilter(participants: [contact], callTypes: states, callCapability: .audioCall)
        let restored = INCallRecordFilter(participants: filter.participants, callTypes: states, callCapability: .audioCall)
        #expect(filter.isEqual(restored) && filter.hash == restored.hash)
        let period = INDateComponentsRange(start: DateComponents(year: 2025), end: DateComponents(year: 2026))
        let search = INSearchCallHistoryIntent(dateCreated: period, recipient: contact, callCapabilities: .audioCall,
                                               callTypes: states, unseen: true)
        #expect(search.callTypes == states && search.unseen == true)
        let missed = INSearchCallHistoryIntent(call: .missed, dateCreated: search.dateCreated, recipient: search.recipient,
                                                callCapabilities: search.callCapabilities)
        #expect(missed.recipient === contact && missed.dateCreated == period && missed.callCapabilities == .audioCall)
        let record = INCallRecord(identifier: "call-4", caller: missed.recipient, callRecordType: missed.callType,
                                  callCapability: filter.callCapability, unseen: true)
        let response = INSearchCallHistoryIntentResponse(code: .success, userActivity: nil)
        response.callRecords = [record]
        let found = try #require(response.callRecords?.first)
        #expect(found.caller == contact && found.callRecordType == .missed && Set([found, record]).count == 1)
        let audio = INStartAudioCallIntent(contacts: [contact])
        let video = INStartVideoCallIntent(contacts: audio.contacts)
        let redial = INStartAudioCallIntent(destinationType: .redialDestination, contacts: video.contacts)
        let request = INStartCallIntent(audioRoute: .speakerphoneAudioRoute, destinationType: redial.destinationType,
            contacts: redial.contacts, recordTypeForRedialing: .outgoing, callCapability: found.callCapability)
        #expect(request.recordTypeForRedialing == .outgoing && request.destinationType == .redial && request.contacts == [contact])
        #expect(INCallDestinationType.emergencyDestination == .emergency && INCallDestinationType.voicemailDestination == .voicemail)
        let capability = INStartCallCallCapabilityResolutionResult(callCapabilityResolutionResult: .success(with: request.callCapability))
        let callback = INStartCallCallRecordToCallBackResolutionResult(callRecordResolutionResult: .success(with: found))
        let participant = INStartCallContactResolutionResult(personResolutionResult: .success(with: contact))
        #expect(capability.values.first as? INCallCapability == .audioCall)
        #expect(callback.values.first as? INCallRecord == found && participant.values.first as? INPerson == contact)
        #expect(INStartCallContactResolutionResult.unsupported(forReason: .invalidHandle).reason == 4)
        #expect(INStartCallCallCapabilityResolutionResult.unsupported(forReason: .cameraNotAccessible).reason == 3)
        #expect(INStartCallCallRecordToCallBackResolutionResult.unsupported(forReason: .noMatchingCall).reason == 1)
        let answer = INAnswerCallIntent(audioRoute: request.audioRoute, callIdentifier: found.identifier)
        let hangup = INHangUpCallIntent(callIdentifier: answer.callIdentifier)
        #expect(hangup.callIdentifier == found.identifier && answer.audioRoute == .speakerphoneAudioRoute)
    }

    @available(*, deprecated)
    @Test func sentMessagesCanBeLocatedEditedAndRetracted() async throws {
        let recipient = INPerson(handle: "team", displayName: "Team", contactIdentifier: "team-1")
        let first = INSendMessageIntent(recipients: [recipient], content: "Ready", groupName: "Dispatch", serviceName: "Relay", sender: nil)
        let group = INSpeakableString(spokenPhrase: try #require(first.groupName))
        let second = INSendMessageIntent(recipients: first.recipients, content: first.content, speakableGroupName: group,
            conversationIdentifier: "c1", serviceName: first.serviceName, sender: nil)
        let send = INSendMessageIntent(recipients: second.recipients, outgoingMessageType: .outgoingMessageText, content: second.content,
            speakableGroupName: group, conversationIdentifier: second.conversationIdentifier, serviceName: second.serviceName, sender: nil)
        let handler = ConversationHandler()
        handler.resolveGroupName(for: send) { #expect($0.outcome == .notRequired) }
        handler.resolveRecipients(for: send) { (options: [INPersonResolutionResult]) in #expect(options.isEmpty) }
        let metadata = INSendMessageIntentDonationMetadata()
        metadata.recipientCount = send.recipients?.count ?? 0
        #expect(metadata.recipientCount == 1 && !metadata.mentionsCurrentUser)
        let reply = await handler.handle(intent: send)
        reply.sentMessage = reply.sentMessages?.first
        let sent = try #require(reply.sentMessage)
        #expect(sent.groupName == group && sent.content == "Ready")
        let edit = INEditMessageIntent(messageIdentifier: sent.identifier, editedContent: "Almost ready")
        let ids = [try #require(edit.messageIdentifier)]
        let mark = INSetMessageAttributeIntent(identifiers: ids, attribute: .read)
        let options: INMessageAttributeOptions = [.read, .played, .unflagged]
        let legacy = INSearchForMessagesIntent(recipients: nil, senders: nil, searchTerms: [try #require(edit.editedContent)],
            attributes: options, dateTime: nil, identifiers: mark.identifiers, notificationIdentifiers: nil, groupNames: ["Dispatch"])
        handler.resolveGroupNames(for: legacy) { #expect($0.isEmpty) }
        #expect(legacy.groupNames == ["Dispatch"] && legacy.groupNamesOperator == .all)
        let filter = INSearchForMessagesIntent(recipients: nil, senders: nil, searchTerms: legacy.searchTerms,
            attributes: legacy.attributes, dateTime: nil, identifiers: legacy.identifiers, notificationIdentifiers: nil,
            speakableGroupNames: [group])
        let thread = INSearchForMessagesIntent(recipients: nil, senders: nil, searchTerms: filter.searchTerms,
            attributes: filter.attributes, dateTime: nil, identifiers: filter.identifiers, notificationIdentifiers: nil,
            speakableGroupNames: filter.speakableGroupNames, conversationIdentifiers: [try #require(sent.conversationIdentifier)])
        #expect(thread.conversationIdentifiers == ["c1"] && thread.attributes == options)
        let undo = INUnsendMessagesIntent(messageIdentifiers: thread.identifiers)
        #expect(undo.messageIdentifiers == [sent.identifier] && mark.attribute == .read)
    }

    @available(*, deprecated)
    @Test func attachmentsAndReactionsRetainTheReferencedMessage() throws {
        let group = INSpeakableString(spokenPhrase: "Studio")
        let file = INFile(data: Data([1, 2]), filename: "voice.wav", typeIdentifier: "audio/wav")
        let attachment = INSendMessageAttachment(audioMessageFile: file)
        #expect(!attachment.isEqual(INSendMessageAttachment()) && Set([attachment, INSendMessageAttachment()]).count == 2)
        let text = INMessage(identifier: "1", conversationIdentifier: "c", content: "Listen", dateSent: nil, sender: nil,
                             recipients: nil, messageType: .text)
        let copy = INMessage(identifier: "1", conversationIdentifier: "c", content: "Listen", dateSent: nil, sender: nil,
                             recipients: nil, groupName: nil, messageType: .text)
        #expect(text.isEqual(copy) && text.hash == copy.hash)
        let voice = INMessage(identifier: "2", conversationIdentifier: "c", content: nil, dateSent: nil, sender: nil,
            recipients: nil, groupName: group, messageType: .audio, serviceName: "Relay", audioMessageFile: attachment.audioMessageFile)
        let files = INMessage(identifier: "3", conversationIdentifier: "c", content: nil, dateSent: nil, sender: nil,
            recipients: nil, groupName: group, messageType: .audio, serviceName: "Relay", attachmentFiles: [file])
        let count = INMessage(identifier: "4", conversationIdentifier: "c", content: nil, dateSent: nil, sender: nil,
            recipients: nil, groupName: group, serviceName: "Relay", messageType: .audio, numberOfAttachments: 1)
        #expect(voice.audioMessageFile === file && files.attachmentFiles?.count == count.numberOfAttachments?.intValue)
        let metadata = INMessageLinkMetadata(siteName: "Studio", summary: "Clip", title: "Take one", openGraphType: "audio",
                                             linkURL: URL(string: "https://example.org/audio"))
        let share = INMessage(identifier: "5", conversationIdentifier: "c", content: nil, dateSent: nil, sender: nil,
            recipients: nil, groupName: group, serviceName: "Relay", linkMetadata: metadata)
        #expect(share.linkMetadata === metadata && !metadata.isEqual(INMessageLinkMetadata()))
        #expect(Set([metadata, INMessageLinkMetadata()]).count == 2)
        let reaction = INMessageReaction(reactionType: .emoji, reactionDescription: "Agree", emoji: "👍")
        let sticker = INSticker(type: .emoji, emoji: "👍")
        #expect(!reaction.isEqual(INMessageReaction()) && Set([reaction, INMessageReaction()]).count == 2)
        #expect(!sticker.isEqual(INSticker()) && Set([sticker, INSticker()]).count == 2)
        let answer = INMessage(identifier: "6", conversationIdentifier: "c", content: nil, dateSent: nil, sender: nil,
            recipients: nil, groupName: group, serviceName: "Relay", messageType: .text, referencedMessage: share, reaction: reaction)
        let decorated = INMessage(identifier: "7", conversationIdentifier: "c", content: nil, dateSent: nil, sender: nil,
            recipients: nil, groupName: group, serviceName: "Relay", messageType: .sticker, referencedMessage: answer,
            sticker: sticker, reaction: answer.reaction)
        #expect(decorated.sticker?.type == .emoji && decorated.reaction?.emoji == sticker.emoji)
        #expect(decorated.referencedMessage?.referencedMessage?.linkMetadata === metadata)
    }
}
