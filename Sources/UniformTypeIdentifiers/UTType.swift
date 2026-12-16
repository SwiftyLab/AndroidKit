import Foundation

/// Uniform type identifiers, as in Apple's UniformTypeIdentifiers: the system types iOS declares (with their
/// conformance tree, filename extensions and MIME types), types an app declares with `init(exportedAs:)` /
/// `init(importedAs:)`, and dynamic types (`dyn.…`) for tags no declared type has. Android names file types by
/// MIME type, which `preferredMIMEType` and `init(mimeType:)` translate.
public struct UTType: Hashable, Sendable, Codable, CustomStringConvertible, CustomDebugStringConvertible {
    public let identifier: String

    /// A declared or registered type; nil for an identifier nothing declares (a dynamic one is accepted).
    public init?(_ identifier: String) {
        let id = identifier.lowercased()
        guard _UTRegistry.shared.declaration(id) != nil || id.hasPrefix("dyn.") else { return nil }
        self.identifier = _UTRegistry.shared.declaration(id)?.identifier ?? identifier
    }

    /// The declared type with this preferred extension, or a dynamic type conforming to `supertype`.
    public init?(filenameExtension: String, conformingTo supertype: UTType = .data) {
        self.init(tag: filenameExtension, tagClass: .filenameExtension, conformingTo: supertype)
    }

    public init?(mimeType: String, conformingTo supertype: UTType = .data) {
        self.init(tag: mimeType, tagClass: .mimeType, conformingTo: supertype)
    }

    public init?(tag: String, tagClass: UTTagClass, conformingTo supertype: UTType?) {
        guard !tag.isEmpty else { return nil }
        if let found = UTType.types(tag: tag, tagClass: tagClass, conformingTo: supertype).first {
            self = found
            return
        }
        // A dynamic type: encodes its tag, and conforms to the supertype asked for.
        let encoded = tag.lowercased().unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" ? String($0) : "_" }.joined()
        let kind = tagClass == .mimeType ? "mime" : "ext"
        let id = "dyn.\(kind).\(encoded)"
        _UTRegistry.shared.register(_UTDeclaration(identifier: id, conformsTo: [(supertype ?? .data).identifier],
                                                   extensions: tagClass == .filenameExtension ? [tag.lowercased()] : [],
                                                   mimeTypes: tagClass == .mimeType ? [tag.lowercased()] : [], description: nil,
                                                   isDynamic: true), replacing: false)
        identifier = id
    }

    /// A type the app declares (Info.plist's exported types on iOS), conforming to `parentType` or `.data`.
    public init(exportedAs identifier: String, conformingTo parentType: UTType? = nil) {
        self.identifier = identifier
        if _UTRegistry.shared.declaration(identifier.lowercased()) == nil {
            _UTRegistry.shared.register(_UTDeclaration(identifier: identifier, conformsTo: [(parentType ?? .data).identifier],
                                                       extensions: [], mimeTypes: [], description: nil), replacing: false)
        }
    }

    public init(importedAs identifier: String, conformingTo parentType: UTType? = nil) {
        self.init(exportedAs: identifier, conformingTo: parentType)
    }

    // MARK: Tags

    public var preferredFilenameExtension: String? { _declaration?.extensions.first }
    public var preferredMIMEType: String? { _declaration?.mimeTypes.first }
    public var tags: [UTTagClass: [String]] {
        var result: [UTTagClass: [String]] = [:]
        if let d = _declaration {
            if !d.extensions.isEmpty { result[.filenameExtension] = d.extensions }
            if !d.mimeTypes.isEmpty { result[.mimeType] = d.mimeTypes }
        }
        return result
    }

    public var localizedDescription: String? { _declaration?.description }
    public var version: Int? { nil }
    public var referenceURL: URL? { nil }
    public var isDynamic: Bool { _declaration?.isDynamic ?? identifier.hasPrefix("dyn.") }
    public var isDeclared: Bool { !isDynamic }
    public var isPublic: Bool { identifier.hasPrefix("public.") || identifier.hasPrefix("com.apple.") }

    // MARK: Conformance

