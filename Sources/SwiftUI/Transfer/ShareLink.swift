// ShareLink: a button that shares items through the share sheet (UIActivityViewController, which hands them to
// Android's chooser). Strings and URLs are shared as they are; other transferable items are exported to files
// first. Also the transfer representations of String, URL, Data and AttributedString, which sharing needs.
import Foundation
import UIKit
import UniformTypeIdentifiers
import LinkPresentation

// MARK: - Transferable values of the standard library and Foundation

/// A representation given by its entries.
struct _EntriesTransferRepresentation<Item: Transferable>: TransferRepresentation, _TransferEntryProviding {
    typealias Body = Never
    let entries: [_TransferEntry<Item>]

    func _transferEntries() -> [Any] { entries }
}

extension String: Transferable {
    /// UTF-8 plain text.
    public static var transferRepresentation: some TransferRepresentation {
        return _EntriesTransferRepresentation<String>(entries: [
            _TransferEntry(contentType: .utf8PlainText, export: { Data($0.utf8) }, importData: { String(decoding: $0, as: UTF8.self) }),
            _TransferEntry(contentType: .plainText, export: { Data($0.utf8) }, importData: { String(decoding: $0, as: UTF8.self) }),
        ])
    }
}

extension AttributedString: Transferable {
    /// The text, as UTF-8 plain text: Android has no rich text type to share it as.
    public static var transferRepresentation: some TransferRepresentation {
        return _EntriesTransferRepresentation<AttributedString>(entries: [
            _TransferEntry(contentType: .utf8PlainText, export: { Data(String($0.characters).utf8) },
                           importData: { AttributedString(String(decoding: $0, as: UTF8.self)) }),
        ])
    }
}

extension URL: Transferable {
    /// The URL, and its text.
    public static var transferRepresentation: some TransferRepresentation {
        return _EntriesTransferRepresentation<URL>(entries: [
            _TransferEntry(contentType: .url, export: { Data($0.absoluteString.utf8) }, importData: { data in
                guard let url = URL(string: String(decoding: data, as: UTF8.self)) else { throw _TransferError.noRepresentation(.url) }
                return url
            }),
            _TransferEntry(contentType: .utf8PlainText, export: { Data($0.absoluteString.utf8) }, importData: nil),
        ])
    }
}

extension Data: Transferable {
    /// The bytes, as data of no particular type.
    public static var transferRepresentation: some TransferRepresentation {
        return _EntriesTransferRepresentation<Data>(entries: [_TransferEntry(contentType: .data, export: { $0 }, importData: { $0 })])
    }
}

// MARK: - SharePreview

/// The title and image the share sheet shows for an item. Android's chooser shows the title, as the share's title.
public struct SharePreview<Image: Transferable, Icon: Transferable> {
    let title: Text
    let image: Image?
    let icon: Icon?

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: Image, icon: Icon) { self.init(title: Text(titleResource), image: image, icon: icon) }
    public init(_ title: Text, image: Image, icon: Icon) { self.init(title: title, image: image, icon: icon) }
    public init(_ titleKey: LocalizedStringKey, image: Image, icon: Icon) { self.init(title: Text(titleKey), image: image, icon: icon) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: Image, icon: Icon) { self.init(title: Text(title), image: image, icon: icon) }

    init(title: Text, image: Image?, icon: Icon?) {
        self.title = title
        self.image = image
        self.icon = icon
    }
}

extension SharePreview where Image == Never, Icon == Never {
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource) { self.init(title: Text(titleResource), image: nil, icon: nil) }
    public init(_ title: Text) { self.init(title: title, image: nil, icon: nil) }
    public init(_ titleKey: LocalizedStringKey) { self.init(title: Text(titleKey), image: nil, icon: nil) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S) { self.init(title: Text(title), image: nil, icon: nil) }
}

extension SharePreview where Image: Transferable, Icon == Never {
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: Image) { self.init(title: Text(titleResource), image: image, icon: nil) }
    public init(_ title: Text, image: Image) { self.init(title: title, image: image, icon: nil) }
    public init(_ titleKey: LocalizedStringKey, image: Image) { self.init(title: Text(titleKey), image: image, icon: nil) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: Image) { self.init(title: Text(title), image: image, icon: nil) }
}

extension SharePreview where Image == Never, Icon: Transferable {
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, icon: Icon) { self.init(title: Text(titleResource), image: nil, icon: icon) }
    public init(_ title: Text, icon: Icon) { self.init(title: title, image: nil, icon: icon) }
    public init(_ titleKey: LocalizedStringKey, icon: Icon) { self.init(title: Text(titleKey), image: nil, icon: icon) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, icon: Icon) { self.init(title: Text(title), image: nil, icon: icon) }
}

// MARK: - ShareLink

