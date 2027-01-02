import Foundation
import CoreMedia
import UIKitPlatform

/// One of the alternatives of a media selection group: a track of a file (an audio language, a subtitle track) or
/// a rendition an HTTP Live Streaming playlist lists (`EXT-X-MEDIA`).
open class AVMediaSelectionOption: NSObject, NSCopying, @unchecked Sendable {
    let _mediaType: AVMediaType
    let _subTypes: [NSNumber]
    let _characteristics: [AVMediaCharacteristic]
    let _language: String?
    let _extendedTag: String?
    let _name: String?
    let _metadata: [AVMetadataItem]
    let _isPlayable: Bool
    /// The file's track, for options of file assets.
    let _trackID: CMPersistentTrackID?
    /// The playlist's rendition (its `TYPE`, `GROUP-ID` and `NAME`), for options of streams.
    let _rendition: String?
    /// Tracks this one follows or is followed by (`folw`, `forc` and `fall` references).
    let _associatedTrackIDs: [CMPersistentTrackID]

    init(mediaType: AVMediaType, subTypes: [NSNumber] = [], characteristics: [AVMediaCharacteristic], language: String?,
         extendedTag: String?, name: String? = nil, metadata: [AVMetadataItem] = [], isPlayable: Bool = true,
         trackID: CMPersistentTrackID? = nil, rendition: String? = nil, associatedTrackIDs: [CMPersistentTrackID] = []) {
        _mediaType = mediaType
        _subTypes = subTypes
        _characteristics = characteristics
        _language = language
        _extendedTag = extendedTag
        _name = name
        _metadata = metadata
        _isPlayable = isPlayable
        _trackID = trackID
        _rendition = rendition
        _associatedTrackIDs = associatedTrackIDs
        super.init()
    }

    open var mediaType: AVMediaType { _mediaType }
    /// The codecs of the option's media, as four-character codes.
    open var mediaSubTypes: [NSNumber] { _subTypes }

    open func hasMediaCharacteristic(_ mediaCharacteristic: AVMediaCharacteristic) -> Bool { _characteristics.contains(mediaCharacteristic) }

    open var isPlayable: Bool { _isPlayable }
    open var extendedLanguageTag: String? { _extendedTag ?? _language.flatMap(_MediaLanguage.tag(fromISO639:)) }
    open var locale: Locale? { extendedLanguageTag.map { Locale(identifier: $0) } }
    open var commonMetadata: [AVMetadataItem] { _metadata.compactMap { $0._asCommon() } }
    open var availableMetadataFormats: [String] { _AssetInfo.formats(of: _metadata).map(\.rawValue) }

    open func metadata(forFormat format: String) -> [AVMetadataItem] { _metadata.filter { $0._format.rawValue == format } }

    /// The option of the other group that goes with this one: the subtitles a dubbed audio track names, or the
    /// forced subtitles of a language.
    open func associatedMediaSelectionOption(in mediaSelectionGroup: AVMediaSelectionGroup) -> AVMediaSelectionOption? {
        if let trackID = _trackID {
            if let option = mediaSelectionGroup._options.first(where: { $0._trackID.map(_associatedTrackIDs.contains) ?? false }) {
                return option
            }
            return mediaSelectionGroup._options.first { $0._associatedTrackIDs.contains(trackID) }
        }
        guard let language = extendedLanguageTag else { return nil }
        return mediaSelectionGroup._options.first { $0.extendedLanguageTag == language && $0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }
    }

    /// A value that names the option within its group, for `AVMediaSelectionGroup.mediaSelectionOption(withPropertyList:)`.
    open func propertyList() -> Any {
        var list: [String: Any] = ["MediaType": _mediaType.rawValue]
        if let trackID = _trackID { list["TrackID"] = NSNumber(value: trackID) }
        if let rendition = _rendition { list["Rendition"] = rendition }
        if let tag = extendedLanguageTag { list["LanguageTag"] = tag }
        return list as NSDictionary
    }