    public func conforms(to type: UTType) -> Bool { _UTRegistry.shared.conforms(identifier, to: type.identifier) }
    public func isSupertype(of type: UTType) -> Bool { type.conforms(to: self) && type != self }
    public func isSubtype(of type: UTType) -> Bool { conforms(to: type) && type != self }

    /// Every type this one conforms to, besides itself.
    public var supertypes: Set<UTType> {
        Set(_UTRegistry.shared.ancestors(identifier).filter { $0 != identifier.lowercased() }.compactMap { UTType($0) })
    }

    /// The declared types with `tag`, conforming to `supertype` (or any).
    public static func types(tag: String, tagClass: UTTagClass, conformingTo supertype: UTType?) -> [UTType] {
        _UTRegistry.shared.types(tag: tag.lowercased(), tagClass: tagClass)
            .filter { supertype == nil || _UTRegistry.shared.conforms($0, to: supertype!.identifier) }
            .map { UTType(_identifier: $0) }
    }

    init(_identifier: String) { identifier = _identifier }

    private var _declaration: _UTDeclaration? { _UTRegistry.shared.declaration(identifier.lowercased()) }

    public var description: String { identifier }
    public var debugDescription: String { "<UTType \(identifier)>" }

    public static func == (a: UTType, b: UTType) -> Bool { a.identifier.lowercased() == b.identifier.lowercased() }
    public func hash(into hasher: inout Hasher) { hasher.combine(identifier.lowercased()) }

    public init(from decoder: any Decoder) throws {
        identifier = try decoder.singleValueContainer().decode(String.self)
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(identifier)
    }
}

public struct UTTagClass: RawRepresentable, Hashable, Sendable, Codable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let filenameExtension = UTTagClass(rawValue: "public.filename-extension")
    public static let mimeType = UTTagClass(rawValue: "public.mime-type")
}

// MARK: - System types

