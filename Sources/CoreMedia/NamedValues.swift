// The named values of Core Media's Swift types (media types and subtypes, extension keys and values,
// attachment keys, flags and errors), with the raw values iOS uses.
import Foundation

extension CMBlockBuffer.Error {
    public static let badCustomBlockSource = NSError(domain: NSOSStatusErrorDomain, code: -12702)
    public static let badLengthParameter = NSError(domain: NSOSStatusErrorDomain, code: -12704)
    public static let badOffsetParameter = NSError(domain: NSOSStatusErrorDomain, code: -12703)
    public static let badPointerParameter = NSError(domain: NSOSStatusErrorDomain, code: -12705)
    public static let blockAllocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12701)
    public static let emptyBlockBuffer = NSError(domain: NSOSStatusErrorDomain, code: -12706)
    public static let insufficientSpace = NSError(domain: NSOSStatusErrorDomain, code: -12708)
    public static let structureAllocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12700)
    public static let unallocatedBlock = NSError(domain: NSOSStatusErrorDomain, code: -12707)
}

extension CMBlockBuffer.Flags {
    public static let alwaysCopyData = CMBlockBuffer.Flags(rawValue: 2)
    public static let assureMemoryNow = CMBlockBuffer.Flags(rawValue: 1)
    public static let dontOptimizeDepth = CMBlockBuffer.Flags(rawValue: 4)
    public static let permitEmptyReference = CMBlockBuffer.Flags(rawValue: 8)
}

extension CMBufferQueue.Error {
    public static let allocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12760)
    public static let badTriggerDuration = NSError(domain: NSOSStatusErrorDomain, code: -12765)
    public static let cannotModifyQueueFromTriggerCallback = NSError(domain: NSOSStatusErrorDomain, code: -12766)
    public static let enqueueAfterEndOfData = NSError(domain: NSOSStatusErrorDomain, code: -12763)
    public static let invalidBuffer = NSError(domain: NSOSStatusErrorDomain, code: -12769)
    public static let invalidCMBufferCallbacksStruct = NSError(domain: NSOSStatusErrorDomain, code: -12762)
    public static let invalidTriggerCondition = NSError(domain: NSOSStatusErrorDomain, code: -12767)
    public static let invalidTriggerToken = NSError(domain: NSOSStatusErrorDomain, code: -12768)
    public static let queueIsFull = NSError(domain: NSOSStatusErrorDomain, code: -12764)
    public static let requiredParameterMissing = NSError(domain: NSOSStatusErrorDomain, code: -12761)
}

extension CMClock.Error {
    public static let allocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12747)
    public static let invalidParameter = NSError(domain: NSOSStatusErrorDomain, code: -12746)
    public static let missingRequiredParameter = NSError(domain: NSOSStatusErrorDomain, code: -12745)
    public static let unsupportedOperation = NSError(domain: NSOSStatusErrorDomain, code: -12756)

    public static let preferredStartTimeNotAvailable = NSError(domain: NSOSStatusErrorDomain, code: -12758)
}

extension CMFormatDescription.EqualityMask {
    public static let all = CMFormatDescription.EqualityMask(rawValue: 0xf)
    public static let channelLayout = CMFormatDescription.EqualityMask(rawValue: 4)
    public static let extensions = CMFormatDescription.EqualityMask(rawValue: 8)
    public static let magicCookie = CMFormatDescription.EqualityMask(rawValue: 2)
    public static let streamBasicDescription = CMFormatDescription.EqualityMask(rawValue: 1)
}

extension CMFormatDescription.Error {
    public static let allocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12711)
    public static let invalidParameter = NSError(domain: NSOSStatusErrorDomain, code: -12710)
    public static let valueNotAvailable = NSError(domain: NSOSStatusErrorDomain, code: -12718)
}

