// Option keys and pixel formats beyond the ones the renderer itself reads. Keys are accepted wherever iOS takes
// them; the ones about HDR, depth, mattes and hardware have no effect here (see docs/frameworks/coreimage.md).
import Foundation

extension CIFormat {
    public static let RGBX8 = CIFormat(rawValue: 0x1010)
    public static let RGBA16 = CIFormat(rawValue: 0x1011)
    public static let RGBX16 = CIFormat(rawValue: 0x1012)
    public static let rgbXh = CIFormat(rawValue: 0x1013)
    public static let rgbXf = CIFormat(rawValue: 0x1014)
    public static let RGB10 = CIFormat(rawValue: 0x1015)
    public static let A16 = CIFormat(rawValue: 0x1016)
    public static let Ah = CIFormat(rawValue: 0x1017)
    public static let Af = CIFormat(rawValue: 0x1018)
    public static let R8 = CIFormat(rawValue: 0x1019)
    public static let R16 = CIFormat(rawValue: 0x101a)
    public static let Rh = CIFormat(rawValue: 0x101b)
    public static let Rf = CIFormat(rawValue: 0x101c)
    public static let RG8 = CIFormat(rawValue: 0x101d)
    public static let RG16 = CIFormat(rawValue: 0x101e)
    public static let RGh = CIFormat(rawValue: 0x101f)
    public static let RGf = CIFormat(rawValue: 0x1020)
    public static let L16 = CIFormat(rawValue: 0x1021)
    public static let Lh = CIFormat(rawValue: 0x1022)
    public static let Lf = CIFormat(rawValue: 0x1023)
    public static let LA8 = CIFormat(rawValue: 0x1024)
    public static let LA16 = CIFormat(rawValue: 0x1025)
    public static let LAh = CIFormat(rawValue: 0x1026)
    public static let LAf = CIFormat(rawValue: 0x1027)
}

extension CIImageOption {
    public static let applyCleanAperture = CIImageOption(rawValue: "kCIImageApplyCleanAperture")
    public static let auxiliaryDepth = CIImageOption(rawValue: "kCIImageAuxiliaryDepth")
    public static let auxiliaryDisparity = CIImageOption(rawValue: "kCIImageAuxiliaryDisparity")
    public static let auxiliaryHDRGainMap = CIImageOption(rawValue: "kCIImageAuxiliaryHDRGainMap")
    public static let auxiliaryPortraitEffectsMatte = CIImageOption(rawValue: "kCIImageAuxiliaryPortraitEffectsMatte")
    public static let auxiliarySemanticSegmentationGlassesMatte = CIImageOption(rawValue: "kCIImageAuxiliarySemanticSegmentationGlassesMatte")
    public static let auxiliarySemanticSegmentationHairMatte = CIImageOption(rawValue: "kCIImageAuxiliarySemanticSegmentationHairMatte")
    public static let auxiliarySemanticSegmentationSkinMatte = CIImageOption(rawValue: "kCIImageAuxiliarySemanticSegmentationSkinMatte")
    public static let auxiliarySemanticSegmentationSkyMatte = CIImageOption(rawValue: "kCIImageAuxiliarySemanticSegmentationSkyMatte")
    public static let auxiliarySemanticSegmentationTeethMatte = CIImageOption(rawValue: "kCIImageAuxiliarySemanticSegmentationTeethMatte")
    public static let cacheImmediately = CIImageOption(rawValue: "kCIImageCacheImmediately")
    public static let contentAverageLightLevel = CIImageOption(rawValue: "kCIImageContentAverageLightLevel")
    public static let contentHeadroom = CIImageOption(rawValue: "kCIImageContentHeadroom")
    public static let expandToHDR = CIImageOption(rawValue: "kCIImageExpandToHDR")
    public static let providerTileSize = CIImageOption(rawValue: "kCIImageProviderTileSize")
    public static let providerUserInfo = CIImageOption(rawValue: "kCIImageProviderUserInfo")
    public static let subsampleFactor = CIImageOption(rawValue: "kCIImageSubsampleFactor")
    public static let toneMapHDRtoSDR = CIImageOption(rawValue: "kCIImageToneMapHDRtoSDR")
    public static let typeIdentifierHint = CIImageOption(rawValue: "kCIImageTypeIdentifierHint")
    public static let useHardwareAcceleration = CIImageOption(rawValue: "kCIImageUseHardwareAcceleration")
}

