import Foundation
import Testing
import UIKitPlatform
import UniformTypeIdentifiers
@testable import SwiftUI
@testable import UIKit

/// Android's chooser, as the share sheet hands it text and files.
private final class RecordingChooser: DocumentServices, SharingService {
    var files: [(paths: [String], text: String?, subject: String?, title: String?)] = []
    var texts: [(items: [ShareItem], subject: String?, title: String?)] = []
    var cacheDirectory: String? { nil }

    func share(_ items: [ShareItem], subject: String?, title: String?) -> Bool {
        texts.append((items, subject, title))
        return true
    }

    func shareFiles(paths: [String], mimeTypes: [String], text: String?, subject: String?, title: String?) -> Bool {
        files.append((paths, text, subject, title))
        return true
    }

    func openDocuments(mimeTypes: [String], allowsMultiple: Bool, folders: Bool, initialDirectoryURI: String?,
                       copyTo directory: String, completion: @escaping (PickerResult) -> Void) -> Bool { false }
    func exportDocuments(paths: [String], mimeTypes: [String], completion: @escaping (PickerResult) -> Void) -> Bool { false }
    func pickMedia(images: Bool, videos: Bool, limit: Int, copyTo directory: String, completion: @escaping (PickerResult) -> Void) -> Bool { false }
    func capture(video: Bool, front: Bool, maximumDuration: Double, outputPath: String, completion: @escaping (PickerResult) -> Void) -> Bool { false }
    func cameraAvailability() -> CameraAvailability { .init(hasCamera: false, hasFrontCamera: false, hasRearCamera: false, hasFlash: false) }
    func saveToPhotos(path: String, mimeType: String, isVideo: Bool, completion: @escaping (String?) -> Void) -> Bool { false }
    func viewFile(path: String, mimeType: String, chooserTitle: String?) -> Bool { false }
    func printPDF(path: String, jobName: String, completion: @escaping (PrintOutcome) -> Void) -> Bool { false }
}

/// A note that names its own file.
private struct Note: Transferable {
    var text: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data($0.text.utf8) }.suggestedFileName("note.txt")
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite(.serialized) struct ShareSheetPreviewTitleTests {
    /// Taps the share link in `content` and returns what reached Android's chooser.
    private func share(_ content: some View) async throws -> RecordingChooser {
        let chooser = RecordingChooser()
        let documents = DocumentServicesOverride.documents, sharing = SharingServices.override
        DocumentServicesOverride.documents = chooser
        SharingServices.override = chooser
        defer {
            DocumentServicesOverride.documents = documents
            SharingServices.override = sharing
        }
        let hosted = Hosted(content)
        await hosted.settle()
        await hosted.tap(text: "Send")
        await hosted.settle(until: { !chooser.files.isEmpty || !chooser.texts.isEmpty }, seconds: 10)
        hosted.controller.presentedViewController?.dismiss(animated: false)
        await hosted.settle()
        return chooser
    }

    @Test func dataSharedWithAPreviewIsAFileNamedAfterTheTitle() async throws {
        let chooser = try await share(ShareLink(item: Data("minutes".utf8), preview: SharePreview("Meeting minutes")) { Text("Send") })
        let shared = try #require(chooser.files.first)
        #expect(shared.title == "Meeting minutes")
        let path = try #require(shared.paths.first)
        #expect(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent == "Meeting minutes")
        #expect(try Data(contentsOf: URL(fileURLWithPath: path)) == Data("minutes".utf8))
    }

    @Test func aSuggestedFileNameWinsOverThePreviewTitle() async throws {
        let chooser = try await share(ShareLink(item: Note(text: "Buy milk"), preview: SharePreview("Shopping")) { Text("Send") })
        let shared = try #require(chooser.files.first)
        #expect(shared.paths.first.map { URL(fileURLWithPath: $0).lastPathComponent } == "note.txt")
        #expect(shared.title == "Shopping")
    }

    @Test func textAndLinksGoWithTheirSubjectMessageAndPreviewTitle() async throws {
        let link = URL(string: "https://example.com/recipes/soup")!
        let chooser = try await share(ShareLink(item: link, subject: Text("Dinner"), message: Text("Try this"),
                                                preview: SharePreview("Tomato soup")) { Text("Send") })
        let shared = try #require(chooser.texts.first)
        #expect(shared.items == [.text("Try this"), .url(link.absoluteString)])
        #expect(shared.subject == "Dinner")
        #expect(shared.title == "Tomato soup")
        // Without a preview there's no title.
        let plain = try await share(ShareLink(item: "Hello", subject: Text("Greeting")) { Text("Send") })
        #expect(plain.texts.first?.title == nil && plain.texts.first?.subject == "Greeting")
    }
}
}