extension CMFormatDescription.Extensions.Key {
    public static let alphaChannelMode = CMFormatDescription.Extensions.Key(rawValue: "AlphaChannelMode")
    public static let alternativeTransferCharacteristics = CMFormatDescription.Extensions.Key(rawValue: "AlternativeTransferCharacteristics")
    public static let ambientViewingEnvironment = CMFormatDescription.Extensions.Key(rawValue: "AmbientViewingEnvironment")
    public static let auxiliaryTypeInfo = CMFormatDescription.Extensions.Key(rawValue: "AuxiliaryTypeInfo")
    public static let backgroundColor = CMFormatDescription.Extensions.Key(rawValue: "BackgroundColor")
    public static let bitsPerComponent = CMFormatDescription.Extensions.Key(rawValue: "BitsPerComponent")
    public static let bytesPerRow = CMFormatDescription.Extensions.Key(rawValue: "CVBytesPerRow")
    public static let cameraCalibrationDataLensCollection = CMFormatDescription.Extensions.Key(rawValue: "CameraCalibrationDataLensCollection")
    public static let chromaLocationBottomField = CMFormatDescription.Extensions.Key(rawValue: "CVImageBufferChromaLocationBottomField")
    public static let chromaLocationTopField = CMFormatDescription.Extensions.Key(rawValue: "CVImageBufferChromaLocationTopField")
    public static let cleanAperture = CMFormatDescription.Extensions.Key(rawValue: "CVCleanAperture")
    public static let colorPrimaries = CMFormatDescription.Extensions.Key(rawValue: "CVImageBufferColorPrimaries")
    public static let conformsToMPEG2VideoProfile = CMFormatDescription.Extensions.Key(rawValue: "ConformsToMPEG2VideoProfile")
    public static let containsAlphaChannel = CMFormatDescription.Extensions.Key(rawValue: "ContainsAlphaChannel")
    public static let contentColorVolume = CMFormatDescription.Extensions.Key(rawValue: "ContentColorVolume")
    public static let contentLightLevelInfo = CMFormatDescription.Extensions.Key(rawValue: "ContentLightLevelInfo")
    public static let convertedFromExternalSphericalTags = CMFormatDescription.Extensions.Key(rawValue: "ConvertedFromExternalSphericalTags")
    public static let defaultFontName = CMFormatDescription.Extensions.Key(rawValue: "DefaultFontName")
    public static let defaultStyle = CMFormatDescription.Extensions.Key(rawValue: "DefaultStyle")
    public static let defaultTextBox = CMFormatDescription.Extensions.Key(rawValue: "DefaultTextBox")
    public static let depth = CMFormatDescription.Extensions.Key(rawValue: "Depth")
    public static let displayFlags = CMFormatDescription.Extensions.Key(rawValue: "DisplayFlags")
    public static let fieldCount = CMFormatDescription.Extensions.Key(rawValue: "CVFieldCount")
    public static let fieldDetail = CMFormatDescription.Extensions.Key(rawValue: "CVFieldDetail")
    public static let fontTable = CMFormatDescription.Extensions.Key(rawValue: "FontTable")
    public static let formatName = CMFormatDescription.Extensions.Key(rawValue: "FormatName")
    public static let fullRangeVideo = CMFormatDescription.Extensions.Key(rawValue: "FullRangeVideo")
    public static let gammaLevel = CMFormatDescription.Extensions.Key(rawValue: "CVImageBufferGammaLevel")
    public static let hasAdditionalViews = CMFormatDescription.Extensions.Key(rawValue: "HasAdditionalViews")
    public static let hasLeftStereoEyeView = CMFormatDescription.Extensions.Key(rawValue: "HasLeftStereoEyeView")
    public static let hasRightStereoEyeView = CMFormatDescription.Extensions.Key(rawValue: "HasRightStereoEyeView")
    public static let heroEye = CMFormatDescription.Extensions.Key(rawValue: "HeroEye")
    public static let horizontalDisparityAdjustment = CMFormatDescription.Extensions.Key(rawValue: "HorizontalDisparityAdjustment")
    public static let horizontalFieldOfView = CMFormatDescription.Extensions.Key(rawValue: "HorizontalFieldOfView")
    public static let horizontalJustification = CMFormatDescription.Extensions.Key(rawValue: "HorizontalJustification")
    public static let iccProfile = CMFormatDescription.Extensions.Key(rawValue: "CVImageBufferICCProfile")
    public static let logTransferFunction = CMFormatDescription.Extensions.Key(rawValue: "LogTransferFunction")
    public static let masteringDisplayColorVolume = CMFormatDescription.Extensions.Key(rawValue: "MasteringDisplayColorVolume")
    public static let metadataKeyTable = CMFormatDescription.Extensions.Key(rawValue: "MetadataKeyTable")
    public static let originalCompressionSettings = CMFormatDescription.Extensions.Key(rawValue: "com.apple.fig.format_description.original_compression_settings")
    public static let pixelAspectRatio = CMFormatDescription.Extensions.Key(rawValue: "CVPixelAspectRatio")
    public static let projectionKind = CMFormatDescription.Extensions.Key(rawValue: "ProjectionKind")
    public static let protectedContentOriginalFormat = CMFormatDescription.Extensions.Key(rawValue: "CommonEncryptionOriginalFormat")
    public static let revisionLevel = CMFormatDescription.Extensions.Key(rawValue: "RevisionLevel")
    public static let sampleDescriptionExtensionAtoms = CMFormatDescription.Extensions.Key(rawValue: "SampleDescriptionExtensionAtoms")
    public static let sourceReferenceName = CMFormatDescription.Extensions.Key(rawValue: "TimeCode_SourceReferenceName")
    public static let spatialQuality = CMFormatDescription.Extensions.Key(rawValue: "SpatialQuality")
    public static let stereoCameraBaseline = CMFormatDescription.Extensions.Key(rawValue: "StereoCameraBaseline")
    public static let temporalQuality = CMFormatDescription.Extensions.Key(rawValue: "TemporalQuality")
    public static let textJustification = CMFormatDescription.Extensions.Key(rawValue: "TextJustification")
    public static let transferFunction = CMFormatDescription.Extensions.Key(rawValue: "CVImageBufferTransferFunction")
    public static let vendor = CMFormatDescription.Extensions.Key(rawValue: "Vendor")
    public static let verbatimISOSampleEntry = CMFormatDescription.Extensions.Key(rawValue: "VerbatimISOSampleEntry")
    public static let verbatimSampleDescription = CMFormatDescription.Extensions.Key(rawValue: "VerbatimSampleDescription")
    public static let version = CMFormatDescription.Extensions.Key(rawValue: "Version")
    public static let verticalJustification = CMFormatDescription.Extensions.Key(rawValue: "VerticalJustification")
    public static let viewPackingKind = CMFormatDescription.Extensions.Key(rawValue: "ViewPackingKind")
    public static let yCbCrMatrix = CMFormatDescription.Extensions.Key(rawValue: "CVImageBufferYCbCrMatrix")
}

extension CMFormatDescription.Extensions.Value.AlphaChannelMode {
    public static let premultipliedAlpha = CMFormatDescription.Extensions.Value.AlphaChannelMode(rawValue: "PremultipliedAlpha")
    public static let straightAlpha = CMFormatDescription.Extensions.Value.AlphaChannelMode(rawValue: "StraightAlpha")
}

