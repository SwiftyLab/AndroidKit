@testable import AppIntents
import Testing

/// Route the schema constants through their public initializers. A member moved into a different domain,
/// given the wrong kind, or aliased to another member would change an intent's stored schema identity.
@Suite struct SchemaCatalogTests {
    private func check(
        _ domain: String, _ names: String, _ kind: String, _ schemas: [AppSchema],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let expected = names.split(separator: " ").map { "\(domain).\($0)" }
        #expect(schemas.map(\.identifier) == expected, sourceLocation: sourceLocation)
        #expect(schemas.allSatisfy { $0.kind == kind }, sourceLocation: sourceLocation)
    }

    @available(*, deprecated)
    private func checkLegacy(
        _ domain: String, _ names: String, _ schemas: [AssistantSchema],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let expected = names.split(separator: " ").map { "\(domain).\($0)" }
        #expect(schemas.map(\.identifier) == expected, sourceLocation: sourceLocation)
    }

    @available(*, deprecated)
    @Test func appIntentSchemas() {
        func item(_ value: some AppSchemaIntent) -> AppSchema { AppSchema(value) }

        check("assistant", "activate", "intent", [
            item(.assistant.activate)
        ])
        check("audio", "addToLibrary addToPlaylist createStation playAudio recognizeAudio updateAudioAffinity " +
            "warmupAudioQueue", "intent", [
            item(.audio.addToLibrary), item(.audio.addToPlaylist), item(.audio.createStation),
            item(.audio.playAudio), item(.audio.recognizeAudio), item(.audio.updateAudioAffinity),
            item(.audio.warmupAudioQueue)
        ])
        check("books", "openBook search playAudiobook navigatePage updateFontSize updateLineSpacing " +
            "updateCharacterSpacing updateWordSpacing updateSettings", "intent", [
            item(.books.openBook), item(.books.search), item(.books.playAudiobook), item(.books.navigatePage),
            item(.books.updateFontSize), item(.books.updateLineSpacing), item(.books.updateCharacterSpacing),
            item(.books.updateWordSpacing), item(.books.updateSettings)
        ])
        check("browser", "search createTab switchTab closeTabs createWindow closeWindows bookmarkTab bookmarkURL " +
            "openBookmark deleteBookmarks findOnPage openURLInTab clearHistory", "intent", [
            item(.browser.search), item(.browser.createTab), item(.browser.switchTab), item(.browser.closeTabs),
            item(.browser.createWindow), item(.browser.closeWindows), item(.browser.bookmarkTab),
            item(.browser.bookmarkURL), item(.browser.openBookmark), item(.browser.deleteBookmarks),
            item(.browser.findOnPage), item(.browser.openURLInTab), item(.browser.clearHistory)
        ])
        check("calendar", "createEvent deleteEvent updateEvent", "intent", [
            item(.calendar.createEvent), item(.calendar.deleteEvent), item(.calendar.updateEvent)
        ])
        check("camera", "switchDevice startCapture openInCaptureMode setDevice stopCapture", "intent", [
            item(.camera.switchDevice), item(.camera.startCapture), item(.camera.openInCaptureMode),
            item(.camera.setDevice), item(.camera.stopCapture)
        ])
        check("clock", "cancelTimer createAlarm createTimer deleteAlarm dismissAlarm lapStopwatch pauseTimer " +
            "resumeTimer snoozeAlarm startStopwatch stopStopwatch resetStopwatch updateAlarm " +
            "updateTimer", "intent", [
            item(.clock.cancelTimer), item(.clock.createAlarm), item(.clock.createTimer), item(.clock.deleteAlarm),
            item(.clock.dismissAlarm), item(.clock.lapStopwatch), item(.clock.pauseTimer), item(.clock.resumeTimer),
            item(.clock.snoozeAlarm), item(.clock.startStopwatch), item(.clock.stopStopwatch),
            item(.clock.resetStopwatch), item(.clock.updateAlarm), item(.clock.updateTimer)
        ])
        check("files", "openFile moveFiles createFolder renameFile deleteFiles", "intent", [
            item(.files.openFile), item(.files.moveFiles), item(.files.createFolder), item(.files.renameFile),
            item(.files.deleteFiles)
        ])
        check("journal", "createEntry createAudioEntry search updateEntry deleteEntry", "intent", [
            item(.journal.createEntry), item(.journal.createAudioEntry), item(.journal.search),
            item(.journal.updateEntry), item(.journal.deleteEntry)
        ])
        check("mail", "createDraft updateDraft saveDraft deleteDraft sendDraft forwardMail replyMail " +
            "archiveMail deleteMail updateMail openDraft openMessage", "intent", [
            item(.mail.createDraft), item(.mail.updateDraft), item(.mail.saveDraft), item(.mail.deleteDraft),
            item(.mail.sendDraft), item(.mail.forwardMail), item(.mail.replyMail), item(.mail.archiveMail),
            item(.mail.deleteMail), item(.mail.updateMail), item(.mail.openDraft), item(.mail.openMessage)
        ])
        check("maps", "shareETA startNavigation stopShareETA updateNavigationWaypoints reportIncident " +
            "stopNavigation", "intent", [
            item(.maps.shareETA), item(.maps.startNavigation), item(.maps.stopShareETA),
            item(.maps.updateNavigationWaypoints), item(.maps.reportIncident), item(.maps.stopNavigation)
        ])
        check("messages", "editSentMessage sendMessage setMessageReadStatus draftMessage unsendMessage", "intent", [
            item(.messages.editSentMessage), item(.messages.sendMessage), item(.messages.setMessageReadStatus),
            item(.messages.draftMessage), item(.messages.unsendMessage)
        ])
        check("notes", "createNote updateNote appendText", "intent", [
            item(.notes.createNote), item(.notes.updateNote), item(.notes.appendText)
        ])
        check("phone", "startCall", "intent", [
            item(.phone.startCall)
        ])
        check("photos", "createAlbum openAlbum updateAlbum deleteAlbum createAssets openAsset postToSharedAlbum " +
            "addAssetsToAlbum removeAssetsFromAlbum search setWarmth cleanupPhoto " +
            "toggleSuggestedEdits setFilter crop updateAsset duplicateAssets deleteAssets copyEdits " +
            "pasteEdits setDepth setExposure setSaturation setRotation toggleDepth " +
            "updateRecognizedPerson straighten editAsset", "intent", [
            item(.photos.createAlbum), item(.photos.openAlbum), item(.photos.updateAlbum), item(.photos.deleteAlbum),
            item(.photos.createAssets), item(.photos.openAsset), item(.photos.postToSharedAlbum),
            item(.photos.addAssetsToAlbum), item(.photos.removeAssetsFromAlbum), item(.photos.search),
            item(.photos.setWarmth), item(.photos.cleanupPhoto), item(.photos.toggleSuggestedEdits),
            item(.photos.setFilter), item(.photos.crop), item(.photos.updateAsset), item(.photos.duplicateAssets),
            item(.photos.deleteAssets), item(.photos.copyEdits), item(.photos.pasteEdits), item(.photos.setDepth),
            item(.photos.setExposure), item(.photos.setSaturation), item(.photos.setRotation),
            item(.photos.toggleDepth), item(.photos.updateRecognizedPerson), item(.photos.straighten),
            item(.photos.editAsset)
        ])
        check("presentation", "create open update startPlayback stopPlayback createSlide openSlide setSlideTitle " +
            "addImageToSlide addVideoToSlide addAudioToSlide addTextBoxToSlide addCommentToSlide " +
            "addWebVideoToSlide deleteSlide", "intent", [
            item(.presentation.create), item(.presentation.open), item(.presentation.update),
            item(.presentation.startPlayback), item(.presentation.stopPlayback), item(.presentation.createSlide),
            item(.presentation.openSlide), item(.presentation.setSlideTitle), item(.presentation.addImageToSlide),
            item(.presentation.addVideoToSlide), item(.presentation.addAudioToSlide),
            item(.presentation.addTextBoxToSlide), item(.presentation.addCommentToSlide),
            item(.presentation.addWebVideoToSlide), item(.presentation.deleteSlide)
        ])
        check("reader", "rotateDocuments resizeDocuments openPage enhanceDocuments searchDocuments openDocument " +
            "rotatePages deletePages insertPages", "intent", [
            item(.reader.rotateDocuments), item(.reader.resizeDocuments), item(.reader.openPage),
            item(.reader.enhanceDocuments), item(.reader.searchDocuments), item(.reader.openDocument),
            item(.reader.rotatePages), item(.reader.deletePages), item(.reader.insertPages)
        ])
        check("reminders", "createList createReminder createSection deleteReminders updateReminder", "intent", [
            item(.reminders.createList), item(.reminders.createReminder), item(.reminders.createSection),
            item(.reminders.deleteReminders), item(.reminders.updateReminder)
        ])
        check("spreadsheet", "create open update delete createSheet openSheet updateSheet addImageToSheet " +
            "addVideoToSheet addAudioToSheet addTextBoxToSheet addCommentToSheet addWebVideoToSheet " +
            "deleteSheet", "intent", [
            item(.spreadsheet.create), item(.spreadsheet.open), item(.spreadsheet.update), item(.spreadsheet.delete),
            item(.spreadsheet.createSheet), item(.spreadsheet.openSheet), item(.spreadsheet.updateSheet),
            item(.spreadsheet.addImageToSheet), item(.spreadsheet.addVideoToSheet),
            item(.spreadsheet.addAudioToSheet), item(.spreadsheet.addTextBoxToSheet),
            item(.spreadsheet.addCommentToSheet), item(.spreadsheet.addWebVideoToSheet),
            item(.spreadsheet.deleteSheet)
        ])
        check("system", "search searchInApp open", "intent", [
            item(.system.search), item(.system.searchInApp), item(.system.open)
        ])
        check("video", "addToWatchList playContent playTrailer removeFromWatchList", "intent", [
            item(.video.addToWatchList), item(.video.playContent), item(.video.playTrailer),
            item(.video.removeFromWatchList)
        ])
        check("visualIntelligence", "semanticContentSearch", "intent", [
            item(.visualIntelligence.semanticContentSearch)
        ])
        check("whiteboard", "createItem createBoard openBoard updateBoard deleteBoard updateItem deleteItem", "intent", [
            item(.whiteboard.createItem), item(.whiteboard.createBoard), item(.whiteboard.openBoard),
            item(.whiteboard.updateBoard), item(.whiteboard.deleteBoard), item(.whiteboard.updateItem),
            item(.whiteboard.deleteItem)
        ])
        check("wordProcessor", "create open createPage openPage addTextBoxToPage addVideoToPage addImageToPage " +
            "addAudioToPage addWebVideoToPage", "intent", [
            item(.wordProcessor.create), item(.wordProcessor.open), item(.wordProcessor.createPage),
            item(.wordProcessor.openPage), item(.wordProcessor.addTextBoxToPage), item(.wordProcessor.addVideoToPage),
            item(.wordProcessor.addImageToPage), item(.wordProcessor.addAudioToPage),
            item(.wordProcessor.addWebVideoToPage)
        ])
    }

