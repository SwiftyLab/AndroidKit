// The schema namespaces that `@AppIntent(schema:)`, `@AppEntity(schema:)` and `@AppEnum(schema:)` take:
// `.photos.createAlbum`, `.mail.message`, `.reader.documentKind`. Android has no assistant that reads them, so a
// schema only names the shape an intent, entity or enum has; the type still works as a plain AppIntents type (in
// shortcuts, and when the app runs it). Each schema value carries a `domain.member` identifier, AndroidKit's own.
import Foundation

public struct AppSchema: Sendable {
    /// What the schema values and their domain namespaces conform to.
    public protocol Kind {}

    /// A schema an `AppIntent` follows: `.photos.createAlbum`.
    public struct Intent: AppSchemaIntent, AppSchema.Kind, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }

    /// A schema an `AppEntity` follows: `.photos.asset`.
    public struct Entity: AppSchemaEntity, AppSchema.Kind, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }

    /// A schema an `AppEnum` follows: `.photos.filterType`.
    public struct Enum: AppSchemaEnum, AppSchema.Kind, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }

    /// The schema's `domain.member` identifier, empty for a value that isn't one of AppIntents' schemas.
    let identifier: String
    let kind: String

    public init(_ schema: some AppSchemaIntent) {
        identifier = (schema as? AppSchema.Intent)?.identifier ?? ""
        kind = "intent"
    }

    public init(_ schema: some AppSchemaEntity) {
        identifier = (schema as? AppSchema.Entity)?.identifier ?? ""
        kind = "entity"
    }

    public init(_ schema: some AppSchemaEnum) {
        identifier = (schema as? AppSchema.Enum)?.identifier ?? ""
        kind = "enum"
    }
}

public protocol AppSchemaIntent: AppSchema.Kind {}
public protocol AppSchemaEntity: AppSchema.Kind {}
public protocol AppSchemaEnum: AppSchema.Kind {}

/// The schemas from before `AppSchema`, which `@AssistantIntent(schema:)` and its siblings take.
public enum AssistantSchemas {
    public protocol Model {}
    public protocol Intent: AssistantSchemas.Model {}
    public protocol Entity: AssistantSchemas.Model {}
    public protocol Enum: AssistantSchemas.Model {}

    public struct IntentSchema: AssistantSchemas.Intent, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }

    public struct EntitySchema: AssistantSchemas.Entity, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }

    public struct EnumSchema: AssistantSchemas.Enum, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }
}

@available(*, deprecated, renamed: "AppSchema")
public struct AssistantSchema: Sendable {
    public struct IntentSchema: AssistantSchemas.Intent, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }

    public struct EntitySchema: AssistantSchemas.Entity, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }

    public struct EnumSchema: AssistantSchemas.Enum, Sendable {
        let identifier: String
        init(_ identifier: String) { self.identifier = identifier }
    }

    let identifier: String

    public init(_ schema: some AssistantSchemas.Intent) {
        identifier = (schema as? AssistantSchemas.IntentSchema)?.identifier ?? ""
    }

    public init(_ schema: some AssistantSchemas.Entity) {
        identifier = (schema as? AssistantSchemas.EntitySchema)?.identifier ?? ""
    }

    public init(_ schema: some AssistantSchemas.Enum) {
        identifier = (schema as? AssistantSchemas.EnumSchema)?.identifier ?? ""
    }
}

// MARK: - AppSchema domains

extension AppSchema {
    public protocol AssistantIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.AssistantIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var assistant: some AppSchema.AssistantIntent { AppSchema.Intent("assistant") }
}

extension AppSchema.AssistantIntent {
    public var activate: some AppSchemaIntent { AppSchema.Intent("assistant.activate") }
}

extension AppSchema {
    public protocol AudioIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.AudioIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var audio: some AppSchema.AudioIntent { AppSchema.Intent("audio") }
}

extension AppSchema.AudioIntent {
    public var addToLibrary: some AppSchemaIntent { AppSchema.Intent("audio.addToLibrary") }
    public var addToPlaylist: some AppSchemaIntent { AppSchema.Intent("audio.addToPlaylist") }
    public var createStation: some AppSchemaIntent { AppSchema.Intent("audio.createStation") }
    public var playAudio: some AppSchemaIntent { AppSchema.Intent("audio.playAudio") }
    public var recognizeAudio: some AppSchemaIntent { AppSchema.Intent("audio.recognizeAudio") }
    public var updateAudioAffinity: some AppSchemaIntent { AppSchema.Intent("audio.updateAudioAffinity") }
    public var warmupAudioQueue: some AppSchemaIntent { AppSchema.Intent("audio.warmupAudioQueue") }
}

extension AppSchema {
    public protocol BooksIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.BooksIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var books: some AppSchema.BooksIntent { AppSchema.Intent("books") }
}

extension AppSchema.BooksIntent {
    public var openBook: some AppSchemaIntent { AppSchema.Intent("books.openBook") }
    @available(*, deprecated)
    public var search: some AppSchemaIntent { AppSchema.Intent("books.search") }
    @available(*, deprecated)
    public var playAudiobook: some AppSchemaIntent { AppSchema.Intent("books.playAudiobook") }
    public var navigatePage: some AppSchemaIntent { AppSchema.Intent("books.navigatePage") }
    public var updateFontSize: some AppSchemaIntent { AppSchema.Intent("books.updateFontSize") }
    public var updateLineSpacing: some AppSchemaIntent { AppSchema.Intent("books.updateLineSpacing") }
    public var updateCharacterSpacing: some AppSchemaIntent { AppSchema.Intent("books.updateCharacterSpacing") }
    public var updateWordSpacing: some AppSchemaIntent { AppSchema.Intent("books.updateWordSpacing") }
    public var updateSettings: some AppSchemaIntent { AppSchema.Intent("books.updateSettings") }
}

extension AppSchema {
    public protocol BrowserIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.BrowserIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var browser: some AppSchema.BrowserIntent { AppSchema.Intent("browser") }
}

extension AppSchema.BrowserIntent {
    @available(*, deprecated)
    public var search: some AppSchemaIntent { AppSchema.Intent("browser.search") }
    public var createTab: some AppSchemaIntent { AppSchema.Intent("browser.createTab") }
    public var switchTab: some AppSchemaIntent { AppSchema.Intent("browser.switchTab") }
    public var closeTabs: some AppSchemaIntent { AppSchema.Intent("browser.closeTabs") }
    public var createWindow: some AppSchemaIntent { AppSchema.Intent("browser.createWindow") }
    public var closeWindows: some AppSchemaIntent { AppSchema.Intent("browser.closeWindows") }
    public var bookmarkTab: some AppSchemaIntent { AppSchema.Intent("browser.bookmarkTab") }
    public var bookmarkURL: some AppSchemaIntent { AppSchema.Intent("browser.bookmarkURL") }
    public var openBookmark: some AppSchemaIntent { AppSchema.Intent("browser.openBookmark") }
    public var deleteBookmarks: some AppSchemaIntent { AppSchema.Intent("browser.deleteBookmarks") }
    public var findOnPage: some AppSchemaIntent { AppSchema.Intent("browser.findOnPage") }
    public var openURLInTab: some AppSchemaIntent { AppSchema.Intent("browser.openURLInTab") }
    public var clearHistory: some AppSchemaIntent { AppSchema.Intent("browser.clearHistory") }
}

extension AppSchema {
    public protocol CalendarIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.CalendarIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var calendar: some AppSchema.CalendarIntent { AppSchema.Intent("calendar") }
}

extension AppSchema.CalendarIntent {
    public var createEvent: some AppSchemaIntent { AppSchema.Intent("calendar.createEvent") }
    public var deleteEvent: some AppSchemaIntent { AppSchema.Intent("calendar.deleteEvent") }
    public var updateEvent: some AppSchemaIntent { AppSchema.Intent("calendar.updateEvent") }
}

extension AppSchema {
    public protocol CameraIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.CameraIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var camera: some AppSchema.CameraIntent { AppSchema.Intent("camera") }
}

extension AppSchema.CameraIntent {
    public var switchDevice: some AppSchemaIntent { AppSchema.Intent("camera.switchDevice") }
    public var startCapture: some AppSchemaIntent { AppSchema.Intent("camera.startCapture") }
    public var openInCaptureMode: some AppSchemaIntent { AppSchema.Intent("camera.openInCaptureMode") }
    public var setDevice: some AppSchemaIntent { AppSchema.Intent("camera.setDevice") }
    public var stopCapture: some AppSchemaIntent { AppSchema.Intent("camera.stopCapture") }
}