    /// The option's name in a locale's language: the rendition's name, else its language's name.
    open func displayName(with locale: Locale) -> String {
        if let name = _name, !name.isEmpty { return name }
        if let tag = extendedLanguageTag, let name = locale.localizedString(forIdentifier: tag) ?? locale.localizedString(forLanguageCode: tag) {
            return name
        }
        return _MediaLanguage.unknown(in: locale)
    }

    open var displayName: String { displayName(with: .current) }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVMediaSelectionOption else { return false }
        if other === self { return true }
        return other._mediaType == _mediaType && other._trackID == _trackID && other._rendition == _rendition && other._language == _language
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(_mediaType.rawValue)
        hasher.combine(_trackID)
        hasher.combine(_rendition)
        return hasher.finalize()
    }

    open override var description: String { "<AVMediaSelectionOption \(_mediaType.rawValue) \(extendedLanguageTag ?? "und") \(displayName)>" }
}

/// Alternatives of which at most one plays at a time: an asset's audio languages (`.audible`) or subtitles
/// (`.legible`).
open class AVMediaSelectionGroup: NSObject, NSCopying, @unchecked Sendable {
    let _options: [AVMediaSelectionOption]
    let _default: AVMediaSelectionOption?
    let _allowsEmpty: Bool
    /// The characteristic the group was made for, and the file's alternate group number (0 when there's none).
    let _key: String

    init(options: [AVMediaSelectionOption], defaultOption: AVMediaSelectionOption?, allowsEmptySelection: Bool, key: String) {
        _options = options
        _default = defaultOption
        _allowsEmpty = allowsEmptySelection
        _key = key
        super.init()
    }

    open var options: [AVMediaSelectionOption] { _options }
    open var defaultOption: AVMediaSelectionOption? { _default }
    /// Whether no option at all may be chosen: true for subtitles, false for sound.
    open var allowsEmptySelection: Bool { _allowsEmpty }
    /// Nil: no asset here has a custom selection scheme.
    open var customMediaSelectionScheme: AVCustomMediaSelectionScheme? { nil }

    open func mediaSelectionOption(withPropertyList plist: Any) -> AVMediaSelectionOption? {
        guard let list = plist as? [String: Any] ?? (plist as? NSDictionary as? [String: Any]) else { return nil }
        if let trackID = (list["TrackID"] as? NSNumber)?.int32Value ?? (list["TrackID"] as? Int32) {
            return _options.first { $0._trackID == trackID }
        }
        if let rendition = list["Rendition"] as? String { return _options.first { $0._rendition == rendition } }
        return nil
    }

    open class func playableMediaSelectionOptions(from mediaSelectionOptions: [AVMediaSelectionOption]) -> [AVMediaSelectionOption] {
        mediaSelectionOptions.filter(\.isPlayable)
    }

    /// The options in one of the languages, ordered as the languages are (best match first); options of other
    /// languages are left out.
    open class func mediaSelectionOptions(from mediaSelectionOptions: [AVMediaSelectionOption],
                                          filteredAndSortedAccordingToPreferredLanguages preferredLanguages: [String]) -> [AVMediaSelectionOption] {
        var result: [AVMediaSelectionOption] = []
        for language in preferredLanguages {
            for option in mediaSelectionOptions where !result.contains(where: { $0 === option }) {
                if let tag = option.extendedLanguageTag, _MediaLanguage.matches(tag, language) { result.append(option) }
            }
        }
        return result
    }

    open class func mediaSelectionOptions(from mediaSelectionOptions: [AVMediaSelectionOption], with locale: Locale) -> [AVMediaSelectionOption] {
        mediaSelectionOptions.filter { option in option.extendedLanguageTag.map { _MediaLanguage.matches($0, locale.identifier) } ?? false }
    }

    open class func mediaSelectionOptions(from mediaSelectionOptions: [AVMediaSelectionOption],
                                          withMediaCharacteristics mediaCharacteristics: [AVMediaCharacteristic]) -> [AVMediaSelectionOption] {
        mediaSelectionOptions.filter { option in mediaCharacteristics.allSatisfy(option.hasMediaCharacteristic) }
    }