extension CMFormatDescription.Extensions.Value.ChromaLocation {
    public static let bottom = CMFormatDescription.Extensions.Value.ChromaLocation(rawValue: "Bottom")
    public static let bottomLeft = CMFormatDescription.Extensions.Value.ChromaLocation(rawValue: "BottomLeft")
    public static let center = CMFormatDescription.Extensions.Value.ChromaLocation(rawValue: "Center")
    public static let dv420 = CMFormatDescription.Extensions.Value.ChromaLocation(rawValue: "DV 4:2:0")
    public static let left = CMFormatDescription.Extensions.Value.ChromaLocation(rawValue: "Left")
    public static let top = CMFormatDescription.Extensions.Value.ChromaLocation(rawValue: "Top")
    public static let topLeft = CMFormatDescription.Extensions.Value.ChromaLocation(rawValue: "TopLeft")
}

extension CMFormatDescription.Extensions.Value.ColorPrimaries {
    public static let dci_P3 = CMFormatDescription.Extensions.Value.ColorPrimaries(rawValue: "DCI_P3")
    public static let ebu_3213 = CMFormatDescription.Extensions.Value.ColorPrimaries(rawValue: "EBU_3213")
    public static let itu_R_2020 = CMFormatDescription.Extensions.Value.ColorPrimaries(rawValue: "ITU_R_2020")
    public static let itu_R_709_2 = CMFormatDescription.Extensions.Value.ColorPrimaries(rawValue: "ITU_R_709_2")
    public static let p22 = CMFormatDescription.Extensions.Value.ColorPrimaries(rawValue: "P22")
    public static let p3_D65 = CMFormatDescription.Extensions.Value.ColorPrimaries(rawValue: "P3_D65")
    public static let smpte_C = CMFormatDescription.Extensions.Value.ColorPrimaries(rawValue: "SMPTE_C")
}

extension CMFormatDescription.Extensions.Value.FieldDetail {
    public static let spatialFirstLineEarly = CMFormatDescription.Extensions.Value.FieldDetail(rawValue: "SpatialFirstLineEarly")
    public static let spatialFirstLineLate = CMFormatDescription.Extensions.Value.FieldDetail(rawValue: "SpatialFirstLineLate")
    public static let temporalBottomFirst = CMFormatDescription.Extensions.Value.FieldDetail(rawValue: "TemporalBottomFirst")
    public static let temporalTopFirst = CMFormatDescription.Extensions.Value.FieldDetail(rawValue: "TemporalTopFirst")
}

extension CMFormatDescription.Extensions.Value.FontFace {
    public static let all = CMFormatDescription.Extensions.Value.FontFace(rawValue: 7)
    public static let bold = CMFormatDescription.Extensions.Value.FontFace(rawValue: 1)
    public static let italic = CMFormatDescription.Extensions.Value.FontFace(rawValue: 2)
    public static let underline = CMFormatDescription.Extensions.Value.FontFace(rawValue: 4)
}

extension CMFormatDescription.Extensions.Value.HeroEye {
    public static let left = CMFormatDescription.Extensions.Value.HeroEye(rawValue: "Left")
    public static let right = CMFormatDescription.Extensions.Value.HeroEye(rawValue: "Right")
}

extension CMFormatDescription.Extensions.Value.LogTransferFunction {
    public static let appleLog = CMFormatDescription.Extensions.Value.LogTransferFunction(rawValue: "com.apple.rec2020.apple-log")
    public static let appleLog2 = CMFormatDescription.Extensions.Value.LogTransferFunction(rawValue: "com.apple.apple-wide-gamut.apple-log")
}

extension CMFormatDescription.Extensions.Value.MPEG2VideoProfile {
    public static let hdv_1080i50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647633 as FourCharCode) // 'hdv3'
    public static let hdv_1080i60 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647632 as FourCharCode) // 'hdv2'
    public static let hdv_1080p24 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647636 as FourCharCode) // 'hdv6'
    public static let hdv_1080p25 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647637 as FourCharCode) // 'hdv7'
    public static let hdv_1080p30 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647638 as FourCharCode) // 'hdv8'
    public static let hdv_720p24 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647634 as FourCharCode) // 'hdv4'
    public static let hdv_720p25 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647635 as FourCharCode) // 'hdv5'
    public static let hdv_720p30 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647631 as FourCharCode) // 'hdv1'
    public static let hdv_720p50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647661 as FourCharCode) // 'hdva'
    public static let hdv_720p60 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x68647639 as FourCharCode) // 'hdv9'
    public static let xdcam_EX_1080i50_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647663 as FourCharCode) // 'xdvc'
    public static let xdcam_EX_1080i60_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647662 as FourCharCode) // 'xdvb'
    public static let xdcam_EX_1080p24_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647664 as FourCharCode) // 'xdvd'
    public static let xdcam_EX_1080p25_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647665 as FourCharCode) // 'xdve'
    public static let xdcam_EX_1080p30_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647666 as FourCharCode) // 'xdvf'
    public static let xdcam_EX_720p24_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647634 as FourCharCode) // 'xdv4'
    public static let xdcam_EX_720p25_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647635 as FourCharCode) // 'xdv5'
    public static let xdcam_EX_720p30_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647631 as FourCharCode) // 'xdv1'
    public static let xdcam_EX_720p50_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647661 as FourCharCode) // 'xdva'
    public static let xdcam_EX_720p60_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647639 as FourCharCode) // 'xdv9'
    public static let xdcam_HD422_1080i50_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643563 as FourCharCode) // 'xd5c'
    public static let xdcam_HD422_1080i60_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643562 as FourCharCode) // 'xd5b'
    public static let xdcam_HD422_1080p24_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643564 as FourCharCode) // 'xd5d'
    public static let xdcam_HD422_1080p25_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643565 as FourCharCode) // 'xd5e'
    public static let xdcam_HD422_1080p30_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643566 as FourCharCode) // 'xd5f'
    public static let xdcam_HD422_540p = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78646832 as FourCharCode) // 'xdh2'
    public static let xdcam_HD422_720p24_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643534 as FourCharCode) // 'xd54'
    public static let xdcam_HD422_720p25_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643535 as FourCharCode) // 'xd55'
    public static let xdcam_HD422_720p30_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643531 as FourCharCode) // 'xd51'
    public static let xdcam_HD422_720p50_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643561 as FourCharCode) // 'xd5a'
    public static let xdcam_HD422_720p60_CBR50 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78643539 as FourCharCode) // 'xd59'
    public static let xdcam_HD_1080i50_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647633 as FourCharCode) // 'xdv3'
    public static let xdcam_HD_1080i60_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647632 as FourCharCode) // 'xdv2'
    public static let xdcam_HD_1080p24_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647636 as FourCharCode) // 'xdv6'
    public static let xdcam_HD_1080p25_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647637 as FourCharCode) // 'xdv7'
    public static let xdcam_HD_1080p30_VBR35 = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78647638 as FourCharCode) // 'xdv8'
    public static let xdcam_HD_540p = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78646864 as FourCharCode) // 'xdhd'
    public static let xf = CMFormatDescription.Extensions.Value.MPEG2VideoProfile(rawValue: 0x78667a31 as FourCharCode) // 'xfz1'
}