extension AppSchema {
    public protocol ClockIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.ClockIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var clock: some AppSchema.ClockIntent { AppSchema.Intent("clock") }
}

extension AppSchema.ClockIntent {
    public var cancelTimer: some AppSchemaIntent { AppSchema.Intent("clock.cancelTimer") }
    public var createAlarm: some AppSchemaIntent { AppSchema.Intent("clock.createAlarm") }
    public var createTimer: some AppSchemaIntent { AppSchema.Intent("clock.createTimer") }
    public var deleteAlarm: some AppSchemaIntent { AppSchema.Intent("clock.deleteAlarm") }
    public var dismissAlarm: some AppSchemaIntent { AppSchema.Intent("clock.dismissAlarm") }
    public var lapStopwatch: some AppSchemaIntent { AppSchema.Intent("clock.lapStopwatch") }
    public var pauseTimer: some AppSchemaIntent { AppSchema.Intent("clock.pauseTimer") }
    public var resumeTimer: some AppSchemaIntent { AppSchema.Intent("clock.resumeTimer") }
    public var snoozeAlarm: some AppSchemaIntent { AppSchema.Intent("clock.snoozeAlarm") }
    public var startStopwatch: some AppSchemaIntent { AppSchema.Intent("clock.startStopwatch") }
    public var stopStopwatch: some AppSchemaIntent { AppSchema.Intent("clock.stopStopwatch") }
    public var resetStopwatch: some AppSchemaIntent { AppSchema.Intent("clock.resetStopwatch") }
    public var updateAlarm: some AppSchemaIntent { AppSchema.Intent("clock.updateAlarm") }
    public var updateTimer: some AppSchemaIntent { AppSchema.Intent("clock.updateTimer") }
}

extension AppSchema {
    public protocol FilesIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.FilesIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var files: some AppSchema.FilesIntent { AppSchema.Intent("files") }
}

extension AppSchema.FilesIntent {
    public var openFile: some AppSchemaIntent { AppSchema.Intent("files.openFile") }
    public var moveFiles: some AppSchemaIntent { AppSchema.Intent("files.moveFiles") }
    public var createFolder: some AppSchemaIntent { AppSchema.Intent("files.createFolder") }
    public var renameFile: some AppSchemaIntent { AppSchema.Intent("files.renameFile") }
    public var deleteFiles: some AppSchemaIntent { AppSchema.Intent("files.deleteFiles") }
}

extension AppSchema {
    public protocol JournalIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.JournalIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var journal: some AppSchema.JournalIntent { AppSchema.Intent("journal") }
}

extension AppSchema.JournalIntent {
    public var createEntry: some AppSchemaIntent { AppSchema.Intent("journal.createEntry") }
    public var createAudioEntry: some AppSchemaIntent { AppSchema.Intent("journal.createAudioEntry") }
    @available(*, deprecated)
    public var search: some AppSchemaIntent { AppSchema.Intent("journal.search") }
    public var updateEntry: some AppSchemaIntent { AppSchema.Intent("journal.updateEntry") }
    public var deleteEntry: some AppSchemaIntent { AppSchema.Intent("journal.deleteEntry") }
}

extension AppSchema {
    public protocol MailIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.MailIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var mail: some AppSchema.MailIntent { AppSchema.Intent("mail") }
}

extension AppSchema.MailIntent {
    public var createDraft: some AppSchemaIntent { AppSchema.Intent("mail.createDraft") }
    public var updateDraft: some AppSchemaIntent { AppSchema.Intent("mail.updateDraft") }
    public var saveDraft: some AppSchemaIntent { AppSchema.Intent("mail.saveDraft") }
    public var deleteDraft: some AppSchemaIntent { AppSchema.Intent("mail.deleteDraft") }
    public var sendDraft: some AppSchemaIntent { AppSchema.Intent("mail.sendDraft") }
    public var forwardMail: some AppSchemaIntent { AppSchema.Intent("mail.forwardMail") }
    public var replyMail: some AppSchemaIntent { AppSchema.Intent("mail.replyMail") }
    public var archiveMail: some AppSchemaIntent { AppSchema.Intent("mail.archiveMail") }
    public var deleteMail: some AppSchemaIntent { AppSchema.Intent("mail.deleteMail") }
    public var updateMail: some AppSchemaIntent { AppSchema.Intent("mail.updateMail") }
    public var openDraft: some AppSchemaIntent { AppSchema.Intent("mail.openDraft") }
    public var openMessage: some AppSchemaIntent { AppSchema.Intent("mail.openMessage") }
}

extension AppSchema {
    public protocol MapsIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.MapsIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var maps: some AppSchema.MapsIntent { AppSchema.Intent("maps") }
}

extension AppSchema.MapsIntent {
    public var shareETA: some AppSchemaIntent { AppSchema.Intent("maps.shareETA") }
    public var startNavigation: some AppSchemaIntent { AppSchema.Intent("maps.startNavigation") }
    public var stopShareETA: some AppSchemaIntent { AppSchema.Intent("maps.stopShareETA") }
    public var updateNavigationWaypoints: some AppSchemaIntent { AppSchema.Intent("maps.updateNavigationWaypoints") }
    public var reportIncident: some AppSchemaIntent { AppSchema.Intent("maps.reportIncident") }
    public var stopNavigation: some AppSchemaIntent { AppSchema.Intent("maps.stopNavigation") }
}

extension AppSchema {
    public protocol MessagesIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.MessagesIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var messages: some AppSchema.MessagesIntent { AppSchema.Intent("messages") }
}

extension AppSchema.MessagesIntent {
    public var editSentMessage: some AppSchemaIntent { AppSchema.Intent("messages.editSentMessage") }
    public var sendMessage: some AppSchemaIntent { AppSchema.Intent("messages.sendMessage") }
    public var setMessageReadStatus: some AppSchemaIntent { AppSchema.Intent("messages.setMessageReadStatus") }
    public var draftMessage: some AppSchemaIntent { AppSchema.Intent("messages.draftMessage") }
    public var unsendMessage: some AppSchemaIntent { AppSchema.Intent("messages.unsendMessage") }
}

extension AppSchema {
    public protocol NotesIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.NotesIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var notes: some AppSchema.NotesIntent { AppSchema.Intent("notes") }
}

extension AppSchema.NotesIntent {
    public var createNote: some AppSchemaIntent { AppSchema.Intent("notes.createNote") }
    public var updateNote: some AppSchemaIntent { AppSchema.Intent("notes.updateNote") }
    public var appendText: some AppSchemaIntent { AppSchema.Intent("notes.appendText") }
}

extension AppSchema {
    public protocol PhoneIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.PhoneIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var phone: some AppSchema.PhoneIntent { AppSchema.Intent("phone") }
}

extension AppSchema.PhoneIntent {
    public var startCall: some AppSchemaIntent { AppSchema.Intent("phone.startCall") }
}

extension AppSchema {
    public protocol PhotosIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.PhotosIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var photos: some AppSchema.PhotosIntent { AppSchema.Intent("photos") }
}

