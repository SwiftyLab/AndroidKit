import Foundation

// The string constants of AVFoundation's metadata, file types, media characteristics, codecs and presets, with
// the values iOS uses, so that what an app stores or compares with them stays the same.

/// A string value of AVFoundation.
public struct AVAssetDownloadedAssetEvictionPriority: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let important = AVAssetDownloadedAssetEvictionPriority(rawValue: "important")
    public static let `default` = AVAssetDownloadedAssetEvictionPriority(rawValue: "Default")
}

/// A string value of AVFoundation.
public struct AVAssetPlaybackConfigurationOption: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let nonRectilinearProjection = AVAssetPlaybackConfigurationOption(rawValue: "AVAssetPlaybackConfigurationOptionNonRectilinearProjection")
    public static let spatialVideo = AVAssetPlaybackConfigurationOption(rawValue: "AVAssetPlaybackConfigurationOptionSpatialVideo")
    public static let stereoMultiviewVideo = AVAssetPlaybackConfigurationOption(rawValue: "AVAssetPlaybackConfigurationOptionStereoMultiviewVideo")
    public static let stereoVideo = AVAssetPlaybackConfigurationOption(rawValue: "AVAssetPlaybackConfigurationOptionStereoVideo")
}

/// A string value of AVFoundation.
public struct AVContentKeySessionServerPlaybackContextOption: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let protocolVersions = AVContentKeySessionServerPlaybackContextOption(rawValue: "ProtocolVersionsKey")
    public static let serverChallenge = AVContentKeySessionServerPlaybackContextOption(rawValue: "ServerChallenge")
}

/// A string value of AVFoundation.
public struct AVContentKeySystem: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let authorizationToken = AVContentKeySystem(rawValue: "AuthorizationTokenSystem")
    public static let clearKey = AVContentKeySystem(rawValue: "ClearKeySystem")
    public static let fairPlayStreaming = AVContentKeySystem(rawValue: "FairPlayStreaming")
}

/// A container file format, by its uniform type identifier.
public struct AVFileType: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let AHAP = AVFileType(rawValue: "public.haptics-content")
    public static let SCC = AVFileType(rawValue: "com.scenarist.closed-caption")
    public static let ac3 = AVFileType(rawValue: "public.ac3-audio")
    public static let aifc = AVFileType(rawValue: "public.aifc-audio")
    public static let aiff = AVFileType(rawValue: "public.aiff-audio")
    public static let amr = AVFileType(rawValue: "org.3gpp.adaptive-multi-rate-audio")
    public static let appleiTT = AVFileType(rawValue: "com.apple.itunes-timed-text")
    public static let au = AVFileType(rawValue: "public.au-audio")
    public static let avci = AVFileType(rawValue: "public.avci")
    public static let caf = AVFileType(rawValue: "com.apple.coreaudio-format")
    public static let dcm = AVFileType(rawValue: "org.nema.dicom")
    public static let dng = AVFileType(rawValue: "com.adobe.raw-image")
    public static let eac3 = AVFileType(rawValue: "public.enhanced-ac3-audio")
    public static let heic = AVFileType(rawValue: "public.heic")
    public static let heif = AVFileType(rawValue: "public.heif")
    public static let jpg = AVFileType(rawValue: "public.jpeg")
    public static let m4a = AVFileType(rawValue: "com.apple.m4a-audio")
    public static let m4v = AVFileType(rawValue: "com.apple.m4v-video")
    public static let mobile3GPP = AVFileType(rawValue: "public.3gpp")
    public static let mobile3GPP2 = AVFileType(rawValue: "public.3gpp2")
    public static let mov = AVFileType(rawValue: "com.apple.quicktime-movie")
    public static let mp3 = AVFileType(rawValue: "public.mp3")
    public static let mp4 = AVFileType(rawValue: "public.mpeg-4")
    public static let qta = AVFileType(rawValue: "com.apple.quicktime-audio")
    public static let tif = AVFileType(rawValue: "public.tiff")
    public static let wav = AVFileType(rawValue: "com.microsoft.waveform-audio")
}

/// A string value of AVFoundation.
public struct AVFileTypeProfile: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let mpeg4AppleHLS = AVFileTypeProfile(rawValue: "MPEG4AppleHLS")
    public static let mpeg4CMAFCompliant = AVFileTypeProfile(rawValue: "MPEG4CMAFCompliant")
}

/// A trait a track or media option has (audible, visual, legible, accessibility features, ...).
public struct AVMediaCharacteristic: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let audible = AVMediaCharacteristic(rawValue: "AVMediaCharacteristicAudible")
    public static let carriesVideoStereoMetadata = AVMediaCharacteristic(rawValue: "com.apple.quicktime.video.stereo-metadata")
    public static let containsAlphaChannel = AVMediaCharacteristic(rawValue: "public.contains-alpha-channel")
    public static let containsHDRVideo = AVMediaCharacteristic(rawValue: "public.contains-hdr-video")
    public static let containsOnlyForcedSubtitles = AVMediaCharacteristic(rawValue: "public.subtitles.forced-only")
    public static let containsStereoMultiviewVideo = AVMediaCharacteristic(rawValue: "public.contains-stereo-multiview-video")
    public static let describesMusicAndSoundForAccessibility = AVMediaCharacteristic(rawValue: "public.accessibility.describes-music-and-sound")
    public static let describesVideoForAccessibility = AVMediaCharacteristic(rawValue: "public.accessibility.describes-video")
    public static let dubbedTranslation = AVMediaCharacteristic(rawValue: "public.translation.dubbed")
    public static let easyToRead = AVMediaCharacteristic(rawValue: "public.easy-to-read")
    public static let enhancesSpeechIntelligibility = AVMediaCharacteristic(rawValue: "public.accessibility.enhances-speech-intelligibility")
    public static let frameBased = AVMediaCharacteristic(rawValue: "AVMediaCharacteristicFrameBased")
    public static let indicatesHorizontalFieldOfView = AVMediaCharacteristic(rawValue: "public.indicates-horizontal-field-of-view")
    public static let indicatesNonRectilinearProjection = AVMediaCharacteristic(rawValue: "public.indicates-non-rectilinear-projection")
    public static let isAuxiliaryContent = AVMediaCharacteristic(rawValue: "public.auxiliary-content")
    public static let isMainProgramContent = AVMediaCharacteristic(rawValue: "public.main-program-content")
    public static let isOriginalContent = AVMediaCharacteristic(rawValue: "public.original-content")
    public static let languageTranslation = AVMediaCharacteristic(rawValue: "public.translation")
    public static let legible = AVMediaCharacteristic(rawValue: "AVMediaCharacteristicLegible")
    public static let machineGenerated = AVMediaCharacteristic(rawValue: "public.machine-generated")
    public static let signLanguageInterpretationForAccessibility = AVMediaCharacteristic(rawValue: "public.accessibility.sign-language-interpretation")
    public static let tactileMinimal = AVMediaCharacteristic(rawValue: "public.haptics.minimal")
    public static let transcribesSpokenDialogForAccessibility = AVMediaCharacteristic(rawValue: "public.accessibility.transcribes-spoken-dialog")
    public static let usesWideGamutColorSpace = AVMediaCharacteristic(rawValue: "public.uses-wide-gamut-color-space")
    public static let visual = AVMediaCharacteristic(rawValue: "AVMediaCharacteristicVisual")
    public static let voiceOverTranslation = AVMediaCharacteristic(rawValue: "public.translation.voice-over")
}

extension AVMediaType {
    public static let auxiliaryPicture = AVMediaType(rawValue: "auxv")
    public static let haptic = AVMediaType(rawValue: "hapt")
    public static let metadataObject = AVMediaType(rawValue: "mobj")
}

/// A key for a metadata item's extra attributes.
public struct AVMetadataExtraAttributeKey: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let baseURI = AVMetadataExtraAttributeKey(rawValue: "baseURL")
    public static let info = AVMetadataExtraAttributeKey(rawValue: "info")
    public static let valueURI = AVMetadataExtraAttributeKey(rawValue: "URL")
}

/// A container's metadata format.
public struct AVMetadataFormat: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let hlsMetadata = AVMetadataFormat(rawValue: "com.apple.quicktime.HLS")
    public static let iTunesMetadata = AVMetadataFormat(rawValue: "com.apple.itunes")
    public static let id3Metadata = AVMetadataFormat(rawValue: "org.id3")
    public static let isoUserData = AVMetadataFormat(rawValue: "org.mp4ra")
    public static let quickTimeMetadata = AVMetadataFormat(rawValue: "com.apple.quicktime.mdta")
    public static let quickTimeUserData = AVMetadataFormat(rawValue: "com.apple.quicktime.udta")
    public static let unknown = AVMetadataFormat(rawValue: "public.unknown")
}