/// The label of a share link: Share, or the link's title, with the share symbol.
nonisolated public struct DefaultShareLinkLabel: View {
    let title: Text

    nonisolated init(title: Text = Text("Share")) { self.title = title }

    public var body: some View {
        Label { title } icon: { Image(systemName: "square.and.arrow.up") }
    }
}

/// A button that shares items: it shows the share sheet, which hands them to Android's chooser.
///
/// Strings, URLs and attributed strings are shared as text and links; other items are exported, in their first
/// exported content type, to files that are shared. The subject goes to apps that take one (mail), and the message
/// is shared as text before the items. The previews' titles become the chooser's title; their images aren't shown.
nonisolated public struct ShareLink<Data: RandomAccessCollection, PreviewImage: Transferable, PreviewIcon: Transferable, Label: View>: View
where Data.Element: Transferable {
    let items: Data
    let subject: Text?
    let message: Text?
    let preview: ((Data.Element) -> SharePreview<PreviewImage, PreviewIcon>)?
    let label: Label

    @State private var isPresented = false

    nonisolated init(items: Data, subject: Text?, message: Text?, preview: ((Data.Element) -> SharePreview<PreviewImage, PreviewIcon>)?, label: Label) {
        self.items = items
        self.subject = subject
        self.message = message
        self.preview = preview
        self.label = label
    }

    public var body: some View {
        let items = Array(self.items)
        let environment = EnvironmentValues()
        let subject = subject?.plainString(in: environment)
        let message = message?.plainString(in: environment)
        let preview = self.preview
        let title = preview.flatMap { preview in items.first.map { preview($0).title.plainString(in: environment) } }
        return Button { isPresented = true } label: { label }
            .modifier(_ShareSheetModifier(isPresented: $isPresented, subject: subject, message: message, title: title) {
                var shared: [Any] = []
                for (index, item) in items.enumerated() {
                    // The other items' previews are made when they're shared, for their files' names.
                    let name = index == 0 ? title : preview.map { $0(item).title.plainString(in: environment) }
                    if let item = await _ShareSheetItems.activityItem(for: item, title: name) { shared.append(item) }
                }
                return shared
            })
    }
}

extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Label == DefaultShareLinkLabel {
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }

    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: title))
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(title)))
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }

    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: title))
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(title)))
    }

    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel())
    }

    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL {
        self.init(items: items, subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel())
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, item: String, subject: Text? = nil, message: Text? = nil)
    where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }

    nonisolated public init(_ title: Text, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: title))
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(title)))
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }

    nonisolated public init(_ title: Text, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: title))
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel(title: Text(title)))
    }

    nonisolated public init(item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel())
    }

    nonisolated public init(item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: DefaultShareLinkLabel())
    }
}

extension ShareLink where PreviewImage == Never, PreviewIcon == Never {
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, @ContentBuilder label: () -> Label) where Data.Element == String {
        self.init(items: items, subject: subject, message: message, preview: nil, label: label())
    }

    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, @ContentBuilder label: () -> Label) where Data.Element == URL {
        self.init(items: items, subject: subject, message: message, preview: nil, label: label())
    }

    nonisolated public init(item: String, subject: Text? = nil, message: Text? = nil, @ContentBuilder label: () -> Label) where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: label())
    }

    nonisolated public init(item: URL, subject: Text? = nil, message: Text? = nil, @ContentBuilder label: () -> Label) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: nil, label: label())
    }
}

extension ShareLink where Label == DefaultShareLinkLabel {
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, items: Data, subject: Text? = nil, message: Text? = nil,
                            preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) {
        self.init(items: items, subject: subject, message: message, preview: preview, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }

    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil,
                            preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) {
        self.init(items: items, subject: subject, message: message, preview: preview, label: DefaultShareLinkLabel(title: title))
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil,
                            preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) {
        self.init(items: items, subject: subject, message: message, preview: preview, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil,
                                               preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) {
        self.init(items: items, subject: subject, message: message, preview: preview, label: DefaultShareLinkLabel(title: Text(title)))
    }

    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) {
        self.init(items: items, subject: subject, message: message, preview: preview, label: DefaultShareLinkLabel())
    }

    @_disfavoredOverload
    nonisolated public init<I: Transferable>(_ titleResource: LocalizedStringResource, item: I, subject: Text? = nil, message: Text? = nil,
                                             preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: { _ in preview }, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }

    nonisolated public init<I: Transferable>(_ title: Text, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>)
    where Data == CollectionOfOne<I> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: { _ in preview }, label: DefaultShareLinkLabel(title: title))
    }

    nonisolated public init<I: Transferable>(_ titleKey: LocalizedStringKey, item: I, subject: Text? = nil, message: Text? = nil,
                                             preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: { _ in preview }, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, I: Transferable>(_ title: S, item: I, subject: Text? = nil, message: Text? = nil,
                                                                preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: { _ in preview }, label: DefaultShareLinkLabel(title: Text(title)))
    }

    nonisolated public init<I: Transferable>(item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>)
    where Data == CollectionOfOne<I> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: { _ in preview }, label: DefaultShareLinkLabel())
    }
}