extension CMFormatDescription.Extensions.Value.ProjectionKind {
    public static let appleImmersiveVideo = CMFormatDescription.Extensions.Value.ProjectionKind(rawValue: "AppleImmersiveVideo")
    public static let equirectangular = CMFormatDescription.Extensions.Value.ProjectionKind(rawValue: "Equirectangular")
    public static let halfEquirectangular = CMFormatDescription.Extensions.Value.ProjectionKind(rawValue: "HalfEquirectangular")
    public static let parametricImmersive = CMFormatDescription.Extensions.Value.ProjectionKind(rawValue: "ParametricImmersive")
    public static let rectilinear = CMFormatDescription.Extensions.Value.ProjectionKind(rawValue: "Rectilinear")
}

extension CMFormatDescription.Extensions.Value.TextDisplayFlags {
    public static let allSubtitlesForced = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x80000000)
    public static let continuousKaraoke = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x800)
    public static let fillTextRegion = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x40000)
    public static let forcedSubtitlesPresent = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x40000000)
    public static let obeySubtitleFormatting = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x20000000)
    public static let scrollDirectionMask = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x180)
    public static let scrollDirection_bottomToTop = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0)
    public static let scrollDirection_leftToRight = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x180)
    public static let scrollDirection_rightToLeft = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x80)
    public static let scrollDirection_topToBottom = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x100)
    public static let scrollIn = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x20)
    public static let scrollOut = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x40)
    public static let writeTextVertically = CMFormatDescription.Extensions.Value.TextDisplayFlags(rawValue: 0x20000)
}

extension CMFormatDescription.Extensions.Value.TextJustification {
    public static let bottom = CMFormatDescription.Extensions.Value.TextJustification(rawValue: -1)
    public static let centered = CMFormatDescription.Extensions.Value.TextJustification(rawValue: 1)
    public static let left = CMFormatDescription.Extensions.Value.TextJustification(rawValue: 0)
    public static let right = CMFormatDescription.Extensions.Value.TextJustification(rawValue: -1)
    public static let top = CMFormatDescription.Extensions.Value.TextJustification(rawValue: 0)
}

extension CMFormatDescription.Extensions.Value.TransferFunction {
    public static let itu_R_2020 = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "ITU_R_2020")
    public static let itu_R_2100_HLG = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "ITU_R_2100_HLG")
    public static let itu_R_709_2 = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "ITU_R_709_2")
    public static let linear = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "Linear")
    public static let sRGB = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "IEC_sRGB")
    public static let smpte_240M_1995 = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "SMPTE_240M_1995")
    public static let smpte_ST_2084_PQ = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "SMPTE_ST_2084_PQ")
    public static let smpte_ST_428_1 = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "SMPTE_ST_428_1")
    public static let useGamma = CMFormatDescription.Extensions.Value.TransferFunction(rawValue: "UseGamma")
}

extension CMFormatDescription.Extensions.Value.Vendor {
    public static let apple = CMFormatDescription.Extensions.Value.Vendor(rawValue: "appl")
}

extension CMFormatDescription.Extensions.Value.ViewPackingKind {
    public static let overUnder = CMFormatDescription.Extensions.Value.ViewPackingKind(rawValue: "OverUnder")
    public static let sideBySide = CMFormatDescription.Extensions.Value.ViewPackingKind(rawValue: "SideBySide")
}

extension CMFormatDescription.Extensions.Value.YCbCrMatrix {
    public static let itu_R_2020 = CMFormatDescription.Extensions.Value.YCbCrMatrix(rawValue: "ITU_R_2020")
    public static let itu_R_601_4 = CMFormatDescription.Extensions.Value.YCbCrMatrix(rawValue: "ITU_R_601_4")
    public static let itu_R_709_2 = CMFormatDescription.Extensions.Value.YCbCrMatrix(rawValue: "ITU_R_709_2")
    public static let smpted_240M_1995 = CMFormatDescription.Extensions.Value.YCbCrMatrix(rawValue: "SMPTE_240M_1995")
}