extension CIImageRepresentationOption {
    public static let avDepthData = CIImageRepresentationOption(rawValue: "kCIImageRepresentationAvDepthData")
    public static let avPortraitEffectsMatte = CIImageRepresentationOption(rawValue: "kCIImageRepresentationAvPortraitEffectsMatte")
    public static let avSemanticSegmentationMattes = CIImageRepresentationOption(rawValue: "kCIImageRepresentationAvSemanticSegmentationMattes")
    public static let depthImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationDepthImage")
    public static let disparityImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationDisparityImage")
    public static let hdrGainMapAsRGB = CIImageRepresentationOption(rawValue: "kCIImageRepresentationHdrGainMapAsRGB")
    public static let hdrGainMapImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationHdrGainMapImage")
    public static let hdrImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationHdrImage")
    public static let portraitEffectsMatteImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationPortraitEffectsMatteImage")
    public static let semanticSegmentationGlassesMatteImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationSemanticSegmentationGlassesMatteImage")
    public static let semanticSegmentationHairMatteImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationSemanticSegmentationHairMatteImage")
    public static let semanticSegmentationSkinMatteImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationSemanticSegmentationSkinMatteImage")
    public static let semanticSegmentationSkyMatteImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationSemanticSegmentationSkyMatteImage")
    public static let semanticSegmentationTeethMatteImage = CIImageRepresentationOption(rawValue: "kCIImageRepresentationSemanticSegmentationTeethMatteImage")
}

extension CIContextOption {
    public static let memoryTarget = CIContextOption(rawValue: "kCIContextMemoryTarget")
    public static let cvMetalTextureCache = CIContextOption(rawValue: "kCIContextCVMetalTextureCache")
}

/// Options for `CIImage.autoAdjustmentFilters(options:)`.
public struct CIImageAutoAdjustmentOption: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let enhance = CIImageAutoAdjustmentOption(rawValue: "kCIImageAutoAdjustEnhance")
    public static let redEye = CIImageAutoAdjustmentOption(rawValue: "kCIImageAutoAdjustRedEye")
    public static let features = CIImageAutoAdjustmentOption(rawValue: "kCIImageAutoAdjustFeatures")
    public static let crop = CIImageAutoAdjustmentOption(rawValue: "kCIImageAutoAdjustCrop")
    public static let level = CIImageAutoAdjustmentOption(rawValue: "kCIImageAutoAdjustLevel")
}

/// How much of an image's dynamic range to show.
public struct CIDynamicRangeOption: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let standard = CIDynamicRangeOption(rawValue: "standard")
    public static let high = CIDynamicRangeOption(rawValue: "high")
    public static let constrainedHigh = CIDynamicRangeOption(rawValue: "constrainedHigh")
}