extension UTType {
    public static let item = UTType(_identifier: "public.item")
    public static let content = UTType(_identifier: "public.content")
    public static let compositeContent = UTType(_identifier: "public.composite-content")
    public static let diskImage = UTType(_identifier: "public.disk-image")
    public static let data = UTType(_identifier: "public.data")
    public static let directory = UTType(_identifier: "public.directory")
    public static let resolvable = UTType(_identifier: "com.apple.resolvable")
    public static let symbolicLink = UTType(_identifier: "public.symlink")
    public static let executable = UTType(_identifier: "public.executable")
    public static let mountPoint = UTType(_identifier: "com.apple.mount-point")
    public static let aliasFile = UTType(_identifier: "com.apple.alias-file")
    public static let urlBookmarkData = UTType(_identifier: "com.apple.bookmark")
    public static let url = UTType(_identifier: "public.url")
    public static let fileURL = UTType(_identifier: "public.file-url")
    public static let text = UTType(_identifier: "public.text")
    public static let plainText = UTType(_identifier: "public.plain-text")
    public static let utf8PlainText = UTType(_identifier: "public.utf8-plain-text")
    public static let utf16ExternalPlainText = UTType(_identifier: "public.utf16-external-plain-text")
    public static let utf16PlainText = UTType(_identifier: "public.utf16-plain-text")
    public static let delimitedText = UTType(_identifier: "public.delimited-values-text")
    public static let commaSeparatedText = UTType(_identifier: "public.comma-separated-values-text")
    public static let tabSeparatedText = UTType(_identifier: "public.tab-separated-values-text")
    public static let utf8TabSeparatedText = UTType(_identifier: "public.utf8-tab-separated-values-text")
    public static let rtf = UTType(_identifier: "public.rtf")
    public static let html = UTType(_identifier: "public.html")
    public static let xml = UTType(_identifier: "public.xml")
    public static let yaml = UTType(_identifier: "public.yaml")
    public static let css = UTType(_identifier: "public.css")
    public static let sourceCode = UTType(_identifier: "public.source-code")
    public static let assemblyLanguageSource = UTType(_identifier: "public.assembly-source")
    public static let cSource = UTType(_identifier: "public.c-source")
    public static let objectiveCSource = UTType(_identifier: "public.objective-c-source")
    public static let swiftSource = UTType(_identifier: "public.swift-source")
    public static let cPlusPlusSource = UTType(_identifier: "public.c-plus-plus-source")
    public static let objectiveCPlusPlusSource = UTType(_identifier: "public.objective-c-plus-plus-source")
    public static let cHeader = UTType(_identifier: "public.c-header")
    public static let cPlusPlusHeader = UTType(_identifier: "public.c-plus-plus-header")
    public static let script = UTType(_identifier: "public.script")
    public static let appleScript = UTType(_identifier: "com.apple.applescript.text")
    public static let javaScript = UTType(_identifier: "com.netscape.javascript-source")
    public static let shellScript = UTType(_identifier: "public.shell-script")
    public static let pythonScript = UTType(_identifier: "public.python-script")
    public static let rubyScript = UTType(_identifier: "public.ruby-script")
    public static let perlScript = UTType(_identifier: "public.perl-script")
    public static let phpScript = UTType(_identifier: "public.php-script")
    public static let makefile = UTType(_identifier: "public.make-source")
    public static let json = UTType(_identifier: "public.json")
    public static let propertyList = UTType(_identifier: "com.apple.property-list")
    public static let xmlPropertyList = UTType(_identifier: "com.apple.xml-property-list")
    public static let binaryPropertyList = UTType(_identifier: "com.apple.binary-property-list")
    public static let pdf = UTType(_identifier: "com.adobe.pdf")
    public static let rtfd = UTType(_identifier: "com.apple.rtfd")
    public static let flatRTFD = UTType(_identifier: "com.apple.flat-rtfd")
    public static let webArchive = UTType(_identifier: "com.apple.webarchive")
    public static let image = UTType(_identifier: "public.image")
    public static let jpeg = UTType(_identifier: "public.jpeg")
    public static let tiff = UTType(_identifier: "public.tiff")
    public static let gif = UTType(_identifier: "com.compuserve.gif")
    public static let png = UTType(_identifier: "public.png")
    public static let icns = UTType(_identifier: "com.apple.icns")
    public static let bmp = UTType(_identifier: "com.microsoft.bmp")
    public static let ico = UTType(_identifier: "com.microsoft.ico")
    public static let rawImage = UTType(_identifier: "public.camera-raw-image")
    public static let svg = UTType(_identifier: "public.svg-image")
    public static let livePhoto = UTType(_identifier: "com.apple.live-photo")
    public static let heif = UTType(_identifier: "public.heif")
    public static let heic = UTType(_identifier: "public.heic")
    public static let webP = UTType(_identifier: "org.webmproject.webp")
    public static let threeDContent = UTType(_identifier: "public.3d-content")
    public static let usd = UTType(_identifier: "com.pixar.universal-scene-description")
    public static let usdz = UTType(_identifier: "com.pixar.universal-scene-description-mobile")
    public static let realityFile = UTType(_identifier: "com.apple.reality")
    public static let sceneKitScene = UTType(_identifier: "com.apple.scenekit.scene")
    public static let arReferenceObject = UTType(_identifier: "com.apple.arobject")
    public static let audiovisualContent = UTType(_identifier: "public.audiovisual-content")
    public static let movie = UTType(_identifier: "public.movie")
    public static let video = UTType(_identifier: "public.video")
    public static let audio = UTType(_identifier: "public.audio")
    public static let quickTimeMovie = UTType(_identifier: "com.apple.quicktime-movie")
    public static let mpeg = UTType(_identifier: "public.mpeg")
    public static let mpeg2Video = UTType(_identifier: "public.mpeg-2-video")
    public static let mpeg2TransportStream = UTType(_identifier: "public.mpeg-2-transport-stream")
    public static let mp3 = UTType(_identifier: "public.mp3")
    public static let mpeg4Movie = UTType(_identifier: "public.mpeg-4")
    public static let mpeg4Audio = UTType(_identifier: "public.mpeg-4-audio")
    public static let appleProtectedMPEG4Audio = UTType(_identifier: "com.apple.protected-mpeg-4-audio")
    public static let appleProtectedMPEG4Video = UTType(_identifier: "com.apple.protected-mpeg-4-video")
    public static let avi = UTType(_identifier: "public.avi")
    public static let aiff = UTType(_identifier: "public.aiff-audio")
    public static let wav = UTType(_identifier: "com.microsoft.waveform-audio")
    public static let midi = UTType(_identifier: "public.midi-audio")
    public static let playlist = UTType(_identifier: "public.playlist")
    public static let m3uPlaylist = UTType(_identifier: "public.m3u-playlist")
    public static let folder = UTType(_identifier: "public.folder")
    public static let volume = UTType(_identifier: "public.volume")
    public static let package = UTType(_identifier: "com.apple.package")
    public static let bundle = UTType(_identifier: "com.apple.bundle")
    public static let pluginBundle = UTType(_identifier: "com.apple.plugin")
    public static let spotlightImporter = UTType(_identifier: "com.apple.metadata-importer")
    public static let quickLookGenerator = UTType(_identifier: "com.apple.quicklook-generator")
    public static let xpcService = UTType(_identifier: "com.apple.xpc-service")
    public static let framework = UTType(_identifier: "com.apple.framework")
    public static let application = UTType(_identifier: "com.apple.application")
    public static let applicationBundle = UTType(_identifier: "com.apple.application-bundle")
    public static let applicationExtension = UTType(_identifier: "com.apple.application-and-system-extension")
    public static let unixExecutable = UTType(_identifier: "public.unix-executable")
    public static let exe = UTType(_identifier: "com.microsoft.windows-executable")
    public static let systemPreferencesPane = UTType(_identifier: "com.apple.systempreference.prefpane")
    public static let archive = UTType(_identifier: "public.archive")
    public static let gzip = UTType(_identifier: "org.gnu.gnu-zip-archive")
    public static let bz2 = UTType(_identifier: "public.bzip2-archive")
    public static let zip = UTType(_identifier: "public.zip-archive")
    public static let appleArchive = UTType(_identifier: "com.apple.archive")
    public static let tarArchive = UTType(_identifier: "public.tar-archive")
    public static let spreadsheet = UTType(_identifier: "public.spreadsheet")
    public static let presentation = UTType(_identifier: "public.presentation")
    public static let database = UTType(_identifier: "public.database")
    public static let message = UTType(_identifier: "public.message")
    public static let contact = UTType(_identifier: "public.contact")
    public static let vCard = UTType(_identifier: "public.vcard")
    public static let toDoItem = UTType(_identifier: "public.to-do-item")
    public static let calendarEvent = UTType(_identifier: "public.calendar-event")
    public static let emailMessage = UTType(_identifier: "public.email-message")
    public static let internetLocation = UTType(_identifier: "com.apple.internet-location")
    public static let internetShortcut = UTType(_identifier: "com.microsoft.internet-shortcut")
    public static let font = UTType(_identifier: "public.font")
    public static let bookmark = UTType(_identifier: "public.bookmark")
    public static let pkcs12 = UTType(_identifier: "com.rsa.pkcs-12")
    public static let x509Certificate = UTType(_identifier: "public.x509-certificate")
    public static let epub = UTType(_identifier: "org.idpf.epub-container")
    public static let log = UTType(_identifier: "public.log")
    public static let ahap = UTType(_identifier: "com.apple.haptics.ahap")
    public static let geoJSON = UTType(_identifier: "public.geojson")
    public static let linkPresentationMetadata = UTType(_identifier: "com.apple.linkpresentation.metadata")
}