/// A metadata item's identifier: its key space and key, as `keySpace/key`.
public struct AVMetadataIdentifier: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let commonIdentifierAccessibilityDescription = AVMetadataIdentifier(rawValue: "common/accessibilityDescription")
    public static let commonIdentifierAlbumName = AVMetadataIdentifier(rawValue: "common/albumName")
    public static let commonIdentifierArtist = AVMetadataIdentifier(rawValue: "common/artist")
    public static let commonIdentifierArtwork = AVMetadataIdentifier(rawValue: "common/artwork")
    public static let commonIdentifierAssetIdentifier = AVMetadataIdentifier(rawValue: "common/identifier")
    public static let commonIdentifierAuthor = AVMetadataIdentifier(rawValue: "common/author")
    public static let commonIdentifierContributor = AVMetadataIdentifier(rawValue: "common/contributor")
    public static let commonIdentifierCopyrights = AVMetadataIdentifier(rawValue: "common/copyrights")
    public static let commonIdentifierCreationDate = AVMetadataIdentifier(rawValue: "common/creationDate")
    public static let commonIdentifierCreator = AVMetadataIdentifier(rawValue: "common/creator")
    public static let commonIdentifierDescription = AVMetadataIdentifier(rawValue: "common/description")
    public static let commonIdentifierFormat = AVMetadataIdentifier(rawValue: "common/format")
    public static let commonIdentifierLanguage = AVMetadataIdentifier(rawValue: "common/language")
    public static let commonIdentifierLastModifiedDate = AVMetadataIdentifier(rawValue: "common/lastModifiedDate")
    public static let commonIdentifierLocation = AVMetadataIdentifier(rawValue: "common/location")
    public static let commonIdentifierMake = AVMetadataIdentifier(rawValue: "common/make")
    public static let commonIdentifierModel = AVMetadataIdentifier(rawValue: "common/model")
    public static let commonIdentifierPublisher = AVMetadataIdentifier(rawValue: "common/publisher")
    public static let commonIdentifierRelation = AVMetadataIdentifier(rawValue: "common/relation")
    public static let commonIdentifierSoftware = AVMetadataIdentifier(rawValue: "common/software")
    public static let commonIdentifierSource = AVMetadataIdentifier(rawValue: "common/source")
    public static let commonIdentifierSubject = AVMetadataIdentifier(rawValue: "common/subject")
    public static let commonIdentifierTitle = AVMetadataIdentifier(rawValue: "common/title")
    public static let commonIdentifierType = AVMetadataIdentifier(rawValue: "common/type")
    public static let iTunesMetadataAccountKind = AVMetadataIdentifier(rawValue: "itsk/akID")
    public static let iTunesMetadataAcknowledgement = AVMetadataIdentifier(rawValue: "itsk/%A9cak")
    public static let iTunesMetadataAlbum = AVMetadataIdentifier(rawValue: "itsk/%A9alb")
    public static let iTunesMetadataAlbumArtist = AVMetadataIdentifier(rawValue: "itsk/aART")
    public static let iTunesMetadataAppleID = AVMetadataIdentifier(rawValue: "itsk/apID")
    public static let iTunesMetadataArranger = AVMetadataIdentifier(rawValue: "itsk/%A9arg")
    public static let iTunesMetadataArtDirector = AVMetadataIdentifier(rawValue: "itsk/%A9ard")
    public static let iTunesMetadataArtist = AVMetadataIdentifier(rawValue: "itsk/%A9ART")
    public static let iTunesMetadataArtistID = AVMetadataIdentifier(rawValue: "itsk/atID")
    public static let iTunesMetadataAuthor = AVMetadataIdentifier(rawValue: "itsk/%A9aut")
    public static let iTunesMetadataBeatsPerMin = AVMetadataIdentifier(rawValue: "itsk/tmpo")
    public static let iTunesMetadataComposer = AVMetadataIdentifier(rawValue: "itsk/%A9wrt")
    public static let iTunesMetadataConductor = AVMetadataIdentifier(rawValue: "itsk/%A9con")
    public static let iTunesMetadataContentRating = AVMetadataIdentifier(rawValue: "itsk/rtng")
    public static let iTunesMetadataCopyright = AVMetadataIdentifier(rawValue: "itsk/cprt")
    public static let iTunesMetadataCoverArt = AVMetadataIdentifier(rawValue: "itsk/covr")
    public static let iTunesMetadataCredits = AVMetadataIdentifier(rawValue: "itsk/%A9src")
    public static let iTunesMetadataDescription = AVMetadataIdentifier(rawValue: "itsk/%A9des")
    public static let iTunesMetadataDirector = AVMetadataIdentifier(rawValue: "itsk/%A9dir")
    public static let iTunesMetadataDiscCompilation = AVMetadataIdentifier(rawValue: "itsk/cpil")
    public static let iTunesMetadataDiscNumber = AVMetadataIdentifier(rawValue: "itsk/disk")
    public static let iTunesMetadataEQ = AVMetadataIdentifier(rawValue: "itsk/%A9equ")
    public static let iTunesMetadataEncodedBy = AVMetadataIdentifier(rawValue: "itsk/%A9enc")
    public static let iTunesMetadataEncodingTool = AVMetadataIdentifier(rawValue: "itsk/%A9too")
    public static let iTunesMetadataExecProducer = AVMetadataIdentifier(rawValue: "itsk/%A9xpd")
    public static let iTunesMetadataGenreID = AVMetadataIdentifier(rawValue: "itsk/geID")
    public static let iTunesMetadataGrouping = AVMetadataIdentifier(rawValue: "itsk/grup")
    public static let iTunesMetadataLinerNotes = AVMetadataIdentifier(rawValue: "itsk/%A9lnt")
    public static let iTunesMetadataLyrics = AVMetadataIdentifier(rawValue: "itsk/%A9lyr")
    public static let iTunesMetadataOnlineExtras = AVMetadataIdentifier(rawValue: "itsk/%A9url")
    public static let iTunesMetadataOriginalArtist = AVMetadataIdentifier(rawValue: "itsk/%A9ope")
    public static let iTunesMetadataPerformer = AVMetadataIdentifier(rawValue: "itsk/%A9prf")
    public static let iTunesMetadataPhonogramRights = AVMetadataIdentifier(rawValue: "itsk/%A9phg")
    public static let iTunesMetadataPlaylistID = AVMetadataIdentifier(rawValue: "itsk/plID")
    public static let iTunesMetadataPredefinedGenre = AVMetadataIdentifier(rawValue: "itsk/gnre")
    public static let iTunesMetadataProducer = AVMetadataIdentifier(rawValue: "itsk/%A9prd")
    public static let iTunesMetadataPublisher = AVMetadataIdentifier(rawValue: "itsk/%A9pub")
    public static let iTunesMetadataRecordCompany = AVMetadataIdentifier(rawValue: "itsk/%A9mak")
    public static let iTunesMetadataReleaseDate = AVMetadataIdentifier(rawValue: "itsk/%A9day")
    public static let iTunesMetadataSoloist = AVMetadataIdentifier(rawValue: "itsk/%A9sol")
    public static let iTunesMetadataSongID = AVMetadataIdentifier(rawValue: "itsk/cnID")
    public static let iTunesMetadataSongName = AVMetadataIdentifier(rawValue: "itsk/%A9nam")
    public static let iTunesMetadataSoundEngineer = AVMetadataIdentifier(rawValue: "itsk/%A9sne")
    public static let iTunesMetadataThanks = AVMetadataIdentifier(rawValue: "itsk/%A9thx")
    public static let iTunesMetadataTrackNumber = AVMetadataIdentifier(rawValue: "itsk/trkn")
    public static let iTunesMetadataTrackSubTitle = AVMetadataIdentifier(rawValue: "itsk/%A9st3")
    public static let iTunesMetadataUserComment = AVMetadataIdentifier(rawValue: "itsk/%A9cmt")
    public static let iTunesMetadataUserGenre = AVMetadataIdentifier(rawValue: "itsk/%A9gen")
    public static let icyMetadataStreamTitle = AVMetadataIdentifier(rawValue: "icy/StreamTitle")
    public static let icyMetadataStreamURL = AVMetadataIdentifier(rawValue: "icy/StreamUrl")
    public static let id3MetadataAlbumSortOrder = AVMetadataIdentifier(rawValue: "id3/TSOA")
    public static let id3MetadataAlbumTitle = AVMetadataIdentifier(rawValue: "id3/TALB")
    public static let id3MetadataAttachedPicture = AVMetadataIdentifier(rawValue: "id3/APIC")
    public static let id3MetadataAudioEncryption = AVMetadataIdentifier(rawValue: "id3/AENC")
    public static let id3MetadataAudioSeekPointIndex = AVMetadataIdentifier(rawValue: "id3/ASPI")
    public static let id3MetadataBand = AVMetadataIdentifier(rawValue: "id3/TPE2")
    public static let id3MetadataBeatsPerMinute = AVMetadataIdentifier(rawValue: "id3/TBPM")
    public static let id3MetadataComments = AVMetadataIdentifier(rawValue: "id3/COMM")
    public static let id3MetadataCommercial = AVMetadataIdentifier(rawValue: "id3/COMR")
    public static let id3MetadataCommercialInformation = AVMetadataIdentifier(rawValue: "id3/WCOM")
    public static let id3MetadataComposer = AVMetadataIdentifier(rawValue: "id3/TCOM")
    public static let id3MetadataConductor = AVMetadataIdentifier(rawValue: "id3/TPE3")
    public static let id3MetadataContentGroupDescription = AVMetadataIdentifier(rawValue: "id3/TIT1")
    public static let id3MetadataContentType = AVMetadataIdentifier(rawValue: "id3/TCON")
    public static let id3MetadataCopyright = AVMetadataIdentifier(rawValue: "id3/TCOP")
    public static let id3MetadataCopyrightInformation = AVMetadataIdentifier(rawValue: "id3/WCOP")
    public static let id3MetadataDate = AVMetadataIdentifier(rawValue: "id3/TDAT")
    public static let id3MetadataEncodedBy = AVMetadataIdentifier(rawValue: "id3/TENC")
    public static let id3MetadataEncodedWith = AVMetadataIdentifier(rawValue: "id3/TSSE")
    public static let id3MetadataEncodingTime = AVMetadataIdentifier(rawValue: "id3/TDEN")
    public static let id3MetadataEncryption = AVMetadataIdentifier(rawValue: "id3/ENCR")
    public static let id3MetadataEqualization = AVMetadataIdentifier(rawValue: "id3/EQUA")
    public static let id3MetadataEqualization2 = AVMetadataIdentifier(rawValue: "id3/EQU2")
    public static let id3MetadataEventTimingCodes = AVMetadataIdentifier(rawValue: "id3/ETCO")
    public static let id3MetadataFileOwner = AVMetadataIdentifier(rawValue: "id3/TOWN")
    public static let id3MetadataFileType = AVMetadataIdentifier(rawValue: "id3/TFLT")
    public static let id3MetadataGeneralEncapsulatedObject = AVMetadataIdentifier(rawValue: "id3/GEOB")
    public static let id3MetadataGroupIdentifier = AVMetadataIdentifier(rawValue: "id3/GRID")
    public static let id3MetadataInitialKey = AVMetadataIdentifier(rawValue: "id3/TKEY")
    public static let id3MetadataInternationalStandardRecordingCode = AVMetadataIdentifier(rawValue: "id3/TSRC")
    public static let id3MetadataInternetRadioStationName = AVMetadataIdentifier(rawValue: "id3/TRSN")
    public static let id3MetadataInternetRadioStationOwner = AVMetadataIdentifier(rawValue: "id3/TRSO")
    public static let id3MetadataInvolvedPeopleList_v23 = AVMetadataIdentifier(rawValue: "id3/IPLS")
    public static let id3MetadataInvolvedPeopleList_v24 = AVMetadataIdentifier(rawValue: "id3/TIPL")
    public static let id3MetadataLanguage = AVMetadataIdentifier(rawValue: "id3/TLAN")
    public static let id3MetadataLeadPerformer = AVMetadataIdentifier(rawValue: "id3/TPE1")
    public static let id3MetadataLength = AVMetadataIdentifier(rawValue: "id3/TLEN")
    public static let id3MetadataLink = AVMetadataIdentifier(rawValue: "id3/LINK")
    public static let id3MetadataLyricist = AVMetadataIdentifier(rawValue: "id3/TEXT")
    public static let id3MetadataMPEGLocationLookupTable = AVMetadataIdentifier(rawValue: "id3/MLLT")
    public static let id3MetadataMediaType = AVMetadataIdentifier(rawValue: "id3/TMED")
    public static let id3MetadataModifiedBy = AVMetadataIdentifier(rawValue: "id3/TPE4")
    public static let id3MetadataMood = AVMetadataIdentifier(rawValue: "id3/TMOO")
    public static let id3MetadataMusicCDIdentifier = AVMetadataIdentifier(rawValue: "id3/MCDI")
    public static let id3MetadataMusicianCreditsList = AVMetadataIdentifier(rawValue: "id3/TMCL")
    public static let id3MetadataOfficialArtistWebpage = AVMetadataIdentifier(rawValue: "id3/WOAR")
    public static let id3MetadataOfficialAudioFileWebpage = AVMetadataIdentifier(rawValue: "id3/WOAF")
    public static let id3MetadataOfficialAudioSourceWebpage = AVMetadataIdentifier(rawValue: "id3/WOAS")
    public static let id3MetadataOfficialInternetRadioStationHomepage = AVMetadataIdentifier(rawValue: "id3/WORS")
    public static let id3MetadataOfficialPublisherWebpage = AVMetadataIdentifier(rawValue: "id3/WPUB")
    public static let id3MetadataOriginalAlbumTitle = AVMetadataIdentifier(rawValue: "id3/TOAL")
    public static let id3MetadataOriginalArtist = AVMetadataIdentifier(rawValue: "id3/TOPE")
    public static let id3MetadataOriginalFilename = AVMetadataIdentifier(rawValue: "id3/TOFN")
    public static let id3MetadataOriginalLyricist = AVMetadataIdentifier(rawValue: "id3/TOLY")
    public static let id3MetadataOriginalReleaseTime = AVMetadataIdentifier(rawValue: "id3/TDOR")
    public static let id3MetadataOriginalReleaseYear = AVMetadataIdentifier(rawValue: "id3/TORY")
    public static let id3MetadataOwnership = AVMetadataIdentifier(rawValue: "id3/OWNE")
    public static let id3MetadataPartOfASet = AVMetadataIdentifier(rawValue: "id3/TPOS")
    public static let id3MetadataPayment = AVMetadataIdentifier(rawValue: "id3/WPAY")
    public static let id3MetadataPerformerSortOrder = AVMetadataIdentifier(rawValue: "id3/TSOP")
    public static let id3MetadataPlayCounter = AVMetadataIdentifier(rawValue: "id3/PCNT")
    public static let id3MetadataPlaylistDelay = AVMetadataIdentifier(rawValue: "id3/TDLY")
    public static let id3MetadataPopularimeter = AVMetadataIdentifier(rawValue: "id3/POPM")
    public static let id3MetadataPositionSynchronization = AVMetadataIdentifier(rawValue: "id3/POSS")
    public static let id3MetadataPrivate = AVMetadataIdentifier(rawValue: "id3/PRIV")
    public static let id3MetadataProducedNotice = AVMetadataIdentifier(rawValue: "id3/TPRO")
    public static let id3MetadataPublisher = AVMetadataIdentifier(rawValue: "id3/TPUB")
    public static let id3MetadataRecommendedBufferSize = AVMetadataIdentifier(rawValue: "id3/RBUF")
    public static let id3MetadataRecordingDates = AVMetadataIdentifier(rawValue: "id3/TRDA")
    public static let id3MetadataRecordingTime = AVMetadataIdentifier(rawValue: "id3/TDRC")
    public static let id3MetadataRelativeVolumeAdjustment = AVMetadataIdentifier(rawValue: "id3/RVAD")
    public static let id3MetadataRelativeVolumeAdjustment2 = AVMetadataIdentifier(rawValue: "id3/RVA2")
    public static let id3MetadataReleaseTime = AVMetadataIdentifier(rawValue: "id3/TDRL")
    public static let id3MetadataReverb = AVMetadataIdentifier(rawValue: "id3/RVRB")
    public static let id3MetadataSeek = AVMetadataIdentifier(rawValue: "id3/SEEK")
    public static let id3MetadataSetSubtitle = AVMetadataIdentifier(rawValue: "id3/TSST")
    public static let id3MetadataSignature = AVMetadataIdentifier(rawValue: "id3/SIGN")
    public static let id3MetadataSize = AVMetadataIdentifier(rawValue: "id3/TSIZ")
    public static let id3MetadataSubTitle = AVMetadataIdentifier(rawValue: "id3/TIT3")
    public static let id3MetadataSynchronizedLyric = AVMetadataIdentifier(rawValue: "id3/SYLT")
    public static let id3MetadataSynchronizedTempoCodes = AVMetadataIdentifier(rawValue: "id3/SYTC")
    public static let id3MetadataTaggingTime = AVMetadataIdentifier(rawValue: "id3/TDTG")
    public static let id3MetadataTermsOfUse = AVMetadataIdentifier(rawValue: "id3/USER")
    public static let id3MetadataTime = AVMetadataIdentifier(rawValue: "id3/TIME")
    public static let id3MetadataTitleDescription = AVMetadataIdentifier(rawValue: "id3/TIT2")
    public static let id3MetadataTitleSortOrder = AVMetadataIdentifier(rawValue: "id3/TSOT")
    public static let id3MetadataTrackNumber = AVMetadataIdentifier(rawValue: "id3/TRCK")
    public static let id3MetadataUniqueFileIdentifier = AVMetadataIdentifier(rawValue: "id3/UFID")
    public static let id3MetadataUnsynchronizedLyric = AVMetadataIdentifier(rawValue: "id3/USLT")
    public static let id3MetadataUserText = AVMetadataIdentifier(rawValue: "id3/TXXX")
    public static let id3MetadataUserURL = AVMetadataIdentifier(rawValue: "id3/WXXX")
    public static let id3MetadataYear = AVMetadataIdentifier(rawValue: "id3/TYER")
    public static let identifier3GPUserDataAlbumAndTrack = AVMetadataIdentifier(rawValue: "uiso/albm")
    public static let identifier3GPUserDataAuthor = AVMetadataIdentifier(rawValue: "uiso/auth")
    public static let identifier3GPUserDataCollection = AVMetadataIdentifier(rawValue: "uiso/coll")
    public static let identifier3GPUserDataCopyright = AVMetadataIdentifier(rawValue: "uiso/cprt")
    public static let identifier3GPUserDataDescription = AVMetadataIdentifier(rawValue: "uiso/dscp")
    public static let identifier3GPUserDataGenre = AVMetadataIdentifier(rawValue: "uiso/gnre")
    public static let identifier3GPUserDataKeywordList = AVMetadataIdentifier(rawValue: "uiso/kywd")
    public static let identifier3GPUserDataLocation = AVMetadataIdentifier(rawValue: "uiso/loci")
    public static let identifier3GPUserDataMediaClassification = AVMetadataIdentifier(rawValue: "uiso/clsf")
    public static let identifier3GPUserDataMediaRating = AVMetadataIdentifier(rawValue: "uiso/rtng")
    public static let identifier3GPUserDataPerformer = AVMetadataIdentifier(rawValue: "uiso/perf")
    public static let identifier3GPUserDataRecordingYear = AVMetadataIdentifier(rawValue: "uiso/yrrc")
    public static let identifier3GPUserDataThumbnail = AVMetadataIdentifier(rawValue: "uiso/thmb")
    public static let identifier3GPUserDataTitle = AVMetadataIdentifier(rawValue: "uiso/titl")
    public static let identifier3GPUserDataUserRating = AVMetadataIdentifier(rawValue: "uiso/urat")
    public static let isoUserDataAccessibilityDescription = AVMetadataIdentifier(rawValue: "uiso/ades")
    public static let isoUserDataAudioStreamLoudness = AVMetadataIdentifier(rawValue: "uiso/ludt")
    public static let isoUserDataContentTypeForLoudnessControl = AVMetadataIdentifier(rawValue: "uiso/ldct")
    public static let isoUserDataCopyright = AVMetadataIdentifier(rawValue: "uiso/cprt")
    public static let isoUserDataDate = AVMetadataIdentifier(rawValue: "uiso/date")
    public static let isoUserDataTaggedCharacteristic = AVMetadataIdentifier(rawValue: "uiso/tagc")
    public static let quickTimeMetadataAIMEData = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.aime-data")
    public static let quickTimeMetadataAccessibilityDescription = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.accessibility.description")
    public static let quickTimeMetadataAlbum = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.album")
    public static let quickTimeMetadataArranger = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.arranger")
    public static let quickTimeMetadataArtist = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.artist")
    public static let quickTimeMetadataArtwork = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.artwork")
    public static let quickTimeMetadataAuthor = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.author")
    public static let quickTimeMetadataAutoLivePhoto = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.live-photo.auto")
    public static let quickTimeMetadataCameraFocalLength35mmEquivalent = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.focal_length.35mm_equivalent")
    public static let quickTimeMetadataCameraFrameReadoutTime = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.framereadouttimeinmicroseconds")
    public static let quickTimeMetadataCameraISOSensitivity = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.iso_sensitivity")
    public static let quickTimeMetadataCameraIdentifier = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.identifier")
    public static let quickTimeMetadataCameraLensIrisFNumber = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.lens_iris_f_number")
    public static let quickTimeMetadataCameraLensModel = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.lens_model")
    public static let quickTimeMetadataCameraShutterSpeedAngle = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.shutter_speed_angle")
    public static let quickTimeMetadataCameraShutterSpeedTime = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.shutter_speed_time")
    public static let quickTimeMetadataCameraWhiteBalance = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.camera.white_balance")
    public static let quickTimeMetadataCinematicVideoIntent = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.cinematic-video-intent")
    public static let quickTimeMetadataCollectionUser = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.collection.user")
    public static let quickTimeMetadataComment = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.comment")
    public static let quickTimeMetadataComposer = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.composer")
    public static let quickTimeMetadataContentIdentifier = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.content.identifier")
    public static let quickTimeMetadataCopyright = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.copyright")
    public static let quickTimeMetadataCreationDate = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.creationdate")
    public static let quickTimeMetadataCredits = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.credits")
    public static let quickTimeMetadataDescription = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.description")
    public static let quickTimeMetadataDetectedCatBody = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.detected-cat-body")
    public static let quickTimeMetadataDetectedDogBody = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.detected-dog-body")
    public static let quickTimeMetadataDetectedFace = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.detected-face")
    public static let quickTimeMetadataDetectedHumanBody = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.detected-human-body")
    public static let quickTimeMetadataDetectedSalientObject = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.detected-salient-object")
    public static let quickTimeMetadataDirectionFacing = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.direction.facing")
    public static let quickTimeMetadataDirectionMotion = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.direction.motion")
    public static let quickTimeMetadataDirector = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.director")
    public static let quickTimeMetadataDisplayName = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.displayname")
    public static let quickTimeMetadataEncodedBy = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.encodedby")
    public static let quickTimeMetadataFullFrameRatePlaybackIntent = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.full-frame-rate-playback-intent")
    public static let quickTimeMetadataGenre = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.genre")
    public static let quickTimeMetadataInformation = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.information")
    public static let quickTimeMetadataIsMontage = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.is-montage")
    public static let quickTimeMetadataKeywords = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.keywords")
    public static let quickTimeMetadataLivePhotoVitalityScore = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.live-photo.vitality-score")
    public static let quickTimeMetadataLivePhotoVitalityScoringVersion = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.live-photo.vitality-scoring-version")
    public static let quickTimeMetadataLocationBody = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.location.body")
    public static let quickTimeMetadataLocationDate = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.location.date")
    public static let quickTimeMetadataLocationHorizontalAccuracyInMeters = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.location.accuracy.horizontal")
    public static let quickTimeMetadataLocationISO6709 = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.location.ISO6709")
    public static let quickTimeMetadataLocationName = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.location.name")
    public static let quickTimeMetadataLocationNote = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.location.note")
    public static let quickTimeMetadataLocationRole = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.location.role")
    public static let quickTimeMetadataMake = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.make")
    public static let quickTimeMetadataModel = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.model")
    public static let quickTimeMetadataOriginalArtist = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.originalartist")
    public static let quickTimeMetadataPerformer = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.performer")
    public static let quickTimeMetadataPhonogramRights = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.phonogramrights")
    public static let quickTimeMetadataPreferredAffineTransform = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.preferred-affine-transform")
    public static let quickTimeMetadataPresentationImmersiveMedia = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.presentation.immersive-media")
    public static let quickTimeMetadataProducer = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.producer")
    public static let quickTimeMetadataPublisher = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.publisher")
    public static let quickTimeMetadataRatingUser = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.rating.user")
    public static let quickTimeMetadataSoftware = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.software")
    public static let quickTimeMetadataSpatialOverCaptureQualityScore = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.spatial-overcapture.quality-score")
    public static let quickTimeMetadataSpatialOverCaptureQualityScoringVersion = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.spatial-overcapture.quality-scoring-version")
    public static let quickTimeMetadataTitle = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.title")
    public static let quickTimeMetadataVideoOrientation = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.video-orientation")
    public static let quickTimeMetadataWhiteBalanceByCCTColorMatrices = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.white_balance_by_cct.color_matrices")
    public static let quickTimeMetadataWhiteBalanceByCCTWhiteBalanceFactors = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.white_balance_by_cct.white_balance_factors")
    public static let quickTimeMetadataYear = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.year")
    public static let quickTimeMetadataiXML = AVMetadataIdentifier(rawValue: "mdta/info.ixml.xml")
    public static let quickTimeUserDataAccessibilityDescription = AVMetadataIdentifier(rawValue: "udta/%A9ade")
    public static let quickTimeUserDataAlbum = AVMetadataIdentifier(rawValue: "udta/%A9alb")
    public static let quickTimeUserDataArranger = AVMetadataIdentifier(rawValue: "udta/%A9arg")
    public static let quickTimeUserDataArtist = AVMetadataIdentifier(rawValue: "udta/%A9ART")
    public static let quickTimeUserDataAudioStreamLoudness = AVMetadataIdentifier(rawValue: "udta/ludt")
    public static let quickTimeUserDataAuthor = AVMetadataIdentifier(rawValue: "udta/%A9aut")
    public static let quickTimeUserDataChapter = AVMetadataIdentifier(rawValue: "udta/%A9chp")
    public static let quickTimeUserDataComment = AVMetadataIdentifier(rawValue: "udta/%A9cmt")
    public static let quickTimeUserDataComposer = AVMetadataIdentifier(rawValue: "udta/%A9com")
    public static let quickTimeUserDataContentTypeForLoudnessControl = AVMetadataIdentifier(rawValue: "udta/ldct")
    public static let quickTimeUserDataCopyright = AVMetadataIdentifier(rawValue: "udta/%A9cpy")
    public static let quickTimeUserDataCreationDate = AVMetadataIdentifier(rawValue: "udta/%A9day")
    public static let quickTimeUserDataCredits = AVMetadataIdentifier(rawValue: "udta/%A9src")
    public static let quickTimeUserDataDescription = AVMetadataIdentifier(rawValue: "udta/%A9des")
    public static let quickTimeUserDataDirector = AVMetadataIdentifier(rawValue: "udta/%A9dir")
    public static let quickTimeUserDataDisclaimer = AVMetadataIdentifier(rawValue: "udta/%A9dis")
    public static let quickTimeUserDataEncodedBy = AVMetadataIdentifier(rawValue: "udta/%A9enc")
    public static let quickTimeUserDataFullName = AVMetadataIdentifier(rawValue: "udta/%A9nam")
    public static let quickTimeUserDataGenre = AVMetadataIdentifier(rawValue: "udta/%A9gen")
    public static let quickTimeUserDataHostComputer = AVMetadataIdentifier(rawValue: "udta/%A9hst")
    public static let quickTimeUserDataInformation = AVMetadataIdentifier(rawValue: "udta/%A9inf")
    public static let quickTimeUserDataKeywords = AVMetadataIdentifier(rawValue: "udta/%A9key")
    public static let quickTimeUserDataLocationISO6709 = AVMetadataIdentifier(rawValue: "udta/%A9xyz")
    public static let quickTimeUserDataMake = AVMetadataIdentifier(rawValue: "udta/%A9mak")
    public static let quickTimeUserDataModel = AVMetadataIdentifier(rawValue: "udta/%A9mod")
    public static let quickTimeUserDataOriginalArtist = AVMetadataIdentifier(rawValue: "udta/%A9ope")
    public static let quickTimeUserDataOriginalFormat = AVMetadataIdentifier(rawValue: "udta/%A9fmt")
    public static let quickTimeUserDataOriginalSource = AVMetadataIdentifier(rawValue: "udta/%A9src")
    public static let quickTimeUserDataPerformers = AVMetadataIdentifier(rawValue: "udta/%A9prf")
    public static let quickTimeUserDataPhonogramRights = AVMetadataIdentifier(rawValue: "udta/%A9phg")
    public static let quickTimeUserDataProducer = AVMetadataIdentifier(rawValue: "udta/%A9prd")
    public static let quickTimeUserDataProduct = AVMetadataIdentifier(rawValue: "udta/%A9PRD")
    public static let quickTimeUserDataPublisher = AVMetadataIdentifier(rawValue: "udta/%A9pub")
    public static let quickTimeUserDataSoftware = AVMetadataIdentifier(rawValue: "udta/%A9swr")
    public static let quickTimeUserDataSpecialPlaybackRequirements = AVMetadataIdentifier(rawValue: "udta/%A9req")
    public static let quickTimeUserDataTaggedCharacteristic = AVMetadataIdentifier(rawValue: "udta/tagc")
    public static let quickTimeUserDataTrack = AVMetadataIdentifier(rawValue: "udta/%A9trk")
    public static let quickTimeUserDataTrackName = AVMetadataIdentifier(rawValue: "udta/tnam")
    public static let quickTimeUserDataURLLink = AVMetadataIdentifier(rawValue: "udta/%A9url")
    public static let quickTimeUserDataWarning = AVMetadataIdentifier(rawValue: "udta/%A9wrn")
    public static let quickTimeUserDataWriter = AVMetadataIdentifier(rawValue: "udta/%A9wrt")
    @available(*, deprecated)
    public static let id3MetadataCommerical = AVMetadataIdentifier(rawValue: "id3/COMR")
}