extension AppSchema.PhotosIntent {
    public var createAlbum: some AppSchemaIntent { AppSchema.Intent("photos.createAlbum") }
    public var openAlbum: some AppSchemaIntent { AppSchema.Intent("photos.openAlbum") }
    public var updateAlbum: some AppSchemaIntent { AppSchema.Intent("photos.updateAlbum") }
    public var deleteAlbum: some AppSchemaIntent { AppSchema.Intent("photos.deleteAlbum") }
    public var createAssets: some AppSchemaIntent { AppSchema.Intent("photos.createAssets") }
    @available(*, deprecated)
    public var openAsset: some AppSchemaIntent { AppSchema.Intent("photos.openAsset") }
    public var postToSharedAlbum: some AppSchemaIntent { AppSchema.Intent("photos.postToSharedAlbum") }
    public var addAssetsToAlbum: some AppSchemaIntent { AppSchema.Intent("photos.addAssetsToAlbum") }
    public var removeAssetsFromAlbum: some AppSchemaIntent { AppSchema.Intent("photos.removeAssetsFromAlbum") }
    @available(*, deprecated)
    public var search: some AppSchemaIntent { AppSchema.Intent("photos.search") }
    public var setWarmth: some AppSchemaIntent { AppSchema.Intent("photos.setWarmth") }
    public var cleanupPhoto: some AppSchemaIntent { AppSchema.Intent("photos.cleanupPhoto") }
    public var toggleSuggestedEdits: some AppSchemaIntent { AppSchema.Intent("photos.toggleSuggestedEdits") }
    public var setFilter: some AppSchemaIntent { AppSchema.Intent("photos.setFilter") }
    public var crop: some AppSchemaIntent { AppSchema.Intent("photos.crop") }
    public var updateAsset: some AppSchemaIntent { AppSchema.Intent("photos.updateAsset") }
    public var duplicateAssets: some AppSchemaIntent { AppSchema.Intent("photos.duplicateAssets") }
    public var deleteAssets: some AppSchemaIntent { AppSchema.Intent("photos.deleteAssets") }
    public var copyEdits: some AppSchemaIntent { AppSchema.Intent("photos.copyEdits") }
    public var pasteEdits: some AppSchemaIntent { AppSchema.Intent("photos.pasteEdits") }
    public var setDepth: some AppSchemaIntent { AppSchema.Intent("photos.setDepth") }
    public var setExposure: some AppSchemaIntent { AppSchema.Intent("photos.setExposure") }
    public var setSaturation: some AppSchemaIntent { AppSchema.Intent("photos.setSaturation") }
    public var setRotation: some AppSchemaIntent { AppSchema.Intent("photos.setRotation") }
    public var toggleDepth: some AppSchemaIntent { AppSchema.Intent("photos.toggleDepth") }
    public var updateRecognizedPerson: some AppSchemaIntent { AppSchema.Intent("photos.updateRecognizedPerson") }
    public var straighten: some AppSchemaIntent { AppSchema.Intent("photos.straighten") }
    public var editAsset: some AppSchemaIntent { AppSchema.Intent("photos.editAsset") }
}

extension AppSchema {
    public protocol PresentationIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.PresentationIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var presentation: some AppSchema.PresentationIntent { AppSchema.Intent("presentation") }
}

extension AppSchema.PresentationIntent {
    public var create: some AppSchemaIntent { AppSchema.Intent("presentation.create") }
    public var open: some AppSchemaIntent { AppSchema.Intent("presentation.open") }
    public var update: some AppSchemaIntent { AppSchema.Intent("presentation.update") }
    public var startPlayback: some AppSchemaIntent { AppSchema.Intent("presentation.startPlayback") }
    public var stopPlayback: some AppSchemaIntent { AppSchema.Intent("presentation.stopPlayback") }
    public var createSlide: some AppSchemaIntent { AppSchema.Intent("presentation.createSlide") }
    public var openSlide: some AppSchemaIntent { AppSchema.Intent("presentation.openSlide") }
    public var setSlideTitle: some AppSchemaIntent { AppSchema.Intent("presentation.setSlideTitle") }
    public var addImageToSlide: some AppSchemaIntent { AppSchema.Intent("presentation.addImageToSlide") }
    public var addVideoToSlide: some AppSchemaIntent { AppSchema.Intent("presentation.addVideoToSlide") }
    public var addAudioToSlide: some AppSchemaIntent { AppSchema.Intent("presentation.addAudioToSlide") }
    public var addTextBoxToSlide: some AppSchemaIntent { AppSchema.Intent("presentation.addTextBoxToSlide") }
    public var addCommentToSlide: some AppSchemaIntent { AppSchema.Intent("presentation.addCommentToSlide") }
    public var addWebVideoToSlide: some AppSchemaIntent { AppSchema.Intent("presentation.addWebVideoToSlide") }
    public var deleteSlide: some AppSchemaIntent { AppSchema.Intent("presentation.deleteSlide") }
}

extension AppSchema {
    public protocol ReaderIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.ReaderIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var reader: some AppSchema.ReaderIntent { AppSchema.Intent("reader") }
}

extension AppSchema.ReaderIntent {
    public var rotateDocuments: some AppSchemaIntent { AppSchema.Intent("reader.rotateDocuments") }
    public var resizeDocuments: some AppSchemaIntent { AppSchema.Intent("reader.resizeDocuments") }
    public var openPage: some AppSchemaIntent { AppSchema.Intent("reader.openPage") }
    public var enhanceDocuments: some AppSchemaIntent { AppSchema.Intent("reader.enhanceDocuments") }
    public var searchDocuments: some AppSchemaIntent { AppSchema.Intent("reader.searchDocuments") }
    public var openDocument: some AppSchemaIntent { AppSchema.Intent("reader.openDocument") }
    public var rotatePages: some AppSchemaIntent { AppSchema.Intent("reader.rotatePages") }
    public var deletePages: some AppSchemaIntent { AppSchema.Intent("reader.deletePages") }
    public var insertPages: some AppSchemaIntent { AppSchema.Intent("reader.insertPages") }
}

extension AppSchema {
    public protocol RemindersIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.RemindersIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var reminders: some AppSchema.RemindersIntent { AppSchema.Intent("reminders") }
}

extension AppSchema.RemindersIntent {
    public var createList: some AppSchemaIntent { AppSchema.Intent("reminders.createList") }
    public var createReminder: some AppSchemaIntent { AppSchema.Intent("reminders.createReminder") }
    public var createSection: some AppSchemaIntent { AppSchema.Intent("reminders.createSection") }
    public var deleteReminders: some AppSchemaIntent { AppSchema.Intent("reminders.deleteReminders") }
    public var updateReminder: some AppSchemaIntent { AppSchema.Intent("reminders.updateReminder") }
}

extension AppSchema {
    public protocol SpreadsheetIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.SpreadsheetIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var spreadsheet: some AppSchema.SpreadsheetIntent { AppSchema.Intent("spreadsheet") }
}

extension AppSchema.SpreadsheetIntent {
    public var create: some AppSchemaIntent { AppSchema.Intent("spreadsheet.create") }
    public var open: some AppSchemaIntent { AppSchema.Intent("spreadsheet.open") }
    public var update: some AppSchemaIntent { AppSchema.Intent("spreadsheet.update") }
    public var delete: some AppSchemaIntent { AppSchema.Intent("spreadsheet.delete") }
    public var createSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.createSheet") }
    public var openSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.openSheet") }
    public var updateSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.updateSheet") }
    public var addImageToSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.addImageToSheet") }
    public var addVideoToSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.addVideoToSheet") }
    public var addAudioToSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.addAudioToSheet") }
    public var addTextBoxToSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.addTextBoxToSheet") }
    public var addCommentToSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.addCommentToSheet") }
    public var addWebVideoToSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.addWebVideoToSheet") }
    public var deleteSheet: some AppSchemaIntent { AppSchema.Intent("spreadsheet.deleteSheet") }
}

extension AppSchema {
    public protocol SystemIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.SystemIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var system: some AppSchema.SystemIntent { AppSchema.Intent("system") }
}

extension AppSchema.SystemIntent {
    @available(*, deprecated)
    public var search: some AppSchemaIntent { AppSchema.Intent("system.search") }
    public var searchInApp: some AppSchemaIntent { AppSchema.Intent("system.searchInApp") }
    public var open: some AppSchemaIntent { AppSchema.Intent("system.open") }
}

extension AppSchema {
    public protocol VideoIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.VideoIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var video: some AppSchema.VideoIntent { AppSchema.Intent("video") }
}

extension AppSchema.VideoIntent {
    public var addToWatchList: some AppSchemaIntent { AppSchema.Intent("video.addToWatchList") }
    public var playContent: some AppSchemaIntent { AppSchema.Intent("video.playContent") }
    public var playTrailer: some AppSchemaIntent { AppSchema.Intent("video.playTrailer") }
    public var removeFromWatchList: some AppSchemaIntent { AppSchema.Intent("video.removeFromWatchList") }
}

extension AppSchema {
    public protocol VisualIntelligenceIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.VisualIntelligenceIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var visualIntelligence: some AppSchema.VisualIntelligenceIntent { AppSchema.Intent("visualIntelligence") }
}

extension AppSchema.VisualIntelligenceIntent {
    public var semanticContentSearch: some AppSchemaIntent { AppSchema.Intent("visualIntelligence.semanticContentSearch") }
}

extension AppSchema {
    public protocol WhiteboardIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.WhiteboardIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var whiteboard: some AppSchema.WhiteboardIntent { AppSchema.Intent("whiteboard") }
}

