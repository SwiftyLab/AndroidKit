// File importers, exporters and movers, shown with UIDocumentPickerViewController (Android's document picker).
import UIKit
import UniformTypeIdentifiers

struct _FilePickerModifier: ViewModifier, _PrimitiveModifier {
    let isPresented: Binding<Bool>
    /// Makes the picker, or fails with an error to report instead (an export that couldn't be written).
    let makePicker: @MainActor () async -> Result<UIDocumentPickerViewController, any Error>
    let onPick: @MainActor ([URL]) -> Void
    let onFailure: @MainActor (any Error) -> Void
    let onCancel: (@MainActor () -> Void)?
    typealias Body = Never
    func makeNode() -> ViewNode { FilePickerNode() }
}

@MainActor final class FilePickerNode: ModifierNode<_FilePickerModifier> {
    override var isTransparent: Bool { true }
    private var presented: UIDocumentPickerViewController?
    private var preparing = false
    private lazy var coordinator = _FilePickerCoordinator(node: self)

    override func didUpdateContent() {
        host?.afterLayout { [weak self] in self?.apply() }
    }

    private func apply() {
        guard isMounted else { return }
        let wanted = modifier.isPresented.wrappedValue
        if wanted, presented == nil, !preparing {
            preparing = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                let result = await self.modifier.makePicker()
                self.preparing = false
                guard self.isMounted, self.modifier.isPresented.wrappedValue else { return }
                switch result {
                case .failure(let error):
                    self.modifier.isPresented.wrappedValue = false
                    self.modifier.onFailure(error)
                case .success(let picker):
                    guard let presenter = presentingController(for: self) else { return }
                    picker.delegate = self.coordinator
                    self.presented = picker
                    presenter.present(picker, animated: true)
                }
            }
        } else if !wanted, let presented {
            self.presented = nil
            presented.dismiss(animated: true)
        }
    }

    fileprivate func finish() {
        presented = nil
        if modifier.isPresented.wrappedValue { modifier.isPresented.wrappedValue = false }
    }

    override func didUnmount() {
        presented?.dismiss(animated: false)
        presented = nil
        super.didUnmount()
    }
}

@MainActor final class _FilePickerCoordinator: NSObject, UIDocumentPickerDelegate {
    unowned let node: FilePickerNode
    init(node: FilePickerNode) { self.node = node }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        node.finish()
        node.modifier.onPick(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        node.finish()
        node.modifier.onCancel?()
    }
}

/// The error a single-file importer reports when nothing was picked.
struct _NoFilePickedError: Error {}

extension View {
    // MARK: Import

    /// Shows the document picker while `isPresented`, for one file of `allowedContentTypes`.
    public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType],
                             onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
        modifier(_FilePickerModifier(
            isPresented: isPresented,
            makePicker: { .success(UIDocumentPickerViewController(forOpeningContentTypes: allowedContentTypes, asCopy: true)) },
            onPick: { urls in onCompletion(urls.first.map { .success($0) } ?? .failure(_NoFilePickedError())) },
            onFailure: { onCompletion(.failure($0)) }, onCancel: nil))
    }

    /// Shows the document picker while `isPresented`, for one or more files of `allowedContentTypes`.
    public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool,
                             onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View {
        _fileImporter(isPresented: isPresented, allowedContentTypes: allowedContentTypes, allowsMultipleSelection: allowsMultipleSelection,
                      onCompletion: onCompletion, onCancellation: nil)
    }

    /// Shows the document picker while `isPresented`; `onCancellation` runs when people close it without picking.
    public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool,
                             onCompletion: @escaping (Result<[URL], any Error>) -> Void, onCancellation: @escaping () -> Void) -> some View {
        _fileImporter(isPresented: isPresented, allowedContentTypes: allowedContentTypes, allowsMultipleSelection: allowsMultipleSelection,
                      onCompletion: onCompletion, onCancellation: onCancellation)
    }

    private func _fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool,
                               onCompletion: @escaping (Result<[URL], any Error>) -> Void, onCancellation: (() -> Void)?) -> some View {
        modifier(_FilePickerModifier(
            isPresented: isPresented,
            makePicker: {
                let picker = UIDocumentPickerViewController(forOpeningContentTypes: allowedContentTypes, asCopy: true)
                picker.allowsMultipleSelection = allowsMultipleSelection
                return .success(picker)
            },
            onPick: { onCompletion(.success($0)) }, onFailure: { onCompletion(.failure($0)) }, onCancel: onCancellation.map { cancel in { cancel() } }))
    }

    // MARK: Move

    /// Shows the document picker while `isPresented`, to move `file` to a place people pick.
    public func fileMover(isPresented: Binding<Bool>, file: URL?, onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
        _fileMover(isPresented: isPresented, files: file.map { [$0] } ?? [], onCompletion: { result in
            onCompletion(result.flatMap { $0.first.map { .success($0) } ?? .failure(_NoFilePickedError()) })
        }, onCancellation: nil)
    }

    public func fileMover(isPresented: Binding<Bool>, file: URL?, onCompletion: @escaping (Result<URL, any Error>) -> Void,
                          onCancellation: @escaping () -> Void) -> some View {
        _fileMover(isPresented: isPresented, files: file.map { [$0] } ?? [], onCompletion: { result in
            onCompletion(result.flatMap { $0.first.map { .success($0) } ?? .failure(_NoFilePickedError()) })
        }, onCancellation: onCancellation)
    }

    /// Shows the document picker while `isPresented`, to move `files` to a place people pick.
    public func fileMover<C: Collection>(isPresented: Binding<Bool>, files: C, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View
    where C.Element == URL {
        _fileMover(isPresented: isPresented, files: Array(files), onCompletion: onCompletion, onCancellation: nil)
    }

    public func fileMover<C: Collection>(isPresented: Binding<Bool>, files: C, onCompletion: @escaping (Result<[URL], any Error>) -> Void,
                                         onCancellation: @escaping () -> Void) -> some View where C.Element == URL {
        _fileMover(isPresented: isPresented, files: Array(files), onCompletion: onCompletion, onCancellation: onCancellation)
    }

    private func _fileMover(isPresented: Binding<Bool>, files: [URL], onCompletion: @escaping (Result<[URL], any Error>) -> Void,
                            onCancellation: (() -> Void)?) -> some View {
        modifier(_FilePickerModifier(
            isPresented: isPresented,
            makePicker: { .success(UIDocumentPickerViewController(forExporting: files, asCopy: false)) },
            onPick: { onCompletion(.success($0)) }, onFailure: { onCompletion(.failure($0)) }, onCancel: onCancellation.map { cancel in { cancel() } }))
    }

    // MARK: Export

    /// Shows the document picker while `isPresented`, to save `item` where people pick.
    public func fileExporter<T: Transferable>(isPresented: Binding<Bool>, item: T?, contentTypes: [UTType] = [], defaultFilename: String? = nil,
                                              onCompletion: @escaping (Result<URL, any Error>) -> Void,
                                              onCancellation: @escaping () -> Void = {}) -> some View {
        _fileExporter(isPresented: isPresented, items: item.map { [$0] } ?? [], contentTypes: contentTypes, defaultFilename: defaultFilename,
                      onCompletion: { result in
                          onCompletion(result.flatMap { $0.first.map { .success($0) } ?? .failure(_NoFilePickedError()) })
                      }, onCancellation: onCancellation)
    }

    /// Shows the document picker while `isPresented`, to save `items` where people pick.
    public func fileExporter<C: Collection, T: Transferable>(isPresented: Binding<Bool>, items: C, contentTypes: [UTType] = [],
                                                             onCompletion: @escaping (Result<[URL], any Error>) -> Void,
                                                             onCancellation: @escaping () -> Void = {}) -> some View where C.Element == T {
        _fileExporter(isPresented: isPresented, items: Array(items), contentTypes: contentTypes, defaultFilename: nil,
                      onCompletion: onCompletion, onCancellation: onCancellation)
    }

    private func _fileExporter<T: Transferable>(isPresented: Binding<Bool>, items: [T], contentTypes: [UTType], defaultFilename: String?,
                                                onCompletion: @escaping (Result<[URL], any Error>) -> Void,
                                                onCancellation: @escaping () -> Void) -> some View {
        modifier(_FilePickerModifier(
            isPresented: isPresented,
            makePicker: {
                do {
                    let urls = try await _ExportFiles.write(items, contentType: contentTypes.first, defaultFilename: defaultFilename)
                    return .success(UIDocumentPickerViewController(forExporting: urls, asCopy: true))
                } catch {
                    return .failure(error)
                }
            },
            onPick: { onCompletion(.success($0)) }, onFailure: { onCompletion(.failure($0)) }, onCancel: { onCancellation() }))
    }
}