    open class func mediaSelectionOptions(from mediaSelectionOptions: [AVMediaSelectionOption],
                                          withoutMediaCharacteristics mediaCharacteristics: [AVMediaCharacteristic]) -> [AVMediaSelectionOption] {
        mediaSelectionOptions.filter { option in !mediaCharacteristics.contains(where: option.hasMediaCharacteristic) }
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVMediaSelectionGroup else { return false }
        return other === self || (other._key == _key && other._options == _options)
    }

    open override var hash: Int { _key.hashValue }

    /// The option the group's selection should be for a set of preferences: the first playable option in a
    /// preferred language that has the most preferred characteristics, else (where the group can't be empty) its
    /// default.
    func _bestOption(languages: [String], characteristics: [AVMediaCharacteristic]) -> AVMediaSelectionOption? {
        let playable = Self.playableMediaSelectionOptions(from: _options)
        let candidates = Self.mediaSelectionOptions(from: playable, filteredAndSortedAccordingToPreferredLanguages: languages)
        func score(_ option: AVMediaSelectionOption) -> Int { characteristics.filter(option.hasMediaCharacteristic).count }
        let forced = AVMediaCharacteristic.containsOnlyForcedSubtitles
        if !characteristics.isEmpty, let best = candidates.max(by: { score($0) < score($1) }), score(best) > 0 { return best }
        if _allowsEmpty {
            // Subtitles are left off unless the preferences ask for them; forced ones still follow the language.
            if characteristics.isEmpty { return candidates.first { $0.hasMediaCharacteristic(forced) } }
            return candidates.first { !$0.hasMediaCharacteristic(forced) }
        }
        return candidates.first ?? _default ?? playable.first
    }
}

/// An option chosen in each of an asset's media selection groups.
open class AVMediaSelection: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    private weak var _asset: AVAsset?
    var _chosen: [String: AVMediaSelectionOption?]
    let _automatic: Set<String>

    init(asset: AVAsset?, chosen: [String: AVMediaSelectionOption?], automatic: Set<String> = []) {
        _asset = asset
        _chosen = chosen
        _automatic = automatic
        super.init()
    }

    open var asset: AVAsset? { _asset }

    /// The chosen option, or the group's default when nothing was chosen in it.
    open func selectedMediaOption(in mediaSelectionGroup: AVMediaSelectionGroup) -> AVMediaSelectionOption? {
        if let chosen = _chosen[mediaSelectionGroup._key] { return chosen }
        return mediaSelectionGroup._allowsEmpty ? nil : mediaSelectionGroup._default
    }

    /// Whether a player's selection criteria choose the group's option (true until one is picked by hand).
    open func mediaSelectionCriteriaCanBeAppliedAutomatically(to mediaSelectionGroup: AVMediaSelectionGroup) -> Bool {
        _automatic.contains(mediaSelectionGroup._key)
    }

    open func copy(with zone: NSZone? = nil) -> Any { AVMediaSelection(asset: _asset, chosen: _chosen, automatic: _automatic) }

    open func mutableCopy(with zone: NSZone? = nil) -> Any { AVMutableMediaSelection(asset: _asset, chosen: _chosen, automatic: _automatic) }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVMediaSelection else { return false }
        return other._asset === _asset && other._chosen.mapValues { $0.map(ObjectIdentifier.init) } == _chosen.mapValues { $0.map(ObjectIdentifier.init) }
    }

    open override var hash: Int { _chosen.count }
}

open class AVMutableMediaSelection: AVMediaSelection, @unchecked Sendable {
    /// Chooses an option of the group (nil for none, where the group allows it).
    open func select(_ mediaSelectionOption: AVMediaSelectionOption?, in mediaSelectionGroup: AVMediaSelectionGroup) {
        if let option = mediaSelectionOption, !mediaSelectionGroup._options.contains(where: { $0 === option || $0 == option }) { return }
        if mediaSelectionOption == nil, !mediaSelectionGroup._allowsEmpty { return }
        _chosen[mediaSelectionGroup._key] = .some(mediaSelectionOption)
    }
}

/// The languages and characteristics a player prefers when it picks an item's options itself.
open class AVPlayerMediaSelectionCriteria: NSObject, @unchecked Sendable {
    let _languages: [String]?
    let _preferred: [AVMediaCharacteristic]?
    let _principal: [AVMediaCharacteristic]?