extension AppSchema.WhiteboardIntent {
    public var createItem: some AppSchemaIntent { AppSchema.Intent("whiteboard.createItem") }
    public var createBoard: some AppSchemaIntent { AppSchema.Intent("whiteboard.createBoard") }
    public var openBoard: some AppSchemaIntent { AppSchema.Intent("whiteboard.openBoard") }
    public var updateBoard: some AppSchemaIntent { AppSchema.Intent("whiteboard.updateBoard") }
    public var deleteBoard: some AppSchemaIntent { AppSchema.Intent("whiteboard.deleteBoard") }
    public var updateItem: some AppSchemaIntent { AppSchema.Intent("whiteboard.updateItem") }
    public var deleteItem: some AppSchemaIntent { AppSchema.Intent("whiteboard.deleteItem") }
}

extension AppSchema {
    public protocol WordProcessorIntent: AppSchema.Kind {}
}

extension AppSchema.Intent: AppSchema.WordProcessorIntent {}

extension AppSchemaIntent where Self == AppSchema.Intent {
    public static var wordProcessor: some AppSchema.WordProcessorIntent { AppSchema.Intent("wordProcessor") }
}

extension AppSchema.WordProcessorIntent {
    public var create: some AppSchemaIntent { AppSchema.Intent("wordProcessor.create") }
    public var open: some AppSchemaIntent { AppSchema.Intent("wordProcessor.open") }
    public var createPage: some AppSchemaIntent { AppSchema.Intent("wordProcessor.createPage") }
    public var openPage: some AppSchemaIntent { AppSchema.Intent("wordProcessor.openPage") }
    public var addTextBoxToPage: some AppSchemaIntent { AppSchema.Intent("wordProcessor.addTextBoxToPage") }
    public var addVideoToPage: some AppSchemaIntent { AppSchema.Intent("wordProcessor.addVideoToPage") }
    public var addImageToPage: some AppSchemaIntent { AppSchema.Intent("wordProcessor.addImageToPage") }
    public var addAudioToPage: some AppSchemaIntent { AppSchema.Intent("wordProcessor.addAudioToPage") }
    public var addWebVideoToPage: some AppSchemaIntent { AppSchema.Intent("wordProcessor.addWebVideoToPage") }
}

extension AppSchema {
    public protocol AudioEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.AudioEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var audio: some AppSchema.AudioEntity { AppSchema.Entity("audio") }
}

extension AppSchema.AudioEntity {
    public var album: some AppSchemaEntity { AppSchema.Entity("audio.album") }
    public var algorithmicRadioStation: some AppSchemaEntity { AppSchema.Entity("audio.algorithmicRadioStation") }
    public var ambientSound: some AppSchemaEntity { AppSchema.Entity("audio.ambientSound") }
    public var artist: some AppSchemaEntity { AppSchema.Entity("audio.artist") }
    public var audiobook: some AppSchemaEntity { AppSchema.Entity("audio.audiobook") }
    public var classicalMusicRecording: some AppSchemaEntity { AppSchema.Entity("audio.classicalMusicRecording") }
    public var liveRadioStation: some AppSchemaEntity { AppSchema.Entity("audio.liveRadioStation") }
    public var newsBrief: some AppSchemaEntity { AppSchema.Entity("audio.newsBrief") }
    public var newsProvider: some AppSchemaEntity { AppSchema.Entity("audio.newsProvider") }
    public var playlist: some AppSchemaEntity { AppSchema.Entity("audio.playlist") }
    public var podcastCollection: some AppSchemaEntity { AppSchema.Entity("audio.podcastCollection") }
    public var podcastEpisode: some AppSchemaEntity { AppSchema.Entity("audio.podcastEpisode") }
    public var podcastShow: some AppSchemaEntity { AppSchema.Entity("audio.podcastShow") }
    public var radioShow: some AppSchemaEntity { AppSchema.Entity("audio.radioShow") }
    public var radioShowEpisode: some AppSchemaEntity { AppSchema.Entity("audio.radioShowEpisode") }
    public var song: some AppSchemaEntity { AppSchema.Entity("audio.song") }
    public var songCollection: some AppSchemaEntity { AppSchema.Entity("audio.songCollection") }
    public var warmupAudioQueueResult: some AppSchemaEntity { AppSchema.Entity("audio.warmupAudioQueueResult") }
}

extension AppSchema {
    public protocol BooksEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.BooksEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var books: some AppSchema.BooksEntity { AppSchema.Entity("books") }
}

extension AppSchema.BooksEntity {
    public var book: some AppSchemaEntity { AppSchema.Entity("books.book") }
    public var audiobook: some AppSchemaEntity { AppSchema.Entity("books.audiobook") }
    public var settings: some AppSchemaEntity { AppSchema.Entity("books.settings") }
}

extension AppSchema {
    public protocol BrowserEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.BrowserEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var browser: some AppSchema.BrowserEntity { AppSchema.Entity("browser") }
}

extension AppSchema.BrowserEntity {
    public var tab: some AppSchemaEntity { AppSchema.Entity("browser.tab") }
    public var bookmark: some AppSchemaEntity { AppSchema.Entity("browser.bookmark") }
    public var window: some AppSchemaEntity { AppSchema.Entity("browser.window") }
    public var tabGroup: some AppSchemaEntity { AppSchema.Entity("browser.tabGroup") }
    public var readingListItem: some AppSchemaEntity { AppSchema.Entity("browser.readingListItem") }
}

extension AppSchema {
    public protocol CalendarEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.CalendarEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var calendar: some AppSchema.CalendarEntity { AppSchema.Entity("calendar") }
}

extension AppSchema.CalendarEntity {
    public var attendee: some AppSchemaEntity { AppSchema.Entity("calendar.attendee") }
    public var calendar: some AppSchemaEntity { AppSchema.Entity("calendar.calendar") }
    public var event: some AppSchemaEntity { AppSchema.Entity("calendar.event") }
}

extension AppSchema {
    public protocol ClockEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.ClockEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var clock: some AppSchema.ClockEntity { AppSchema.Entity("clock") }
}

extension AppSchema.ClockEntity {
    public var alarm: some AppSchemaEntity { AppSchema.Entity("clock.alarm") }
    public var stopwatch: some AppSchemaEntity { AppSchema.Entity("clock.stopwatch") }
    public var timer: some AppSchemaEntity { AppSchema.Entity("clock.timer") }
}

extension AppSchema {
    public protocol FilesEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.FilesEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var files: some AppSchema.FilesEntity { AppSchema.Entity("files") }
}

extension AppSchema.FilesEntity {
    public var file: some AppSchemaEntity { AppSchema.Entity("files.file") }
}

extension AppSchema {
    public protocol JournalEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.JournalEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var journal: some AppSchema.JournalEntity { AppSchema.Entity("journal") }
}

extension AppSchema.JournalEntity {
    public var entry: some AppSchemaEntity { AppSchema.Entity("journal.entry") }
}

extension AppSchema {
    public protocol MailEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.MailEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var mail: some AppSchema.MailEntity { AppSchema.Entity("mail") }
}

extension AppSchema.MailEntity {
    public var account: some AppSchemaEntity { AppSchema.Entity("mail.account") }
    public var mailbox: some AppSchemaEntity { AppSchema.Entity("mail.mailbox") }
    public var draft: some AppSchemaEntity { AppSchema.Entity("mail.draft") }
    public var message: some AppSchemaEntity { AppSchema.Entity("mail.message") }
    public var thread: some AppSchemaEntity { AppSchema.Entity("mail.thread") }
}

extension AppSchema {
    public protocol MapsEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.MapsEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var maps: some AppSchema.MapsEntity { AppSchema.Entity("maps") }
}

extension AppSchema.MapsEntity {
    public var currentLocation: some AppSchemaEntity { AppSchema.Entity("maps.currentLocation") }
    public var navigationSession: some AppSchemaEntity { AppSchema.Entity("maps.navigationSession") }
    public var place: some AppSchemaEntity { AppSchema.Entity("maps.place") }
    public var operatingHours: some AppSchemaEntity { AppSchema.Entity("maps.operatingHours") }
    public var operatingTimeRange: some AppSchemaEntity { AppSchema.Entity("maps.operatingTimeRange") }
    public var rating: some AppSchemaEntity { AppSchema.Entity("maps.rating") }
}

extension AppSchema {
    public protocol MessagesEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.MessagesEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var messages: some AppSchema.MessagesEntity { AppSchema.Entity("messages") }
}

extension AppSchema.MessagesEntity {
    public var conversation: some AppSchemaEntity { AppSchema.Entity("messages.conversation") }
    public var customAttachment: some AppSchemaEntity { AppSchema.Entity("messages.customAttachment") }
    public var message: some AppSchemaEntity { AppSchema.Entity("messages.message") }
    public var messagePerson: some AppSchemaEntity { AppSchema.Entity("messages.messagePerson") }
}