    @Test func appEntitySchemas() {
        func item(_ value: some AppSchemaEntity) -> AppSchema { AppSchema(value) }

        check("audio", "album algorithmicRadioStation ambientSound artist audiobook classicalMusicRecording " +
            "liveRadioStation newsBrief newsProvider playlist podcastCollection podcastEpisode " +
            "podcastShow radioShow radioShowEpisode song songCollection warmupAudioQueueResult", "entity", [
            item(.audio.album), item(.audio.algorithmicRadioStation), item(.audio.ambientSound), item(.audio.artist),
            item(.audio.audiobook), item(.audio.classicalMusicRecording), item(.audio.liveRadioStation),
            item(.audio.newsBrief), item(.audio.newsProvider), item(.audio.playlist), item(.audio.podcastCollection),
            item(.audio.podcastEpisode), item(.audio.podcastShow), item(.audio.radioShow),
            item(.audio.radioShowEpisode), item(.audio.song), item(.audio.songCollection),
            item(.audio.warmupAudioQueueResult)
        ])
        check("books", "book audiobook settings", "entity", [
            item(.books.book), item(.books.audiobook), item(.books.settings)
        ])
        check("browser", "tab bookmark window tabGroup readingListItem", "entity", [
            item(.browser.tab), item(.browser.bookmark), item(.browser.window), item(.browser.tabGroup),
            item(.browser.readingListItem)
        ])
        check("calendar", "attendee calendar event", "entity", [
            item(.calendar.attendee), item(.calendar.calendar), item(.calendar.event)
        ])
        check("clock", "alarm stopwatch timer", "entity", [
            item(.clock.alarm), item(.clock.stopwatch), item(.clock.timer)
        ])
        check("files", "file", "entity", [
            item(.files.file)
        ])
        check("journal", "entry", "entity", [
            item(.journal.entry)
        ])
        check("mail", "account mailbox draft message thread", "entity", [
            item(.mail.account), item(.mail.mailbox), item(.mail.draft), item(.mail.message), item(.mail.thread)
        ])
        check("maps", "currentLocation navigationSession place operatingHours operatingTimeRange rating", "entity", [
            item(.maps.currentLocation), item(.maps.navigationSession), item(.maps.place),
            item(.maps.operatingHours), item(.maps.operatingTimeRange), item(.maps.rating)
        ])
        check("messages", "conversation customAttachment message messagePerson", "entity", [
            item(.messages.conversation), item(.messages.customAttachment), item(.messages.message),
            item(.messages.messagePerson)
        ])
        check("notes", "note account folder", "entity", [
            item(.notes.note), item(.notes.account), item(.notes.folder)
        ])
        check("phone", "phonePerson", "entity", [
            item(.phone.phonePerson)
        ])
        check("photos", "asset album recognizedPerson", "entity", [
            item(.photos.asset), item(.photos.album), item(.photos.recognizedPerson)
        ])
        check("presentation", "slide template document", "entity", [
            item(.presentation.slide), item(.presentation.template), item(.presentation.document)
        ])
        check("reader", "page document", "entity", [
            item(.reader.page), item(.reader.document)
        ])
        check("reminders", "group list reminder section locationTrigger", "entity", [
            item(.reminders.group), item(.reminders.list), item(.reminders.reminder), item(.reminders.section),
            item(.reminders.locationTrigger)
        ])
        check("spreadsheet", "sheet document template", "entity", [
            item(.spreadsheet.sheet), item(.spreadsheet.document), item(.spreadsheet.template)
        ])
        check("video", "movie tvEpisode tvSeason tvShow freeformVideo image contentCreator person", "entity", [
            item(.video.movie), item(.video.tvEpisode), item(.video.tvSeason), item(.video.tvShow),
            item(.video.freeformVideo), item(.video.image), item(.video.contentCreator), item(.video.person)
        ])
        check("whiteboard", "board item", "entity", [
            item(.whiteboard.board), item(.whiteboard.item)
        ])
        check("wordProcessor", "document template page", "entity", [
            item(.wordProcessor.document), item(.wordProcessor.template), item(.wordProcessor.page)
        ])
    }