    public init(preferredLanguages: [String]?, preferredMediaCharacteristics: [AVMediaCharacteristic]?) {
        _languages = preferredLanguages
        _preferred = preferredMediaCharacteristics
        _principal = nil
        super.init()
    }

    public init(principalMediaCharacteristics: [AVMediaCharacteristic]?, preferredLanguages: [String]?,
                preferredMediaCharacteristics: [AVMediaCharacteristic]?) {
        _languages = preferredLanguages
        _preferred = preferredMediaCharacteristics
        _principal = principalMediaCharacteristics
        super.init()
    }

    open var preferredLanguages: [String]? { _languages }
    open var preferredMediaCharacteristics: [AVMediaCharacteristic]? { _preferred }
    open var principalMediaCharacteristics: [AVMediaCharacteristic]? { _principal }
}

enum _MediaLanguage {
    /// ISO 639-2 three-letter codes (what MP4 files and Android store) for the languages that have a two-letter code.
    private static let twoLetter: [String: String] = [
        "eng": "en", "fra": "fr", "fre": "fr", "deu": "de", "ger": "de", "spa": "es", "ita": "it", "por": "pt", "nld": "nl",
        "dut": "nl", "rus": "ru", "jpn": "ja", "zho": "zh", "chi": "zh", "kor": "ko", "ara": "ar", "hin": "hi", "ben": "bn",
        "tur": "tr", "pol": "pl", "swe": "sv", "nor": "no", "nob": "nb", "nno": "nn", "dan": "da", "fin": "fi", "ces": "cs",
        "cze": "cs", "slk": "sk", "slo": "sk", "hun": "hu", "ron": "ro", "rum": "ro", "ell": "el", "gre": "el", "heb": "he",
        "tha": "th", "vie": "vi", "ind": "id", "msa": "ms", "may": "ms", "ukr": "uk", "bul": "bg", "hrv": "hr", "srp": "sr",
        "slv": "sl", "cat": "ca", "eus": "eu", "baq": "eu", "glg": "gl", "isl": "is", "ice": "is", "lit": "lt", "lav": "lv",
        "est": "et", "fas": "fa", "per": "fa", "urd": "ur", "tam": "ta", "tel": "te", "mar": "mr", "guj": "gu", "kan": "kn",
        "mal": "ml", "pan": "pa", "fil": "fil", "tgl": "tl", "swa": "sw", "afr": "af", "zul": "zu", "cym": "cy", "wel": "cy",
        "gle": "ga", "mlt": "mt", "sqi": "sq", "alb": "sq", "mkd": "mk", "mac": "mk", "bel": "be", "kaz": "kk", "uzb": "uz",
        "aze": "az", "hye": "hy", "arm": "hy", "kat": "ka", "geo": "ka", "mon": "mn", "nep": "ne", "sin": "si", "khm": "km",
        "lao": "lo", "mya": "my", "bur": "my", "amh": "am", "som": "so", "yor": "yo", "ibo": "ig", "hau": "ha",
    ]

    /// The BCP 47 tag of an ISO 639-2 code, or nil for an undetermined language (`und`, empty).
    static func tag(fromISO639 code: String) -> String? {
        let lower = code.lowercased()
        guard !lower.isEmpty, lower != "und", lower != "zxx", lower != "mul" else { return nil }
        return twoLetter[lower] ?? lower
    }

    /// Whether an option's tag is in a preferred language (`en` matches `en-GB` either way).
    static func matches(_ tag: String, _ preferred: String) -> Bool {
        func parts(_ s: String) -> [String] { s.replacingOccurrences(of: "_", with: "-").lowercased().split(separator: "-").map(String.init) }
        let a = parts(tag), b = parts(preferred)
        guard let first = a.first, first == b.first else { return false }
        let shorter = min(a.count, b.count)
        return Array(a.prefix(shorter)) == Array(b.prefix(shorter)) || shorter == 1
    }

    static func unknown(in locale: Locale) -> String {
        locale.localizedString(forLanguageCode: "und") ?? "Unknown Language"
    }
}

// MARK: Assets