extension AppSchema {
    public protocol NotesEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.NotesEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var notes: some AppSchema.NotesEntity { AppSchema.Entity("notes") }
}

extension AppSchema.NotesEntity {
    public var note: some AppSchemaEntity { AppSchema.Entity("notes.note") }
    public var account: some AppSchemaEntity { AppSchema.Entity("notes.account") }
    public var folder: some AppSchemaEntity { AppSchema.Entity("notes.folder") }
}

extension AppSchema {
    public protocol PhoneEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.PhoneEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var phone: some AppSchema.PhoneEntity { AppSchema.Entity("phone") }
}

extension AppSchema.PhoneEntity {
    public var phonePerson: some AppSchemaEntity { AppSchema.Entity("phone.phonePerson") }
}

extension AppSchema {
    public protocol PhotosEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.PhotosEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var photos: some AppSchema.PhotosEntity { AppSchema.Entity("photos") }
}

extension AppSchema.PhotosEntity {
    public var asset: some AppSchemaEntity { AppSchema.Entity("photos.asset") }
    public var album: some AppSchemaEntity { AppSchema.Entity("photos.album") }
    public var recognizedPerson: some AppSchemaEntity { AppSchema.Entity("photos.recognizedPerson") }
}

extension AppSchema {
    public protocol PresentationEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.PresentationEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var presentation: some AppSchema.PresentationEntity { AppSchema.Entity("presentation") }
}

extension AppSchema.PresentationEntity {
    public var slide: some AppSchemaEntity { AppSchema.Entity("presentation.slide") }
    public var template: some AppSchemaEntity { AppSchema.Entity("presentation.template") }
    public var document: some AppSchemaEntity { AppSchema.Entity("presentation.document") }
}

extension AppSchema {
    public protocol ReaderEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.ReaderEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var reader: some AppSchema.ReaderEntity { AppSchema.Entity("reader") }
}

extension AppSchema.ReaderEntity {
    public var page: some AppSchemaEntity { AppSchema.Entity("reader.page") }
    public var document: some AppSchemaEntity { AppSchema.Entity("reader.document") }
}

extension AppSchema {
    public protocol RemindersEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.RemindersEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var reminders: some AppSchema.RemindersEntity { AppSchema.Entity("reminders") }
}

extension AppSchema.RemindersEntity {
    public var group: some AppSchemaEntity { AppSchema.Entity("reminders.group") }
    public var list: some AppSchemaEntity { AppSchema.Entity("reminders.list") }
    public var reminder: some AppSchemaEntity { AppSchema.Entity("reminders.reminder") }
    public var section: some AppSchemaEntity { AppSchema.Entity("reminders.section") }
    public var locationTrigger: some AppSchemaEntity { AppSchema.Entity("reminders.locationTrigger") }
}

extension AppSchema {
    public protocol SpreadsheetEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.SpreadsheetEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var spreadsheet: some AppSchema.SpreadsheetEntity { AppSchema.Entity("spreadsheet") }
}

extension AppSchema.SpreadsheetEntity {
    public var sheet: some AppSchemaEntity { AppSchema.Entity("spreadsheet.sheet") }
    public var document: some AppSchemaEntity { AppSchema.Entity("spreadsheet.document") }
    public var template: some AppSchemaEntity { AppSchema.Entity("spreadsheet.template") }
}

extension AppSchema {
    public protocol VideoEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.VideoEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var video: some AppSchema.VideoEntity { AppSchema.Entity("video") }
}

extension AppSchema.VideoEntity {
    public var movie: some AppSchemaEntity { AppSchema.Entity("video.movie") }
    public var tvEpisode: some AppSchemaEntity { AppSchema.Entity("video.tvEpisode") }
    public var tvSeason: some AppSchemaEntity { AppSchema.Entity("video.tvSeason") }
    public var tvShow: some AppSchemaEntity { AppSchema.Entity("video.tvShow") }
    public var freeformVideo: some AppSchemaEntity { AppSchema.Entity("video.freeformVideo") }
    public var image: some AppSchemaEntity { AppSchema.Entity("video.image") }
    public var contentCreator: some AppSchemaEntity { AppSchema.Entity("video.contentCreator") }
    public var person: some AppSchemaEntity { AppSchema.Entity("video.person") }
}

extension AppSchema {
    public protocol WhiteboardEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.WhiteboardEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var whiteboard: some AppSchema.WhiteboardEntity { AppSchema.Entity("whiteboard") }
}

extension AppSchema.WhiteboardEntity {
    public var board: some AppSchemaEntity { AppSchema.Entity("whiteboard.board") }
    public var item: some AppSchemaEntity { AppSchema.Entity("whiteboard.item") }
}

extension AppSchema {
    public protocol WordProcessorEntity: AppSchema.Kind {}
}

extension AppSchema.Entity: AppSchema.WordProcessorEntity {}

extension AppSchemaEntity where Self == AppSchema.Entity {
    public static var wordProcessor: some AppSchema.WordProcessorEntity { AppSchema.Entity("wordProcessor") }
}

extension AppSchema.WordProcessorEntity {
    public var document: some AppSchemaEntity { AppSchema.Entity("wordProcessor.document") }
    public var template: some AppSchemaEntity { AppSchema.Entity("wordProcessor.template") }
    public var page: some AppSchemaEntity { AppSchema.Entity("wordProcessor.page") }
}

extension AppSchema {
    public protocol AudioEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.AudioEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var audio: some AppSchema.AudioEnum { AppSchema.Enum("audio") }
}

extension AppSchema.AudioEnum {
    public var appViewIdentifier: some AppSchemaEnum { AppSchema.Enum("audio.appViewIdentifier") }
    public var affinityState: some AppSchemaEnum { AppSchema.Enum("audio.affinityState") }
    public var activity: some AppSchemaEnum { AppSchema.Enum("audio.activity") }
    public var invocationSource: some AppSchemaEnum { AppSchema.Enum("audio.invocationSource") }
    public var playbackAttributes: some AppSchemaEnum { AppSchema.Enum("audio.playbackAttributes") }
    public var queueInsertionLocation: some AppSchemaEnum { AppSchema.Enum("audio.queueInsertionLocation") }
}

extension AppSchema {
    public protocol BooksEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.BooksEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var books: some AppSchema.BooksEnum { AppSchema.Enum("books") }
}

extension AppSchema.BooksEnum {
    public var contentType: some AppSchemaEnum { AppSchema.Enum("books.contentType") }
    public var font: some AppSchemaEnum { AppSchema.Enum("books.font") }
    public var fontSize: some AppSchemaEnum { AppSchema.Enum("books.fontSize") }
    public var navigationDirection: some AppSchemaEnum { AppSchema.Enum("books.navigationDirection") }
    public var relativeFontChange: some AppSchemaEnum { AppSchema.Enum("books.relativeFontChange") }
    public var relativeCharacterSpacingChange: some AppSchemaEnum { AppSchema.Enum("books.relativeCharacterSpacingChange") }
    public var relativeLineSpacingChange: some AppSchemaEnum { AppSchema.Enum("books.relativeLineSpacingChange") }
    public var relativeWordSpacingChange: some AppSchemaEnum { AppSchema.Enum("books.relativeWordSpacingChange") }
    public var theme: some AppSchemaEnum { AppSchema.Enum("books.theme") }
    public var pageNavigationSetting: some AppSchemaEnum { AppSchema.Enum("books.pageNavigationSetting") }
}

extension AppSchema {
    public protocol BrowserEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.BrowserEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var browser: some AppSchema.BrowserEnum { AppSchema.Enum("browser") }
}

extension AppSchema.BrowserEnum {
    public var clearHistoryTimeFrame: some AppSchemaEnum { AppSchema.Enum("browser.clearHistoryTimeFrame") }
}

extension AppSchema {
    public protocol CalendarEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.CalendarEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var calendar: some AppSchema.CalendarEnum { AppSchema.Enum("calendar") }
}

extension AppSchema.CalendarEnum {
    public var attendeeType: some AppSchemaEnum { AppSchema.Enum("calendar.attendeeType") }
    public var eventStatus: some AppSchemaEnum { AppSchema.Enum("calendar.eventStatus") }
    public var eventSpan: some AppSchemaEnum { AppSchema.Enum("calendar.eventSpan") }
    public var attendeeStatus: some AppSchemaEnum { AppSchema.Enum("calendar.attendeeStatus") }
}

extension AppSchema {
    public protocol CameraEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.CameraEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var camera: some AppSchema.CameraEnum { AppSchema.Enum("camera") }
}