    @Test func appEnumSchemas() {
        func item(_ value: some AppSchemaEnum) -> AppSchema { AppSchema(value) }

        check("audio", "appViewIdentifier affinityState activity invocationSource playbackAttributes " +
            "queueInsertionLocation", "enum", [
            item(.audio.appViewIdentifier), item(.audio.affinityState), item(.audio.activity),
            item(.audio.invocationSource), item(.audio.playbackAttributes), item(.audio.queueInsertionLocation)
        ])
        check("books", "contentType font fontSize navigationDirection relativeFontChange " +
            "relativeCharacterSpacingChange relativeLineSpacingChange relativeWordSpacingChange theme " +
            "pageNavigationSetting", "enum", [
            item(.books.contentType), item(.books.font), item(.books.fontSize), item(.books.navigationDirection),
            item(.books.relativeFontChange), item(.books.relativeCharacterSpacingChange),
            item(.books.relativeLineSpacingChange), item(.books.relativeWordSpacingChange), item(.books.theme),
            item(.books.pageNavigationSetting)
        ])
        check("browser", "clearHistoryTimeFrame", "enum", [
            item(.browser.clearHistoryTimeFrame)
        ])
        check("calendar", "attendeeType eventStatus eventSpan attendeeStatus", "enum", [
            item(.calendar.attendeeType), item(.calendar.eventStatus), item(.calendar.eventSpan),
            item(.calendar.attendeeStatus)
        ])
        check("camera", "captureMode captureDevice captureDuration", "enum", [
            item(.camera.captureMode), item(.camera.captureDevice), item(.camera.captureDuration)
        ])
        check("clock", "alarmTriggerState stopwatchState timerState", "enum", [
            item(.clock.alarmTriggerState), item(.clock.stopwatchState), item(.clock.timerState)
        ])
        check("mail", "category", "enum", [
            item(.mail.category)
        ])
        check("maps", "incident navigationPreferences operatingStatus priceRange transportType ratingDescriptor " +
            "amenity", "enum", [
            item(.maps.incident), item(.maps.navigationPreferences), item(.maps.operatingStatus),
            item(.maps.priceRange), item(.maps.transportType), item(.maps.ratingDescriptor), item(.maps.amenity)
        ])
        check("messages", "conversationAttribute messageAttribute messageEffect messageType customReaction", "enum", [
            item(.messages.conversationAttribute), item(.messages.messageAttribute), item(.messages.messageEffect),
            item(.messages.messageType), item(.messages.customReaction)
        ])
        check("phone", "audioVisualMode", "enum", [
            item(.phone.audioVisualMode)
        ])
        check("photos", "assetType albumType filterType rotationDirection", "enum", [
            item(.photos.assetType), item(.photos.albumType), item(.photos.filterType),
            item(.photos.rotationDirection)
        ])
        check("reader", "documentKind", "enum", [
            item(.reader.documentKind)
        ])
        check("reminders", "listType locationTriggerEvent", "enum", [
            item(.reminders.listType), item(.reminders.locationTriggerEvent)
        ])
        check("video", "videoContentType imageType personRole", "enum", [
            item(.video.videoContentType), item(.video.imageType), item(.video.personRole)
        ])
        check("whiteboard", "itemType color", "enum", [
            item(.whiteboard.itemType), item(.whiteboard.color)
        ])
    }