enum _ExportFiles {
    /// Writes each item to a new temporary folder, for the picker to copy from.
    static func write<T: Transferable>(_ items: [T], contentType: UTType?, defaultFilename: String?) async throws -> [URL] {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var urls: [URL] = []
        for item in items {
            var url = try await item.export(to: directory, contentType: contentType)
            if let defaultFilename, items.count == 1 {
                var target = directory.appendingPathComponent(defaultFilename)
                if target.pathExtension.isEmpty, !url.pathExtension.isEmpty { target.appendPathExtension(url.pathExtension) }
                try FileManager.default.moveItem(at: url, to: target)
                url = target
            }
            urls.append(url)
        }
        return urls
    }
}

/// Options for the file dialog's browser. They are macOS options; Android's picker has none of them.
public struct FileDialogBrowserOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let enumeratePackages = FileDialogBrowserOptions(rawValue: 1 << 0)
    public static let includeHiddenFiles = FileDialogBrowserOptions(rawValue: 1 << 1)
    public static let displayFileExtensions = FileDialogBrowserOptions(rawValue: 1 << 2)
}

extension View {
    /// Where the file dialog opens. Android's picker opens where people last were.
    public func fileDialogDefaultDirectory(_ defaultDirectory: URL?) -> some View { self }
    public func fileDialogBrowserOptions(_ options: FileDialogBrowserOptions) -> some View { self }
    public func fileDialogCustomizationID(_ id: String) -> some View { self }
    public func fileDialogImportsUnresolvedAliases(_ imports: Bool) -> some View { self }
    public func fileDialogURLEnabled(_ predicate: Predicate<URL>) -> some View { self }
    /// The message and labels of the dialog. Android's picker shows its own.
    public func fileDialogMessage(_ message: Text?) -> some View { self }
    public func fileDialogMessage(_ messageKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload
    public func fileDialogMessage(_ messageResource: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload
    public func fileDialogMessage<S: StringProtocol>(_ message: S) -> some View { self }
    public func fileDialogConfirmationLabel(_ label: Text?) -> some View { self }
    public func fileDialogConfirmationLabel(_ labelKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload
    public func fileDialogConfirmationLabel(_ labelResource: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload
    public func fileDialogConfirmationLabel<S: StringProtocol>(_ label: S) -> some View { self }
    public func fileExporterFilenameLabel(_ label: Text?) -> some View { self }
    public func fileExporterFilenameLabel(_ labelKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload
    public func fileExporterFilenameLabel(_ labelResource: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload
    public func fileExporterFilenameLabel<S: StringProtocol>(_ label: S) -> some View { self }
}