extension AppSchema.CameraEnum {
    public var captureMode: some AppSchemaEnum { AppSchema.Enum("camera.captureMode") }
    public var captureDevice: some AppSchemaEnum { AppSchema.Enum("camera.captureDevice") }
    public var captureDuration: some AppSchemaEnum { AppSchema.Enum("camera.captureDuration") }
}

extension AppSchema {
    public protocol ClockEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.ClockEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var clock: some AppSchema.ClockEnum { AppSchema.Enum("clock") }
}

extension AppSchema.ClockEnum {
    public var alarmTriggerState: some AppSchemaEnum { AppSchema.Enum("clock.alarmTriggerState") }
    public var stopwatchState: some AppSchemaEnum { AppSchema.Enum("clock.stopwatchState") }
    public var timerState: some AppSchemaEnum { AppSchema.Enum("clock.timerState") }
}

extension AppSchema {
    public protocol MailEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.MailEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var mail: some AppSchema.MailEnum { AppSchema.Enum("mail") }
}

extension AppSchema.MailEnum {
    public var category: some AppSchemaEnum { AppSchema.Enum("mail.category") }
}

extension AppSchema {
    public protocol MapsEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.MapsEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var maps: some AppSchema.MapsEnum { AppSchema.Enum("maps") }
}

extension AppSchema.MapsEnum {
    public var incident: some AppSchemaEnum { AppSchema.Enum("maps.incident") }
    public var navigationPreferences: some AppSchemaEnum { AppSchema.Enum("maps.navigationPreferences") }
    public var operatingStatus: some AppSchemaEnum { AppSchema.Enum("maps.operatingStatus") }
    public var priceRange: some AppSchemaEnum { AppSchema.Enum("maps.priceRange") }
    public var transportType: some AppSchemaEnum { AppSchema.Enum("maps.transportType") }
    public var ratingDescriptor: some AppSchemaEnum { AppSchema.Enum("maps.ratingDescriptor") }
    public var amenity: some AppSchemaEnum { AppSchema.Enum("maps.amenity") }
}

extension AppSchema {
    public protocol MessagesEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.MessagesEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var messages: some AppSchema.MessagesEnum { AppSchema.Enum("messages") }
}

extension AppSchema.MessagesEnum {
    public var conversationAttribute: some AppSchemaEnum { AppSchema.Enum("messages.conversationAttribute") }
    public var messageAttribute: some AppSchemaEnum { AppSchema.Enum("messages.messageAttribute") }
    public var messageEffect: some AppSchemaEnum { AppSchema.Enum("messages.messageEffect") }
    public var messageType: some AppSchemaEnum { AppSchema.Enum("messages.messageType") }
    public var customReaction: some AppSchemaEnum { AppSchema.Enum("messages.customReaction") }
}

extension AppSchema {
    public protocol PhoneEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.PhoneEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var phone: some AppSchema.PhoneEnum { AppSchema.Enum("phone") }
}

extension AppSchema.PhoneEnum {
    public var audioVisualMode: some AppSchemaEnum { AppSchema.Enum("phone.audioVisualMode") }
}

extension AppSchema {
    public protocol PhotosEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.PhotosEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var photos: some AppSchema.PhotosEnum { AppSchema.Enum("photos") }
}

extension AppSchema.PhotosEnum {
    public var assetType: some AppSchemaEnum { AppSchema.Enum("photos.assetType") }
    public var albumType: some AppSchemaEnum { AppSchema.Enum("photos.albumType") }
    public var filterType: some AppSchemaEnum { AppSchema.Enum("photos.filterType") }
    public var rotationDirection: some AppSchemaEnum { AppSchema.Enum("photos.rotationDirection") }
}

extension AppSchema {
    public protocol ReaderEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.ReaderEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var reader: some AppSchema.ReaderEnum { AppSchema.Enum("reader") }
}

extension AppSchema.ReaderEnum {
    public var documentKind: some AppSchemaEnum { AppSchema.Enum("reader.documentKind") }
}

extension AppSchema {
    public protocol RemindersEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.RemindersEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var reminders: some AppSchema.RemindersEnum { AppSchema.Enum("reminders") }
}

extension AppSchema.RemindersEnum {
    public var listType: some AppSchemaEnum { AppSchema.Enum("reminders.listType") }
    public var locationTriggerEvent: some AppSchemaEnum { AppSchema.Enum("reminders.locationTriggerEvent") }
}

extension AppSchema {
    public protocol VideoEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.VideoEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var video: some AppSchema.VideoEnum { AppSchema.Enum("video") }
}

extension AppSchema.VideoEnum {
    public var videoContentType: some AppSchemaEnum { AppSchema.Enum("video.videoContentType") }
    public var imageType: some AppSchemaEnum { AppSchema.Enum("video.imageType") }
    public var personRole: some AppSchemaEnum { AppSchema.Enum("video.personRole") }
}

extension AppSchema {
    public protocol WhiteboardEnum: AppSchema.Kind {}
}

extension AppSchema.Enum: AppSchema.WhiteboardEnum {}

extension AppSchemaEnum where Self == AppSchema.Enum {
    public static var whiteboard: some AppSchema.WhiteboardEnum { AppSchema.Enum("whiteboard") }
}

extension AppSchema.WhiteboardEnum {
    public var itemType: some AppSchemaEnum { AppSchema.Enum("whiteboard.itemType") }
    public var color: some AppSchemaEnum { AppSchema.Enum("whiteboard.color") }
}

// MARK: - AssistantSchemas domains

extension AssistantSchemas {
    public protocol AssistantIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.AssistantIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.AssistantIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var assistant: some AssistantSchemas.AssistantIntent { AssistantSchemas.IntentSchema("assistant") }
}

extension AssistantSchemas.AssistantIntent {
    public var activate: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("assistant.activate") }
}

extension AssistantSchemas {
    public protocol BooksIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.BooksIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.BooksIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var books: some AssistantSchemas.BooksIntent { AssistantSchemas.IntentSchema("books") }
}

extension AssistantSchemas.BooksIntent {
    public var openBook: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.openBook") }
    public var playAudiobook: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.playAudiobook") }
    public var navigatePage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.navigatePage") }
    public var updateFontSize: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.updateFontSize") }
    public var updateLineSpacing: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.updateLineSpacing") }
    public var updateCharacterSpacing: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.updateCharacterSpacing") }
    public var updateWordSpacing: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.updateWordSpacing") }
    public var updateSettings: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.updateSettings") }
    public var search: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("books.search") }
}

extension AssistantSchemas {
    public protocol BrowserIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.BrowserIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.BrowserIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var browser: some AssistantSchemas.BrowserIntent { AssistantSchemas.IntentSchema("browser") }
}

extension AssistantSchemas.BrowserIntent {
    public var bookmarkTab: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.bookmarkTab") }
    public var bookmarkURL: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.bookmarkURL") }
    public var openBookmark: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.openBookmark") }
    public var deleteBookmarks: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.deleteBookmarks") }
    public var clearHistory: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.clearHistory") }
    public var closeTabs: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.closeTabs") }
    public var createTab: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.createTab") }
    public var openURLInTab: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.openURLInTab") }
    public var switchTab: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.switchTab") }
    public var createWindow: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.createWindow") }
    public var closeWindows: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.closeWindows") }
    public var findOnPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.findOnPage") }
    public var search: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("browser.search") }
}

extension AssistantSchemas {
    public protocol CameraIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.CameraIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.CameraIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var camera: some AssistantSchemas.CameraIntent { AssistantSchemas.IntentSchema("camera") }
}

extension AssistantSchemas.CameraIntent {
    public var openInCaptureMode: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("camera.openInCaptureMode") }
    public var switchDevice: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("camera.switchDevice") }
    public var setDevice: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("camera.setDevice") }
    public var startCapture: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("camera.startCapture") }
    public var stopCapture: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("camera.stopCapture") }
}

extension AssistantSchemas {
    public protocol FilesIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.FilesIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.FilesIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var files: some AssistantSchemas.FilesIntent { AssistantSchemas.IntentSchema("files") }
}

extension AssistantSchemas.FilesIntent {
    public var createFolder: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("files.createFolder") }
    public var openFile: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("files.openFile") }
    public var deleteFiles: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("files.deleteFiles") }
    public var renameFile: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("files.renameFile") }
    public var moveFiles: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("files.moveFiles") }
}

extension AssistantSchemas {
    public protocol JournalIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.JournalIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.JournalIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var journal: some AssistantSchemas.JournalIntent { AssistantSchemas.IntentSchema("journal") }
}

