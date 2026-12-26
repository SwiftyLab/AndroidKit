import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// The general pasteboard is Android's clipboard, through the platform's `PasteboardService` (JNI's
/// `ClipboardManager`); without one it lives in the process. Named pasteboards always live in the process.
/// Android's clipboard holds text and URLs; images, colors and other data stay in the process (Android shares
/// those through content URIs, which need a Java content provider), on top of the clipboard's text, until
/// another app copies something. Item providers are kept by what they can give right away (registered objects
/// and data their loaders return at once).
open class UIPasteboard: NSObject {
    /// A pasteboard's contents, shared by every instance with its name.
    final class _Board {
        var items: [PasteboardItem] = []
        var changeCount = 0
        var contentsVersion: Int64?
        /// Items with more than text and URLs, kept in the process; valid while the clipboard's version is
        /// still `localVersion`.
        var local: [[String: Any]]?
        var localVersion: Int64?
    }

    nonisolated(unsafe) private static var _boards: [UIPasteboard.Name: _Board] = [.general: _Board()]
    nonisolated(unsafe) private static let _general = UIPasteboard(_name: .general, board: _boards[.general]!)

    static let _textType = "public.utf8-plain-text"
    static let _urlType = "public.url"

    open class var general: UIPasteboard { _general }

    let _name: UIPasteboard.Name
    let _board: _Board

    init(_name name: UIPasteboard.Name, board: _Board) {
        _name = name
        _board = board
        super.init()
    }

    /// A pasteboard with a new unique name.
    public convenience override init() {
        let name = UIPasteboard.Name("com.soumyamahunt.uikit.pboard." + UUID().uuidString)
        let board = _Board()
        UIPasteboard._boards[name] = board
        self.init(_name: name, board: board)
    }

    public init?(name pasteboardName: UIPasteboard.Name, create: Bool) {
        if let board = UIPasteboard._boards[pasteboardName] {
            _board = board
        } else if create {
            _board = _Board()
            UIPasteboard._boards[pasteboardName] = _board
        } else {
            return nil
        }
        _name = pasteboardName
        super.init()
    }

    @discardableResult open class func withUniqueName() -> UIPasteboard { UIPasteboard() }

    open class func remove(withName pasteboardName: UIPasteboard.Name) {
        guard pasteboardName != .general else { return }
        _boards[pasteboardName] = nil
    }

    open var name: UIPasteboard.Name { _name }
    /// The general pasteboard is the system clipboard, which outlives the app.
    open var isPersistent: Bool { _name == .general }
    open func setPersistent(_ persistent: Bool) {}

    // MARK: Contents

    private var _service: (any PasteboardService)? {
        _name == .general ? Platforms.current?.pasteboard : nil
    }

    var _items: [PasteboardItem] {
        guard let service = _service else { return _board.items }
        _noticeExternalChange(service)
        return service.items()
    }

    func _setItems(_ items: [PasteboardItem]) {
        // The system clipboard's old types come from its description: reading its items would show Android
        // 12's "pasted from your clipboard" toast when another app's copy is on it.
        let removed = _service.map { $0.hasText ? [Self._textType] : [] } ?? types
        // New contents replace what was kept in the process (an image copied before a string is set is gone).
        _board.local = nil
        if let service = _service {
            service.setItems(items)
            _board.contentsVersion = service.contentsVersion
        } else {
            _board.items = items
        }
        _board.changeCount += 1
        NotificationCenter.default.post(name: UIPasteboard.changedNotification, object: self, userInfo: [
            UIPasteboard.changedTypesAddedUserInfoKey: Array(Set(items.map(Self._type))),
            UIPasteboard.changedTypesRemovedUserInfoKey: removed,
        ])
    }

    private static func _type(_ item: PasteboardItem) -> String {
        if case .url = item { return _urlType }
        return _textType
    }

    /// Counts a change another app made, which shows as new contents; posts `changedNotification`.
    @discardableResult
    func _noticeExternalChange(_ service: (any PasteboardService)? = nil) -> Bool {
        guard let service = service ?? _service, let version = service.contentsVersion else { return false }
        let last = _board.contentsVersion
        // Recorded before posting: an observer that reads `changeCount` comes back here, and must see the
        // change as already counted rather than post again without end.
        _board.contentsVersion = version
        guard let last, last != version else { return false }
        _board.changeCount += 1
        NotificationCenter.default.post(name: UIPasteboard.changedNotification, object: self)
        return true
    }