// MARK: - Registry

struct _UTDeclaration: Sendable {
    var identifier: String
    var conformsTo: [String]
    var extensions: [String]
    var mimeTypes: [String]
    var description: String?
    var isDynamic = false
}

/// The declared types: iOS's system declarations (the common ones), plus those the app declares at run time.
final class _UTRegistry: @unchecked Sendable {
    static let shared = _UTRegistry()
    private let lock = NSLock()
    private var byID: [String: _UTDeclaration] = [:]
    private var order: [String] = []

    private init() {
        for d in Self.system { register(d, replacing: true) }
    }

    func register(_ d: _UTDeclaration, replacing: Bool) {
        lock.lock(); defer { lock.unlock() }
        let key = d.identifier.lowercased()
        if byID[key] != nil && !replacing { return }
        if byID[key] == nil { order.append(key) }
        byID[key] = d
    }

    func declaration(_ id: String) -> _UTDeclaration? {
        lock.lock(); defer { lock.unlock() }
        return byID[id.lowercased()]
    }

    /// The identifier and everything it conforms to, transitively (lowercased).
    func ancestors(_ id: String) -> Set<String> {
        var seen: Set<String> = []
        var queue = [id.lowercased()]
        while let next = queue.popLast() {
            guard seen.insert(next).inserted else { continue }
            if let d = declaration(next) { queue.append(contentsOf: d.conformsTo.map { $0.lowercased() }) }
        }
        return seen
    }