/// A metadata key within a key space.
public struct AVMetadataKey: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let commonKeyAccessibilityDescription = AVMetadataKey(rawValue: "accessibilityDescription")
    public static let commonKeyAlbumName = AVMetadataKey(rawValue: "albumName")
    public static let commonKeyArtist = AVMetadataKey(rawValue: "artist")
    public static let commonKeyArtwork = AVMetadataKey(rawValue: "artwork")
    public static let commonKeyAuthor = AVMetadataKey(rawValue: "author")
    public static let commonKeyContributor = AVMetadataKey(rawValue: "contributor")
    public static let commonKeyCopyrights = AVMetadataKey(rawValue: "copyrights")
    public static let commonKeyCreationDate = AVMetadataKey(rawValue: "creationDate")
    public static let commonKeyCreator = AVMetadataKey(rawValue: "creator")
    public static let commonKeyDescription = AVMetadataKey(rawValue: "description")
    public static let commonKeyFormat = AVMetadataKey(rawValue: "format")
    public static let commonKeyIdentifier = AVMetadataKey(rawValue: "identifier")
    public static let commonKeyLanguage = AVMetadataKey(rawValue: "language")
    public static let commonKeyLastModifiedDate = AVMetadataKey(rawValue: "lastModifiedDate")
    public static let commonKeyLocation = AVMetadataKey(rawValue: "location")
    public static let commonKeyMake = AVMetadataKey(rawValue: "make")
    public static let commonKeyModel = AVMetadataKey(rawValue: "model")
    public static let commonKeyPublisher = AVMetadataKey(rawValue: "publisher")
    public static let commonKeyRelation = AVMetadataKey(rawValue: "relation")
    public static let commonKeySoftware = AVMetadataKey(rawValue: "software")
    public static let commonKeySource = AVMetadataKey(rawValue: "source")
    public static let commonKeySubject = AVMetadataKey(rawValue: "subject")
    public static let commonKeyTitle = AVMetadataKey(rawValue: "title")
    public static let commonKeyType = AVMetadataKey(rawValue: "type")
    public static let iTunesMetadataKeyAccountKind = AVMetadataKey(rawValue: "akID")
    public static let iTunesMetadataKeyAcknowledgement = AVMetadataKey(rawValue: "@cak")
    public static let iTunesMetadataKeyAlbum = AVMetadataKey(rawValue: "@alb")
    public static let iTunesMetadataKeyAlbumArtist = AVMetadataKey(rawValue: "aART")
    public static let iTunesMetadataKeyAppleID = AVMetadataKey(rawValue: "apID")
    public static let iTunesMetadataKeyArranger = AVMetadataKey(rawValue: "@arg")
    public static let iTunesMetadataKeyArtDirector = AVMetadataKey(rawValue: "@ard")
    public static let iTunesMetadataKeyArtist = AVMetadataKey(rawValue: "@ART")
    public static let iTunesMetadataKeyArtistID = AVMetadataKey(rawValue: "atID")
    public static let iTunesMetadataKeyAuthor = AVMetadataKey(rawValue: "@aut")
    public static let iTunesMetadataKeyBeatsPerMin = AVMetadataKey(rawValue: "tmpo")
    public static let iTunesMetadataKeyComposer = AVMetadataKey(rawValue: "@wrt")
    public static let iTunesMetadataKeyConductor = AVMetadataKey(rawValue: "@con")
    public static let iTunesMetadataKeyContentRating = AVMetadataKey(rawValue: "rtng")
    public static let iTunesMetadataKeyCopyright = AVMetadataKey(rawValue: "cprt")
    public static let iTunesMetadataKeyCoverArt = AVMetadataKey(rawValue: "covr")
    public static let iTunesMetadataKeyCredits = AVMetadataKey(rawValue: "@src")
    public static let iTunesMetadataKeyDescription = AVMetadataKey(rawValue: "@des")
    public static let iTunesMetadataKeyDirector = AVMetadataKey(rawValue: "@dir")
    public static let iTunesMetadataKeyDiscCompilation = AVMetadataKey(rawValue: "cpil")
    public static let iTunesMetadataKeyDiscNumber = AVMetadataKey(rawValue: "disk")
    public static let iTunesMetadataKeyEQ = AVMetadataKey(rawValue: "@equ")
    public static let iTunesMetadataKeyEncodedBy = AVMetadataKey(rawValue: "@enc")
    public static let iTunesMetadataKeyEncodingTool = AVMetadataKey(rawValue: "@too")
    public static let iTunesMetadataKeyExecProducer = AVMetadataKey(rawValue: "@xpd")
    public static let iTunesMetadataKeyGenreID = AVMetadataKey(rawValue: "geID")
    public static let iTunesMetadataKeyGrouping = AVMetadataKey(rawValue: "grup")
    public static let iTunesMetadataKeyLinerNotes = AVMetadataKey(rawValue: "@lnt")
    public static let iTunesMetadataKeyLyrics = AVMetadataKey(rawValue: "@lyr")
    public static let iTunesMetadataKeyOnlineExtras = AVMetadataKey(rawValue: "@url")
    public static let iTunesMetadataKeyOriginalArtist = AVMetadataKey(rawValue: "@ope")
    public static let iTunesMetadataKeyPerformer = AVMetadataKey(rawValue: "@prf")
    public static let iTunesMetadataKeyPhonogramRights = AVMetadataKey(rawValue: "@phg")
    public static let iTunesMetadataKeyPlaylistID = AVMetadataKey(rawValue: "plID")
    public static let iTunesMetadataKeyPredefinedGenre = AVMetadataKey(rawValue: "gnre")
    public static let iTunesMetadataKeyProducer = AVMetadataKey(rawValue: "@prd")
    public static let iTunesMetadataKeyPublisher = AVMetadataKey(rawValue: "@pub")
    public static let iTunesMetadataKeyRecordCompany = AVMetadataKey(rawValue: "@mak")
    public static let iTunesMetadataKeyReleaseDate = AVMetadataKey(rawValue: "@day")
    public static let iTunesMetadataKeySoloist = AVMetadataKey(rawValue: "@sol")
    public static let iTunesMetadataKeySongID = AVMetadataKey(rawValue: "cnID")
    public static let iTunesMetadataKeySongName = AVMetadataKey(rawValue: "@nam")
    public static let iTunesMetadataKeySoundEngineer = AVMetadataKey(rawValue: "@sne")
    public static let iTunesMetadataKeyThanks = AVMetadataKey(rawValue: "@thx")
    public static let iTunesMetadataKeyTrackNumber = AVMetadataKey(rawValue: "trkn")
    public static let iTunesMetadataKeyTrackSubTitle = AVMetadataKey(rawValue: "@st3")
    public static let iTunesMetadataKeyUserComment = AVMetadataKey(rawValue: "@cmt")
    public static let iTunesMetadataKeyUserGenre = AVMetadataKey(rawValue: "@gen")
    public static let icyMetadataKeyStreamTitle = AVMetadataKey(rawValue: "StreamTitle")
    public static let icyMetadataKeyStreamURL = AVMetadataKey(rawValue: "StreamUrl")
    public static let id3MetadataKeyAlbumSortOrder = AVMetadataKey(rawValue: "TSOA")
    public static let id3MetadataKeyAlbumTitle = AVMetadataKey(rawValue: "TALB")
    public static let id3MetadataKeyAttachedPicture = AVMetadataKey(rawValue: "APIC")
    public static let id3MetadataKeyAudioEncryption = AVMetadataKey(rawValue: "AENC")
    public static let id3MetadataKeyAudioSeekPointIndex = AVMetadataKey(rawValue: "ASPI")
    public static let id3MetadataKeyBand = AVMetadataKey(rawValue: "TPE2")
    public static let id3MetadataKeyBeatsPerMinute = AVMetadataKey(rawValue: "TBPM")
    public static let id3MetadataKeyComments = AVMetadataKey(rawValue: "COMM")
    public static let id3MetadataKeyCommercial = AVMetadataKey(rawValue: "COMR")
    public static let id3MetadataKeyCommercialInformation = AVMetadataKey(rawValue: "WCOM")
    public static let id3MetadataKeyComposer = AVMetadataKey(rawValue: "TCOM")
    public static let id3MetadataKeyConductor = AVMetadataKey(rawValue: "TPE3")
    public static let id3MetadataKeyContentGroupDescription = AVMetadataKey(rawValue: "TIT1")
    public static let id3MetadataKeyContentType = AVMetadataKey(rawValue: "TCON")
    public static let id3MetadataKeyCopyright = AVMetadataKey(rawValue: "TCOP")
    public static let id3MetadataKeyCopyrightInformation = AVMetadataKey(rawValue: "WCOP")
    public static let id3MetadataKeyDate = AVMetadataKey(rawValue: "TDAT")
    public static let id3MetadataKeyEncodedBy = AVMetadataKey(rawValue: "TENC")
    public static let id3MetadataKeyEncodedWith = AVMetadataKey(rawValue: "TSSE")
    public static let id3MetadataKeyEncodingTime = AVMetadataKey(rawValue: "TDEN")
    public static let id3MetadataKeyEncryption = AVMetadataKey(rawValue: "ENCR")
    public static let id3MetadataKeyEqualization = AVMetadataKey(rawValue: "EQUA")
    public static let id3MetadataKeyEqualization2 = AVMetadataKey(rawValue: "EQU2")
    public static let id3MetadataKeyEventTimingCodes = AVMetadataKey(rawValue: "ETCO")
    public static let id3MetadataKeyFileOwner = AVMetadataKey(rawValue: "TOWN")
    public static let id3MetadataKeyFileType = AVMetadataKey(rawValue: "TFLT")
    public static let id3MetadataKeyGeneralEncapsulatedObject = AVMetadataKey(rawValue: "GEOB")
    public static let id3MetadataKeyGroupIdentifier = AVMetadataKey(rawValue: "GRID")
    public static let id3MetadataKeyInitialKey = AVMetadataKey(rawValue: "TKEY")
    public static let id3MetadataKeyInternationalStandardRecordingCode = AVMetadataKey(rawValue: "TSRC")
    public static let id3MetadataKeyInternetRadioStationName = AVMetadataKey(rawValue: "TRSN")
    public static let id3MetadataKeyInternetRadioStationOwner = AVMetadataKey(rawValue: "TRSO")
    public static let id3MetadataKeyInvolvedPeopleList_v23 = AVMetadataKey(rawValue: "IPLS")
    public static let id3MetadataKeyInvolvedPeopleList_v24 = AVMetadataKey(rawValue: "TIPL")
    public static let id3MetadataKeyLanguage = AVMetadataKey(rawValue: "TLAN")
    public static let id3MetadataKeyLeadPerformer = AVMetadataKey(rawValue: "TPE1")
    public static let id3MetadataKeyLength = AVMetadataKey(rawValue: "TLEN")
    public static let id3MetadataKeyLink = AVMetadataKey(rawValue: "LINK")
    public static let id3MetadataKeyLyricist = AVMetadataKey(rawValue: "TEXT")
    public static let id3MetadataKeyMPEGLocationLookupTable = AVMetadataKey(rawValue: "MLLT")
    public static let id3MetadataKeyMediaType = AVMetadataKey(rawValue: "TMED")
    public static let id3MetadataKeyModifiedBy = AVMetadataKey(rawValue: "TPE4")
    public static let id3MetadataKeyMood = AVMetadataKey(rawValue: "TMOO")
    public static let id3MetadataKeyMusicCDIdentifier = AVMetadataKey(rawValue: "MCDI")
    public static let id3MetadataKeyMusicianCreditsList = AVMetadataKey(rawValue: "TMCL")
    public static let id3MetadataKeyOfficialArtistWebpage = AVMetadataKey(rawValue: "WOAR")
    public static let id3MetadataKeyOfficialAudioFileWebpage = AVMetadataKey(rawValue: "WOAF")
    public static let id3MetadataKeyOfficialAudioSourceWebpage = AVMetadataKey(rawValue: "WOAS")
    public static let id3MetadataKeyOfficialInternetRadioStationHomepage = AVMetadataKey(rawValue: "WORS")
    public static let id3MetadataKeyOfficialPublisherWebpage = AVMetadataKey(rawValue: "WPUB")
    public static let id3MetadataKeyOriginalAlbumTitle = AVMetadataKey(rawValue: "TOAL")
    public static let id3MetadataKeyOriginalArtist = AVMetadataKey(rawValue: "TOPE")
    public static let id3MetadataKeyOriginalFilename = AVMetadataKey(rawValue: "TOFN")
    public static let id3MetadataKeyOriginalLyricist = AVMetadataKey(rawValue: "TOLY")
    public static let id3MetadataKeyOriginalReleaseTime = AVMetadataKey(rawValue: "TDOR")
    public static let id3MetadataKeyOriginalReleaseYear = AVMetadataKey(rawValue: "TORY")
    public static let id3MetadataKeyOwnership = AVMetadataKey(rawValue: "OWNE")
    public static let id3MetadataKeyPartOfASet = AVMetadataKey(rawValue: "TPOS")
    public static let id3MetadataKeyPayment = AVMetadataKey(rawValue: "WPAY")
    public static let id3MetadataKeyPerformerSortOrder = AVMetadataKey(rawValue: "TSOP")
    public static let id3MetadataKeyPlayCounter = AVMetadataKey(rawValue: "PCNT")
    public static let id3MetadataKeyPlaylistDelay = AVMetadataKey(rawValue: "TDLY")
    public static let id3MetadataKeyPopularimeter = AVMetadataKey(rawValue: "POPM")
    public static let id3MetadataKeyPositionSynchronization = AVMetadataKey(rawValue: "POSS")
    public static let id3MetadataKeyPrivate = AVMetadataKey(rawValue: "PRIV")
    public static let id3MetadataKeyProducedNotice = AVMetadataKey(rawValue: "TPRO")
    public static let id3MetadataKeyPublisher = AVMetadataKey(rawValue: "TPUB")
    public static let id3MetadataKeyRecommendedBufferSize = AVMetadataKey(rawValue: "RBUF")
    public static let id3MetadataKeyRecordingDates = AVMetadataKey(rawValue: "TRDA")
    public static let id3MetadataKeyRecordingTime = AVMetadataKey(rawValue: "TDRC")
    public static let id3MetadataKeyRelativeVolumeAdjustment = AVMetadataKey(rawValue: "RVAD")
    public static let id3MetadataKeyRelativeVolumeAdjustment2 = AVMetadataKey(rawValue: "RVA2")
    public static let id3MetadataKeyReleaseTime = AVMetadataKey(rawValue: "TDRL")
    public static let id3MetadataKeyReverb = AVMetadataKey(rawValue: "RVRB")
    public static let id3MetadataKeySeek = AVMetadataKey(rawValue: "SEEK")
    public static let id3MetadataKeySetSubtitle = AVMetadataKey(rawValue: "TSST")
    public static let id3MetadataKeySignature = AVMetadataKey(rawValue: "SIGN")
    public static let id3MetadataKeySize = AVMetadataKey(rawValue: "TSIZ")
    public static let id3MetadataKeySubTitle = AVMetadataKey(rawValue: "TIT3")
    public static let id3MetadataKeySynchronizedLyric = AVMetadataKey(rawValue: "SYLT")
    public static let id3MetadataKeySynchronizedTempoCodes = AVMetadataKey(rawValue: "SYTC")
    public static let id3MetadataKeyTaggingTime = AVMetadataKey(rawValue: "TDTG")
    public static let id3MetadataKeyTermsOfUse = AVMetadataKey(rawValue: "USER")
    public static let id3MetadataKeyTime = AVMetadataKey(rawValue: "TIME")
    public static let id3MetadataKeyTitleDescription = AVMetadataKey(rawValue: "TIT2")
    public static let id3MetadataKeyTitleSortOrder = AVMetadataKey(rawValue: "TSOT")
    public static let id3MetadataKeyTrackNumber = AVMetadataKey(rawValue: "TRCK")
    public static let id3MetadataKeyUniqueFileIdentifier = AVMetadataKey(rawValue: "UFID")
    public static let id3MetadataKeyUnsynchronizedLyric = AVMetadataKey(rawValue: "USLT")
    public static let id3MetadataKeyUserText = AVMetadataKey(rawValue: "TXXX")
    public static let id3MetadataKeyUserURL = AVMetadataKey(rawValue: "WXXX")
    public static let id3MetadataKeyYear = AVMetadataKey(rawValue: "TYER")
    public static let isoUserDataKeyAccessibilityDescription = AVMetadataKey(rawValue: "ades")
    public static let isoUserDataKeyCopyright = AVMetadataKey(rawValue: "cprt")
    public static let isoUserDataKeyDate = AVMetadataKey(rawValue: "date")
    public static let isoUserDataKeyTaggedCharacteristic = AVMetadataKey(rawValue: "tagc")
    public static let metadata3GPUserDataKeyAlbumAndTrack = AVMetadataKey(rawValue: "albm")
    public static let metadata3GPUserDataKeyAuthor = AVMetadataKey(rawValue: "auth")
    public static let metadata3GPUserDataKeyCollection = AVMetadataKey(rawValue: "coll")
    public static let metadata3GPUserDataKeyCopyright = AVMetadataKey(rawValue: "cprt")
    public static let metadata3GPUserDataKeyDescription = AVMetadataKey(rawValue: "dscp")
    public static let metadata3GPUserDataKeyGenre = AVMetadataKey(rawValue: "gnre")
    public static let metadata3GPUserDataKeyKeywordList = AVMetadataKey(rawValue: "kywd")
    public static let metadata3GPUserDataKeyLocation = AVMetadataKey(rawValue: "loci")
    public static let metadata3GPUserDataKeyMediaClassification = AVMetadataKey(rawValue: "clsf")
    public static let metadata3GPUserDataKeyMediaRating = AVMetadataKey(rawValue: "rtng")
    public static let metadata3GPUserDataKeyPerformer = AVMetadataKey(rawValue: "perf")
    public static let metadata3GPUserDataKeyRecordingYear = AVMetadataKey(rawValue: "yrrc")
    public static let metadata3GPUserDataKeyThumbnail = AVMetadataKey(rawValue: "thmb")
    public static let metadata3GPUserDataKeyTitle = AVMetadataKey(rawValue: "titl")
    public static let metadata3GPUserDataKeyUserRating = AVMetadataKey(rawValue: "urat")
    public static let quickTimeMetadataKeyAccessibilityDescription = AVMetadataKey(rawValue: "com.apple.quicktime.accessibility.description")
    public static let quickTimeMetadataKeyAlbum = AVMetadataKey(rawValue: "com.apple.quicktime.album")
    public static let quickTimeMetadataKeyArranger = AVMetadataKey(rawValue: "com.apple.quicktime.arranger")
    public static let quickTimeMetadataKeyArtist = AVMetadataKey(rawValue: "com.apple.quicktime.artist")
    public static let quickTimeMetadataKeyArtwork = AVMetadataKey(rawValue: "com.apple.quicktime.artwork")
    public static let quickTimeMetadataKeyAuthor = AVMetadataKey(rawValue: "com.apple.quicktime.author")
    public static let quickTimeMetadataKeyCameraFocalLength35mmEquivalent = AVMetadataKey(rawValue: "com.apple.quicktime.camera.focal_length.35mm_equivalent")
    public static let quickTimeMetadataKeyCameraFrameReadoutTime = AVMetadataKey(rawValue: "com.apple.quicktime.camera.framereadouttimeinmicroseconds")
    public static let quickTimeMetadataKeyCameraISOSensitivity = AVMetadataKey(rawValue: "com.apple.quicktime.camera.iso_sensitivity")
    public static let quickTimeMetadataKeyCameraIdentifier = AVMetadataKey(rawValue: "com.apple.quicktime.camera.identifier")
    public static let quickTimeMetadataKeyCameraLensIrisFNumber = AVMetadataKey(rawValue: "com.apple.quicktime.camera.lens_iris_f_number")
    public static let quickTimeMetadataKeyCameraLensModel = AVMetadataKey(rawValue: "com.apple.quicktime.camera.lens_model")
    public static let quickTimeMetadataKeyCameraShutterSpeedAngle = AVMetadataKey(rawValue: "com.apple.quicktime.camera.shutter_speed_angle")
    public static let quickTimeMetadataKeyCameraShutterSpeedTime = AVMetadataKey(rawValue: "com.apple.quicktime.camera.shutter_speed_time")
    public static let quickTimeMetadataKeyCameraWhiteBalance = AVMetadataKey(rawValue: "com.apple.quicktime.camera.white_balance")
    public static let quickTimeMetadataKeyCinematicVideoIntent = AVMetadataKey(rawValue: "com.apple.quicktime.cinematic-video-intent")
    public static let quickTimeMetadataKeyCollectionUser = AVMetadataKey(rawValue: "com.apple.quicktime.collection.user")
    public static let quickTimeMetadataKeyComment = AVMetadataKey(rawValue: "com.apple.quicktime.comment")
    public static let quickTimeMetadataKeyComposer = AVMetadataKey(rawValue: "com.apple.quicktime.composer")
    public static let quickTimeMetadataKeyContentIdentifier = AVMetadataKey(rawValue: "com.apple.quicktime.content.identifier")
    public static let quickTimeMetadataKeyCopyright = AVMetadataKey(rawValue: "com.apple.quicktime.copyright")
    public static let quickTimeMetadataKeyCreationDate = AVMetadataKey(rawValue: "com.apple.quicktime.creationdate")
    public static let quickTimeMetadataKeyCredits = AVMetadataKey(rawValue: "com.apple.quicktime.credits")
    public static let quickTimeMetadataKeyDescription = AVMetadataKey(rawValue: "com.apple.quicktime.description")
    public static let quickTimeMetadataKeyDirectionFacing = AVMetadataKey(rawValue: "com.apple.quicktime.direction.facing")
    public static let quickTimeMetadataKeyDirectionMotion = AVMetadataKey(rawValue: "com.apple.quicktime.direction.motion")
    public static let quickTimeMetadataKeyDirector = AVMetadataKey(rawValue: "com.apple.quicktime.director")
    public static let quickTimeMetadataKeyDisplayName = AVMetadataKey(rawValue: "com.apple.quicktime.displayname")
    public static let quickTimeMetadataKeyEncodedBy = AVMetadataKey(rawValue: "com.apple.quicktime.encodedby")
    public static let quickTimeMetadataKeyFullFrameRatePlaybackIntent = AVMetadataKey(rawValue: "com.apple.quicktime.full-frame-rate-playback-intent")
    public static let quickTimeMetadataKeyGenre = AVMetadataKey(rawValue: "com.apple.quicktime.genre")
    public static let quickTimeMetadataKeyInformation = AVMetadataKey(rawValue: "com.apple.quicktime.information")
    public static let quickTimeMetadataKeyIsMontage = AVMetadataKey(rawValue: "com.apple.quicktime.is-montage")
    public static let quickTimeMetadataKeyKeywords = AVMetadataKey(rawValue: "com.apple.quicktime.keywords")
    public static let quickTimeMetadataKeyLocationBody = AVMetadataKey(rawValue: "com.apple.quicktime.location.body")
    public static let quickTimeMetadataKeyLocationDate = AVMetadataKey(rawValue: "com.apple.quicktime.location.date")
    public static let quickTimeMetadataKeyLocationISO6709 = AVMetadataKey(rawValue: "com.apple.quicktime.location.ISO6709")
    public static let quickTimeMetadataKeyLocationName = AVMetadataKey(rawValue: "com.apple.quicktime.location.name")
    public static let quickTimeMetadataKeyLocationNote = AVMetadataKey(rawValue: "com.apple.quicktime.location.note")
    public static let quickTimeMetadataKeyLocationRole = AVMetadataKey(rawValue: "com.apple.quicktime.location.role")
    public static let quickTimeMetadataKeyMake = AVMetadataKey(rawValue: "com.apple.quicktime.make")
    public static let quickTimeMetadataKeyModel = AVMetadataKey(rawValue: "com.apple.quicktime.model")
    public static let quickTimeMetadataKeyOriginalArtist = AVMetadataKey(rawValue: "com.apple.quicktime.originalartist")
    public static let quickTimeMetadataKeyPerformer = AVMetadataKey(rawValue: "com.apple.quicktime.performer")
    public static let quickTimeMetadataKeyPhonogramRights = AVMetadataKey(rawValue: "com.apple.quicktime.phonogramrights")
    public static let quickTimeMetadataKeyProducer = AVMetadataKey(rawValue: "com.apple.quicktime.producer")
    public static let quickTimeMetadataKeyPublisher = AVMetadataKey(rawValue: "com.apple.quicktime.publisher")
    public static let quickTimeMetadataKeyRatingUser = AVMetadataKey(rawValue: "com.apple.quicktime.rating.user")
    public static let quickTimeMetadataKeySoftware = AVMetadataKey(rawValue: "com.apple.quicktime.software")
    public static let quickTimeMetadataKeyTitle = AVMetadataKey(rawValue: "com.apple.quicktime.title")
    public static let quickTimeMetadataKeyWhiteBalanceByCCTColorMatrices = AVMetadataKey(rawValue: "com.apple.quicktime.white_balance_by_cct.color_matrices")
    public static let quickTimeMetadataKeyWhiteBalanceByCCTWhiteBalanceFactors = AVMetadataKey(rawValue: "com.apple.quicktime.white_balance_by_cct.white_balance_factors")
    public static let quickTimeMetadataKeyYear = AVMetadataKey(rawValue: "com.apple.quicktime.year")
    public static let quickTimeMetadataKeyiXML = AVMetadataKey(rawValue: "info.ixml.xml")
    public static let quickTimeUserDataKeyAccessibilityDescription = AVMetadataKey(rawValue: "@ade")
    public static let quickTimeUserDataKeyAlbum = AVMetadataKey(rawValue: "@alb")
    public static let quickTimeUserDataKeyArranger = AVMetadataKey(rawValue: "@arg")
    public static let quickTimeUserDataKeyArtist = AVMetadataKey(rawValue: "@ART")
    public static let quickTimeUserDataKeyAuthor = AVMetadataKey(rawValue: "@aut")
    public static let quickTimeUserDataKeyChapter = AVMetadataKey(rawValue: "@chp")
    public static let quickTimeUserDataKeyComment = AVMetadataKey(rawValue: "@cmt")
    public static let quickTimeUserDataKeyComposer = AVMetadataKey(rawValue: "@com")
    public static let quickTimeUserDataKeyCopyright = AVMetadataKey(rawValue: "@cpy")
    public static let quickTimeUserDataKeyCreationDate = AVMetadataKey(rawValue: "@day")
    public static let quickTimeUserDataKeyCredits = AVMetadataKey(rawValue: "@src")
    public static let quickTimeUserDataKeyDescription = AVMetadataKey(rawValue: "@des")
    public static let quickTimeUserDataKeyDirector = AVMetadataKey(rawValue: "@dir")
    public static let quickTimeUserDataKeyDisclaimer = AVMetadataKey(rawValue: "@dis")
    public static let quickTimeUserDataKeyEncodedBy = AVMetadataKey(rawValue: "@enc")
    public static let quickTimeUserDataKeyFullName = AVMetadataKey(rawValue: "@nam")
    public static let quickTimeUserDataKeyGenre = AVMetadataKey(rawValue: "@gen")
    public static let quickTimeUserDataKeyHostComputer = AVMetadataKey(rawValue: "@hst")
    public static let quickTimeUserDataKeyInformation = AVMetadataKey(rawValue: "@inf")
    public static let quickTimeUserDataKeyKeywords = AVMetadataKey(rawValue: "@key")
    public static let quickTimeUserDataKeyLocationISO6709 = AVMetadataKey(rawValue: "@xyz")
    public static let quickTimeUserDataKeyMake = AVMetadataKey(rawValue: "@mak")
    public static let quickTimeUserDataKeyModel = AVMetadataKey(rawValue: "@mod")
    public static let quickTimeUserDataKeyOriginalArtist = AVMetadataKey(rawValue: "@ope")
    public static let quickTimeUserDataKeyOriginalFormat = AVMetadataKey(rawValue: "@fmt")
    public static let quickTimeUserDataKeyOriginalSource = AVMetadataKey(rawValue: "@src")
    public static let quickTimeUserDataKeyPerformers = AVMetadataKey(rawValue: "@prf")
    public static let quickTimeUserDataKeyPhonogramRights = AVMetadataKey(rawValue: "@phg")
    public static let quickTimeUserDataKeyProducer = AVMetadataKey(rawValue: "@prd")
    public static let quickTimeUserDataKeyProduct = AVMetadataKey(rawValue: "@PRD")
    public static let quickTimeUserDataKeyPublisher = AVMetadataKey(rawValue: "@pub")
    public static let quickTimeUserDataKeySoftware = AVMetadataKey(rawValue: "@swr")
    public static let quickTimeUserDataKeySpecialPlaybackRequirements = AVMetadataKey(rawValue: "@req")
    public static let quickTimeUserDataKeyTaggedCharacteristic = AVMetadataKey(rawValue: "tagc")
    public static let quickTimeUserDataKeyTrack = AVMetadataKey(rawValue: "@trk")
    public static let quickTimeUserDataKeyTrackName = AVMetadataKey(rawValue: "tnam")
    public static let quickTimeUserDataKeyURLLink = AVMetadataKey(rawValue: "@url")
    public static let quickTimeUserDataKeyWarning = AVMetadataKey(rawValue: "@wrn")
    public static let quickTimeUserDataKeyWriter = AVMetadataKey(rawValue: "@wrt")
    @available(*, deprecated)
    public static let id3MetadataKeyCommerical = AVMetadataKey(rawValue: "COMR")
}