extension AssistantSchemas.JournalIntent {
    public var createEntry: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("journal.createEntry") }
    public var createAudioEntry: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("journal.createAudioEntry") }
    public var search: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("journal.search") }
    public var updateEntry: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("journal.updateEntry") }
    public var deleteEntry: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("journal.deleteEntry") }
}

extension AssistantSchemas {
    public protocol MailIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.MailIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.MailIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var mail: some AssistantSchemas.MailIntent { AssistantSchemas.IntentSchema("mail") }
}

extension AssistantSchemas.MailIntent {
    public var createDraft: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.createDraft") }
    public var updateDraft: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.updateDraft") }
    public var saveDraft: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.saveDraft") }
    public var deleteDraft: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.deleteDraft") }
    public var sendDraft: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.sendDraft") }
    public var forwardMail: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.forwardMail") }
    public var replyMail: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.replyMail") }
    public var archiveMail: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.archiveMail") }
    public var deleteMail: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.deleteMail") }
    public var updateMail: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("mail.updateMail") }
}

extension AssistantSchemas {
    public protocol PhotosIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.PhotosIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.PhotosIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var photos: some AssistantSchemas.PhotosIntent { AssistantSchemas.IntentSchema("photos") }
}

extension AssistantSchemas.PhotosIntent {
    public var createAlbum: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.createAlbum") }
    public var openAlbum: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.openAlbum") }
    public var updateAlbum: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.updateAlbum") }
    public var deleteAlbum: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.deleteAlbum") }
    public var createAssets: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.createAssets") }
    public var openAsset: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.openAsset") }
    public var updateAsset: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.updateAsset") }
    public var deleteAssets: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.deleteAssets") }
    public var duplicateAssets: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.duplicateAssets") }
    public var postToSharedAlbum: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.postToSharedAlbum") }
    public var addAssetsToAlbum: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.addAssetsToAlbum") }
    public var removeAssetsFromAlbum: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.removeAssetsFromAlbum") }
    public var search: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.search") }
    public var updateRecognizedPerson: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.updateRecognizedPerson") }
    public var copyEdits: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.copyEdits") }
    public var pasteEdits: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.pasteEdits") }
    public var cleanupPhoto: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.cleanupPhoto") }
    public var setExposure: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.setExposure") }
    public var setSaturation: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.setSaturation") }
    public var setWarmth: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.setWarmth") }
    public var toggleSuggestedEdits: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.toggleSuggestedEdits") }
    public var setFilter: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.setFilter") }
    public var setDepth: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.setDepth") }
    public var toggleDepth: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.toggleDepth") }
    public var crop: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.crop") }
    public var straighten: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.straighten") }
    public var setRotation: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("photos.setRotation") }
}

extension AssistantSchemas {
    public protocol PresentationIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.PresentationIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.PresentationIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var presentation: some AssistantSchemas.PresentationIntent { AssistantSchemas.IntentSchema("presentation") }
}

extension AssistantSchemas.PresentationIntent {
    public var create: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.create") }
    public var open: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.open") }
    public var startPlayback: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.startPlayback") }
    public var stopPlayback: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.stopPlayback") }
    public var update: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.update") }
    public var createSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.createSlide") }
    public var openSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.openSlide") }
    public var setSlideTitle: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.setSlideTitle") }
    public var addTextBoxToSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.addTextBoxToSlide") }
    public var addVideoToSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.addVideoToSlide") }
    public var addImageToSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.addImageToSlide") }
    public var addAudioToSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.addAudioToSlide") }
    public var addWebVideoToSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.addWebVideoToSlide") }
    public var addCommentToSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.addCommentToSlide") }
    public var deleteSlide: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("presentation.deleteSlide") }
}

extension AssistantSchemas {
    public protocol ReaderIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.ReaderIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.ReaderIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var reader: some AssistantSchemas.ReaderIntent { AssistantSchemas.IntentSchema("reader") }
}

extension AssistantSchemas.ReaderIntent {
    public var rotateDocuments: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.rotateDocuments") }
    public var resizeDocuments: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.resizeDocuments") }
    public var openPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.openPage") }
    public var enhanceDocuments: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.enhanceDocuments") }
    public var searchDocuments: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.searchDocuments") }
    public var openDocument: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.openDocument") }
    public var rotatePages: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.rotatePages") }
    public var deletePages: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.deletePages") }
    public var insertPages: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("reader.insertPages") }
}

extension AssistantSchemas {
    public protocol SpreadsheetIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.SpreadsheetIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.SpreadsheetIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var spreadsheet: some AssistantSchemas.SpreadsheetIntent { AssistantSchemas.IntentSchema("spreadsheet") }
}

extension AssistantSchemas.SpreadsheetIntent {
    public var create: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.create") }
    public var open: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.open") }
    public var update: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.update") }
    public var delete: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.delete") }
    public var createSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.createSheet") }
    public var openSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.openSheet") }
    public var updateSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.updateSheet") }
    public var addImageToSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.addImageToSheet") }
    public var addTextBoxToSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.addTextBoxToSheet") }
    public var addVideoToSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.addVideoToSheet") }
    public var addAudioToSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.addAudioToSheet") }
    public var addWebVideoToSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.addWebVideoToSheet") }
    public var addCommentToSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.addCommentToSheet") }
    public var deleteSheet: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("spreadsheet.deleteSheet") }
}

extension AssistantSchemas {
    public protocol SystemIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.SystemIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.SystemIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var system: some AssistantSchemas.SystemIntent { AssistantSchemas.IntentSchema("system") }
}

extension AssistantSchemas.SystemIntent {
    public var search: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("system.search") }
}

extension AssistantSchemas {
    public protocol VisualIntelligenceIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.VisualIntelligenceIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.VisualIntelligenceIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var visualIntelligence: some AssistantSchemas.VisualIntelligenceIntent { AssistantSchemas.IntentSchema("visualIntelligence") }
}

extension AssistantSchemas.VisualIntelligenceIntent {
    public var semanticContentSearch: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("visualIntelligence.semanticContentSearch") }
}

extension AssistantSchemas {
    public protocol WhiteboardIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.WhiteboardIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.WhiteboardIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var whiteboard: some AssistantSchemas.WhiteboardIntent { AssistantSchemas.IntentSchema("whiteboard") }
}

extension AssistantSchemas.WhiteboardIntent {
    public var createBoard: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("whiteboard.createBoard") }
    public var openBoard: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("whiteboard.openBoard") }
    public var updateBoard: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("whiteboard.updateBoard") }
    public var deleteBoard: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("whiteboard.deleteBoard") }
    public var createItem: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("whiteboard.createItem") }
    public var updateItem: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("whiteboard.updateItem") }
    public var deleteItem: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("whiteboard.deleteItem") }
}

extension AssistantSchemas {
    public protocol WordProcessorIntent: AssistantSchemas.Model {}
}

extension AssistantSchemas.IntentSchema: AssistantSchemas.WordProcessorIntent {}

@available(*, deprecated)
extension AssistantSchema.IntentSchema: AssistantSchemas.WordProcessorIntent {}

extension AssistantSchemas.Intent where Self == AssistantSchemas.IntentSchema {
    public static var wordProcessor: some AssistantSchemas.WordProcessorIntent { AssistantSchemas.IntentSchema("wordProcessor") }
}

extension AssistantSchemas.WordProcessorIntent {
    public var create: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.create") }
    public var open: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.open") }
    public var createPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.createPage") }
    public var openPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.openPage") }
    public var addTextBoxToPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.addTextBoxToPage") }
    public var addVideoToPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.addVideoToPage") }
    public var addImageToPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.addImageToPage") }
    public var addAudioToPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.addAudioToPage") }
    public var addWebVideoToPage: some AssistantSchemas.Intent { AssistantSchemas.IntentSchema("wordProcessor.addWebVideoToPage") }
}

extension AssistantSchemas {
    public protocol BooksEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.BooksEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.BooksEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var books: some AssistantSchemas.BooksEntity { AssistantSchemas.EntitySchema("books") }
}

extension AssistantSchemas.BooksEntity {
    public var book: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("books.book") }
    public var audiobook: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("books.audiobook") }
    public var settings: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("books.settings") }
}

extension AssistantSchemas {
    public protocol BrowserEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.BrowserEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.BrowserEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var browser: some AssistantSchemas.BrowserEntity { AssistantSchemas.EntitySchema("browser") }
}

