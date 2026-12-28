import CoreSpotlight
import Foundation
import Testing

private typealias Attributes = CSSearchableItemAttributeSet

/// Each attribute has a distinct value so a property wired to its neighbor cannot pass by accident.
/// Fetch names come from the public constants, including names that differ from their Swift key paths.
private struct Metadata {
    let attributes = Attributes(contentType: .image)
    var names = [String]()
    var checks = [(Attributes) -> Void]()

    mutating func add<Value: Equatable>(
        _ fields: [(SearchableItemAttribute, ReferenceWritableKeyPath<Attributes, Value?>)],
        sample: (Int, String) throws -> Value
    ) rethrows {
        for (index, field) in fields.enumerated() {
            let (name, keyPath) = field
            let expected = try sample(index, name.rawValue)
            attributes[keyPath: keyPath] = expected
            names.append(name.rawValue)
            checks.append { result in
                let actual = result[keyPath: keyPath]
                #expect(actual == expected, "Missing or changed field \(name.rawValue)")
                result[keyPath: keyPath] = nil
                #expect(result[keyPath: keyPath] == nil, "Could not remove \(name.rawValue)")
            }
        }
    }

    init() throws {
        add([
            (.accountIdentifier, \.accountIdentifier), (.acquisitionMake, \.acquisitionMake),
            (.acquisitionModel, \.acquisitionModel), (.album, \.album), (.artist, \.artist),
            (.audioEncodingApplication, \.audioEncodingApplication), (.cameraOwner, \.cameraOwner),
            (.city, \.city), (.colorSpace, \.colorSpace), (.comment, \.comment), (.composer, \.composer),
            (.containerDisplayName, \.containerDisplayName), (.containerIdentifier, \.containerIdentifier),
            (.containerTitle, \.containerTitle), (.contentDescription, \.contentDescription),
            (.contentType, \.contentType), (.copyright, \.copyright), (.country, \.country),
            (.creator, \.creator), (.director, \.director), (.displayName, \.displayName),
            (.domainIdentifier, \.domainIdentifier), (.exifVersion, \.exifVersion),
            (.exifGPSVersion, \.exifgpsVersion), (.exposureProgram, \.exposureProgram),
            (.exposureTimeString, \.exposureTimeString), (.fullyFormattedAddress, \.fullyFormattedAddress),
            (.genre, \.genre), (.gpsAreaInformation, \.gpsAreaInformation), (.gpsMapDatum, \.gpsMapDatum),
            (.gpsMeasureMode, \.gpsMeasureMode), (.gpsProcessingMethod, \.gpsProcessingMethod),
            (.gpsStatus, \.gpsStatus), (.headline, \.headline), (.identifier, \.identifier),
            (.information, \.information), (.instructions, \.instructions), (.keySignature, \.keySignature),
            (.kind, \.kind), (.lensModel, \.lensModel), (.lyricist, \.lyricist), (.meteringMode, \.meteringMode),
            (.musicalGenre, \.musicalGenre), (.musicalInstrumentCategory, \.musicalInstrumentCategory),
            (.musicalInstrumentName, \.musicalInstrumentName), (.namedLocation, \.namedLocation),
            (.originalFormat, \.originalFormat), (.originalSource, \.originalSource), (.path, \.path),
            (.postalCode, \.postalCode), (.producer, \.producer), (.profileName, \.profileName),
            (.ratingDescription, \.ratingDescription), (.relatedUniqueIdentifier, \.relatedUniqueIdentifier),
            (.rights, \.rights), (.role, \.role), (.securityMethod, \.securityMethod),
            (.stateOrProvince, \.stateOrProvince), (.subThoroughfare, \.subThoroughfare), (.subject, \.subject),
            (.textContent, \.textContent), (.theme, \.theme), (.thoroughfare, \.thoroughfare),
            (.timeSignature, \.timeSignature), (.title, \.title),
            (.init(rawValue: "transcribedTextContent"), \.transcribedTextContent), (.version, \.version),
            (.weakRelatedUniqueIdentifier, \.weakRelatedUniqueIdentifier),
        ]) { _, name in name == "contentType" ? "public.image" : "sample-\(name)" }
        add([
            (.allDay, \.allDay), (.altitude, \.altitude), (.aperture, \.aperture),
            (.audioBitRate, \.audioBitRate), (.audioChannelCount, \.audioChannelCount),
            (.audioSampleRate, \.audioSampleRate), (.audioTrackNumber, \.audioTrackNumber),
            (.bitsPerSample, \.bitsPerSample), (.containerOrder, \.containerOrder),
            (.contentRating, \.contentRating), (.deliveryType, \.deliveryType), (.duration, \.duration),
            (.exposureMode, \.exposureMode), (.exposureTime, \.exposureTime), (.fNumber, \.fNumber),
            (.fileSize, \.fileSize), (.flashOn, \.flashOn), (.focalLength, \.focalLength),
            (.focalLength35mmEquivalent, \.focalLength35mm), (.generalMIDISequence, \.generalMIDISequence),
            (.gpsDestinationBearing, \.gpsDestBearing), (.gpsDestinationDistance, \.gpsDestDistance),
            (.gpsDestinationLatitude, \.gpsDestLatitude), (.gpsDestinationLongitude, \.gpsDestLongitude),
            (.gpsDifferential, \.gpsDifferental), (.gpsTrack, \.gpsTrack), (.gpsDilutionOfPrecision, \.gpsdop),
            (.hasAlphaChannel, \.hasAlphaChannel), (.imageDirection, \.imageDirection), (.isoSpeed, \.isoSpeed),
            (.latitude, \.latitude), (.local, \.local), (.longitude, \.longitude),
            (.maximumAperture, \.maxAperture), (.orientation, \.orientation), (.pageCount, \.pageCount),
            (.pageHeight, \.pageHeight), (.pageWidth, \.pageWidth), (.pixelCount, \.pixelCount),
            (.pixelHeight, \.pixelHeight), (.pixelWidth, \.pixelWidth), (.playCount, \.playCount),
            (.rankingHint, \.rankingHint), (.rating, \.rating), (.redEyeOn, \.redEyeOn),
            (.resolutionHeightDPI, \.resolutionHeightDPI), (.resolutionWidthDPI, \.resolutionWidthDPI),
            (.speed, \.speed), (.streamable, \.streamable), (.supportsNavigation, \.supportsNavigation),
            (.supportsPhoneCall, \.supportsPhoneCall), (.tempo, \.tempo), (.totalBitRate, \.totalBitRate),
            (.userCreated, \.userCreated), (.userCurated, \.userCurated), (.userOwned, \.userOwned),
            (.videoBitRate, \.videoBitRate), (.whiteBalance, \.whiteBalance),
        ]) { index, _ in NSNumber(value: index + 2) }
        add([
            (.accountHandles, \.accountHandles), (.alternateNames, \.alternateNames), (.audiences, \.audiences),
            (.authorAddresses, \.authorAddresses), (.authorEmailAddresses, \.authorEmailAddresses),
            (.authorNames, \.authorNames), (.codecs, \.codecs), (.contactKeywords, \.contactKeywords),
            (.contentSources, \.contentSources), (.contentTypeTree, \.contentTypeTree),
            (.contributors, \.contributors), (.coverage, \.coverage), (.editors, \.editors),
            (.emailAddresses, \.emailAddresses), (.encodingApplications, \.encodingApplications),
            (.fontNames, \.fontNames), (.instantMessageAddresses, \.instantMessageAddresses),
            (.keywords, \.keywords), (.languages, \.languages), (.layerNames, \.layerNames),
            (.mailboxIdentifiers, \.mailboxIdentifiers), (.mediaTypes, \.mediaTypes),
            (.organizations, \.organizations), (.participants, \.participants), (.performers, \.performers),
            (.phoneNumbers, \.phoneNumbers), (.projects, \.projects),
            (.init(rawValue: "providerDataTypeIdentifiers"), \.providerDataTypeIdentifiers),
            (.init(rawValue: "providerFileTypeIdentifiers"), \.providerFileTypeIdentifiers),
            (.init(rawValue: "providerInPlaceFileTypeIdentifiers"), \.providerInPlaceFileTypeIdentifiers),
            (.publishers, \.publishers), (.recipientAddresses, \.recipientAddresses),
            (.recipientEmailAddresses, \.recipientEmailAddresses), (.recipientNames, \.recipientNames),
        ]) { _, name in ["first-\(name)", "second-\(name)"] }
        add([
            (.addedDate, \.addedDate), (.completionDate, \.completionDate),
            (.contentCreationDate, \.contentCreationDate), (.contentModificationDate, \.contentModificationDate),
            (.downloadedDate, \.downloadedDate), (.dueDate, \.dueDate), (.endDate, \.endDate),
            (.gpsDateStamp, \.gpsDateStamp), (.lastUsedDate, \.lastUsedDate),
            (.metadataModificationDate, \.metadataModificationDate), (.recordingDate, \.recordingDate),
            (.startDate, \.startDate), (.timestamp, \.timestamp),
        ]) { index, _ in Date(timeIntervalSince1970: 1_750_000_000 + Double(index)) }
        add([
            (.importantDates, \.importantDates),
        ]) { _, _ in [Date(timeIntervalSince1970: 100), Date(timeIntervalSince1970: 200)] }
        add([
            (.init(rawValue: "htmlContentData"), \.htmlContentData), (.thumbnailData, \.thumbnailData),
        ]) { _, name in Data(name.utf8) }
        try add([
            (.contentURL, \.contentURL), (.darkThumbnailURL, \.darkThumbnailURL), (.thumbnailURL, \.thumbnailURL),
            (.url, \.url),
        ]) { _, name in
            try #require(URL(string: "https://example.org/\(name)"))
        }
        add([
            (.init(rawValue: "additionalRecipients"), \.additionalRecipients),
            (.init(rawValue: "authors"), \.authors),
            (.init(rawValue: "hiddenAdditionalRecipients"), \.hiddenAdditionalRecipients),
            (.init(rawValue: "primaryRecipients"), \.primaryRecipients),
        ]) { _, name in
            let person = CSPerson(displayName: name, handles: ["\(name)@example.org"], handleIdentifier: "email")
            person.contactIdentifier = "contact-\(name)"
            return [person]
        }

        names += ["likelyJunk", "actionIdentifiers", "emailHeaders", "sharedItemContentType"]
        attributes.likelyJunk = true
        attributes.actionIdentifiers = ["reply", "share"]
        attributes.emailHeaders = ["x-route": ["north", "south"]]
        attributes.sharedItemContentType = .png
    }