/// A family of metadata keys (common, QuickTime, iTunes, ID3, ...).
public struct AVMetadataKeySpace: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let audioFile = AVMetadataKeySpace(rawValue: "caaf")
    public static let common = AVMetadataKeySpace(rawValue: "comn")
    public static let hlsDateRange = AVMetadataKeySpace(rawValue: "lsdr")
    public static let iTunes = AVMetadataKeySpace(rawValue: "itsk")
    public static let icy = AVMetadataKeySpace(rawValue: "icy")
    public static let id3 = AVMetadataKeySpace(rawValue: "org.id3")
    public static let isoUserData = AVMetadataKeySpace(rawValue: "uiso")
    public static let quickTimeMetadata = AVMetadataKeySpace(rawValue: "mdta")
    public static let quickTimeUserData = AVMetadataKeySpace(rawValue: "udta")
}

/// A preset of output settings for writing media.
public struct AVOutputSettingsPreset: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let hevc1920x1080 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetHEVC1920x1080")
    public static let hevc1920x1080WithAlpha = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetHEVC1920x1080WithAlpha")
    public static let hevc3840x2160 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetHEVC3840x2160")
    public static let hevc3840x2160WithAlpha = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetHEVC3840x2160WithAlpha")
    public static let hevc4320x2160 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetHEVC4320x2160")
    public static let hevc7680x4320 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetHEVC7680x4320")
    public static let mvhevc1440x1440 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetMVHEVC1440x1440")
    public static let mvhevc4320x4320 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetMVHEVC4320x4320")
    public static let mvhevc7680x7680 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetMVHEVC7680x7680")
    public static let mvhevc960x960 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPresetMVHEVC960x960")
    public static let preset1280x720 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPreset1280x720")
    public static let preset1920x1080 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPreset1920x1080")
    public static let preset3840x2160 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPreset3840x2160")
    public static let preset640x480 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPreset640x480")
    public static let preset960x540 = AVOutputSettingsPreset(rawValue: "AVOutputSettingsPreset960x540")
}