extension AssistantSchemas.BrowserEntity {
    public var bookmark: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("browser.bookmark") }
    public var tab: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("browser.tab") }
    public var window: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("browser.window") }
}

extension AssistantSchemas {
    public protocol FilesEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.FilesEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.FilesEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var files: some AssistantSchemas.FilesEntity { AssistantSchemas.EntitySchema("files") }
}

extension AssistantSchemas.FilesEntity {
    public var file: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("files.file") }
}

extension AssistantSchemas {
    public protocol JournalEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.JournalEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.JournalEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var journal: some AssistantSchemas.JournalEntity { AssistantSchemas.EntitySchema("journal") }
}

extension AssistantSchemas.JournalEntity {
    public var entry: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("journal.entry") }
}

extension AssistantSchemas {
    public protocol MailEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.MailEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.MailEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var mail: some AssistantSchemas.MailEntity { AssistantSchemas.EntitySchema("mail") }
}

extension AssistantSchemas.MailEntity {
    public var account: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("mail.account") }
    public var mailbox: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("mail.mailbox") }
    public var draft: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("mail.draft") }
    public var message: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("mail.message") }
}

extension AssistantSchemas {
    public protocol PhotosEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.PhotosEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.PhotosEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var photos: some AssistantSchemas.PhotosEntity { AssistantSchemas.EntitySchema("photos") }
}

extension AssistantSchemas.PhotosEntity {
    public var asset: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("photos.asset") }
    public var album: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("photos.album") }
    public var recognizedPerson: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("photos.recognizedPerson") }
}

extension AssistantSchemas {
    public protocol PresentationEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.PresentationEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.PresentationEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var presentation: some AssistantSchemas.PresentationEntity { AssistantSchemas.EntitySchema("presentation") }
}

extension AssistantSchemas.PresentationEntity {
    public var slide: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("presentation.slide") }
    public var document: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("presentation.document") }
    public var template: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("presentation.template") }
}

extension AssistantSchemas {
    public protocol ReaderEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.ReaderEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.ReaderEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var reader: some AssistantSchemas.ReaderEntity { AssistantSchemas.EntitySchema("reader") }
}

extension AssistantSchemas.ReaderEntity {
    public var document: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("reader.document") }
    public var page: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("reader.page") }
}

extension AssistantSchemas {
    public protocol SpreadsheetEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.SpreadsheetEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.SpreadsheetEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var spreadsheet: some AssistantSchemas.SpreadsheetEntity { AssistantSchemas.EntitySchema("spreadsheet") }
}

extension AssistantSchemas.SpreadsheetEntity {
    public var sheet: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("spreadsheet.sheet") }
    public var document: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("spreadsheet.document") }
    public var template: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("spreadsheet.template") }
}

extension AssistantSchemas {
    public protocol WhiteboardEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.WhiteboardEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.WhiteboardEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var whiteboard: some AssistantSchemas.WhiteboardEntity { AssistantSchemas.EntitySchema("whiteboard") }
}

extension AssistantSchemas.WhiteboardEntity {
    public var board: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("whiteboard.board") }
    public var item: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("whiteboard.item") }
}

extension AssistantSchemas {
    public protocol WordProcessorEntity: AssistantSchemas.Model {}
}

extension AssistantSchemas.EntitySchema: AssistantSchemas.WordProcessorEntity {}

@available(*, deprecated)
extension AssistantSchema.EntitySchema: AssistantSchemas.WordProcessorEntity {}

extension AssistantSchemas.Entity where Self == AssistantSchemas.EntitySchema {
    public static var wordProcessor: some AssistantSchemas.WordProcessorEntity { AssistantSchemas.EntitySchema("wordProcessor") }
}

extension AssistantSchemas.WordProcessorEntity {
    public var document: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("wordProcessor.document") }
    public var page: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("wordProcessor.page") }
    public var template: some AssistantSchemas.Entity { AssistantSchemas.EntitySchema("wordProcessor.template") }
}

extension AssistantSchemas {
    public protocol BooksEnum: AssistantSchemas.Model {}
}

extension AssistantSchemas.EnumSchema: AssistantSchemas.BooksEnum {}

@available(*, deprecated)
extension AssistantSchema.EnumSchema: AssistantSchemas.BooksEnum {}

extension AssistantSchemas.Enum where Self == AssistantSchemas.EnumSchema {
    public static var books: some AssistantSchemas.BooksEnum { AssistantSchemas.EnumSchema("books") }
}

extension AssistantSchemas.BooksEnum {
    public var contentType: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.contentType") }
    public var font: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.font") }
    public var fontSize: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.fontSize") }
    public var navigationDirection: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.navigationDirection") }
    public var relativeFontChange: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.relativeFontChange") }
    public var relativeCharacterSpacingChange: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.relativeCharacterSpacingChange") }
    public var relativeLineSpacingChange: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.relativeLineSpacingChange") }
    public var relativeWordSpacingChange: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.relativeWordSpacingChange") }
    public var theme: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.theme") }
    public var pageNavigationSetting: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("books.pageNavigationSetting") }
}

extension AssistantSchemas {
    public protocol BrowserEnum: AssistantSchemas.Model {}
}

extension AssistantSchemas.EnumSchema: AssistantSchemas.BrowserEnum {}

@available(*, deprecated)
extension AssistantSchema.EnumSchema: AssistantSchemas.BrowserEnum {}

extension AssistantSchemas.Enum where Self == AssistantSchemas.EnumSchema {
    public static var browser: some AssistantSchemas.BrowserEnum { AssistantSchemas.EnumSchema("browser") }
}

extension AssistantSchemas.BrowserEnum {
    public var clearHistoryTimeFrame: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("browser.clearHistoryTimeFrame") }
}

extension AssistantSchemas {
    public protocol CameraEnum: AssistantSchemas.Model {}
}

extension AssistantSchemas.EnumSchema: AssistantSchemas.CameraEnum {}

@available(*, deprecated)
extension AssistantSchema.EnumSchema: AssistantSchemas.CameraEnum {}

extension AssistantSchemas.Enum where Self == AssistantSchemas.EnumSchema {
    public static var camera: some AssistantSchemas.CameraEnum { AssistantSchemas.EnumSchema("camera") }
}

extension AssistantSchemas.CameraEnum {
    public var captureMode: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("camera.captureMode") }
    public var captureDuration: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("camera.captureDuration") }
    public var captureDevice: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("camera.captureDevice") }
}

extension AssistantSchemas {
    public protocol PhotosEnum: AssistantSchemas.Model {}
}

extension AssistantSchemas.EnumSchema: AssistantSchemas.PhotosEnum {}

@available(*, deprecated)
extension AssistantSchema.EnumSchema: AssistantSchemas.PhotosEnum {}

extension AssistantSchemas.Enum where Self == AssistantSchemas.EnumSchema {
    public static var photos: some AssistantSchemas.PhotosEnum { AssistantSchemas.EnumSchema("photos") }
}

extension AssistantSchemas.PhotosEnum {
    public var assetType: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("photos.assetType") }
    public var albumType: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("photos.albumType") }
    public var filterType: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("photos.filterType") }
    public var rotationDirection: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("photos.rotationDirection") }
}

extension AssistantSchemas {
    public protocol ReaderEnum: AssistantSchemas.Model {}
}

extension AssistantSchemas.EnumSchema: AssistantSchemas.ReaderEnum {}

@available(*, deprecated)
extension AssistantSchema.EnumSchema: AssistantSchemas.ReaderEnum {}

extension AssistantSchemas.Enum where Self == AssistantSchemas.EnumSchema {
    public static var reader: some AssistantSchemas.ReaderEnum { AssistantSchemas.EnumSchema("reader") }
}

extension AssistantSchemas.ReaderEnum {
    public var documentKind: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("reader.documentKind") }
}

extension AssistantSchemas {
    public protocol WhiteboardEnum: AssistantSchemas.Model {}
}

extension AssistantSchemas.EnumSchema: AssistantSchemas.WhiteboardEnum {}

@available(*, deprecated)
extension AssistantSchema.EnumSchema: AssistantSchemas.WhiteboardEnum {}

extension AssistantSchemas.Enum where Self == AssistantSchemas.EnumSchema {
    public static var whiteboard: some AssistantSchemas.WhiteboardEnum { AssistantSchemas.EnumSchema("whiteboard") }
}

extension AssistantSchemas.WhiteboardEnum {
    public var color: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("whiteboard.color") }
    public var itemType: some AssistantSchemas.Enum { AssistantSchemas.EnumSchema("whiteboard.itemType") }
}