    /// Goes up by one each time the contents change, whether through this app or (best effort, when the
    /// app next looks) another app.
    open var changeCount: Int {
        _noticeExternalChange()
        return _board.changeCount
    }

    open var string: String? {
        get { _items.first?.text }
        set { _setItems(newValue.map { [.text($0)] } ?? []) }
    }

    open var strings: [String]? {
        get {
            let texts = _items.map(\.text)
            return texts.isEmpty ? nil : texts
        }
        set { _setItems((newValue ?? []).map { .text($0) }) }
    }

    /// URL items, and text items that are a URL with a scheme (Android apps usually copy links as text).
    open var url: URL? {
        get { urls?.first }
        set { _setItems(newValue.map { [.url($0.absoluteString)] } ?? []) }
    }

    open var urls: [URL]? {
        get {
            let found = _items.compactMap(Self._url)
            return found.isEmpty ? nil : found
        }
        set { _setItems((newValue ?? []).map { .url($0.absoluteString) }) }
    }

    private static func _url(_ item: PasteboardItem) -> URL? {
        switch item {
        case .url(let s): return URL(string: s)
        case .text(let s):
            guard !s.contains(where: \.isWhitespace), let url = URL(string: s), url.scheme != nil else { return nil }
            return url
        }
    }

    // MARK: Items

    /// Items kept in the process (images, colors, data), unless another app has copied since.
    private var _localItems: [[String: Any]]? {
        guard let local = _board.local else { return nil }
        if let service = _service, service.contentsVersion != _board.localVersion {
            _board.local = nil
            return nil
        }
        return local
    }

    private var _plainItems: [[String: Any]] {
        _items.map { item in
            switch item {
            case .text(let s): [Self._textType: s]
            case .url(let s): URL(string: s).map { [Self._urlType: $0] } ?? [Self._textType: s]
            }
        }
    }

    /// Sets the contents: the text and URLs go to the clipboard, and everything stays in the process when
    /// there's more than that.
    func _setDictionaries(_ dictionaries: [[String: Any]]) {
        let plain = dictionaries.compactMap(Self._item)
        let representable = plain.count == dictionaries.count && dictionaries.allSatisfy { $0.count == 1 }
        _board.local = nil
        _setItems(plain)
        if !representable {
            _board.local = dictionaries
            _board.localVersion = _service?.contentsVersion
        }
    }

    /// Whether the pasteboard holds text, without reading it (reading another app's clip shows Android's
    /// "pasted" notice).
    open var hasStrings: Bool {
        if let local = _localItems { return local.contains { Self._string($0) != nil } }
        return _service?.hasText ?? !_board.items.isEmpty
    }
    open var hasURLs: Bool { urls != nil }
    open var hasImages: Bool { _localItems?.contains { Self._image($0) != nil } ?? false }
    open var hasColors: Bool { _localItems?.contains { $0[Self._colorType] is UIColor } ?? false }
    open var numberOfItems: Int { _localItems?.count ?? _items.count }
    open var types: [String] { items.first.map { Array($0.keys).sorted() } ?? [] }

    /// Items keyed by type: `public.utf8-plain-text` (String), `public.url` (URL), `public.png` /
    /// `public.jpeg` (UIImage or Data), `com.apple.uikit.color` (UIColor), or any type with Data.
    open var items: [[String: Any]] {
        get { _localItems ?? _plainItems }
        set { _setDictionaries(newValue) }
    }

    open func addItems(_ items: [[String: Any]]) {
        _setDictionaries(self.items + items)
    }

    /// `localOnly` changes nothing (Android has no Universal Clipboard to keep the items from); with
    /// `expirationDate` the items are removed at that date, unless they've been replaced by then.
    open func setItems(_ items: [[String: Any]], options: [UIPasteboard.OptionsKey: Any] = [:]) {
        self.items = items
        if let date = options[.expirationDate] as? Date { _expire(at: date) }
    }