    func verifyAndClear(_ result: Attributes) {
        for check in checks { check(result) }
        #expect(result.likelyJunk.boolValue)
        #expect(result.actionIdentifiers == ["reply", "share"])
        #expect(result.emailHeaders?["x-route"] as? [String] == ["north", "south"])
        #expect(result.sharedItemContentType == .png)
        #expect(result.textContentSummary == nil && result.isPriority == nil)
        result.actionIdentifiers = []
        #expect(result.actionIdentifiers.isEmpty)
    }
}

private func roundTrip<Value: NSObject & NSSecureCoding>(_ value: Value) throws -> Value {
    let data = try NSKeyedArchiver.archivedData(withRootObject: value, requiringSecureCoding: true)
    let decoded = try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data)
    return try #require(decoded as? Value)
}

extension SearchableIndexTests {
    @Test func metadataSurvivesArchivingIndexingAndFieldSelection() async throws {
        let fixture = try Metadata()
        #expect(Set(fixture.names).count == fixture.names.count)
        let item = CSSearchableItem(uniqueIdentifier: "metadata-1", domainIdentifier: "metadata",
                                    attributeSet: fixture.attributes)
        let restored = try roundTrip(item)
        #expect(restored.uniqueIdentifier == item.uniqueIdentifier && restored.domainIdentifier == "metadata")
        let index = CSSearchableIndex(name: "metadata", protectionClass: .complete)
        try await index.indexSearchableItems([restored])
        fixture.verifyAndClear(restored.attributeSet)

        let context = CSSearchQueryContext()
        context.fetchAttributes = fixture.names
        context.filterQueries = [#"uniqueIdentifier == "metadata-1""#]
        context.keyboardLanguage = "en"
        let saved = try roundTrip(context)
        #expect(saved.keyboardLanguage == "en" && saved.filterQueries == context.filterQueries)
        let query = CSSearchQuery(queryString: #"artist == "sample-artist" && pixelWidth > 0"#, queryContext: saved)
        query.protectionClasses = [.complete]
        saved.fetchAttributes = []
        var results: [CSSearchableItem] = []
        for try await match in query.results { results.append(match.item) }
        try await index.deleteSearchableItems(withIdentifiers: [item.uniqueIdentifier])
        try #require(results.count == 1)
        fixture.verifyAndClear(results[0].attributeSet)
        #expect(item.attributeSet.artist == "sample-artist")
    }

    @Test func contactCopiesAndCustomMetadataKeepTheirIdentity() throws {
        let key = try #require(CSCustomAttributeKey(keyName: "mailThread", searchable: true,
            searchableByDefault: false, unique: true, multiValued: false))
        let decoded = try roundTrip(key)
        #expect(Set([decoded, key]).count == 1 && decoded.isUnique && decoded.isSearchable)
        #expect(!decoded.isSearchableByDefault && !decoded.isMultiValued)
        #expect(key.copy() as? CSCustomAttributeKey == key)
        let sender = CSPerson(displayName: "Sam", handles: ["sam@example.org"], handleIdentifier: "email")
        sender.contactIdentifier = "sam-1"
        let contact = try roundTrip(sender)
        let copy = try #require(contact.copy() as? CSPerson)
        #expect(Set([contact, sender, copy]).count == 1)
        copy.contactIdentifier = "sam-2"
        #expect(copy != sender && contact.contactIdentifier == "sam-1")

        let attributes = Attributes()
        attributes.authors = [contact]
        attributes.setValue("thread-1" as NSString, forCustomKey: key)
        let restored = try roundTrip(attributes)
        attributes.setValue(nil, forCustomKey: key)
        #expect(attributes.value(forCustomKey: key) == nil)
        #expect(restored.value(forCustomKey: decoded) as? NSString == "thread-1")
        #expect(restored.authors == [sender])
    }
}

