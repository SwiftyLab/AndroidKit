import Foundation
import Testing
import UIKitPlatform
import UniformTypeIdentifiers
@testable import SwiftUI
@testable import UIKit

private final class StoragePicker: DocumentServices {
    var pending: ((PickerResult) -> Void)?
    var multiple = false
    var paths: [String] = []
    var types: [String] = []
    var cacheDirectory: String?

    func openDocuments(mimeTypes: [String], allowsMultiple: Bool, folders: Bool, initialDirectoryURI: String?,
                       copyTo directory: String, completion: @escaping (PickerResult) -> Void) -> Bool {
        multiple = allowsMultiple
        types = mimeTypes
        pending = completion
        return true
    }

    func exportDocuments(paths: [String], mimeTypes: [String], completion: @escaping (PickerResult) -> Void) -> Bool {
        self.paths = paths
        types = mimeTypes
        pending = completion
        return true
    }

    func pickMedia(images: Bool, videos: Bool, limit: Int, copyTo directory: String, completion: @escaping (PickerResult) -> Void) -> Bool { false }
    func capture(video: Bool, front: Bool, maximumDuration: Double, outputPath: String, completion: @escaping (PickerResult) -> Void) -> Bool { false }
    func cameraAvailability() -> CameraAvailability { .init(hasCamera: false, hasFrontCamera: false, hasRearCamera: false, hasFlash: false) }
    func saveToPhotos(path: String, mimeType: String, isVideo: Bool, completion: @escaping (String?) -> Void) -> Bool { false }
    func viewFile(path: String, mimeType: String, chooserTitle: String?) -> Bool { false }
    func shareFiles(paths: [String], mimeTypes: [String], text: String?, subject: String?, title: String?) -> Bool { false }
    func printPDF(path: String, jobName: String, completion: @escaping (PrintOutcome) -> Void) -> Bool { false }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct StoragePickerJourneyTests {
    private func present(_ content: AnyView, with picker: StoragePicker, shown: State<Bool>,
                         result: PickerResult, mode: UIDocumentPickerMode) async throws {
        let previous = DocumentServicesOverride.documents
        DocumentServicesOverride.documents = picker
        defer { DocumentServicesOverride.documents = previous }
        let host = Hosted(content)
        await host.settle(until: { host.controller.presentedViewController != nil })
        await host.finishTransitions()
        let controller = try #require(host.controller.presentedViewController as? UIDocumentPickerViewController)
        #expect(controller.documentPickerMode == mode)
        let finish = try #require(picker.pending)
        finish(result)
        await host.finishTransitions()
        #expect(!shown.wrappedValue && host.controller.presentedViewController == nil)
    }

    @Test func importsLimitSelectionAndCancelWithoutCompleting() async throws {
        let shown = State(initialValue: true)
        let picker = StoragePicker()
        let first = PickedFile(path: "/Inbox/first.pdf", name: "first.pdf")
        let last = PickedFile(path: "/Inbox/last.pdf", name: "last.pdf")
        let text = Text("Open").fileDialogDefaultDirectory(nil)
            .fileDialogBrowserOptions([.enumeratePackages, .includeHiddenFiles, .displayFileExtensions])
            .fileDialogCustomizationID("open").fileDialogImportsUnresolvedAliases(false)
            .fileDialogURLEnabled(Predicate<URL> { _ in PredicateExpressions.Value(true) })
            .fileDialogMessage(Text("File")).fileDialogMessage(String("File"))
            .fileDialogMessage(LocalizedStringKey("File")).fileDialogMessage(LocalizedStringResource("File"))
            .fileDialogConfirmationLabel(Text("Open")).fileDialogConfirmationLabel(String("Open"))
            .fileDialogConfirmationLabel(LocalizedStringKey("Open")).fileDialogConfirmationLabel(LocalizedStringResource("Open"))
        var received: [URL] = []
        let single = text.fileImporter(isPresented: shown.projectedValue, allowedContentTypes: [.pdf]) { result in
            if let url = try? result.get() { received.append(url) }
        }
        try await present(AnyView(single), with: picker, shown: shown, result: .picked([first]), mode: .import)
        #expect(!picker.multiple && picker.types == ["application/pdf"])
        #expect(received.map(\.path) == [first.path])
        shown.wrappedValue = true
        let multiple = text.fileImporter(isPresented: shown.projectedValue, allowedContentTypes: [.pdf],
                                         allowsMultipleSelection: true) { received = (try? $0.get()) ?? [] }
        try await present(AnyView(multiple), with: picker, shown: shown, result: .picked([last, first]), mode: .import)
        #expect(picker.multiple && received.map(\.path) == [last.path, first.path])
        shown.wrappedValue = true
        var cancelled = false
        let cancel = text.fileImporter(isPresented: shown.projectedValue, allowedContentTypes: [.pdf],
                                       allowsMultipleSelection: true, onCompletion: { _ in Issue.record("Unexpected import") },
                                       onCancellation: { cancelled = true })
        try await present(AnyView(cancel), with: picker, shown: shown, result: .cancelled, mode: .import)
        #expect(cancelled)
    }

    @Test(arguments: [true, false])
    func movesRemoveOnlySuccessfullyTransferredSources(multiple: Bool) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = folder.appendingPathComponent("one.txt")
        let files = multiple ? [first, folder.appendingPathComponent("two.txt")] : [first]
        for url in files { try Data("Invoice".utf8).write(to: url) }
        let picker = StoragePicker()
        let shown = State(initialValue: true)
        var cancelled = false
        var urls: [URL] = []
        let text = Text("Move")
        let cancel: AnyView
        let move: AnyView
        if multiple {
            cancel = AnyView(text.fileMover(isPresented: shown.projectedValue, files: files,
                onCompletion: { _ in Issue.record("Unexpected move") }, onCancellation: { cancelled = true }))
            move = AnyView(text.fileMover(isPresented: shown.projectedValue, files: files) { urls = (try? $0.get()) ?? [] })
        } else {
            cancel = AnyView(text.fileMover(isPresented: shown.projectedValue, file: first,
                onCompletion: { _ in Issue.record("Unexpected move") }, onCancellation: { cancelled = true }))
            move = AnyView(text.fileMover(isPresented: shown.projectedValue, file: first) {
                if let url = try? $0.get() { urls.append(url) }
            })
        }
        try await present(cancel, with: picker, shown: shown, result: .cancelled, mode: .moveToService)
        #expect(cancelled && files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        shown.wrappedValue = true
        let saved = files.map { PickedFile(path: $0.path, name: $0.lastPathComponent, sourceURI: "content://saved/\($0.lastPathComponent)") }
        try await present(move, with: picker, shown: shown, result: .picked(saved), mode: .moveToService)
        #expect(picker.paths == files.map(\.path))
        #expect(urls.map(\.absoluteString) == saved.compactMap(\.sourceURI))
        #expect(files.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    }

    @Test(arguments: [true, false])
    func exportersHandThePlatformCopiesOfTheOriginalBytes(multiple: Bool) async throws {
        let shown = State(initialValue: true)
        let picker = StoragePicker()
        let source = multiple ? ["One", "Two"] : ["One"]
        let text = Text("Save").fileExporterFilenameLabel(Text("Name")).fileExporterFilenameLabel(String("Name"))
            .fileExporterFilenameLabel(LocalizedStringKey("Name")).fileExporterFilenameLabel(LocalizedStringResource("Name"))
        let exporter: AnyView
        var received: [URL] = []
        if multiple {
            exporter = AnyView(text.fileExporter(isPresented: shown.projectedValue, items: source, onCompletion: {
                received = (try? $0.get()) ?? []
            }))
        } else {
            exporter = AnyView(text.fileExporter(isPresented: shown.projectedValue, item: source.first, defaultFilename: "Report",
                onCompletion: { result in if let url = try? result.get() { received.append(url) } }))
        }
        let saved = source.map { PickedFile(path: "", name: $0, sourceURI: "content://saved/\($0)") }
        try await present(exporter, with: picker, shown: shown, result: .picked(saved), mode: .exportToService)
        let files = picker.paths.map { URL(fileURLWithPath: $0) }
        defer {
            for file in files { try? FileManager.default.removeItem(at: file) }
            if let directory = files.first?.deletingLastPathComponent(), directory.lastPathComponent.hasPrefix("Export-") {
                try? FileManager.default.removeItem(at: directory)
            }
        }
        let copies = try files.map { try String(contentsOf: $0, encoding: .utf8) }
        #expect(copies == source)
        #expect(received.map(\.absoluteString) == saved.compactMap(\.sourceURI))
        if !multiple { #expect(files.first?.deletingPathExtension().lastPathComponent == "Report") }
    }
}
}