    /// Clears the contents at `date` if they're still the ones just set.
    private func _expire(at date: Date) {
        let count = changeCount
        let delay = max(0, date.timeIntervalSinceNow)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.changeCount == count else { return }
            self.items = []
        }
    }

    // MARK: Item providers

    /// The items as item providers: text, URLs, images, colors and data, each by its type.
    open var itemProviders: [NSItemProvider] {
        get {
            items.map { item in
                let provider = NSItemProvider()
                for (type, value) in item.sorted(by: { $0.key < $1.key }) {
                    switch value {
                    case let text as String: provider.registerObject(text)
                    case let url as URL: provider.registerObject(url)
                    case let object as any NSItemProviderWriting: provider.registerObject(object, visibility: .all)
                    case let data as Data:
                        nonisolated(unsafe) let bytes = data
                        provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { done in done(bytes, nil); return nil }
                    default: break
                    }
                }
                return provider
            }
        }
        set { setItemProviders(newValue, localOnly: false, expirationDate: nil) }
    }

    /// Takes what each provider can give right away (registered objects, and data its loaders return at once):
    /// text and URLs go to the system clipboard, the rest stays in the process.
    open func setItemProviders(_ itemProviders: [NSItemProvider], localOnly: Bool, expirationDate: Date?) {
        let dictionaries: [[String: Any]] = itemProviders.map { provider in
            var item: [String: Any] = [:]
            for type in provider.registeredTypeIdentifiers where item[type] == nil {
                guard var value = provider._immediateValue(forTypeIdentifier: type) else { continue }
                if let string = value as? NSString { value = string.description }
                if let url = value as? NSURL, let u = URL(string: url.absoluteString ?? "") { value = u }
                if !(value is String || value is URL || value is UIImage || value is UIColor || value is Data),
                   let writing = value as? any NSItemProviderWriting {
                    final class Box: @unchecked Sendable { var data: Data? }
                    let box = Box()
                    _ = writing.loadData(withTypeIdentifier: type) { data, _ in box.data = data }
                    guard let data = box.data else { continue }
                    value = data
                }
                // Text as UTF-8 data under a text type reads back as a string.
                if let data = value as? Data, UTType(type)?.conforms(to: .text) == true, let text = String(data: data, encoding: .utf8) {
                    value = text
                }
                if type == UTType.url.identifier, let text = value as? String, let url = URL(string: text) { value = url }
                if type == UTType.fileURL.identifier { continue }
                let key = (value is String) ? Self._textType : type
                item[key] = value
            }
            return item
        }
        var options: [UIPasteboard.OptionsKey: Any] = [.localOnly: localOnly]
        if let expirationDate { options[.expirationDate] = expirationDate }
        setItems(dictionaries.filter { !$0.isEmpty }, options: options)
    }

    open func setObjects(_ objects: [any NSItemProviderWriting]) {
        setObjects(objects, localOnly: false, expirationDate: nil)
    }

    open func setObjects(_ objects: [any NSItemProviderWriting], localOnly: Bool, expirationDate: Date?) {
        setItemProviders(objects.map { NSItemProvider(object: $0) }, localOnly: localOnly, expirationDate: expirationDate)
    }

    /// Swift values that bridge to objects that can be written (`String`, `URL`...), as their objects.
    open func setObjects<T: _ObjectiveCBridgeable>(_ objects: [T]) where T._ObjectiveCType: NSItemProviderWriting {
        setObjects(objects.map { $0._bridgeToObjectiveC() as any NSItemProviderWriting })
    }

    open func setObjects<T: _ObjectiveCBridgeable>(_ objects: [T], localOnly: Bool, expirationDate: Date?) where T._ObjectiveCType: NSItemProviderWriting {
        setObjects(objects.map { $0._bridgeToObjectiveC() as any NSItemProviderWriting }, localOnly: localOnly, expirationDate: expirationDate)
    }

    /// As `setItemProviders(_:localOnly:expirationDate:)`. `concealed` isn't passed on: the system clipboard
    /// gets the text without Android's sensitive-content flag.
    open func setItemProviders(_ itemProviders: [NSItemProvider], localOnly: Bool, expirationDate: Date?, concealed: Bool) {
        setItemProviders(itemProviders, localOnly: localOnly, expirationDate: expirationDate)
    }

    /// As `setObjects(_:localOnly:expirationDate:)`; `concealed` isn't passed on, as with item providers.
    open func setObjects(_ objects: [any NSItemProviderWriting], localOnly: Bool, expirationDate: Date?, concealed: Bool) {
        setObjects(objects, localOnly: localOnly, expirationDate: expirationDate)
    }

    private static func _item(_ dictionary: [String: Any]) -> PasteboardItem? {
        if let url = dictionary[_urlType] as? URL { return .url(url.absoluteString) }
        if let url = dictionary[_urlType] as? String { return .url(url) }
        if let text = _string(dictionary) { return .text(text) }
        return nil
    }

    private static func _string(_ dictionary: [String: Any]) -> String? {
        for type in typeListString.compactMap({ $0 as? String }) {
            if let text = dictionary[type] as? String { return text }
            if let data = dictionary[type] as? Data, let text = String(data: data, encoding: .utf8) { return text }
        }
        return nil
    }

    private static func _image(_ dictionary: [String: Any]) -> UIImage? {
        for type in typeListImage.compactMap({ $0 as? String }) {
            if let image = dictionary[type] as? UIImage { return image }
            if let data = dictionary[type] as? Data, let image = UIImage(data: data) { return image }
        }
        return nil
    }

    @discardableResult open func contains(pasteboardTypes: [String]) -> Bool {
        contains(pasteboardTypes: pasteboardTypes, inItemSet: nil)
    }

    @discardableResult open func contains(pasteboardTypes: [String], inItemSet itemSet: IndexSet?) -> Bool {
        let wanted = Set(pasteboardTypes)
        return _selected(itemSet).contains { !wanted.isDisjoint(with: $0.keys) }
    }

    open func setValue(_ value: Any, forPasteboardType pasteboardType: String) {
        if let url = value as? URL { _setDictionaries([[Self._urlType: url]]) }
        else if let text = value as? String { _setDictionaries([[pasteboardType == Self._urlType ? Self._urlType : Self._textType: text]]) }
        else { _setDictionaries([[pasteboardType: value]]) }
    }

    @discardableResult open func value(forPasteboardType pasteboardType: String) -> Any? {
        items.first?[pasteboardType]
    }

    open func setData(_ data: Data, forPasteboardType pasteboardType: String) {
        if Self.typeListString.contains(where: { ($0 as? String) == pasteboardType }), let text = String(data: data, encoding: .utf8) {
            _setDictionaries([[Self._textType: text]])
        } else {
            _setDictionaries([[pasteboardType: data]])
        }
    }

    /// The first item's value for the type as data: Data as it is, text as UTF-8, images as PNG or JPEG.
    @discardableResult open func data(forPasteboardType pasteboardType: String) -> Data? {
        items.first.flatMap { Self._data($0[pasteboardType], type: pasteboardType) }
    }

    @discardableResult open func data(forPasteboardType pasteboardType: String, inItemSet itemSet: IndexSet?) -> [Data]? {
        let found = _selected(itemSet).compactMap { Self._data($0[pasteboardType], type: pasteboardType) }
        return found.isEmpty ? nil : found
    }

    private static func _data(_ value: Any?, type: String) -> Data? {
        switch value {
        case let data as Data: return data
        case let text as String: return Data(text.utf8)
        case let url as URL: return Data(url.absoluteString.utf8)
        case let image as UIImage: return type == "public.jpeg" ? image.jpegData(compressionQuality: 0.9) : image.pngData()
        default: return nil
        }
    }

    @discardableResult open func itemSet(withPasteboardTypes pasteboardTypes: [String]) -> IndexSet? {
        let wanted = Set(pasteboardTypes)
        let indexes = items.enumerated().filter { !wanted.isDisjoint(with: $0.element.keys) }.map(\.offset)
        return indexes.isEmpty ? nil : IndexSet(indexes)
    }

    @discardableResult open func types(forItemSet itemSet: IndexSet?) -> [[String]]? {
        let selected = _selected(itemSet)
        return selected.isEmpty ? nil : selected.map { Array($0.keys).sorted() }
    }

    @discardableResult open func values(forPasteboardType pasteboardType: String, inItemSet itemSet: IndexSet?) -> [Any]? {
        let found = _selected(itemSet).compactMap { $0[pasteboardType] }
        return found.isEmpty ? nil : found
    }

    private func _selected(_ itemSet: IndexSet?) -> [[String: Any]] {
        let all = items
        guard let itemSet else { return all }
        return itemSet.filter { $0 < all.count }.map { all[$0] }
    }

    public class var typeListString: NSArray { [_textType, "public.plain-text", "public.text", "public.utf16-plain-text"] as NSArray }
    public class var typeListURL: NSArray { [_urlType] as NSArray }
    public class var typeListImage: NSArray { ["public.png", "public.jpeg", "public.image"] as NSArray }
    public class var typeListColor: NSArray { [_colorType] as NSArray }
    static let _colorType = "com.apple.uikit.color"

    // MARK: Images and colors (in the process)

    open var image: UIImage? {
        get { images?.first }
        set { images = newValue.map { [$0] } }
    }

    open var images: [UIImage]? {
        get {
            let found = (_localItems ?? []).compactMap(Self._image)
            return found.isEmpty ? nil : found
        }
        set { _setDictionaries((newValue ?? []).map { ["public.png": $0] }) }
    }

    open var color: UIColor? {
        get { colors?.first }
        set { colors = newValue.map { [$0] } }
    }

    open var colors: [UIColor]? {
        get {
            let found = (_localItems ?? []).compactMap { $0[Self._colorType] as? UIColor }
            return found.isEmpty ? nil : found
        }
        set { _setDictionaries((newValue ?? []).map { [Self._colorType: $0] }) }
    }

    // MARK: Detecting patterns

    /// What the first item's text is likely to be, without reading it out to the app: a web URL, a number,
    /// or (any other text) a web search.
    public func detectPatterns(for patterns: Set<UIPasteboard.DetectionPattern>, completionHandler: @escaping (Result<Set<UIPasteboard.DetectionPattern>, any Error>) -> ()) {
        let found = Self._patterns(in: items.first, among: patterns)
        DispatchQueue.main.async { completionHandler(.success(found)) }
    }

    public func detectPatterns(for patterns: Set<UIPasteboard.DetectionPattern>, inItemSet itemSet: IndexSet?, completionHandler: @escaping (Result<[Set<UIPasteboard.DetectionPattern>], any Error>) -> ()) {
        let found = _selected(itemSet).map { Self._patterns(in: $0, among: patterns) }
        DispatchQueue.main.async { completionHandler(.success(found)) }
    }

    public func detectValues(for patterns: Set<UIPasteboard.DetectionPattern>, completionHandler: @escaping (Result<[UIPasteboard.DetectionPattern: Any], any Error>) -> ()) {
        let found = Self._values(in: items.first, among: patterns)
        nonisolated(unsafe) let result = found
        DispatchQueue.main.async { completionHandler(.success(result)) }
    }

    public func detectValues(for patterns: Set<UIPasteboard.DetectionPattern>, inItemSet itemSet: IndexSet?, completionHandler: @escaping (Result<[[UIPasteboard.DetectionPattern: Any]], any Error>) -> ()) {
        let found = _selected(itemSet).map { Self._values(in: $0, among: patterns) }
        nonisolated(unsafe) let result = found
        DispatchQueue.main.async { completionHandler(.success(result)) }
    }

    public func detectPatterns(for keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>, completionHandler: @escaping (Result<Set<PartialKeyPath<UIPasteboard.DetectedValues>>, any Error>) -> ()) {
        let found = Self._detected(items.first).patterns.intersection(keyPaths)
        nonisolated(unsafe) let result = found
        DispatchQueue.main.async { completionHandler(.success(result)) }
    }

    public func detectPatterns(for keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>, inItemSet itemSet: IndexSet?, completionHandler: @escaping (Result<[Set<PartialKeyPath<UIPasteboard.DetectedValues>>], any Error>) -> ()) {
        let found = _selected(itemSet).map { Self._detected($0).patterns.intersection(keyPaths) }
        nonisolated(unsafe) let result = found
        DispatchQueue.main.async { completionHandler(.success(result)) }
    }

    public func detectValues(for keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>, completionHandler: @escaping (Result<UIPasteboard.DetectedValues, any Error>) -> ()) {
        let found = Self._detected(items.first, keeping: keyPaths)
        nonisolated(unsafe) let result = found
        DispatchQueue.main.async { completionHandler(.success(result)) }
    }

    public func detectValues(for keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>, inItemSet itemSet: IndexSet?, completionHandler: @escaping (Result<[UIPasteboard.DetectedValues], any Error>) -> ()) {
        let found = _selected(itemSet).map { Self._detected($0, keeping: keyPaths) }
        nonisolated(unsafe) let result = found
        DispatchQueue.main.async { completionHandler(.success(result)) }
    }

    public func detectedPatterns(for keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>) async throws -> Set<PartialKeyPath<UIPasteboard.DetectedValues>> {
        Self._detected(items.first).patterns.intersection(keyPaths)
    }

    public func detectedPatterns(for keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>, inItemSet itemSet: IndexSet?) async throws -> [Set<PartialKeyPath<UIPasteboard.DetectedValues>>] {
        _selected(itemSet).map { Self._detected($0).patterns.intersection(keyPaths) }
    }

    public func detectedValues(for keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>) async throws -> UIPasteboard.DetectedValues {
        Self._detected(items.first, keeping: keyPaths)
    }

    public func detectedValues(for keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>, inItemSet itemSet: IndexSet?) async throws -> [UIPasteboard.DetectedValues] {
        _selected(itemSet).map { Self._detected($0, keeping: keyPaths) }
    }

    static func _detected(_ item: [String: Any]?, keeping keyPaths: Set<PartialKeyPath<UIPasteboard.DetectedValues>>? = nil) -> UIPasteboard.DetectedValues {
        var values = UIPasteboard.DetectedValues()
        guard let item else { return values }
        let text = (item[_urlType] as? URL)?.absoluteString ?? (item[_urlType] as? String) ?? _string(item)
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return values }
        if let number = Double(text.replacingOccurrences(of: ",", with: "")) {
            values._number = number
        } else if _isWebURL(text) {
            values._probableWebURL = text
        } else {
            values._probableWebSearch = text
        }
        if let keyPaths {
            if !keyPaths.contains(\UIPasteboard.DetectedValues.number) { values._number = nil }
            if !keyPaths.contains(\UIPasteboard.DetectedValues.probableWebURL) { values._probableWebURL = nil }
            if !keyPaths.contains(\UIPasteboard.DetectedValues.probableWebSearch) { values._probableWebSearch = nil }
        }
        return values
    }

    private static func _isWebURL(_ text: String) -> Bool {
        guard !text.contains(where: \.isWhitespace) else { return false }
        if let url = URL(string: text), let scheme = url.scheme?.lowercased() { return scheme == "http" || scheme == "https" }
        // A bare domain ("example.com/page").
        let host = text.split(separator: "/").first.map(String.init) ?? text
        let parts = host.split(separator: ".")
        return parts.count >= 2 && parts.last!.count >= 2 && parts.last!.allSatisfy(\.isLetter)
    }

    private static func _patterns(in item: [String: Any]?, among patterns: Set<UIPasteboard.DetectionPattern>) -> Set<UIPasteboard.DetectionPattern> {
        Set(_values(in: item, among: patterns).keys)
    }

    private static func _values(in item: [String: Any]?, among patterns: Set<UIPasteboard.DetectionPattern>) -> [UIPasteboard.DetectionPattern: Any] {
        let detected = _detected(item)
        var result: [UIPasteboard.DetectionPattern: Any] = [:]
        if patterns.contains(.number), let number = detected._number { result[.number] = number }
        if patterns.contains(.probableWebURL), let url = detected._probableWebURL { result[.probableWebURL] = url }
        if patterns.contains(.probableWebSearch), let search = detected._probableWebSearch { result[.probableWebSearch] = search }
        return result
    }

    // MARK: @generated stubs begin UIPasteboard
    nonisolated public static let changedNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIPasteboardChangedNotification")
    nonisolated public static let changedTypesAddedUserInfoKey: String = "UIPasteboardChangedTypesAddedKey"
    nonisolated public static let changedTypesRemovedUserInfoKey: String = "UIPasteboardChangedTypesRemovedKey"
    nonisolated public static let removedNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIPasteboardRemovedNotification")
    public static let typeAutomatic: String = "com.apple.uikit.type-automatic"
    // MARK: @generated stubs end
}

extension UIPasteboard {
    /// What `detectValues(for:)` found in an item's text.
    public struct DetectedValues {
        var _number: Double?
        var _probableWebURL: String?
        var _probableWebSearch: String?

        init() {}

        public var number: Double? { _number }
        public var probableWebURL: String { _probableWebURL ?? "" }
        public var probableWebSearch: String { _probableWebSearch ?? "" }

        public var patterns: Set<PartialKeyPath<UIPasteboard.DetectedValues>> {
            var found = Set<PartialKeyPath<UIPasteboard.DetectedValues>>()
            if _number != nil { found.insert(\UIPasteboard.DetectedValues.number) }
            if _probableWebURL != nil { found.insert(\UIPasteboard.DetectedValues.probableWebURL) }
            if _probableWebSearch != nil { found.insert(\UIPasteboard.DetectedValues.probableWebSearch) }
            return found
        }
    }
}