/// A string value of AVFoundation.
public struct AVPlayerIntegratedTimelineSnapshotsOutOfSyncReason: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let currentSegmentChanged = AVPlayerIntegratedTimelineSnapshotsOutOfSyncReason(rawValue: "AVPlayerIntegratedTimelineSnapshotsOutOfSyncReasonCurrentSegmentChanged")
    public static let loadedTimeRangesChanged = AVPlayerIntegratedTimelineSnapshotsOutOfSyncReason(rawValue: "AVPlayerIntegratedTimelineSnapshotsOutOfSyncReasonLoadedTimeRangesChanged")
    public static let segmentsChanged = AVPlayerIntegratedTimelineSnapshotsOutOfSyncReason(rawValue: "AVPlayerIntegratedTimelineSnapshotsOutOfSyncReasonSegmentsChanged")
}

/// A string value of AVFoundation.
public struct AVVideoApertureMode: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let cleanAperture = AVVideoApertureMode(rawValue: "CleanAperture")
    public static let encodedPixels = AVVideoApertureMode(rawValue: "EncodedPixels")
    public static let productionAperture = AVVideoApertureMode(rawValue: "ProductionAperture")
}

/// A video codec, by its four-character code.
public struct AVVideoCodecType: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let JPEGXL = AVVideoCodecType(rawValue: "jxlc")
    public static let appleProRes4444XQ = AVVideoCodecType(rawValue: "ap4x")
    public static let h264 = AVVideoCodecType(rawValue: "avc1")
    public static let hevc = AVVideoCodecType(rawValue: "hvc1")
    public static let hevcWithAlpha = AVVideoCodecType(rawValue: "muxa")
    public static let jpeg = AVVideoCodecType(rawValue: "jpeg")
    public static let proRes422 = AVVideoCodecType(rawValue: "apcn")
    public static let proRes422HQ = AVVideoCodecType(rawValue: "apch")
    public static let proRes422LT = AVVideoCodecType(rawValue: "apcs")
    public static let proRes422Proxy = AVVideoCodecType(rawValue: "apco")
    public static let proRes4444 = AVVideoCodecType(rawValue: "ap4h")
    public static let proResRAW = AVVideoCodecType(rawValue: "aprn")
    public static let proResRAWHQ = AVVideoCodecType(rawValue: "aprh")
}