extension CMFormatDescription.MediaSubType {
    public static let aLaw = CMFormatDescription.MediaSubType(rawValue: 0x616c6177) // 'alaw'
    public static let aacAudibleProtected = CMFormatDescription.MediaSubType(rawValue: 0x61616163) // 'aaac'
    public static let aacLCProtected = CMFormatDescription.MediaSubType(rawValue: 0x70616163) // 'paac'
    public static let ac3 = CMFormatDescription.MediaSubType(rawValue: 0x61632d33) // 'ac-3'
    public static let aes3 = CMFormatDescription.MediaSubType(rawValue: 0x61657333) // 'aes3'
    public static let amr = CMFormatDescription.MediaSubType(rawValue: 0x73616d72) // 'samr'
    public static let amr_WB = CMFormatDescription.MediaSubType(rawValue: 0x73617762) // 'sawb'
    public static let animation = CMFormatDescription.MediaSubType(rawValue: 0x726c6520) // 'rle '
    public static let appleIMA4 = CMFormatDescription.MediaSubType(rawValue: 0x696d6134) // 'ima4'
    public static let appleLossless = CMFormatDescription.MediaSubType(rawValue: 0x616c6163) // 'alac'
    public static let atsc = CMFormatDescription.MediaSubType(rawValue: 0x61746363) // 'atcc'
    public static let audible = CMFormatDescription.MediaSubType(rawValue: 0x41554442) // 'AUDB'
    public static let boxed = CMFormatDescription.MediaSubType(rawValue: 0x6d656278) // 'mebx'
    public static let cea608 = CMFormatDescription.MediaSubType(rawValue: 0x63363038) // 'c608'
    public static let cea708 = CMFormatDescription.MediaSubType(rawValue: 0x63373038) // 'c708'
    public static let cinepak = CMFormatDescription.MediaSubType(rawValue: 0x63766964) // 'cvid'
    public static let counter32 = CMFormatDescription.MediaSubType(rawValue: 0x636e3332) // 'cn32'
    public static let counter64 = CMFormatDescription.MediaSubType(rawValue: 0x636e3634) // 'cn64'
    public static let dv = CMFormatDescription.MediaSubType(rawValue: 0x64762020) // 'dv  '
    public static let dvcNTSC = CMFormatDescription.MediaSubType(rawValue: 0x64766320) // 'dvc '
    public static let dvcPAL = CMFormatDescription.MediaSubType(rawValue: 0x64766370) // 'dvcp'
    public static let dvcPROHD1080i50 = CMFormatDescription.MediaSubType(rawValue: 0x64766835) // 'dvh5'
    public static let dvcPROHD1080i60 = CMFormatDescription.MediaSubType(rawValue: 0x64766836) // 'dvh6'
    public static let dvcPROHD1080p25 = CMFormatDescription.MediaSubType(rawValue: 0x64766832) // 'dvh2'
    public static let dvcPROHD1080p30 = CMFormatDescription.MediaSubType(rawValue: 0x64766833) // 'dvh3'
    public static let dvcPROHD720p50 = CMFormatDescription.MediaSubType(rawValue: 0x64766871) // 'dvhq'
    public static let dvcPROHD720p60 = CMFormatDescription.MediaSubType(rawValue: 0x64766870) // 'dvhp'
    public static let dvcPro50NTSC = CMFormatDescription.MediaSubType(rawValue: 0x6476356e) // 'dv5n'
    public static let dvcPro50PAL = CMFormatDescription.MediaSubType(rawValue: 0x64763570) // 'dv5p'
    public static let dvcProPAL = CMFormatDescription.MediaSubType(rawValue: 0x64767070) // 'dvpp'
    public static let dviIntelIMA = CMFormatDescription.MediaSubType(rawValue: 0x6d730011)
    public static let embeddedDeviceScreenRecording = CMFormatDescription.MediaSubType(rawValue: 0x69737220) // 'isr '
    public static let emsg = CMFormatDescription.MediaSubType(rawValue: 0x656d7367) // 'emsg'
    public static let enhancedAC3 = CMFormatDescription.MediaSubType(rawValue: 0x65632d33) // 'ec-3'
    public static let flac = CMFormatDescription.MediaSubType(rawValue: 0x666c6163) // 'flac'
    public static let h263 = CMFormatDescription.MediaSubType(rawValue: 0x68323633) // 'h263'
    public static let h264 = CMFormatDescription.MediaSubType(rawValue: 0x61766331) // 'avc1'
    public static let hevc = CMFormatDescription.MediaSubType(rawValue: 0x68766331) // 'hvc1'
    public static let hevcWithAlpha = CMFormatDescription.MediaSubType(rawValue: 0x6d757861) // 'muxa'
    public static let iLBC = CMFormatDescription.MediaSubType(rawValue: 0x696c6263) // 'ilbc'
    public static let icy = CMFormatDescription.MediaSubType(rawValue: 0x69637920) // 'icy '
    public static let id3 = CMFormatDescription.MediaSubType(rawValue: 0x69643320) // 'id3 '
    public static let iec60958AC3 = CMFormatDescription.MediaSubType(rawValue: 0x63616333) // 'cac3'
    public static let jpeg = CMFormatDescription.MediaSubType(rawValue: 0x6a706567) // 'jpeg'
    public static let jpeg_OpenDML = CMFormatDescription.MediaSubType(rawValue: 0x646d6231) // 'dmb1'
    public static let linearPCM = CMFormatDescription.MediaSubType(rawValue: 0x6c70636d) // 'lpcm'
    public static let mace3 = CMFormatDescription.MediaSubType(rawValue: 0x4d414333) // 'MAC3'
    public static let mace6 = CMFormatDescription.MediaSubType(rawValue: 0x4d414336) // 'MAC6'
    public static let microsoftGSM = CMFormatDescription.MediaSubType(rawValue: 0x6d730031)
    public static let midiStream = CMFormatDescription.MediaSubType(rawValue: 0x6d696469) // 'midi'
    public static let mobile3GPP = CMFormatDescription.MediaSubType(rawValue: 0x74783367) // 'tx3g'
    public static let mpeg1System = CMFormatDescription.MediaSubType(rawValue: 0x6d703173) // 'mp1s'
    public static let mpeg1Video = CMFormatDescription.MediaSubType(rawValue: 0x6d703176) // 'mp1v'
    public static let mpeg2Program = CMFormatDescription.MediaSubType(rawValue: 0x6d703270) // 'mp2p'
    public static let mpeg2Transport = CMFormatDescription.MediaSubType(rawValue: 0x6d703274) // 'mp2t'
    public static let mpeg2Video = CMFormatDescription.MediaSubType(rawValue: 0x6d703276) // 'mp2v'
    public static let mpeg4AAC = CMFormatDescription.MediaSubType(rawValue: 0x61616320) // 'aac '
    public static let mpeg4AAC_ELD = CMFormatDescription.MediaSubType(rawValue: 0x61616365) // 'aace'
    public static let mpeg4AAC_ELD_SBR = CMFormatDescription.MediaSubType(rawValue: 0x61616366) // 'aacf'
    public static let mpeg4AAC_ELD_V2 = CMFormatDescription.MediaSubType(rawValue: 0x61616367) // 'aacg'
    public static let mpeg4AAC_HE = CMFormatDescription.MediaSubType(rawValue: 0x61616368) // 'aach'
    public static let mpeg4AAC_HE_V2 = CMFormatDescription.MediaSubType(rawValue: 0x61616370) // 'aacp'
    public static let mpeg4AAC_LD = CMFormatDescription.MediaSubType(rawValue: 0x6161636c) // 'aacl'
    public static let mpeg4AAC_Spatial = CMFormatDescription.MediaSubType(rawValue: 0x61616373) // 'aacs'
    public static let mpeg4CELP = CMFormatDescription.MediaSubType(rawValue: 0x63656c70) // 'celp'
    public static let mpeg4HVXC = CMFormatDescription.MediaSubType(rawValue: 0x68767863) // 'hvxc'
    public static let mpeg4TwinVQ = CMFormatDescription.MediaSubType(rawValue: 0x74777671) // 'twvq'
    public static let mpeg4Video = CMFormatDescription.MediaSubType(rawValue: 0x6d703476) // 'mp4v'
    public static let mpegD_USAC = CMFormatDescription.MediaSubType(rawValue: 0x75736163) // 'usac'
    public static let mpegLayer1 = CMFormatDescription.MediaSubType(rawValue: 0x2e6d7031) // '.mp1'
    public static let mpegLayer2 = CMFormatDescription.MediaSubType(rawValue: 0x2e6d7032) // '.mp2'
    public static let mpegLayer3 = CMFormatDescription.MediaSubType(rawValue: 0x2e6d7033) // '.mp3'
    public static let opus = CMFormatDescription.MediaSubType(rawValue: 0x6f707573) // 'opus'
    public static let parameterValueStream = CMFormatDescription.MediaSubType(rawValue: 0x61707673) // 'apvs'
    public static let pixelFormat_16BE555 = CMFormatDescription.MediaSubType(rawValue: 0x10)
    public static let pixelFormat_16BE565 = CMFormatDescription.MediaSubType(rawValue: 0x42353635) // 'B565'
    public static let pixelFormat_16LE555 = CMFormatDescription.MediaSubType(rawValue: 0x4c353535) // 'L555'
    public static let pixelFormat_16LE5551 = CMFormatDescription.MediaSubType(rawValue: 0x35353531) // '5551'
    public static let pixelFormat_16LE565 = CMFormatDescription.MediaSubType(rawValue: 0x4c353635) // 'L565'
    public static let pixelFormat_24RGB = CMFormatDescription.MediaSubType(rawValue: 0x18)
    public static let pixelFormat_32ARGB = CMFormatDescription.MediaSubType(rawValue: 0x20)
    public static let pixelFormat_32BGRA = CMFormatDescription.MediaSubType(rawValue: 0x42475241) // 'BGRA'
    public static let pixelFormat_422YpCbCr10 = CMFormatDescription.MediaSubType(rawValue: 0x76323130) // 'v210'
    public static let pixelFormat_422YpCbCr16 = CMFormatDescription.MediaSubType(rawValue: 0x76323136) // 'v216'
    public static let pixelFormat_422YpCbCr8 = CMFormatDescription.MediaSubType(rawValue: 0x32767579) // '2vuy'
    public static let pixelFormat_422YpCbCr8_yuvs = CMFormatDescription.MediaSubType(rawValue: 0x79757673) // 'yuvs'
    public static let pixelFormat_4444YpCbCrA8 = CMFormatDescription.MediaSubType(rawValue: 0x76343038) // 'v408'
    public static let pixelFormat_444YpCbCr10 = CMFormatDescription.MediaSubType(rawValue: 0x76343130) // 'v410'
    public static let pixelFormat_444YpCbCr8 = CMFormatDescription.MediaSubType(rawValue: 0x76333038) // 'v308'
    public static let pixelFormat_8IndexedGray_WhiteIsZero = CMFormatDescription.MediaSubType(rawValue: 0x28)
    public static let proRes422 = CMFormatDescription.MediaSubType(rawValue: 0x6170636e) // 'apcn'
    public static let proRes422HQ = CMFormatDescription.MediaSubType(rawValue: 0x61706368) // 'apch'
    public static let proRes422LT = CMFormatDescription.MediaSubType(rawValue: 0x61706373) // 'apcs'
    public static let proRes422Proxy = CMFormatDescription.MediaSubType(rawValue: 0x6170636f) // 'apco'
    public static let proRes4444 = CMFormatDescription.MediaSubType(rawValue: 0x61703468) // 'ap4h'
    public static let proRes4444XQ = CMFormatDescription.MediaSubType(rawValue: 0x61703478) // 'ap4x'
    public static let proResRAW = CMFormatDescription.MediaSubType(rawValue: 0x6170726e) // 'aprn'
    public static let proResRAWHQ = CMFormatDescription.MediaSubType(rawValue: 0x61707268) // 'aprh'
    public static let qDesign = CMFormatDescription.MediaSubType(rawValue: 0x51444d43) // 'QDMC'
    public static let qDesign2 = CMFormatDescription.MediaSubType(rawValue: 0x51444d32) // 'QDM2'
    public static let qt = CMFormatDescription.MediaSubType(rawValue: 0x74657874) // 'text'
    public static let qualcomm = CMFormatDescription.MediaSubType(rawValue: 0x51636c70) // 'Qclp'
    public static let sorensonVideo = CMFormatDescription.MediaSubType(rawValue: 0x53565131) // 'SVQ1'
    public static let sorensonVideo3 = CMFormatDescription.MediaSubType(rawValue: 0x53565133) // 'SVQ3'
    public static let tbgr = CMFormatDescription.MediaSubType(rawValue: 0x74626772) // 'tbgr'
    public static let timeCode = CMFormatDescription.MediaSubType(rawValue: 0x74696d65) // 'time'
    public static let timeCode32 = CMFormatDescription.MediaSubType(rawValue: 0x746d6364) // 'tmcd'
    public static let timeCode64 = CMFormatDescription.MediaSubType(rawValue: 0x74633634) // 'tc64'
    public static let uLaw = CMFormatDescription.MediaSubType(rawValue: 0x756c6177) // 'ulaw'
    public static let webVTT = CMFormatDescription.MediaSubType(rawValue: 0x77767474) // 'wvtt'
}