    @available(*, deprecated)
    @Test func assistantIntentSchemas() {
        func item(_ value: some AssistantSchemas.Intent) -> AssistantSchema { AssistantSchema(value) }

        checkLegacy("assistant", "activate", [
            item(.assistant.activate)
        ])
        checkLegacy("books", "openBook playAudiobook navigatePage updateFontSize updateLineSpacing " +
            "updateCharacterSpacing updateWordSpacing updateSettings search", [
            item(.books.openBook), item(.books.playAudiobook), item(.books.navigatePage),
            item(.books.updateFontSize), item(.books.updateLineSpacing), item(.books.updateCharacterSpacing),
            item(.books.updateWordSpacing), item(.books.updateSettings), item(.books.search)
        ])
        checkLegacy("browser", "bookmarkTab bookmarkURL openBookmark deleteBookmarks clearHistory closeTabs createTab " +
            "openURLInTab switchTab createWindow closeWindows findOnPage search", [
            item(.browser.bookmarkTab), item(.browser.bookmarkURL), item(.browser.openBookmark),
            item(.browser.deleteBookmarks), item(.browser.clearHistory), item(.browser.closeTabs),
            item(.browser.createTab), item(.browser.openURLInTab), item(.browser.switchTab),
            item(.browser.createWindow), item(.browser.closeWindows), item(.browser.findOnPage),
            item(.browser.search)
        ])
        checkLegacy("camera", "openInCaptureMode switchDevice setDevice startCapture stopCapture", [
            item(.camera.openInCaptureMode), item(.camera.switchDevice), item(.camera.setDevice),
            item(.camera.startCapture), item(.camera.stopCapture)
        ])
        checkLegacy("files", "createFolder openFile deleteFiles renameFile moveFiles", [
            item(.files.createFolder), item(.files.openFile), item(.files.deleteFiles), item(.files.renameFile),
            item(.files.moveFiles)
        ])
        checkLegacy("journal", "createEntry createAudioEntry search updateEntry deleteEntry", [
            item(.journal.createEntry), item(.journal.createAudioEntry), item(.journal.search),
            item(.journal.updateEntry), item(.journal.deleteEntry)
        ])
        checkLegacy("mail", "createDraft updateDraft saveDraft deleteDraft sendDraft forwardMail replyMail " +
            "archiveMail deleteMail updateMail", [
            item(.mail.createDraft), item(.mail.updateDraft), item(.mail.saveDraft), item(.mail.deleteDraft),
            item(.mail.sendDraft), item(.mail.forwardMail), item(.mail.replyMail), item(.mail.archiveMail),
            item(.mail.deleteMail), item(.mail.updateMail)
        ])
        checkLegacy("photos", "createAlbum openAlbum updateAlbum deleteAlbum createAssets openAsset updateAsset " +
            "deleteAssets duplicateAssets postToSharedAlbum addAssetsToAlbum removeAssetsFromAlbum " +
            "search updateRecognizedPerson copyEdits pasteEdits cleanupPhoto setExposure " +
            "setSaturation setWarmth toggleSuggestedEdits setFilter setDepth toggleDepth crop " +
            "straighten setRotation", [
            item(.photos.createAlbum), item(.photos.openAlbum), item(.photos.updateAlbum), item(.photos.deleteAlbum),
            item(.photos.createAssets), item(.photos.openAsset), item(.photos.updateAsset),
            item(.photos.deleteAssets), item(.photos.duplicateAssets), item(.photos.postToSharedAlbum),
            item(.photos.addAssetsToAlbum), item(.photos.removeAssetsFromAlbum), item(.photos.search),
            item(.photos.updateRecognizedPerson), item(.photos.copyEdits), item(.photos.pasteEdits),
            item(.photos.cleanupPhoto), item(.photos.setExposure), item(.photos.setSaturation),
            item(.photos.setWarmth), item(.photos.toggleSuggestedEdits), item(.photos.setFilter),
            item(.photos.setDepth), item(.photos.toggleDepth), item(.photos.crop), item(.photos.straighten),
            item(.photos.setRotation)
        ])
        checkLegacy("presentation", "create open startPlayback stopPlayback update createSlide openSlide setSlideTitle " +
            "addTextBoxToSlide addVideoToSlide addImageToSlide addAudioToSlide addWebVideoToSlide " +
            "addCommentToSlide deleteSlide", [
            item(.presentation.create), item(.presentation.open), item(.presentation.startPlayback),
            item(.presentation.stopPlayback), item(.presentation.update), item(.presentation.createSlide),
            item(.presentation.openSlide), item(.presentation.setSlideTitle), item(.presentation.addTextBoxToSlide),
            item(.presentation.addVideoToSlide), item(.presentation.addImageToSlide),
            item(.presentation.addAudioToSlide), item(.presentation.addWebVideoToSlide),
            item(.presentation.addCommentToSlide), item(.presentation.deleteSlide)
        ])
        checkLegacy("reader", "rotateDocuments resizeDocuments openPage enhanceDocuments searchDocuments openDocument " +
            "rotatePages deletePages insertPages", [
            item(.reader.rotateDocuments), item(.reader.resizeDocuments), item(.reader.openPage),
            item(.reader.enhanceDocuments), item(.reader.searchDocuments), item(.reader.openDocument),
            item(.reader.rotatePages), item(.reader.deletePages), item(.reader.insertPages)
        ])
        checkLegacy("spreadsheet", "create open update delete createSheet openSheet updateSheet addImageToSheet " +
            "addTextBoxToSheet addVideoToSheet addAudioToSheet addWebVideoToSheet addCommentToSheet " +
            "deleteSheet", [
            item(.spreadsheet.create), item(.spreadsheet.open), item(.spreadsheet.update), item(.spreadsheet.delete),
            item(.spreadsheet.createSheet), item(.spreadsheet.openSheet), item(.spreadsheet.updateSheet),
            item(.spreadsheet.addImageToSheet), item(.spreadsheet.addTextBoxToSheet),
            item(.spreadsheet.addVideoToSheet), item(.spreadsheet.addAudioToSheet),
            item(.spreadsheet.addWebVideoToSheet), item(.spreadsheet.addCommentToSheet),
            item(.spreadsheet.deleteSheet)
        ])
        checkLegacy("system", "search", [
            item(.system.search)
        ])
        checkLegacy("visualIntelligence", "semanticContentSearch", [
            item(.visualIntelligence.semanticContentSearch)
        ])
        checkLegacy("whiteboard", "createBoard openBoard updateBoard deleteBoard createItem updateItem deleteItem", [
            item(.whiteboard.createBoard), item(.whiteboard.openBoard), item(.whiteboard.updateBoard),
            item(.whiteboard.deleteBoard), item(.whiteboard.createItem), item(.whiteboard.updateItem),
            item(.whiteboard.deleteItem)
        ])
        checkLegacy("wordProcessor", "create open createPage openPage addTextBoxToPage addVideoToPage addImageToPage " +
            "addAudioToPage addWebVideoToPage", [
            item(.wordProcessor.create), item(.wordProcessor.open), item(.wordProcessor.createPage),
            item(.wordProcessor.openPage), item(.wordProcessor.addTextBoxToPage), item(.wordProcessor.addVideoToPage),
            item(.wordProcessor.addImageToPage), item(.wordProcessor.addAudioToPage),
            item(.wordProcessor.addWebVideoToPage)
        ])
    }

