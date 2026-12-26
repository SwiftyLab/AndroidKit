// Core Image's string constants: filter input keys, attribute keys and types, categories, sampler options,
// detector options and the framework's feature macros.
import Foundation

// MARK: Filter input keys

public let kCIInputAmountKey = "inputAmount"
public let kCIInputAngleKey = "inputAngle"
public let kCIInputBacksideImageKey = "inputBacksideImage"
public let kCIInputBiasKey = "inputBias"
public let kCIInputBiasVectorKey = "inputBiasVector"
public let kCIInputCenterKey = "inputCenter"
public let kCIInputColor0Key = "inputColor0"
public let kCIInputColor1Key = "inputColor1"
public let kCIInputColorSpaceKey = "inputColorSpace"
public let kCIInputCountKey = "inputCount"
public let kCIInputDepthImageKey = "inputDepthImage"
public let kCIInputDisparityImageKey = "inputDisparityImage"
public let kCIInputExtrapolateKey = "inputExtrapolate"
public let kCIInputGradientImageKey = "inputGradientImage"
public let kCIInputMaskImageKey = "inputMaskImage"
public let kCIInputMatteImageKey = "inputMatteImage"
public let kCIInputPaletteImageKey = "inputPaletteImage"
public let kCIInputPerceptualKey = "inputPerceptual"
public let kCIInputPoint0Key = "inputPoint0"
public let kCIInputPoint1Key = "inputPoint1"
public let kCIInputRadius0Key = "inputRadius0"
public let kCIInputRadius1Key = "inputRadius1"
public let kCIInputRefractionKey = "inputRefraction"
public let kCIInputShadingImageKey = "inputShadingImage"
public let kCIInputSharpnessKey = "inputSharpness"
public let kCIInputTargetImageKey = "inputTargetImage"
public let kCIInputThresholdKey = "inputThreshold"
public let kCIInputTimeKey = "inputTime"
public let kCIInputVersionKey = "__inputVersion"
public let kCIInputWeightsKey = "inputWeights"
public let kCIInputWidthKey = "inputWidth"

// MARK: Filter attributes

public let kCIAttributeClass = "CIAttributeClass"
public let kCIAttributeDefault = "CIAttributeDefault"
public let kCIAttributeDescription = "CIAttributeDescription"
public let kCIAttributeDisplayName = "CIAttributeDisplayName"
public let kCIAttributeFilterAvailable_Mac = "CIAttributeFilterAvailable_Mac"
public let kCIAttributeFilterAvailable_iOS = "CIAttributeFilterAvailable_iOS"
public let kCIAttributeFilterCategories = "CIAttributeFilterCategories"
public let kCIAttributeIdentity = "CIAttributeIdentity"
public let kCIAttributeMax = "CIAttributeMax"
public let kCIAttributeMin = "CIAttributeMin"
public let kCIAttributeName = "CIAttributeName"
public let kCIAttributeReferenceDocumentation = "CIAttributeReferenceDocumentation"
public let kCIAttributeSliderMax = "CIAttributeSliderMax"
public let kCIAttributeSliderMin = "CIAttributeSliderMin"
public let kCIAttributeType = "CIAttributeType"
public let kCIAttributeTypeAngle = "CIAttributeTypeAngle"
public let kCIAttributeTypeBoolean = "CIAttributeTypeBoolean"
public let kCIAttributeTypeColor = "CIAttributeTypeColor"
public let kCIAttributeTypeCount = "CIAttributeTypeCount"
public let kCIAttributeTypeDistance = "CIAttributeTypeDistance"
public let kCIAttributeTypeGradient = "CIAttributeTypeGradient"
public let kCIAttributeTypeImage = "CIAttributeTypeImage"
public let kCIAttributeTypeInteger = "CIAttributeTypeInteger"
public let kCIAttributeTypeOffset = "CIAttributeTypeOffset"
public let kCIAttributeTypeOpaqueColor = "CIAttributeTypeOpaqueColor"
public let kCIAttributeTypePosition = "CIAttributeTypePosition"
public let kCIAttributeTypePosition3 = "CIAttributeTypePosition3"
public let kCIAttributeTypeRectangle = "CIAttributeTypeRectangle"
public let kCIAttributeTypeScalar = "CIAttributeTypeScalar"
public let kCIAttributeTypeTime = "CIAttributeTypeTime"
public let kCIAttributeTypeTransform = "CIAttributeTypeTransform"