extension CMFormatDescription.MediaType {
    public static let audio = CMFormatDescription.MediaType(rawValue: 0x736f756e) // 'soun'
    public static let closedCaption = CMFormatDescription.MediaType(rawValue: 0x636c6370) // 'clcp'
    public static let metadata = CMFormatDescription.MediaType(rawValue: 0x6d657461) // 'meta'
    public static let muxed = CMFormatDescription.MediaType(rawValue: 0x6d757878) // 'muxx'
    public static let subtitle = CMFormatDescription.MediaType(rawValue: 0x7362746c) // 'sbtl'
    public static let taggedBufferGroup = CMFormatDescription.MediaType(rawValue: 0x74626772) // 'tbgr'
    public static let text = CMFormatDescription.MediaType(rawValue: 0x74657874) // 'text'
    public static let timeCode = CMFormatDescription.MediaType(rawValue: 0x746d6364) // 'tmcd'
    public static let video = CMFormatDescription.MediaType(rawValue: 0x76696465) // 'vide'
}

extension CMFormatDescription.TimeCode.Flag {
    public static let dropFrame = CMFormatDescription.TimeCode.Flag(rawValue: 1)
    public static let negTimesOK = CMFormatDescription.TimeCode.Flag(rawValue: 4)
    public static let twentyFourHourMax = CMFormatDescription.TimeCode.Flag(rawValue: 2)
}