extension AVAsset {
    /// The asset's media selection groups: subtitles (`.legible`) and sound (`.audible`). A file's tracks of one kind
    /// that share an alternate group (`tkhd`) make a group; without alternate groups, a file's subtitle tracks make
    /// one, and so do its audio tracks when there are several. A stream's groups are its playlist's renditions.
    func _selectionGroups() -> [AVMediaSelectionGroup] {
        if let playlist = _streamPlaylist() { return playlist.selectionGroups() }
        guard let info = _infoNow() else { return [] }
        var groups: [AVMediaSelectionGroup] = []
        for (characteristic, types) in [(AVMediaCharacteristic.audible, [AVMediaType.audio]),
                                        (.legible, [.subtitle, .closedCaption, .text])] {
            let tracks = info.tracks.filter { types.contains($0.mediaType) }
            guard !tracks.isEmpty else { continue }
            var byGroup: [Int16: [_TrackInfo]] = [:]
            for track in tracks { byGroup[track.alternateGroup, default: []].append(track) }
            let numbered = byGroup.keys.filter { $0 != 0 }.sorted()
            var sets: [(Int16, [_TrackInfo])] = numbered.map { ($0, byGroup[$0]!) }
            if sets.isEmpty, characteristic == .legible || tracks.count > 1 { sets = [(0, tracks)] }
            for (number, members) in sets {
                let options = members.map { track -> AVMediaSelectionOption in
                    var traits = track.characteristics
                    if track.associations[.forcedSubtitlesOnly] != nil, characteristic == .legible { traits.append(.containsOnlyForcedSubtitles) }
                    let related = track.associations.filter { [.selectionFollower, .forcedSubtitlesOnly, .audioFallback].contains($0.key) }.values.flatMap { $0 }
                    return AVMediaSelectionOption(mediaType: track.mediaType,
                                                  subTypes: track.codec.map { [NSNumber(value: _FourCC.value($0))] } ?? [],
                                                  characteristics: traits, language: track.languageCode, extendedTag: track.extendedLanguageTag,
                                                  metadata: track.metadata, isPlayable: track.isDecodable, trackID: track.trackID,
                                                  associatedTrackIDs: related)
                }
                let enabled = zip(members, options).first { $0.0.isEnabled }?.1
                let fallback: AVMediaSelectionOption? = characteristic == .legible ? nil : options.first
                groups.append(AVMediaSelectionGroup(options: options, defaultOption: enabled ?? fallback,
                                                    allowsEmptySelection: characteristic == .legible,
                                                    key: "\(characteristic.rawValue)#\(number)"))
            }
        }
        return groups
    }

    func _selectionCharacteristicsFromGroups() -> [AVMediaCharacteristic] {
        var result: [AVMediaCharacteristic] = []
        for group in _selectionGroups() {
            let characteristic: AVMediaCharacteristic = group._key.hasPrefix(AVMediaCharacteristic.legible.rawValue) ? .legible
                : group._key.hasPrefix(AVMediaCharacteristic.visual.rawValue) ? .visual : .audible
            if !result.contains(characteristic) { result.append(characteristic) }
        }
        return result
    }

    func _group(for characteristic: AVMediaCharacteristic) -> AVMediaSelectionGroup? {
        _selectionGroups().first { $0._key.hasPrefix(characteristic.rawValue + "#") }
    }

    /// Loads what the selection groups come from: a stream's multivariant playlist, or else the file's tracks.
    func _loadSelectionSource() async throws {
        await _loadStreamPlaylist()
        if _playlist.value ?? nil != nil { return }
        _ = try await _loadInfo()
    }

    open func loadMediaSelectionGroup(for mediaCharacteristic: AVMediaCharacteristic) async throws -> AVMediaSelectionGroup? {
        try await _loadSelectionSource()
        return _group(for: mediaCharacteristic)
    }

    open func loadMediaSelectionGroup(for mediaCharacteristic: AVMediaCharacteristic,
                                      completionHandler: @escaping @Sendable (AVMediaSelectionGroup?, (any Error)?) -> Void) {
        Task {
            do { completionHandler(try await self.loadMediaSelectionGroup(for: mediaCharacteristic), nil) } catch { completionHandler(nil, error) }
        }
    }

