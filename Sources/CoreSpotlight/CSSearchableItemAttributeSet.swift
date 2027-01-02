// CSSearchableItemAttributeSet: an item's metadata. Every attribute is kept under its property's name, which is
// what queries match (`title == "Notes*"c`) and `fetchAttributes` names.

import Foundation

/// The metadata of a searchable item: what a result shows and what a search matches.
open class CSSearchableItemAttributeSet: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    /// The attributes that are set, by name. Values are strings, numbers, dates, data, URLs, people, content
    /// types, or arrays of them.
    var attributes: [String: Any] = [:]
    /// Values set for custom attribute keys, by key name.
    var customValues: [String: any NSSecureCoding] = [:]

    subscript<Value>(name: String) -> Value? {
        get { attributes[name] as? Value }
        set { attributes[name] = newValue }
    }

    public init(contentType: UTType) {
        super.init()
        self.contentType = contentType.identifier
    }

    @available(iOS, deprecated: 14.0, message: "Use init(contentType:)")
    public init(itemContentType: String) {
        super.init()
        contentType = itemContentType
    }

    /// An attribute set with the generic content type, for when one is filled in later.
    public override convenience init() {
        self.init(contentType: .content)
    }

    public static var supportsSecureCoding: Bool { true }

    public func encode(with coder: NSCoder) {
        coder.encode(SpotlightStore.propertyList(of: self), forKey: "attributes")
    }

    public required init?(coder: NSCoder) {
        super.init()
        guard let plist = coder.decodeObject(forKey: "attributes") else { return }
        SpotlightStore.restore(self, from: plist)
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = CSSearchableItemAttributeSet(itemContentType: contentType ?? UTType.content.identifier)
        copy.attributes = attributes
        copy.customValues = customValues
        return copy
    }

    /// The value set for a custom attribute, or nil.
    open func value(forCustomKey key: CSCustomAttributeKey) -> (any NSSecureCoding)? { customValues[key.keyName] }

    /// Sets or, with nil, removes a custom attribute's value.
    open func setValue(_ value: (any NSSecureCoding)?, forCustomKey key: CSCustomAttributeKey) {
        customValues[key.keyName] = value
    }

    /// Identifiers of the actions results show for the item. None by default.
    open var actionIdentifiers: [String] {
        get { self["actionIdentifiers"] ?? [] }
        set { attributes["actionIdentifiers"] = newValue.isEmpty ? nil : newValue }
    }

    /// Whether a message is likely junk; false by default.
    open var likelyJunk: NSNumber {
        get { self["likelyJunk"] ?? NSNumber(value: false) }
        set { attributes["likelyJunk"] = newValue }
    }

    /// Whether the system ranked the item as a priority. Nothing ranks items on Android, so nil.
    open var isPriority: NSNumber? { self["isPriority"] }

    /// A summary the system wrote of the text content. Nothing summarizes items on Android, so nil.
    open var textContentSummary: String? { self["textContentSummary"] }

    open var accountHandles: [String]? {
        get { self["accountHandles"] }
        set { self["accountHandles"] = newValue }
    }

    open var accountIdentifier: String? {
        get { self["accountIdentifier"] }
        set { self["accountIdentifier"] = newValue }
    }

    open var acquisitionMake: String? {
        get { self["acquisitionMake"] }
        set { self["acquisitionMake"] = newValue }
    }

    open var acquisitionModel: String? {
        get { self["acquisitionModel"] }
        set { self["acquisitionModel"] = newValue }
    }

    open var addedDate: Date? {
        get { self["addedDate"] }
        set { self["addedDate"] = newValue }
    }

    open var additionalRecipients: [CSPerson]? {
        get { self["additionalRecipients"] }
        set { self["additionalRecipients"] = newValue }
    }

    open var album: String? {
        get { self["album"] }
        set { self["album"] = newValue }
    }

    open var allDay: NSNumber? {
        get { self["allDay"] }
        set { self["allDay"] = newValue }
    }

    open var alternateNames: [String]? {
        get { self["alternateNames"] }
        set { self["alternateNames"] = newValue }
    }

    open var altitude: NSNumber? {
        get { self["altitude"] }
        set { self["altitude"] = newValue }
    }

    open var aperture: NSNumber? {
        get { self["aperture"] }
        set { self["aperture"] = newValue }
    }

    open var artist: String? {
        get { self["artist"] }
        set { self["artist"] = newValue }
    }

    open var audiences: [String]? {
        get { self["audiences"] }
        set { self["audiences"] = newValue }
    }

    open var audioBitRate: NSNumber? {
        get { self["audioBitRate"] }
        set { self["audioBitRate"] = newValue }
    }

    open var audioChannelCount: NSNumber? {
        get { self["audioChannelCount"] }
        set { self["audioChannelCount"] = newValue }
    }

    open var audioEncodingApplication: String? {
        get { self["audioEncodingApplication"] }
        set { self["audioEncodingApplication"] = newValue }
    }

    open var audioSampleRate: NSNumber? {
        get { self["audioSampleRate"] }
        set { self["audioSampleRate"] = newValue }
    }

    open var audioTrackNumber: NSNumber? {
        get { self["audioTrackNumber"] }
        set { self["audioTrackNumber"] = newValue }
    }

    open var authorAddresses: [String]? {
        get { self["authorAddresses"] }
        set { self["authorAddresses"] = newValue }
    }

    open var authorEmailAddresses: [String]? {
        get { self["authorEmailAddresses"] }
        set { self["authorEmailAddresses"] = newValue }
    }

    open var authorNames: [String]? {
        get { self["authorNames"] }
        set { self["authorNames"] = newValue }
    }

    open var authors: [CSPerson]? {
        get { self["authors"] }
        set { self["authors"] = newValue }
    }

    open var bitsPerSample: NSNumber? {
        get { self["bitsPerSample"] }
        set { self["bitsPerSample"] = newValue }
    }

    open var cameraOwner: String? {
        get { self["cameraOwner"] }
        set { self["cameraOwner"] = newValue }
    }

    open var city: String? {
        get { self["city"] }
        set { self["city"] = newValue }
    }

    open var codecs: [String]? {
        get { self["codecs"] }
        set { self["codecs"] = newValue }
    }

    open var colorSpace: String? {
        get { self["colorSpace"] }
        set { self["colorSpace"] = newValue }
    }

    open var comment: String? {
        get { self["comment"] }
        set { self["comment"] = newValue }
    }

    open var completionDate: Date? {
        get { self["completionDate"] }
        set { self["completionDate"] = newValue }
    }

    open var composer: String? {
        get { self["composer"] }
        set { self["composer"] = newValue }
    }

    open var contactKeywords: [String]? {
        get { self["contactKeywords"] }
        set { self["contactKeywords"] = newValue }
    }

    open var containerDisplayName: String? {
        get { self["containerDisplayName"] }
        set { self["containerDisplayName"] = newValue }
    }

    open var containerIdentifier: String? {
        get { self["containerIdentifier"] }
        set { self["containerIdentifier"] = newValue }
    }

    open var containerOrder: NSNumber? {
        get { self["containerOrder"] }
        set { self["containerOrder"] = newValue }
    }

    open var containerTitle: String? {
        get { self["containerTitle"] }
        set { self["containerTitle"] = newValue }
    }

    open var contentCreationDate: Date? {
        get { self["contentCreationDate"] }
        set { self["contentCreationDate"] = newValue }
    }

    open var contentDescription: String? {
        get { self["contentDescription"] }
        set { self["contentDescription"] = newValue }
    }

    open var contentModificationDate: Date? {
        get { self["contentModificationDate"] }
        set { self["contentModificationDate"] = newValue }
    }

    open var contentRating: NSNumber? {
        get { self["contentRating"] }
        set { self["contentRating"] = newValue }
    }

    open var contentSources: [String]? {
        get { self["contentSources"] }
        set { self["contentSources"] = newValue }
    }

    open var contentType: String? {
        get { self["contentType"] }
        set { self["contentType"] = newValue }
    }

    open var contentTypeTree: [String]? {
        get { self["contentTypeTree"] }
        set { self["contentTypeTree"] = newValue }
    }

    open var contentURL: URL? {
        get { self["contentURL"] }
        set { self["contentURL"] = newValue }
    }

    open var contributors: [String]? {
        get { self["contributors"] }
        set { self["contributors"] = newValue }
    }

    open var copyright: String? {
        get { self["copyright"] }
        set { self["copyright"] = newValue }
    }

    open var country: String? {
        get { self["country"] }
        set { self["country"] = newValue }
    }

    open var coverage: [String]? {
        get { self["coverage"] }
        set { self["coverage"] = newValue }
    }

    open var creator: String? {
        get { self["creator"] }
        set { self["creator"] = newValue }
    }

    open var darkThumbnailURL: URL? {
        get { self["darkThumbnailURL"] }
        set { self["darkThumbnailURL"] = newValue }
    }

    open var deliveryType: NSNumber? {
        get { self["deliveryType"] }
        set { self["deliveryType"] = newValue }
    }

    open var director: String? {
        get { self["director"] }
        set { self["director"] = newValue }
    }

    open var displayName: String? {
        get { self["displayName"] }
        set { self["displayName"] = newValue }
    }

    open var domainIdentifier: String? {
        get { self["domainIdentifier"] }
        set { self["domainIdentifier"] = newValue }
    }

    open var downloadedDate: Date? {
        get { self["downloadedDate"] }
        set { self["downloadedDate"] = newValue }
    }

    open var dueDate: Date? {
        get { self["dueDate"] }
        set { self["dueDate"] = newValue }
    }

    open var duration: NSNumber? {
        get { self["duration"] }
        set { self["duration"] = newValue }
    }

    open var editors: [String]? {
        get { self["editors"] }
        set { self["editors"] = newValue }
    }

    open var emailAddresses: [String]? {
        get { self["emailAddresses"] }
        set { self["emailAddresses"] = newValue }
    }

    open var emailHeaders: [String : [Any]]? {
        get { self["emailHeaders"] }
        set { self["emailHeaders"] = newValue }
    }

    open var encodingApplications: [String]? {
        get { self["encodingApplications"] }
        set { self["encodingApplications"] = newValue }
    }

    open var endDate: Date? {
        get { self["endDate"] }
        set { self["endDate"] = newValue }
    }

    open var exifVersion: String? {
        get { self["exifVersion"] }
        set { self["exifVersion"] = newValue }
    }

    open var exifgpsVersion: String? {
        get { self["exifgpsVersion"] }
        set { self["exifgpsVersion"] = newValue }
    }

    open var exposureMode: NSNumber? {
        get { self["exposureMode"] }
        set { self["exposureMode"] = newValue }
    }

    open var exposureProgram: String? {
        get { self["exposureProgram"] }
        set { self["exposureProgram"] = newValue }
    }

    open var exposureTime: NSNumber? {
        get { self["exposureTime"] }
        set { self["exposureTime"] = newValue }
    }

    open var exposureTimeString: String? {
        get { self["exposureTimeString"] }
        set { self["exposureTimeString"] = newValue }
    }

    open var fNumber: NSNumber? {
        get { self["fNumber"] }
        set { self["fNumber"] = newValue }
    }

    open var fileSize: NSNumber? {
        get { self["fileSize"] }
        set { self["fileSize"] = newValue }
    }

    open var flashOn: NSNumber? {
        get { self["flashOn"] }
        set { self["flashOn"] = newValue }
    }

    open var focalLength: NSNumber? {
        get { self["focalLength"] }
        set { self["focalLength"] = newValue }
    }

    open var focalLength35mm: NSNumber? {
        get { self["focalLength35mm"] }
        set { self["focalLength35mm"] = newValue }
    }

    open var fontNames: [String]? {
        get { self["fontNames"] }
        set { self["fontNames"] = newValue }
    }

    open var fullyFormattedAddress: String? {
        get { self["fullyFormattedAddress"] }
        set { self["fullyFormattedAddress"] = newValue }
    }

    open var generalMIDISequence: NSNumber? {
        get { self["generalMIDISequence"] }
        set { self["generalMIDISequence"] = newValue }
    }

    open var genre: String? {
        get { self["genre"] }
        set { self["genre"] = newValue }
    }

    open var gpsAreaInformation: String? {
        get { self["gpsAreaInformation"] }
        set { self["gpsAreaInformation"] = newValue }
    }

    open var gpsDateStamp: Date? {
        get { self["gpsDateStamp"] }
        set { self["gpsDateStamp"] = newValue }
    }

    open var gpsDestBearing: NSNumber? {
        get { self["gpsDestBearing"] }
        set { self["gpsDestBearing"] = newValue }
    }

    open var gpsDestDistance: NSNumber? {
        get { self["gpsDestDistance"] }
        set { self["gpsDestDistance"] = newValue }
    }

    open var gpsDestLatitude: NSNumber? {
        get { self["gpsDestLatitude"] }
        set { self["gpsDestLatitude"] = newValue }
    }

    open var gpsDestLongitude: NSNumber? {
        get { self["gpsDestLongitude"] }
        set { self["gpsDestLongitude"] = newValue }
    }

    open var gpsDifferental: NSNumber? {
        get { self["gpsDifferental"] }
        set { self["gpsDifferental"] = newValue }
    }

    open var gpsMapDatum: String? {
        get { self["gpsMapDatum"] }
        set { self["gpsMapDatum"] = newValue }
    }

    open var gpsMeasureMode: String? {
        get { self["gpsMeasureMode"] }
        set { self["gpsMeasureMode"] = newValue }
    }

    open var gpsProcessingMethod: String? {
        get { self["gpsProcessingMethod"] }
        set { self["gpsProcessingMethod"] = newValue }
    }

    open var gpsStatus: String? {
        get { self["gpsStatus"] }
        set { self["gpsStatus"] = newValue }
    }

    open var gpsTrack: NSNumber? {
        get { self["gpsTrack"] }
        set { self["gpsTrack"] = newValue }
    }

    open var gpsdop: NSNumber? {
        get { self["gpsdop"] }
        set { self["gpsdop"] = newValue }
    }

    open var hasAlphaChannel: NSNumber? {
        get { self["hasAlphaChannel"] }
        set { self["hasAlphaChannel"] = newValue }
    }

    open var headline: String? {
        get { self["headline"] }
        set { self["headline"] = newValue }
    }

    open var hiddenAdditionalRecipients: [CSPerson]? {
        get { self["hiddenAdditionalRecipients"] }
        set { self["hiddenAdditionalRecipients"] = newValue }
    }

    open var htmlContentData: Data? {
        get { self["htmlContentData"] }
        set { self["htmlContentData"] = newValue }
    }

    open var identifier: String? {
        get { self["identifier"] }
        set { self["identifier"] = newValue }
    }

    open var imageDirection: NSNumber? {
        get { self["imageDirection"] }
        set { self["imageDirection"] = newValue }
    }

    open var importantDates: [Date]? {
        get { self["importantDates"] }
        set { self["importantDates"] = newValue }
    }

    open var information: String? {
        get { self["information"] }
        set { self["information"] = newValue }
    }

    open var instantMessageAddresses: [String]? {
        get { self["instantMessageAddresses"] }
        set { self["instantMessageAddresses"] = newValue }
    }

    open var instructions: String? {
        get { self["instructions"] }
        set { self["instructions"] = newValue }
    }

    open var isoSpeed: NSNumber? {
        get { self["isoSpeed"] }
        set { self["isoSpeed"] = newValue }
    }

    open var keySignature: String? {
        get { self["keySignature"] }
        set { self["keySignature"] = newValue }
    }

    open var keywords: [String]? {
        get { self["keywords"] }
        set { self["keywords"] = newValue }
    }

    open var kind: String? {
        get { self["kind"] }
        set { self["kind"] = newValue }
    }

    open var languages: [String]? {
        get { self["languages"] }
        set { self["languages"] = newValue }
    }

    open var lastUsedDate: Date? {
        get { self["lastUsedDate"] }
        set { self["lastUsedDate"] = newValue }
    }

    open var latitude: NSNumber? {
        get { self["latitude"] }
        set { self["latitude"] = newValue }
    }

    open var layerNames: [String]? {
        get { self["layerNames"] }
        set { self["layerNames"] = newValue }
    }

    open var lensModel: String? {
        get { self["lensModel"] }
        set { self["lensModel"] = newValue }
    }

    open var local: NSNumber? {
        get { self["local"] }
        set { self["local"] = newValue }
    }

    open var longitude: NSNumber? {
        get { self["longitude"] }
        set { self["longitude"] = newValue }
    }

    open var lyricist: String? {
        get { self["lyricist"] }
        set { self["lyricist"] = newValue }
    }

    open var mailboxIdentifiers: [String]? {
        get { self["mailboxIdentifiers"] }
        set { self["mailboxIdentifiers"] = newValue }
    }

    open var maxAperture: NSNumber? {
        get { self["maxAperture"] }
        set { self["maxAperture"] = newValue }
    }

    open var mediaTypes: [String]? {
        get { self["mediaTypes"] }
        set { self["mediaTypes"] = newValue }
    }

    open var metadataModificationDate: Date? {
        get { self["metadataModificationDate"] }
        set { self["metadataModificationDate"] = newValue }
    }

    open var meteringMode: String? {
        get { self["meteringMode"] }
        set { self["meteringMode"] = newValue }
    }

    open var musicalGenre: String? {
        get { self["musicalGenre"] }
        set { self["musicalGenre"] = newValue }
    }

    open var musicalInstrumentCategory: String? {
        get { self["musicalInstrumentCategory"] }
        set { self["musicalInstrumentCategory"] = newValue }
    }

    open var musicalInstrumentName: String? {
        get { self["musicalInstrumentName"] }
        set { self["musicalInstrumentName"] = newValue }
    }

    open var namedLocation: String? {
        get { self["namedLocation"] }
        set { self["namedLocation"] = newValue }
    }

    open var organizations: [String]? {
        get { self["organizations"] }
        set { self["organizations"] = newValue }
    }

    open var orientation: NSNumber? {
        get { self["orientation"] }
        set { self["orientation"] = newValue }
    }

    open var originalFormat: String? {
        get { self["originalFormat"] }
        set { self["originalFormat"] = newValue }
    }

    open var originalSource: String? {
        get { self["originalSource"] }
        set { self["originalSource"] = newValue }
    }

    open var pageCount: NSNumber? {
        get { self["pageCount"] }
        set { self["pageCount"] = newValue }
    }

    open var pageHeight: NSNumber? {
        get { self["pageHeight"] }
        set { self["pageHeight"] = newValue }
    }

    open var pageWidth: NSNumber? {
        get { self["pageWidth"] }
        set { self["pageWidth"] = newValue }
    }

    open var participants: [String]? {
        get { self["participants"] }
        set { self["participants"] = newValue }
    }

    open var path: String? {
        get { self["path"] }
        set { self["path"] = newValue }
    }

    open var performers: [String]? {
        get { self["performers"] }
        set { self["performers"] = newValue }
    }

    open var phoneNumbers: [String]? {
        get { self["phoneNumbers"] }
        set { self["phoneNumbers"] = newValue }
    }

    open var pixelCount: NSNumber? {
        get { self["pixelCount"] }
        set { self["pixelCount"] = newValue }
    }

    open var pixelHeight: NSNumber? {
        get { self["pixelHeight"] }
        set { self["pixelHeight"] = newValue }
    }

    open var pixelWidth: NSNumber? {
        get { self["pixelWidth"] }
        set { self["pixelWidth"] = newValue }
    }

    open var playCount: NSNumber? {
        get { self["playCount"] }
        set { self["playCount"] = newValue }
    }

    open var postalCode: String? {
        get { self["postalCode"] }
        set { self["postalCode"] = newValue }
    }

    open var primaryRecipients: [CSPerson]? {
        get { self["primaryRecipients"] }
        set { self["primaryRecipients"] = newValue }
    }

    open var producer: String? {
        get { self["producer"] }
        set { self["producer"] = newValue }
    }

    open var profileName: String? {
        get { self["profileName"] }
        set { self["profileName"] = newValue }
    }

    open var projects: [String]? {
        get { self["projects"] }
        set { self["projects"] = newValue }
    }

    open var providerDataTypeIdentifiers: [String]? {
        get { self["providerDataTypeIdentifiers"] }
        set { self["providerDataTypeIdentifiers"] = newValue }
    }

    open var providerFileTypeIdentifiers: [String]? {
        get { self["providerFileTypeIdentifiers"] }
        set { self["providerFileTypeIdentifiers"] = newValue }
    }

    open var providerInPlaceFileTypeIdentifiers: [String]? {
        get { self["providerInPlaceFileTypeIdentifiers"] }
        set { self["providerInPlaceFileTypeIdentifiers"] = newValue }
    }

    open var publishers: [String]? {
        get { self["publishers"] }
        set { self["publishers"] = newValue }
    }

    open var rankingHint: NSNumber? {
        get { self["rankingHint"] }
        set { self["rankingHint"] = newValue }
    }

    open var rating: NSNumber? {
        get { self["rating"] }
        set { self["rating"] = newValue }
    }

    open var ratingDescription: String? {
        get { self["ratingDescription"] }
        set { self["ratingDescription"] = newValue }
    }

    open var recipientAddresses: [String]? {
        get { self["recipientAddresses"] }
        set { self["recipientAddresses"] = newValue }
    }

    open var recipientEmailAddresses: [String]? {
        get { self["recipientEmailAddresses"] }
        set { self["recipientEmailAddresses"] = newValue }
    }

    open var recipientNames: [String]? {
        get { self["recipientNames"] }
        set { self["recipientNames"] = newValue }
    }

    open var recordingDate: Date? {
        get { self["recordingDate"] }
        set { self["recordingDate"] = newValue }
    }

    open var redEyeOn: NSNumber? {
        get { self["redEyeOn"] }
        set { self["redEyeOn"] = newValue }
    }

    open var relatedUniqueIdentifier: String? {
        get { self["relatedUniqueIdentifier"] }
        set { self["relatedUniqueIdentifier"] = newValue }
    }

    open var resolutionHeightDPI: NSNumber? {
        get { self["resolutionHeightDPI"] }
        set { self["resolutionHeightDPI"] = newValue }
    }

    open var resolutionWidthDPI: NSNumber? {
        get { self["resolutionWidthDPI"] }
        set { self["resolutionWidthDPI"] = newValue }
    }

    open var rights: String? {
        get { self["rights"] }
        set { self["rights"] = newValue }
    }

    open var role: String? {
        get { self["role"] }
        set { self["role"] = newValue }
    }

    open var securityMethod: String? {
        get { self["securityMethod"] }
        set { self["securityMethod"] = newValue }
    }

    open var sharedItemContentType: UTType? {
        get { self["sharedItemContentType"] }
        set { self["sharedItemContentType"] = newValue }
    }

    open var speed: NSNumber? {
        get { self["speed"] }
        set { self["speed"] = newValue }
    }

    open var startDate: Date? {
        get { self["startDate"] }
        set { self["startDate"] = newValue }
    }

    open var stateOrProvince: String? {
        get { self["stateOrProvince"] }
        set { self["stateOrProvince"] = newValue }
    }

    open var streamable: NSNumber? {
        get { self["streamable"] }
        set { self["streamable"] = newValue }
    }

    open var subThoroughfare: String? {
        get { self["subThoroughfare"] }
        set { self["subThoroughfare"] = newValue }
    }

    open var subject: String? {
        get { self["subject"] }
        set { self["subject"] = newValue }
    }

    open var supportsNavigation: NSNumber? {
        get { self["supportsNavigation"] }
        set { self["supportsNavigation"] = newValue }
    }

    open var supportsPhoneCall: NSNumber? {
        get { self["supportsPhoneCall"] }
        set { self["supportsPhoneCall"] = newValue }
    }

    open var tempo: NSNumber? {
        get { self["tempo"] }
        set { self["tempo"] = newValue }
    }

    open var textContent: String? {
        get { self["textContent"] }
        set { self["textContent"] = newValue }
    }

    open var theme: String? {
        get { self["theme"] }
        set { self["theme"] = newValue }
    }

    open var thoroughfare: String? {
        get { self["thoroughfare"] }
        set { self["thoroughfare"] = newValue }
    }

    open var thumbnailData: Data? {
        get { self["thumbnailData"] }
        set { self["thumbnailData"] = newValue }
    }

    open var thumbnailURL: URL? {
        get { self["thumbnailURL"] }
        set { self["thumbnailURL"] = newValue }
    }

    open var timeSignature: String? {
        get { self["timeSignature"] }
        set { self["timeSignature"] = newValue }
    }

    open var timestamp: Date? {
        get { self["timestamp"] }
        set { self["timestamp"] = newValue }
    }

    open var title: String? {
        get { self["title"] }
        set { self["title"] = newValue }
    }

    open var totalBitRate: NSNumber? {
        get { self["totalBitRate"] }
        set { self["totalBitRate"] = newValue }
    }

    open var transcribedTextContent: String? {
        get { self["transcribedTextContent"] }
        set { self["transcribedTextContent"] = newValue }
    }

    open var url: URL? {
        get { self["url"] }
        set { self["url"] = newValue }
    }

    open var userCreated: NSNumber? {
        get { self["userCreated"] }
        set { self["userCreated"] = newValue }
    }

    open var userCurated: NSNumber? {
        get { self["userCurated"] }
        set { self["userCurated"] = newValue }
    }

    open var userOwned: NSNumber? {
        get { self["userOwned"] }
        set { self["userOwned"] = newValue }
    }

    open var version: String? {
        get { self["version"] }
        set { self["version"] = newValue }
    }

    open var videoBitRate: NSNumber? {
        get { self["videoBitRate"] }
        set { self["videoBitRate"] = newValue }
    }

    open var weakRelatedUniqueIdentifier: String? {
        get { self["weakRelatedUniqueIdentifier"] }
        set { self["weakRelatedUniqueIdentifier"] = newValue }
    }

    open var whiteBalance: NSNumber? {
        get { self["whiteBalance"] }
        set { self["whiteBalance"] = newValue }
    }
}