extension ShareLink {
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>,
                            @ContentBuilder label: () -> Label) {
        self.init(items: items, subject: subject, message: message, preview: preview, label: label())
    }

    nonisolated public init<I: Transferable>(item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>,
                                             @ContentBuilder label: () -> Label) where Data == CollectionOfOne<I> {
        self.init(items: CollectionOfOne(item), subject: subject, message: message, preview: { _ in preview }, label: label())
    }
}

// MARK: - Share sheet

/// Turns shared items into what the share sheet takes.
enum _ShareSheetItems {
    /// `item` as text or a URL when it's one, else exported to a file. A file without a name of its own (from
    /// `suggestedFileName`) is named after `title`, the item's preview title, which Android's sheet shows.
    @MainActor static func activityItem<T: Transferable>(for item: T, title: String? = nil) async -> Any? {
        switch item {
        case let string as String: return string
        case let url as URL: return url
        case let text as AttributedString: return String(text.characters)
        default: break
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ShareLink-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = try await item.export(to: directory, contentType: nil)
            guard item.suggestedFilename == nil, let name = title.map(fileName(for:)), !name.isEmpty else { return file }
            let ext = file.pathExtension
            let named = directory.appendingPathComponent(ext.isEmpty ? name : name + "." + ext)
            try FileManager.default.moveItem(at: file, to: named)
            return named
        } catch {
            return nil
        }
    }

    /// `title` as a file name: without path separators or leading dots.
    static func fileName(for title: String) -> String {
        var name = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        return name
    }
}

/// An item for the share sheet with the subject apps that take one use, and the title of its preview, which the
/// sheet shows over what's shared.
final class _SubjectActivityItem: NSObject, UIActivityItemSource {
    let item: Any
    let subject: String
    let title: String?

    init(item: Any, subject: String, title: String? = nil) {
        self.item = item
        self.subject = subject
        self.title = title
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        guard let title, !title.isEmpty else { return nil }
        let metadata = LPLinkMetadata()
        metadata.title = title
        if let url = item as? URL, !url.isFileURL { metadata.originalURL = url; metadata.url = url }
        return metadata
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { item }

    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { item }

    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
        subject
    }
}

struct _ShareSheetModifier: ViewModifier, _PrimitiveModifier {
    let isPresented: Binding<Bool>
    let subject: String?
    let message: String?
    let title: String?
    let items: @MainActor () async -> [Any]
    typealias Body = Never
    func makeNode() -> ViewNode { ShareSheetNode() }
}

/// Presents the share sheet while the binding is true, and resets it when the sheet is done.
@MainActor final class ShareSheetNode: ModifierNode<_ShareSheetModifier> {
    override var isTransparent: Bool { true }
    private var isShowing = false
    private weak var presented: UIActivityViewController?

    override func didUpdateContent() {
        host?.afterLayout { [weak self] in self?.apply() }
    }

    private func apply() {
        guard isMounted else { return }
        let wanted = modifier.isPresented.wrappedValue
        if wanted, !isShowing {
            isShowing = true
            let modifier: _ShareSheetModifier = self.modifier
            Task { @MainActor [weak self] in
                var items = await modifier.items()
                // The subject goes with the first shared item, and the message is shared as text before the items.
                // So does the preview's title, which the sheet shows over what's shared.
                let subject = modifier.subject ?? "", title = modifier.title ?? ""
                if !subject.isEmpty || !title.isEmpty, !items.isEmpty {
                    items[0] = _SubjectActivityItem(item: items[0], subject: subject, title: title.isEmpty ? nil : title)
                }
                if let message = modifier.message, !message.isEmpty { items.insert(message, at: 0) }
                guard let self, self.isMounted, modifier.isPresented.wrappedValue, let presenter = presentingController(for: self) else {
                    self?.isShowing = false
                    if modifier.isPresented.wrappedValue { modifier.isPresented.wrappedValue = false }
                    return
                }
                let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
                if let title = modifier.title { controller.title = title }
                controller.completionWithItemsHandler = { [weak self] _, _, _, _ in
                    self?.isShowing = false
                    if modifier.isPresented.wrappedValue { modifier.isPresented.wrappedValue = false }
                }
                self.presented = controller
                presenter.present(controller, animated: true)
            }
        } else if !wanted, isShowing, let presented {
            isShowing = false
            presented.dismiss(animated: true)
        }
    }

    override func didUnmount() { if isShowing { presented?.dismiss(animated: false) } }
}