    func _preferredSelection() -> AVMediaSelection {
        var chosen: [String: AVMediaSelectionOption?] = [:]
        for group in _selectionGroups() { chosen[group._key] = .some(group._allowsEmpty ? nil : group._default) }
        return AVMediaSelection(asset: self, chosen: chosen)
    }

    func _allSelections() -> [AVMediaSelection] {
        var combinations: [[String: AVMediaSelectionOption?]] = [[:]]
        for group in _selectionGroups() {
            var choices: [AVMediaSelectionOption?] = group._options.map { $0 }
            if group._allowsEmpty { choices.insert(nil, at: 0) }
            combinations = combinations.flatMap { partial in
                choices.map { choice -> [String: AVMediaSelectionOption?] in
                    var next = partial
                    next[group._key] = .some(choice)
                    return next
                }
            }
        }
        return combinations.map { AVMediaSelection(asset: self, chosen: $0) }
    }
}

/// A lazily filled value an asset keeps.
final class _AssetCache<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value?
    var value: Value? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

enum _FourCC {
    static func value(_ code: String) -> UInt32 {
        var result: UInt32 = 0
        for byte in code.utf8.prefix(4) { result = result << 8 | UInt32(byte) }
        for _ in code.utf8.count..<4 { result = result << 8 | 0x20 }
        return result
    }
}

extension AVPartialAsyncProperty where Root: AVAsset {
    public static var preferredMediaSelection: AVAsyncProperty<Root, AVMediaSelection> {
        AVAsyncProperty(key: "preferredMediaSelection") { asset in
            try await asset._loadSelectionSource()
            return asset._preferredSelection()
        }
    }

    public static var allMediaSelections: AVAsyncProperty<Root, [AVMediaSelection]> {
        AVAsyncProperty(key: "allMediaSelections") { asset in
            try await asset._loadSelectionSource()
            return asset._allSelections()
        }
    }
}

extension AVPartialAsyncProperty where Root: AVAssetTrack {
    public static var formatDescriptions: AVAsyncProperty<Root, [CMFormatDescription]> {
        AVAsyncProperty(key: "formatDescriptions") { track in track._formatDescriptions() }
    }

    public static var segments: AVAsyncProperty<Root, [AVAssetTrackSegment]> {
        AVAsyncProperty(key: "segments") { track in track.segments }
    }
}

// MARK: Player items

extension AVPlayerItem {
    /// Chooses an option of one of the asset's groups (nil for none, where the group allows it). Android's player
    /// switches to the option's track: the sound of an audio option; a subtitle option's track is selected in the
    /// player, which doesn't draw subtitles itself (`AVPlayerItemLegibleOutput` gets their text).
    open func select(_ mediaSelectionOption: AVMediaSelectionOption?, in mediaSelectionGroup: AVMediaSelectionGroup) {
        let selection = _mediaSelection.mutableCopy() as! AVMutableMediaSelection
        selection.select(mediaSelectionOption, in: mediaSelectionGroup)
        var automatic = selection._automatic
        automatic.remove(mediaSelectionGroup._key)
        _setSelection(AVMediaSelection(asset: asset, chosen: selection._chosen, automatic: automatic), changed: [mediaSelectionGroup])
    }

    /// Picks the group's option from the player's criteria for it (or the system's preferred languages), and
    /// keeps picking it that way.
    open func selectMediaOptionAutomatically(in mediaSelectionGroup: AVMediaSelectionGroup) {
        let option = _automaticOption(in: mediaSelectionGroup)
        var chosen = _mediaSelection._chosen
        chosen[mediaSelectionGroup._key] = .some(option)
        var automatic = _mediaSelection._automatic
        automatic.insert(mediaSelectionGroup._key)
        _setSelection(AVMediaSelection(asset: asset, chosen: chosen, automatic: automatic), changed: [mediaSelectionGroup])
    }

    open var currentMediaSelection: AVMediaSelection { _mediaSelection.copy() as! AVMediaSelection }

    /// The group's playable options.
    open func selectableMediaSelectionOptions(in mediaSelectionGroup: AVMediaSelectionGroup) -> [AVMediaSelectionOption] {
        AVMediaSelectionGroup.playableMediaSelectionOptions(from: mediaSelectionGroup._options)
    }