    @available(*, deprecated)
    @Test func assistantEntitySchemas() {
        func item(_ value: some AssistantSchemas.Entity) -> AssistantSchema { AssistantSchema(value) }

        checkLegacy("books", "book audiobook settings", [
            item(.books.book), item(.books.audiobook), item(.books.settings)
        ])
        checkLegacy("browser", "bookmark tab window", [
            item(.browser.bookmark), item(.browser.tab), item(.browser.window)
        ])
        checkLegacy("files", "file", [
            item(.files.file)
        ])
        checkLegacy("journal", "entry", [
            item(.journal.entry)
        ])
        checkLegacy("mail", "account mailbox draft message", [
            item(.mail.account), item(.mail.mailbox), item(.mail.draft), item(.mail.message)
        ])
        checkLegacy("photos", "asset album recognizedPerson", [
            item(.photos.asset), item(.photos.album), item(.photos.recognizedPerson)
        ])
        checkLegacy("presentation", "slide document template", [
            item(.presentation.slide), item(.presentation.document), item(.presentation.template)
        ])
        checkLegacy("reader", "document page", [
            item(.reader.document), item(.reader.page)
        ])
        checkLegacy("spreadsheet", "sheet document template", [
            item(.spreadsheet.sheet), item(.spreadsheet.document), item(.spreadsheet.template)
        ])
        checkLegacy("whiteboard", "board item", [
            item(.whiteboard.board), item(.whiteboard.item)
        ])
        checkLegacy("wordProcessor", "document page template", [
            item(.wordProcessor.document), item(.wordProcessor.page), item(.wordProcessor.template)
        ])
    }