extension CMImageDescriptionFlavor {
    public static let isoFamily = CMImageDescriptionFlavor(rawValue: "ISOFamily")
    public static let isoFamilyWithAppleExtensions = CMImageDescriptionFlavor(rawValue: "ISOFamilyWithAppleExtensions")
    public static let mobile3GPFamily = CMImageDescriptionFlavor(rawValue: "3GPFamily")
    public static let quickTimeMovie = CMImageDescriptionFlavor(rawValue: "QuickTimeMovie")
}

extension CMSampleBuffer.AttachmentKey {
    public static let cameraIntrinsicMatrix = CMSampleBuffer.AttachmentKey(rawValue: "CameraIntrinsicMatrix")
    public static let displayEmptyMediaImmediately = CMSampleBuffer.AttachmentKey(rawValue: "DisplayEmptyMediaImmediately")
    public static let drainAfterDecoding = CMSampleBuffer.AttachmentKey(rawValue: "DrainAfterDecoding")
    public static let droppedFrameReason = CMSampleBuffer.AttachmentKey(rawValue: "DroppedFrameReason")
    public static let droppedFrameReasonInfo = CMSampleBuffer.AttachmentKey(rawValue: "DroppedFrameReasonInfo")
    public static let emptyMedia = CMSampleBuffer.AttachmentKey(rawValue: "EmptyMedia")
    public static let endsPreviousSampleDuration = CMSampleBuffer.AttachmentKey(rawValue: "EndsPreviousSampleDuration")
    public static let fillDiscontinuitiesWithSilence = CMSampleBuffer.AttachmentKey(rawValue: "FillDiscontinuitiesWithSilence")
    public static let forceKeyFrame = CMSampleBuffer.AttachmentKey(rawValue: "ForceKeyFrame")
    public static let gradualDecoderRefresh = CMSampleBuffer.AttachmentKey(rawValue: "GradualDecoderRefresh")
    public static let permanentEmptyMedia = CMSampleBuffer.AttachmentKey(rawValue: "PermanentEmptyMedia")
    public static let postNotificationWhenConsumed = CMSampleBuffer.AttachmentKey(rawValue: "PostNotificationWhenConsumed")
    public static let resetDecoderBeforeDecoding = CMSampleBuffer.AttachmentKey(rawValue: "ResetDecoderBeforeDecoding")
    public static let resumeOutput = CMSampleBuffer.AttachmentKey(rawValue: "ResumeOutput")
    public static let reverse = CMSampleBuffer.AttachmentKey(rawValue: "Reverse")
    public static let sampleReferenceByteOffset = CMSampleBuffer.AttachmentKey(rawValue: "SampleReferenceByteOffset")
    public static let sampleReferenceURL = CMSampleBuffer.AttachmentKey(rawValue: "SampleReferenceURL")
    public static let speedMultiplier = CMSampleBuffer.AttachmentKey(rawValue: "SpeedMultiplier")
    public static let stillImageLensStabilizationInfo = CMSampleBuffer.AttachmentKey(rawValue: "StillImageLensStabilizationInfo")
    public static let transitionID = CMSampleBuffer.AttachmentKey(rawValue: "TransitionID")
    public static let trimDurationAtEnd = CMSampleBuffer.AttachmentKey(rawValue: "TrimDurationAtEnd")
    public static let trimDurationAtStart = CMSampleBuffer.AttachmentKey(rawValue: "TrimDurationAtStart")
}