    @available(*, deprecated, message: "Use currentMediaSelection to obtain an instance of AVMediaSelection, which encapsulates the currently selected options in all groups")
    open func selectedMediaOption(in mediaSelectionGroup: AVMediaSelectionGroup) -> AVMediaSelectionOption? {
        _mediaSelection.selectedMediaOption(in: mediaSelectionGroup)
    }

    var _mediaSelection: AVMediaSelection {
        if let selection = _selectionStore.value { return selection }
        let made = AVMediaSelection(asset: asset, chosen: [:], automatic: Set(asset._selectionGroups().map(\._key)))
        _selectionStore.value = made
        return made
    }

    func _automaticOption(in group: AVMediaSelectionGroup) -> AVMediaSelectionOption? {
        let characteristic: AVMediaCharacteristic = group._key.hasPrefix(AVMediaCharacteristic.legible.rawValue) ? .legible : .audible
        let criteria = _player?.mediaSelectionCriteria(forMediaCharacteristic: characteristic)
        let languages = criteria?.preferredLanguages ?? Locale.preferredLanguages
        return group._bestOption(languages: languages, characteristics: criteria?.preferredMediaCharacteristics ?? [])
    }

    /// Applies the player's criteria to the groups still chosen automatically, once the item is ready.
    func _applyAutomaticSelection() {
        guard _player?.appliesMediaSelectionCriteriaAutomatically ?? false else { _applySelectionToPlayer(); return }
        var chosen = _mediaSelection._chosen
        var changed: [AVMediaSelectionGroup] = []
        for group in asset._selectionGroups() where _mediaSelection._automatic.contains(group._key) {
            let option = _automaticOption(in: group)
            if chosen[group._key].map({ $0 != option }) ?? true {
                chosen[group._key] = .some(option)
                changed.append(group)
            }
        }
        _setSelection(AVMediaSelection(asset: asset, chosen: chosen, automatic: _mediaSelection._automatic), changed: changed, notify: !changed.isEmpty)
    }

    private func _setSelection(_ selection: AVMediaSelection, changed: [AVMediaSelectionGroup], notify: Bool = true) {
        _selectionStore.value = selection
        _applySelectionToPlayer()
        if notify { NotificationCenter.default.post(name: AVPlayerItem.mediaSelectionDidChangeNotification, object: self) }
    }

    /// Selects the chosen options' tracks in Android's player: the nth audio or subtitle option of a file is the
    /// player's nth track of that kind.
    func _applySelectionToPlayer() {
        guard status == .readyToPlay, let player = _player, player.currentItem === self, let info = asset._infoNow() else { return }
        let selection = _mediaSelection
        for group in asset._selectionGroups() {
            let legible = group._key.hasPrefix(AVMediaCharacteristic.legible.rawValue)
            let kind: MediaPlayerTrack.Kind = legible ? .timedText : .audio
            let ordered = info.tracks.filter { legible ? [.subtitle, .closedCaption, .text].contains($0.mediaType) : $0.mediaType == .audio }
            let chosen = selection.selectedMediaOption(in: group)
            for option in group._options {
                guard let trackID = option._trackID, let position = ordered.firstIndex(where: { $0.trackID == trackID }) else { continue }
                let isChosen = chosen == option
                if isChosen || legible { player._selectNativeTrack(kind: kind, position: position, selected: isChosen) }
            }
        }
    }
}

extension AVPlayer {
    /// The languages and characteristics the player picks options of a kind (`.audible`, `.legible`) by.
    open func setMediaSelectionCriteria(_ criteria: AVPlayerMediaSelectionCriteria?, forMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) {
        _criteria.value = (_criteria.value ?? [:]).merging([mediaCharacteristic.rawValue: criteria]) { $1 }
        if let item = currentItem, item.status == .readyToPlay { item._applyAutomaticSelection() }
    }

    open func mediaSelectionCriteria(forMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> AVPlayerMediaSelectionCriteria? {
        _criteria.value?[mediaCharacteristic.rawValue] ?? nil
    }
}