    func conforms(_ id: String, to other: String) -> Bool { ancestors(id).contains(other.lowercased()) }

    func types(tag: String, tagClass: UTTagClass) -> [String] {
        lock.lock(); defer { lock.unlock() }
        var preferred: [String] = [], others: [String] = []
        for key in order {
            guard let d = byID[key], !d.isDynamic else { continue }
            let list = tagClass == .mimeType ? d.mimeTypes : tagClass == .filenameExtension ? d.extensions : []
            if list.first == tag { preferred.append(d.identifier) } else if list.contains(tag) { others.append(d.identifier) }
        }
        return preferred + others
    }

    private static func t(_ id: String, _ conforms: [String], ext: [String] = [], mime: [String] = [], _ description: String? = nil) -> _UTDeclaration {
        _UTDeclaration(identifier: id, conformsTo: conforms, extensions: ext, mimeTypes: mime, description: description)
    }

    static let system: [_UTDeclaration] = [
        t("public.item", [], "item"),
        t("public.content", [], "content"),
        t("public.composite-content", ["public.content"], "composite content"),
        t("public.data", ["public.item"], mime: ["application/octet-stream"], "data"),
        t("public.disk-image", ["public.data", "public.archive"], "disk image"),
        t("public.directory", ["public.item"], "folder"),
        t("public.folder", ["public.directory"], "folder"),
        t("public.volume", ["public.folder"], "volume"),
        t("com.apple.package", ["public.directory"], "package"),
        t("com.apple.bundle", ["public.directory"], "bundle"),
        t("com.apple.plugin", ["com.apple.bundle", "com.apple.package"], "plug-in"),
        t("com.apple.metadata-importer", ["com.apple.plugin"]),
        t("com.apple.quicklook-generator", ["com.apple.plugin"]),
        t("com.apple.xpc-service", ["com.apple.bundle", "com.apple.package"]),
        t("com.apple.framework", ["com.apple.bundle"], ext: ["framework"]),
        t("com.apple.application", ["public.executable"], "application"),
        t("com.apple.application-bundle", ["com.apple.application", "com.apple.bundle", "com.apple.package"], ext: ["app"]),
        t("com.apple.application-and-system-extension", ["com.apple.xpc-service"], ext: ["appex"]),
        t("com.apple.systempreference.prefpane", ["com.apple.package", "com.apple.bundle"], ext: ["prefpane"]),
        t("com.apple.resolvable", []),
        t("public.symlink", ["public.item", "com.apple.resolvable"]),
        t("com.apple.mount-point", ["public.item", "com.apple.resolvable"]),
        t("com.apple.alias-file", ["public.data", "com.apple.resolvable"]),
        t("com.apple.bookmark", ["public.data", "com.apple.resolvable"]),
        t("public.executable", ["public.item"], "executable"),
        t("public.unix-executable", ["public.data", "public.executable"]),
        t("com.microsoft.windows-executable", ["public.data", "public.executable"], ext: ["exe"], mime: ["application/x-msdownload"]),
        t("public.url", ["public.data"], "URL"),
        t("public.file-url", ["public.url"], "file URL"),
        t("public.bookmark", ["public.data"]),
        t("com.apple.internet-location", ["public.data"], ext: ["inetloc"]),
        t("com.microsoft.internet-shortcut", ["public.data"], ext: ["url"]),
        t("public.text", ["public.data", "public.content"], mime: ["text/*"], "text"),
        t("public.plain-text", ["public.text"], ext: ["txt", "text"], mime: ["text/plain"], "plain text"),
        t("public.utf8-plain-text", ["public.plain-text"], mime: ["text/plain;charset=utf-8"], "Unicode text"),
        t("public.utf16-external-plain-text", ["public.plain-text"]),
        t("public.utf16-plain-text", ["public.plain-text"]),
        t("public.delimited-values-text", ["public.text"]),
        t("public.comma-separated-values-text", ["public.delimited-values-text"], ext: ["csv"], mime: ["text/csv", "text/comma-separated-values"], "CSV"),
        t("public.tab-separated-values-text", ["public.delimited-values-text"], ext: ["tsv"], mime: ["text/tab-separated-values"]),
        t("public.utf8-tab-separated-values-text", ["public.tab-separated-values-text"]),
        t("public.rtf", ["public.text"], ext: ["rtf"], mime: ["text/rtf", "application/rtf"], "rich text"),
        t("public.html", ["public.text"], ext: ["html", "htm"], mime: ["text/html"], "HTML"),
        t("public.xml", ["public.text"], ext: ["xml"], mime: ["application/xml", "text/xml"], "XML"),
        t("public.yaml", ["public.text"], ext: ["yaml", "yml"], mime: ["application/x-yaml"], "YAML"),
        t("public.css", ["public.text"], ext: ["css"], mime: ["text/css"], "CSS"),
        t("public.source-code", ["public.plain-text"], "source code"),
        t("public.assembly-source", ["public.source-code"], ext: ["s"]),
        t("public.c-source", ["public.source-code"], ext: ["c"], mime: ["text/x-csrc"]),
        t("public.objective-c-source", ["public.source-code"], ext: ["m"]),
        t("public.swift-source", ["public.source-code"], ext: ["swift"], mime: ["text/x-swift"]),
        t("public.c-plus-plus-source", ["public.source-code"], ext: ["cpp", "cc", "cxx"], mime: ["text/x-c++src"]),
        t("public.objective-c-plus-plus-source", ["public.source-code"], ext: ["mm"]),
        t("public.c-header", ["public.source-code"], ext: ["h"], mime: ["text/x-chdr"]),
        t("public.c-plus-plus-header", ["public.source-code"], ext: ["hpp", "hh", "hxx"]),
        t("public.script", ["public.source-code"]),
        t("com.apple.applescript.text", ["public.script"], ext: ["applescript"]),
        t("com.netscape.javascript-source", ["public.script"], ext: ["js"], mime: ["text/javascript", "application/javascript"], "JavaScript"),
        t("public.shell-script", ["public.script"], ext: ["sh"], mime: ["application/x-sh", "text/x-shellscript"]),
        t("public.python-script", ["public.script"], ext: ["py"], mime: ["text/x-python"]),
        t("public.ruby-script", ["public.script"], ext: ["rb"], mime: ["text/x-ruby"]),
        t("public.perl-script", ["public.script"], ext: ["pl", "pm"], mime: ["text/x-perl"]),
        t("public.php-script", ["public.script"], ext: ["php"], mime: ["application/x-php"]),
        t("public.make-source", ["public.script"]),
        t("public.json", ["public.text"], ext: ["json"], mime: ["application/json"], "JSON"),
        t("public.geojson", ["public.json"], ext: ["geojson"], mime: ["application/geo+json"]),
        t("com.apple.property-list", ["public.data"], ext: ["plist"], "property list"),
        t("com.apple.xml-property-list", ["public.xml", "com.apple.property-list"]),
        t("com.apple.binary-property-list", ["com.apple.property-list"]),
        t("com.adobe.pdf", ["public.data", "public.composite-content"], ext: ["pdf"], mime: ["application/pdf"], "PDF document"),
        t("com.apple.rtfd", ["com.apple.package", "public.composite-content"], ext: ["rtfd"]),
        t("com.apple.flat-rtfd", ["public.data", "public.composite-content"], ext: ["rtfd"]),
        t("com.apple.webarchive", ["public.data", "public.composite-content"], ext: ["webarchive"], mime: ["application/x-webarchive"]),
        t("public.image", ["public.data", "public.content"], mime: ["image/*"], "image"),
        t("public.jpeg", ["public.image"], ext: ["jpeg", "jpg", "jpe"], mime: ["image/jpeg", "image/jpg"], "JPEG image"),
        t("public.tiff", ["public.image"], ext: ["tiff", "tif"], mime: ["image/tiff"], "TIFF image"),
        t("com.compuserve.gif", ["public.image"], ext: ["gif"], mime: ["image/gif"], "GIF image"),
        t("public.png", ["public.image"], ext: ["png"], mime: ["image/png"], "PNG image"),
        t("com.apple.icns", ["public.image"], ext: ["icns"]),
        t("com.microsoft.bmp", ["public.image"], ext: ["bmp"], mime: ["image/bmp"], "Windows bitmap image"),
        t("com.microsoft.ico", ["public.image"], ext: ["ico"], mime: ["image/vnd.microsoft.icon", "image/x-icon"]),
        t("public.camera-raw-image", ["public.image"], ext: ["dng"], mime: ["image/x-adobe-dng"]),
        t("public.svg-image", ["public.image"], ext: ["svg"], mime: ["image/svg+xml"], "SVG image"),
        t("com.apple.live-photo", []),
        t("public.heif", ["public.image"], ext: ["heif", "hif"], mime: ["image/heif"], "HEIF image"),
        t("public.heic", ["public.heif"], ext: ["heic"], mime: ["image/heic"], "HEIC image"),
        t("org.webmproject.webp", ["public.image"], ext: ["webp"], mime: ["image/webp"], "WebP image"),
        t("public.3d-content", ["public.content"]),
        t("com.pixar.universal-scene-description", ["public.3d-content", "public.data"], ext: ["usd"]),
        t("com.pixar.universal-scene-description-mobile", ["public.3d-content", "public.data", "public.zip-archive"], ext: ["usdz"], mime: ["model/vnd.usdz+zip"]),
        t("com.apple.reality", ["public.data"], ext: ["reality"]),
        t("com.apple.scenekit.scene", ["public.3d-content", "public.data"], ext: ["scn"]),
        t("com.apple.arobject", ["public.data"], ext: ["arobject"]),
        t("public.audiovisual-content", ["public.data", "public.content"], "audiovisual content"),
        t("public.movie", ["public.audiovisual-content"], mime: ["video/*"], "movie"),
        t("public.video", ["public.movie"], "video"),
        t("public.audio", ["public.audiovisual-content"], mime: ["audio/*"], "audio"),
        t("com.apple.quicktime-movie", ["public.movie"], ext: ["mov", "qt"], mime: ["video/quicktime"], "QuickTime movie"),
        t("public.mpeg", ["public.movie"], ext: ["mpg", "mpeg"], mime: ["video/mpeg"]),
        t("public.mpeg-2-video", ["public.movie"], ext: ["m2v"], mime: ["video/mpeg2"]),
        t("public.mpeg-2-transport-stream", ["public.movie"], ext: ["ts"], mime: ["video/mp2t"]),
        t("public.mp3", ["public.audio"], ext: ["mp3"], mime: ["audio/mpeg", "audio/mp3"], "MP3 audio"),
        t("public.mpeg-4", ["public.movie"], ext: ["mp4", "mpeg4"], mime: ["video/mp4"], "MPEG-4 movie"),
        t("public.mpeg-4-audio", ["public.mpeg-4", "public.audio"], ext: ["m4a"], mime: ["audio/mp4", "audio/m4a"], "MPEG-4 audio"),
        t("com.apple.protected-mpeg-4-audio", ["public.audio"], ext: ["m4p"]),
        t("com.apple.protected-mpeg-4-video", ["com.apple.m4v-video"], ext: ["m4v"]),
        t("com.apple.m4v-video", ["public.movie"], ext: ["m4v"], mime: ["video/x-m4v"]),
        t("public.avi", ["public.movie"], ext: ["avi"], mime: ["video/avi", "video/x-msvideo"]),
        t("public.aiff-audio", ["public.audio"], ext: ["aiff", "aif"], mime: ["audio/aiff", "audio/x-aiff"]),
        t("com.microsoft.waveform-audio", ["public.audio"], ext: ["wav", "wave"], mime: ["audio/wav", "audio/x-wav", "audio/vnd.wave"]),
        t("public.midi-audio", ["public.audio"], ext: ["mid", "midi"], mime: ["audio/midi", "audio/x-midi"]),
        t("org.webmproject.webm", ["public.movie"], ext: ["webm"], mime: ["video/webm"]),
        t("public.3gpp", ["public.movie"], ext: ["3gp", "3gpp"], mime: ["video/3gpp"]),
        t("org.xiph.ogg-audio", ["public.audio"], ext: ["ogg", "oga"], mime: ["audio/ogg"]),
        t("public.playlist", []),
        t("public.m3u-playlist", ["public.text", "public.playlist"], ext: ["m3u", "m3u8"], mime: ["audio/mpegurl", "audio/x-mpegurl"]),
        t("public.archive", ["public.data"], "archive"),
        t("org.gnu.gnu-zip-archive", ["public.data", "public.archive"], ext: ["gz", "gzip"], mime: ["application/gzip", "application/x-gzip"]),
        t("public.bzip2-archive", ["public.data", "public.archive"], ext: ["bz2", "bzip2"], mime: ["application/x-bzip2"]),
        t("public.zip-archive", ["com.pkware.zip-archive"], ext: ["zip"], mime: ["application/zip"], "ZIP archive"),
        t("com.pkware.zip-archive", ["public.data", "public.archive"]),
        t("com.apple.archive", ["public.data", "public.archive"], ext: ["aar"]),
        t("public.tar-archive", ["public.data", "public.archive"], ext: ["tar"], mime: ["application/x-tar"]),
        t("public.spreadsheet", ["public.content"], "spreadsheet"),
        t("public.presentation", ["public.composite-content"], "presentation"),
        t("public.database", []),
        t("public.message", []),
        t("public.contact", []),
        t("public.vcard", ["public.text", "public.contact"], ext: ["vcf", "vcard"], mime: ["text/vcard", "text/x-vcard"], "vCard"),
        t("public.to-do-item", []),
        t("public.calendar-event", []),
        t("com.apple.ical.ics", ["public.data", "public.calendar-event"], ext: ["ics"], mime: ["text/calendar"]),
        t("public.email-message", ["public.data", "public.message"], ext: ["eml"], mime: ["message/rfc822"]),
        t("public.font", ["public.data"], mime: ["font/*"], "font"),
        t("public.truetype-ttf-font", ["public.font"], ext: ["ttf"], mime: ["font/ttf"]),
        t("public.opentype-font", ["public.font"], ext: ["otf"], mime: ["font/otf"]),
        t("com.rsa.pkcs-12", ["public.data"], ext: ["p12", "pfx"], mime: ["application/x-pkcs12"]),
        t("public.x509-certificate", ["public.data"], ext: ["cer", "crt", "der"], mime: ["application/x-x509-ca-cert"]),
        t("org.idpf.epub-container", ["public.zip-archive", "public.composite-content"], ext: ["epub"], mime: ["application/epub+zip"], "EPUB"),
        t("public.log", ["public.plain-text"], ext: ["log"]),
        t("com.apple.haptics.ahap", ["public.json"], ext: ["ahap"]),
        t("com.apple.linkpresentation.metadata", ["public.data"]),
        t("org.openxmlformats.wordprocessingml.document", ["public.data", "public.composite-content", "public.zip-archive"], ext: ["docx"],
          mime: ["application/vnd.openxmlformats-officedocument.wordprocessingml.document"], "Word document"),
        t("org.openxmlformats.spreadsheetml.sheet", ["public.data", "public.spreadsheet", "public.zip-archive"], ext: ["xlsx"],
          mime: ["application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"], "Excel workbook"),
        t("org.openxmlformats.presentationml.presentation", ["public.data", "public.presentation", "public.zip-archive"], ext: ["pptx"],
          mime: ["application/vnd.openxmlformats-officedocument.presentationml.presentation"], "PowerPoint presentation"),
        t("com.microsoft.word.doc", ["public.data", "public.composite-content"], ext: ["doc"], mime: ["application/msword"]),
        t("com.microsoft.excel.xls", ["public.data", "public.spreadsheet"], ext: ["xls"], mime: ["application/vnd.ms-excel"]),
        t("com.microsoft.powerpoint.ppt", ["public.data", "public.presentation"], ext: ["ppt"], mime: ["application/vnd.ms-powerpoint"]),
        t("public.markdown", ["public.plain-text"], ext: ["md", "markdown"], mime: ["text/markdown"], "Markdown"),
        // UIKit's own pasteboard types.
        t("com.apple.uikit.image", ["public.image"]),
        t("com.apple.uikit.color", ["public.data"]),
        t("com.apple.uikit.attributedstring", ["public.data"]),
    ]
}