/// Option keys for RAW camera images. They're names only: there's no RAW decoder here (see
/// docs/frameworks/coreimage.md).
public struct CIRAWFilterOption: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let activeKeys = CIRAWFilterOption(rawValue: "kCIInputActiveKeys")
    public static let allowDraftMode = CIRAWFilterOption(rawValue: "kCIInputAllowDraftMode")
    public static let baselineExposure = CIRAWFilterOption(rawValue: "kCIInputBaselineExposure")
    public static let boostAmount = CIRAWFilterOption(rawValue: "kCIInputBoostAmount")
    public static let boostShadowAmount = CIRAWFilterOption(rawValue: "kCIInputBoostShadowAmount")
    public static let ciInputEnableEDRModeKey = CIRAWFilterOption(rawValue: "kCIInputCiInputEnableEDRModeKey")
    public static let ciInputLocalToneMapAmountKey = CIRAWFilterOption(rawValue: "kCIInputCiInputLocalToneMapAmountKey")
    public static let colorNoiseReductionAmount = CIRAWFilterOption(rawValue: "kCIInputColorNoiseReductionAmount")
    public static let decoderVersion = CIRAWFilterOption(rawValue: "kCIInputDecoderVersion")
    public static let disableGamutMap = CIRAWFilterOption(rawValue: "kCIInputDisableGamutMap")
    public static let enableChromaticNoiseTracking = CIRAWFilterOption(rawValue: "kCIInputEnableChromaticNoiseTracking")
    public static let enableSharpening = CIRAWFilterOption(rawValue: "kCIInputEnableSharpening")
    public static let enableVendorLensCorrection = CIRAWFilterOption(rawValue: "kCIInputEnableVendorLensCorrection")
    public static let ignoreImageOrientation = CIRAWFilterOption(rawValue: "kCIInputIgnoreImageOrientation")
    public static let imageOrientation = CIRAWFilterOption(rawValue: "kCIInputImageOrientation")
    public static let linearSpaceFilter = CIRAWFilterOption(rawValue: "kCIInputLinearSpaceFilter")
    public static let luminanceNoiseReductionAmount = CIRAWFilterOption(rawValue: "kCIInputLuminanceNoiseReductionAmount")
    public static let moireAmount = CIRAWFilterOption(rawValue: "kCIInputMoireAmount")
    public static let neutralChromaticityX = CIRAWFilterOption(rawValue: "kCIInputNeutralChromaticityX")
    public static let neutralChromaticityY = CIRAWFilterOption(rawValue: "kCIInputNeutralChromaticityY")
    public static let neutralLocation = CIRAWFilterOption(rawValue: "kCIInputNeutralLocation")
    public static let neutralTemperature = CIRAWFilterOption(rawValue: "kCIInputNeutralTemperature")
    public static let neutralTint = CIRAWFilterOption(rawValue: "kCIInputNeutralTint")
    public static let noiseReductionAmount = CIRAWFilterOption(rawValue: "kCIInputNoiseReductionAmount")
    public static let noiseReductionContrastAmount = CIRAWFilterOption(rawValue: "kCIInputNoiseReductionContrastAmount")
    public static let noiseReductionDetailAmount = CIRAWFilterOption(rawValue: "kCIInputNoiseReductionDetailAmount")
    public static let noiseReductionSharpnessAmount = CIRAWFilterOption(rawValue: "kCIInputNoiseReductionSharpnessAmount")
    public static let outputNativeSize = CIRAWFilterOption(rawValue: "kCIInputOutputNativeSize")
    public static let propertiesKey = CIRAWFilterOption(rawValue: "kCIInputPropertiesKey")
    public static let scaleFactor = CIRAWFilterOption(rawValue: "kCIInputScaleFactor")
    public static let supportedDecoderVersions = CIRAWFilterOption(rawValue: "kCIInputSupportedDecoderVersions")
}

/// Versions of the RAW decoder.
public struct CIRAWDecoderVersion: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let none = CIRAWDecoderVersion(rawValue: "None")
    public static let version6 = CIRAWDecoderVersion(rawValue: "6")
    public static let version6DNG = CIRAWDecoderVersion(rawValue: "6.DNG")
    public static let version7 = CIRAWDecoderVersion(rawValue: "7")
    public static let version7DNG = CIRAWDecoderVersion(rawValue: "7.DNG")
    public static let version8 = CIRAWDecoderVersion(rawValue: "8")
    public static let version8DNG = CIRAWDecoderVersion(rawValue: "8.DNG")
    public static let version9 = CIRAWDecoderVersion(rawValue: "9")
    public static let version9DNG = CIRAWDecoderVersion(rawValue: "9.DNG")
}