/// A string value of AVFoundation.
public struct AVVideoRange: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let hlg = AVVideoRange(rawValue: "AVVideoRangeHLG")
    public static let pq = AVVideoRange(rawValue: "AVVideoRangePQ")
    public static let sdr = AVVideoRange(rawValue: "AVVideoRangeSDR")
}

public let AVAssetExportPreset1280x720: String = "AVAssetExportPreset1280x720"
public let AVAssetExportPreset1920x1080: String = "AVAssetExportPreset1920x1080"
public let AVAssetExportPreset3840x2160: String = "AVAssetExportPreset3840x2160"
public let AVAssetExportPreset640x480: String = "AVAssetExportPreset640x480"
public let AVAssetExportPreset960x540: String = "AVAssetExportPreset960x540"
public let AVAssetExportPresetAppleM4A: String = "AVAssetExportPresetAppleM4A"
public let AVAssetExportPresetAppleProRes422LPCM: String = "AVAssetExportPresetAppleProRes422LPCM"
public let AVAssetExportPresetAppleProRes4444LPCM: String = "AVAssetExportPresetAppleProRes4444LPCM"
public let AVAssetExportPresetHEVC1920x1080: String = "AVAssetExportPresetHEVC1920x1080"
public let AVAssetExportPresetHEVC1920x1080WithAlpha: String = "AVAssetExportPresetHEVC1920x1080WithAlpha"
public let AVAssetExportPresetHEVC3840x2160: String = "AVAssetExportPresetHEVC3840x2160"
public let AVAssetExportPresetHEVC3840x2160WithAlpha: String = "AVAssetExportPresetHEVC3840x2160WithAlpha"
public let AVAssetExportPresetHEVC4320x2160: String = "AVAssetExportPresetHEVC4320x2160"
public let AVAssetExportPresetHEVC7680x4320: String = "AVAssetExportPresetHEVC7680x4320"
public let AVAssetExportPresetHEVCHighestQuality: String = "AVAssetExportPresetHEVCHighestQuality"
public let AVAssetExportPresetHEVCHighestQualityWithAlpha: String = "AVAssetExportPresetHEVCHighestQualityWithAlpha"
public let AVAssetExportPresetHighestQuality: String = "AVAssetExportPresetHighestQuality"
public let AVAssetExportPresetLowQuality: String = "AVAssetExportPresetLowQuality"
public let AVAssetExportPresetMVHEVC1440x1440: String = "AVAssetExportPresetMVHEVC1440x1440"
public let AVAssetExportPresetMVHEVC4320x4320: String = "AVAssetExportPresetMVHEVC4320x4320"
public let AVAssetExportPresetMVHEVC7680x7680: String = "AVAssetExportPresetMVHEVC7680x7680"
public let AVAssetExportPresetMVHEVC960x960: String = "AVAssetExportPresetMVHEVC960x960"
public let AVAssetExportPresetMediumQuality: String = "AVAssetExportPresetMediumQuality"
public let AVAssetExportPresetPassthrough: String = "AVAssetExportPresetPassthrough"
public let AVContentKeyRequestProtocolVersionsKey: String = "ProtocolVersionsKey"
public let AVContentKeyRequestRandomDeviceIdentifierSeedKey: String = "RandomDeviceIdentifierSeedKey"
public let AVContentKeyRequestRequiresValidationDataInSecureTokenKey: String = "RequiresValidationDataInSecureTokenKey"
public let AVContentKeyRequestShouldRandomizeDeviceIdentifierKey: String = "ShouldRandomizeDeviceIdentifierKey"
public let AVCoreAnimationBeginTimeAtZero: CFTimeInterval = 1e-100
public let AVErrorDeviceKey: String = "AVErrorDeviceKey"
public let AVErrorFileSizeKey: String = "AVErrorFileSizeKey"
public let AVErrorFileTypeKey: String = "AVErrorFileTypeKey"
public let AVErrorMediaSubTypeKey: String = "AVErrorMediaSubTypeKey"
public let AVErrorMediaTypeKey: String = "AVErrorMediaTypeKey"
public let AVErrorPIDKey: String = "AVErrorPIDKey"
public let AVErrorPersistentTrackIDKey: String = "AVErrorPersistentTrackIDKey"
public let AVErrorPresentationTimeStampKey: String = "AVErrorPresentationTimeStampKey"
public let AVErrorRecordingSuccessfullyFinishedKey: String = "AVErrorRecordingSuccessfullyFinishedKey"
public let AVErrorTimeKey: String = "AVErrorTimeKey"
public let AVMovieReferenceRestrictionsKey: String = "AVMovieReferenceRestrictionsKey"
public let AVPlayerInterstitialEventMonitorScheduleRequestErrorKey: String = "InterstitialScheduleRequestCompletedErrorKey"
public let AVPlayerInterstitialEventMonitorScheduleRequestIdentifierKey: String = "InterstitialScheduleRequestCompletedIdentifierKey"
public let AVPlayerInterstitialEventMonitorScheduleRequestResponseKey: String = "InterstitialScheduleRequestCompletedResponseKey"
public let AVSampleBufferDisplayLayerFailedToDecodeNotificationErrorKey: String = "AVSampleBufferDisplayLayerFailedToDecodeNotificationErrorKey"
public let AVStreamingKeyDeliveryContentKeyType: String = "com.apple.streamingkeydelivery.contentkey"
public let AVStreamingKeyDeliveryPersistentContentKeyType: String = "com.apple.streamingkeydelivery.persistentcontentkey"
public let AVURLAssetAllowsCellularAccessKey: String = "AVURLAssetAllowsCellularAccessKey"
public let AVURLAssetAllowsConstrainedNetworkAccessKey: String = "AVURLAssetAllowsConstrainedNetworkAccessKey"
public let AVURLAssetAllowsExpensiveNetworkAccessKey: String = "AVURLAssetAllowsExpensiveNetworkAccessKey"
public let AVURLAssetHTTPCookiesKey: String = "AVURLAssetHTTPCookiesKey"
public let AVURLAssetHTTPUserAgentKey: String = "AVURLAssetHTTPUserAgentKey"
public let AVURLAssetOverrideMIMETypeKey: String = "AVURLAssetOutOfBandMIMETypeKey"
public let AVURLAssetPrimarySessionIdentifierKey: String = "AVURLAssetPrimarySessionIdentifierKey"
public let AVURLAssetReferenceRestrictionsKey: String = "AVURLAssetReferenceRestrictionsKey"
public let AVURLAssetShouldParseExternalSphericalTagsKey: String = "AVURLAssetShouldParseExternalSphericalTagsKey"
public let AVURLAssetURLRequestAttributionKey: String = "AVURLAssetURLRequestAttributionKey"
public let AVVideoAllowFrameReorderingKey: String = "AllowFrameReordering"
public let AVVideoAllowWideColorKey: String = "AVVideoAllowWideColorKey"
public let AVVideoAverageBitRateKey: String = "AverageBitRate"
public let AVVideoAverageNonDroppableFrameRateKey: String = "AverageNonDroppableFrameRate"
public let AVVideoCleanApertureHeightKey: String = "AVVideoCleanApertureHeightKey"
public let AVVideoCleanApertureHorizontalOffsetKey: String = "AVVideoCleanApertureHorizontalOffsetKey"
public let AVVideoCleanApertureKey: String = "AVVideoCleanApertureKey"
public let AVVideoCleanApertureVerticalOffsetKey: String = "AVVideoCleanApertureVerticalOffsetKey"
public let AVVideoCleanApertureWidthKey: String = "AVVideoCleanApertureWidthKey"
public let AVVideoCodecKey: String = "AVVideoCodecKey"
public let AVVideoColorPrimariesKey: String = "ColorPrimaries"
public let AVVideoColorPrimaries_ITU_R_2020: String = "ITU_R_2020"
public let AVVideoColorPrimaries_ITU_R_709_2: String = "ITU_R_709_2"
public let AVVideoColorPrimaries_P3_D65: String = "P3_D65"
public let AVVideoColorPrimaries_SMPTE_C: String = "SMPTE_C"
public let AVVideoColorPropertiesKey: String = "AVVideoColorPropertiesKey"
public let AVVideoCompressionPropertiesKey: String = "AVVideoCompressionPropertiesKey"
public let AVVideoDecompressionPropertiesKey: String = "AVVideoDecompressionPropertiesKey"
public let AVVideoExpectedSourceFrameRateKey: String = "ExpectedFrameRate"
public let AVVideoH264EntropyModeCABAC: String = "CABAC"
public let AVVideoH264EntropyModeCAVLC: String = "CAVLC"
public let AVVideoH264EntropyModeKey: String = "H264EntropyMode"
public let AVVideoHeightKey: String = "AVVideoHeightKey"
public let AVVideoLogTransferFunctionKey: String = "LogTransferFunction"
public let AVVideoLogTransferFunction_AppleLog: String = "com.apple.rec2020.apple-log"
public let AVVideoLogTransferFunction_AppleLog2: String = "com.apple.apple-wide-gamut.apple-log"
public let AVVideoMaxKeyFrameIntervalDurationKey: String = "MaxKeyFrameIntervalDuration"
public let AVVideoMaxKeyFrameIntervalKey: String = "MaxKeyFrameInterval"
public let AVVideoPixelAspectRatioHorizontalSpacingKey: String = "AVVideoPixelAspectRatioHorizontalSpacingKey"
public let AVVideoPixelAspectRatioKey: String = "AVVideoPixelAspectRatioKey"
public let AVVideoPixelAspectRatioVerticalSpacingKey: String = "AVVideoPixelAspectRatioVerticalSpacingKey"
public let AVVideoProfileLevelH264Baseline30: String = "H264_Baseline_3_0"
public let AVVideoProfileLevelH264Baseline31: String = "H264_Baseline_3_1"
public let AVVideoProfileLevelH264Baseline41: String = "H264_Baseline_4_1"
public let AVVideoProfileLevelH264BaselineAutoLevel: String = "H264_Baseline_AutoLevel"
public let AVVideoProfileLevelH264High40: String = "H264_High_4_0"
public let AVVideoProfileLevelH264High41: String = "H264_High_4_1"
public let AVVideoProfileLevelH264HighAutoLevel: String = "H264_High_AutoLevel"
public let AVVideoProfileLevelH264Main30: String = "H264_Main_3_0"
public let AVVideoProfileLevelH264Main31: String = "H264_Main_3_1"
public let AVVideoProfileLevelH264Main32: String = "H264_Main_3_2"
public let AVVideoProfileLevelH264Main41: String = "H264_Main_4_1"
public let AVVideoProfileLevelH264MainAutoLevel: String = "H264_Main_AutoLevel"
public let AVVideoProfileLevelKey: String = "ProfileLevel"
public let AVVideoQualityKey: String = "Quality"
public let AVVideoScalingModeFit: String = "AVVideoScalingModeFit"
public let AVVideoScalingModeKey: String = "AVVideoScalingModeKey"
public let AVVideoScalingModeResize: String = "AVVideoScalingModeResize"
public let AVVideoScalingModeResizeAspect: String = "AVVideoScalingModeResizeAspect"
public let AVVideoScalingModeResizeAspectFill: String = "AVVideoScalingModeResizeAspectFill"
public let AVVideoTransferFunctionKey: String = "TransferFunction"
public let AVVideoTransferFunction_IEC_sRGB: String = "IEC_sRGB"
public let AVVideoTransferFunction_ITU_R_2100_HLG: String = "ITU_R_2100_HLG"
public let AVVideoTransferFunction_ITU_R_709_2: String = "ITU_R_709_2"
public let AVVideoTransferFunction_Linear: String = "Linear"
public let AVVideoTransferFunction_SMPTE_ST_2084_PQ: String = "SMPTE_ST_2084_PQ"
public let AVVideoWidthKey: String = "AVVideoWidthKey"
public let AVVideoYCbCrMatrixKey: String = "YCbCrMatrix"
public let AVVideoYCbCrMatrix_ITU_R_2020: String = "ITU_R_2020"
public let AVVideoYCbCrMatrix_ITU_R_601_4: String = "ITU_R_601_4"
public let AVVideoYCbCrMatrix_ITU_R_709_2: String = "ITU_R_709_2"
@available(*, deprecated)
public let AVAssetDownloadTaskMediaSelectionKey: String = "AVAssetDownloadTaskMediaSelectionKey"
@available(*, deprecated)
public let AVAssetDownloadTaskMediaSelectionPrefersMultichannelKey: String = "AVAssetDownloadTaskMediaSelectionPrefersMultichannelKey"
@available(*, deprecated)
public let AVAssetDownloadTaskMinimumRequiredMediaBitrateKey: String = "AVAssetDownloadTaskMinimumRequiredMediaBitrateKey"
@available(*, deprecated)
public let AVAssetDownloadTaskMinimumRequiredPresentationSizeKey: String = "AVAssetDownloadTaskMinimumRequiredPresentationSizeKey"
@available(*, deprecated)
public let AVAssetDownloadTaskPrefersHDRKey: String = "AVAssetDownloadTaskPrefersHDRKey"
@available(*, deprecated)
public let AVAssetResourceLoadingRequestStreamingContentKeyRequestRequiresPersistentKey: String = "StreamingContentKeyRequestRequiresPersistentKey"
@available(*, deprecated)
public let AVMovieShouldSupportAliasDataReferencesKey: String = "AVMovieShouldSupportAliasDataReferencesKey"
@available(*, deprecated)
public let AVSampleBufferVideoRendererRequiresFlushToResumeDecodingDidChangeNotificationRequiresFlushKey: String = "AVSampleBufferVideoRendererRequiresFlushToResumeDecodingDidChangeNotificationRequiresFlushKey"
@available(*, deprecated)
public let AVVideoCodecH264: String = "avc1"
@available(*, deprecated)
public let AVVideoCodecHEVC: String = "hvc1"
@available(*, deprecated)
public let AVVideoCodecJPEG: String = "jpeg"