// MARK: Filter categories

public let kCICategoryDistortionEffect = "CICategoryDistortionEffect"
public let kCICategoryFilterGenerator = "CICategoryFilterGenerator"
public let kCICategoryGradient = "CICategoryGradient"
public let kCICategoryHalftoneEffect = "CICategoryHalftoneEffect"
public let kCICategoryHighDynamicRange = "CICategoryHighDynamicRange"
public let kCICategoryInterlaced = "CICategoryInterlaced"
public let kCICategoryNonSquarePixels = "CICategoryNonSquarePixels"
public let kCICategoryReduction = "CICategoryReduction"
public let kCICategorySharpen = "CICategorySharpen"
public let kCICategoryStillImage = "CICategoryStillImage"
public let kCICategoryStylize = "CICategoryStylize"
public let kCICategoryTileEffect = "CICategoryTileEffect"
public let kCICategoryTransition = "CICategoryTransition"
public let kCICategoryVideo = "CICategoryVideo"

// MARK: Filter UI sets

public let kCIUIParameterSet = "CIUIParameterSet"
public let kCIUISetBasic = "CIUISetBasic"
public let kCIUISetIntermediate = "CIUISetIntermediate"
public let kCIUISetAdvanced = "CIUISetAdvanced"
public let kCIUISetDevelopment = "CIUISetDevelopment"

// MARK: Sampler options (`CISampler(image:options:)`)

public let kCISamplerAffineMatrix = "affine_matrix"
public let kCISamplerWrapMode = "wrap_mode"
public let kCISamplerFilterMode = "filter_mode"
public let kCISamplerWrapBlack = "black"
public let kCISamplerWrapClamp = "clamp"
public let kCISamplerFilterNearest = "nearest"
public let kCISamplerFilterLinear = "linear"
public let kCISamplerColorSpace = "color_space"

// MARK: Detectors and features

public let CIDetectorTypeFace = "CIDetectorTypeFace"
public let CIDetectorTypeRectangle = "CIDetectorTypeRectangle"
public let CIDetectorTypeQRCode = "CIDetectorTypeQRCode"
public let CIDetectorTypeText = "CIDetectorTypeText"
public let CIDetectorAccuracy = "CIDetectorAccuracy"
public let CIDetectorAccuracyLow = "CIDetectorAccuracyLow"
public let CIDetectorAccuracyHigh = "CIDetectorAccuracyHigh"
public let CIDetectorTracking = "CIDetectorTracking"
public let CIDetectorMinFeatureSize = "CIDetectorMinFeatureSize"
public let CIDetectorMaxFeatureCount = "CIDetectorMaxFeatureCount"
public let CIDetectorNumberOfAngles = "CIDetectorNumberOfAngles"
public let CIDetectorImageOrientation = "CIDetectorImageOrientation"
public let CIDetectorEyeBlink = "CIDetectorEyeBlink"
public let CIDetectorSmile = "CIDetectorSmile"
public let CIDetectorFocalLength = "CIDetectorFocalLength"
public let CIDetectorAspectRatio = "CIDetectorAspectRatio"
public let CIDetectorReturnSubFeatures = "CIDetectorReturnSubFeatures"

public let CIFeatureTypeFace = "Face"
public let CIFeatureTypeRectangle = "Rectangle"
public let CIFeatureTypeQRCode = "QRCode"
public let CIFeatureTypeText = "Text"

// MARK: Feature macros

/// 0: there are no IOSurfaces on Android.
public var COREIMAGE_SUPPORTS_IOSURFACE: Int32 { 0 }
/// 0: Core Image renders in software here, not through OpenGL ES.
public var COREIMAGE_SUPPORTS_OPENGLES: Int32 { 0 }
public var UNIFIED_CORE_IMAGE: Int32 { 1 }