extension CMSampleBuffer.Error {
    public static let allocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12730)
    public static let alreadyHasDataBuffer = NSError(domain: NSOSStatusErrorDomain, code: -12732)
    public static let arrayTooSmall = NSError(domain: NSOSStatusErrorDomain, code: -12737)
    public static let bufferHasNoSampleSizes = NSError(domain: NSOSStatusErrorDomain, code: -12735)
    public static let bufferHasNoSampleTimingInfo = NSError(domain: NSOSStatusErrorDomain, code: -12736)
    public static let bufferNotReady = NSError(domain: NSOSStatusErrorDomain, code: -12733)
    public static let cannotSubdivide = NSError(domain: NSOSStatusErrorDomain, code: -12739)
    public static let dataCanceled = NSError(domain: NSOSStatusErrorDomain, code: -16751)
    public static let dataFailed = NSError(domain: NSOSStatusErrorDomain, code: -16750)
    public static let invalidEntryCount = NSError(domain: NSOSStatusErrorDomain, code: -12738)
    public static let invalidMediaFormat = NSError(domain: NSOSStatusErrorDomain, code: -12743)
    public static let invalidMediaTypeForOperation = NSError(domain: NSOSStatusErrorDomain, code: -12741)
    public static let invalidSampleData = NSError(domain: NSOSStatusErrorDomain, code: -12742)
    public static let invalidated = NSError(domain: NSOSStatusErrorDomain, code: -12744)
    public static let requiredParameterMissing = NSError(domain: NSOSStatusErrorDomain, code: -12731)
    public static let sampleIndexOutOfRange = NSError(domain: NSOSStatusErrorDomain, code: -12734)
    public static let sampleTimingInfoInvalid = NSError(domain: NSOSStatusErrorDomain, code: -12740)
}

extension CMSampleBuffer.Flags {
    public static let audioBufferListAssure16ByteAlignment = CMSampleBuffer.Flags(rawValue: 1)
}

extension CMSampleBuffer.NotificationKey {
    public static let status = CMSampleBuffer.NotificationKey(rawValue: "OSStatus")
}

extension CMSampleBuffer.PerSampleAttachmentsDictionary.Key {
    public static let audioIndependentSampleDecoderRefreshCount = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "AudioIndependentSampleDecoderRefreshCount")
    public static let dependsOnOthers = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "DependsOnOthers")
    public static let displayImmediately = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "DisplayImmediately")
    public static let doNotDisplay = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "DoNotDisplay")
    public static let earlierDisplayTimesAllowed = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "EarlierDisplayTimesAllowed")
    public static let hasRedundantCoding = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "HasRedundantCoding")
    public static let hevcStepwiseTemporalSubLayerAccess = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "HEVCStepwiseTemporalSubLayerAccess")
    public static let hevcSyncSampleNALUnitType = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "HEVCSyncSampleNALUnitType")
    public static let hevcTemporalLevelInfo = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "HEVCTemporalLevelInfo")
    public static let hevcTemporalSubLayerAccess = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "HEVCTemporalSubLayerAccess")
    public static let isDependedOnByOthers = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "IsDependedOnByOthers")
    public static let notSync = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "NotSync")
    public static let partialSync = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "PartialSync")
}

extension CMSimpleQueue.Error {
    public static let allocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12770)
    public static let parameterOutOfRange = NSError(domain: NSOSStatusErrorDomain, code: -12772)
    public static let queueIsFull = NSError(domain: NSOSStatusErrorDomain, code: -12773)
    public static let requiredParameterMissing = NSError(domain: NSOSStatusErrorDomain, code: -12771)
}

extension CMSoundDescriptionFlavor {
    public static let isoFamily = CMSoundDescriptionFlavor(rawValue: "ISOFamily")
    public static let mobile3GPFamily = CMSoundDescriptionFlavor(rawValue: "3GPFamily")
    public static let quickTimeMovie = CMSoundDescriptionFlavor(rawValue: "QuickTimeMovie")
    public static let quickTimeMovieV2 = CMSoundDescriptionFlavor(rawValue: "QuickTimeMovieV2")
}

extension CMStereoViewComponents {
    public static let leftEye = CMStereoViewComponents(rawValue: 1)
    public static let rightEye = CMStereoViewComponents(rawValue: 2)
}

extension CMStereoViewInterpretationOptions {
    public static let additionalViews = CMStereoViewInterpretationOptions(rawValue: 2)
    public static let stereoOrderReversed = CMStereoViewInterpretationOptions(rawValue: 1)
}

extension CMSync.Error {
    public static let allocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12754)
    public static let invalidParameter = NSError(domain: NSOSStatusErrorDomain, code: -12753)
    public static let missingRequiredParameter = NSError(domain: NSOSStatusErrorDomain, code: -12752)
    public static let rateMustBeNonZero = NSError(domain: NSOSStatusErrorDomain, code: -12755)
}

extension CMTimebase.Error {
    public static let allocationFailed = NSError(domain: NSOSStatusErrorDomain, code: -12750)
    public static let invalidParameter = NSError(domain: NSOSStatusErrorDomain, code: -12749)
    public static let missingRequiredParameter = NSError(domain: NSOSStatusErrorDomain, code: -12748)
    public static let readOnly = NSError(domain: NSOSStatusErrorDomain, code: -12757)
    public static let timerIntervalTooShort = NSError(domain: NSOSStatusErrorDomain, code: -12751)
}

extension CMTimebase.NotificationKey {
    public static let eventTime = CMTimebase.NotificationKey(rawValue: "CMTimebaseEventTime")
}