    @available(*, deprecated)
    @Test func assistantEnumSchemas() {
        func item(_ value: some AssistantSchemas.Enum) -> AssistantSchema { AssistantSchema(value) }

        checkLegacy("books", "contentType font fontSize navigationDirection relativeFontChange " +
            "relativeCharacterSpacingChange relativeLineSpacingChange relativeWordSpacingChange theme " +
            "pageNavigationSetting", [
            item(.books.contentType), item(.books.font), item(.books.fontSize), item(.books.navigationDirection),
            item(.books.relativeFontChange), item(.books.relativeCharacterSpacingChange),
            item(.books.relativeLineSpacingChange), item(.books.relativeWordSpacingChange), item(.books.theme),
            item(.books.pageNavigationSetting)
        ])
        checkLegacy("browser", "clearHistoryTimeFrame", [
            item(.browser.clearHistoryTimeFrame)
        ])
        checkLegacy("camera", "captureMode captureDuration captureDevice", [
            item(.camera.captureMode), item(.camera.captureDuration), item(.camera.captureDevice)
        ])
        checkLegacy("photos", "assetType albumType filterType rotationDirection", [
            item(.photos.assetType), item(.photos.albumType), item(.photos.filterType),
            item(.photos.rotationDirection)
        ])
        checkLegacy("reader", "documentKind", [
            item(.reader.documentKind)
        ])
        checkLegacy("whiteboard", "color itemType", [
            item(.whiteboard.color), item(.whiteboard.itemType)
        ])
    }
}