extension SearchableIndexTests {
    @Test func suggestionsCarryRankingIntoASavedSearch() async throws {
        let index = CSSearchableIndex(name: "routes", protectionClass: .complete)
        let titles = ["Route East", "Route West", "Route South"]
        let records = titles.enumerated().map { number, title in
            let metadata = Attributes()
            metadata.title = title
            metadata.rankingHint = NSNumber(value: number)
            return CSSearchableItem(uniqueIdentifier: "route-\(number)", domainIdentifier: "routes", attributeSet: metadata)
        }
        index.beginBatch()
        try await index.indexSearchableItems(records)
        try await index.endBatch(withClientState: Data([3]))
        let state = try await index.fetchLastClientState()
        #expect(state == Data([3]))

        let context = CSUserQueryContext()
        context.fetchAttributes = ["title"]
        context.filterQueries = [#"domainIdentifier == "routes""#]
        context.enableRankedResults = true
        context.disableSemanticSearch = true
        context.maxResultCount = 2
        context.maxRankedResultCount = 1
        context.maxSuggestionCount = 2
        let query = CSUserQuery(userQueryString: "rou", userQueryContext: try roundTrip(context))
        query.protectionClasses = [.complete]
        var suggestions = [CSUserQuery.Suggestion]()
        var items = [CSUserQuery.Item]()
        var responses = [CSUserQuery.Responses.Response]()
        for try await response in query.responses {
            responses.append(response)
            switch response {
            case .suggestion(let suggestion): suggestions.append(suggestion)
            case .item(let item): items.append(item)
            }
        }
        // Only the first item is ranked. The rest retain insertion order before the result limit applies.
        #expect(responses.map(\.id) == ["suggestion:Route South", "suggestion:Route West", "item:route-2", "item:route-0"])
        #expect(Set(responses + responses).count == 4)
        try #require(items.count == 2 && suggestions.count == 2)
        #expect(items[0] > items[1] && items[1] < items[0] && Set(items + items).count == 2)
        #expect(suggestions[0] > suggestions[1] && suggestions[1] < suggestions[0])
        var separate = [CSUserQuery.Suggestion]()
        for try await suggestion in query.suggestions { separate.append(suggestion) }
        #expect(Set(separate) == Set(suggestions))
        let selected = suggestions[0].suggestion
        #expect(selected.suggestionKind == .default && selected.localizedAttributedSuggestion == AttributedString(titles[2]))
        #expect(selected.compare(suggestions[1].suggestion) == .orderedAscending)
        #expect(selected.copy() as? CSSuggestion == selected)
        query.userEngaged(suggestions[0], visibleSuggestions: suggestions, interaction: .default)
        let next = CSUserQueryContext(currentSuggestion: selected)
        next.filterQueries = context.filterQueries
        next.fetchAttributes = context.fetchAttributes
        let saved = try roundTrip(next)
        let chosen = CSUserQuery(userQueryString: nil, userQueryContext: saved)
        var found = [String]()
        for try await match in chosen.results { found.append(match.id) }
        #expect(found == ["route-2"])

        let ranked = CSSearchQuery(queryString: #"domainIdentifier == "routes""#, attributes: ["title"])
        var results = [CSSearchQuery.Results.Item]()
        for try await match in ranked.results { results.append(match) }
        try await index.deleteSearchableItems(withDomainIdentifiers: ["routes"])
        try #require(results.count == 3)
        #expect(results[0] > results[2] && results[2] < results[0] && Set(results + results).count == 3)
        #expect(results.map(\.item.attributeSet.title) == ["Route South", "Route West", "Route East"])
    }
}
