// The Core Text types, option sets and callbacks of the C API, with the raw values iOS gives them.

import CoreGraphics
import Foundation

public enum CTCharacterCollection: UInt16, Sendable {
    case identityMapping = 0
    case adobeCNS1 = 1
    case adobeGB1 = 2
    case adobeJapan1 = 3
    case adobeJapan2 = 4
    case adobeKorea1 = 5
    @available(*, deprecated, renamed: "identityMapping")
    public static var kCTIdentityMappingCharacterCollection: CTCharacterCollection { .identityMapping }
    @available(*, deprecated, renamed: "adobeCNS1")
    public static var kCTAdobeCNS1CharacterCollection: CTCharacterCollection { .adobeCNS1 }
    @available(*, deprecated, renamed: "adobeGB1")
    public static var kCTAdobeGB1CharacterCollection: CTCharacterCollection { .adobeGB1 }
    @available(*, deprecated, renamed: "adobeJapan1")
    public static var kCTAdobeJapan1CharacterCollection: CTCharacterCollection { .adobeJapan1 }
    @available(*, deprecated, renamed: "adobeJapan2")
    public static var kCTAdobeJapan2CharacterCollection: CTCharacterCollection { .adobeJapan2 }
    @available(*, deprecated, renamed: "adobeKorea1")
    public static var kCTAdobeKorea1CharacterCollection: CTCharacterCollection { .adobeKorea1 }
}

public struct CTFontCollectionCopyOptions: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let unique = CTFontCollectionCopyOptions(rawValue: 1)
    public static let standardSort = CTFontCollectionCopyOptions(rawValue: 2)
}

public typealias CTFontCollectionSortDescriptorsCallback = (CTFontDescriptor, CTFontDescriptor, UnsafeMutableRawPointer) -> CFComparisonResult

public enum CTFontDescriptorMatchingState: UInt32, Sendable {
    case didBegin = 0
    case didFinish = 1
    case willBeginQuerying = 2
    case stalled = 3
    case willBeginDownloading = 4
    case downloading = 5
    case didFinishDownloading = 6
    case didMatch = 7
    case didFailWithError = 8
}

public typealias CTFontDescriptorProgressHandler = (CTFontDescriptorMatchingState, CFDictionary) -> Bool

public enum CTFontFormat: UInt32, Sendable {
    case unrecognized = 0
    case openTypePostScript = 1
    case openTypeTrueType = 2
    case trueType = 3
    case postScript = 4
    case bitmap = 5
}

public enum CTFontManagerAutoActivationSetting: UInt32, Sendable {
    case `default` = 0
    case disabled = 1
    case enabled = 2
}

public enum CTFontManagerError: CFIndex, Sendable {
    case fileNotFound = 101
    case insufficientPermissions = 102
    case unrecognizedFormat = 103
    case invalidFontData = 104
    case alreadyRegistered = 105
    case exceededResourceLimit = 106
    case assetNotFound = 107
    case notRegistered = 201
    case inUse = 202
    case systemRequired = 203
    case registrationFailed = 301
    case missingEntitlement = 302
    case insufficientInfo = 303
    case cancelledByUser = 304
    case duplicatedName = 305
    case invalidFilePath = 306
    case unsupportedScope = 307
}

public enum CTFontManagerScope: UInt32, Sendable {
    case none = 0
    case process = 1
    case persistent = 2
    public static var user: CTFontManagerScope { .persistent }
}

public struct CTFontOptions: OptionSet, Hashable, Sendable {
    public var rawValue: CFOptionFlags
    public init(rawValue: CFOptionFlags) { self.rawValue = rawValue }
    public static let preventAutoActivation = CTFontOptions(rawValue: 1)
    public static let preventAutoDownload = CTFontOptions(rawValue: 2)
    public static let preferSystemFont = CTFontOptions(rawValue: 4)
}

public enum CTFontOrientation: UInt32, Sendable {
    case `default` = 0
    case horizontal = 1
    case vertical = 2
    @available(*, deprecated, renamed: "default")
    public static var kCTFontDefaultOrientation: CTFontOrientation { .`default` }
    @available(*, deprecated, renamed: "horizontal")
    public static var kCTFontHorizontalOrientation: CTFontOrientation { .horizontal }
    @available(*, deprecated, renamed: "vertical")
    public static var kCTFontVerticalOrientation: CTFontOrientation { .vertical }
}

public typealias CTFontPriority = UInt32

public struct CTFontStylisticClass: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let classOldStyleSerifs = CTFontStylisticClass(rawValue: 268435456)
    public static let classTransitionalSerifs = CTFontStylisticClass(rawValue: 536870912)
    public static let classModernSerifs = CTFontStylisticClass(rawValue: 805306368)
    public static let classClarendonSerifs = CTFontStylisticClass(rawValue: 1073741824)
    public static let classSlabSerifs = CTFontStylisticClass(rawValue: 1342177280)
    public static let classFreeformSerifs = CTFontStylisticClass(rawValue: 1879048192)
    public static let classSansSerif = CTFontStylisticClass(rawValue: 2147483648)
    public static let classOrnamentals = CTFontStylisticClass(rawValue: 2415919104)
    public static let classScripts = CTFontStylisticClass(rawValue: 2684354560)
    public static let classSymbolic = CTFontStylisticClass(rawValue: 3221225472)
    public static let oldStyleSerifsClass = CTFontStylisticClass(rawValue: 268435456)
    public static let transitionalSerifsClass = CTFontStylisticClass(rawValue: 536870912)
    public static let modernSerifsClass = CTFontStylisticClass(rawValue: 805306368)
    public static let clarendonSerifsClass = CTFontStylisticClass(rawValue: 1073741824)
    public static let slabSerifsClass = CTFontStylisticClass(rawValue: 1342177280)
    public static let freeformSerifsClass = CTFontStylisticClass(rawValue: 1879048192)
    public static let sansSerifClass = CTFontStylisticClass(rawValue: 2147483648)
    public static let ornamentalsClass = CTFontStylisticClass(rawValue: 2415919104)
    public static let scriptsClass = CTFontStylisticClass(rawValue: 2684354560)
    public static let symbolicClass = CTFontStylisticClass(rawValue: 3221225472)
}

public struct CTFontSymbolicTraits: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let traitItalic = CTFontSymbolicTraits(rawValue: 1)
    public static let traitBold = CTFontSymbolicTraits(rawValue: 2)
    public static let traitExpanded = CTFontSymbolicTraits(rawValue: 32)
    public static let traitCondensed = CTFontSymbolicTraits(rawValue: 64)
    public static let traitMonoSpace = CTFontSymbolicTraits(rawValue: 1024)
    public static let traitVertical = CTFontSymbolicTraits(rawValue: 2048)
    public static let traitUIOptimized = CTFontSymbolicTraits(rawValue: 4096)
    public static let traitColorGlyphs = CTFontSymbolicTraits(rawValue: 8192)
    public static let traitComposite = CTFontSymbolicTraits(rawValue: 16384)
    public static let traitClassMask = CTFontSymbolicTraits(rawValue: 4026531840)
    public static let italicTrait = CTFontSymbolicTraits(rawValue: 1)
    public static let boldTrait = CTFontSymbolicTraits(rawValue: 2)
    public static let expandedTrait = CTFontSymbolicTraits(rawValue: 32)
    public static let condensedTrait = CTFontSymbolicTraits(rawValue: 64)
    public static let monoSpaceTrait = CTFontSymbolicTraits(rawValue: 1024)
    public static let verticalTrait = CTFontSymbolicTraits(rawValue: 2048)
    public static let uiOptimizedTrait = CTFontSymbolicTraits(rawValue: 4096)
    public static let colorGlyphsTrait = CTFontSymbolicTraits(rawValue: 8192)
    public static let compositeTrait = CTFontSymbolicTraits(rawValue: 16384)
    public static let classMaskTrait = CTFontSymbolicTraits(rawValue: 4026531840)
}

public struct CTFontTableOptions: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}

public typealias CTFontTableTag = FourCharCode

public enum CTFontUIFontType: UInt32, Sendable {
    case none = 4294967295
    case user = 0
    case userFixedPitch = 1
    case system = 2
    case emphasizedSystem = 3
    case smallSystem = 4
    case smallEmphasizedSystem = 5
    case miniSystem = 6
    case miniEmphasizedSystem = 7
    case views = 8
    case application = 9
    case label = 10
    case menuTitle = 11
    case menuItem = 12
    case menuItemMark = 13
    case menuItemCmdKey = 14
    case windowTitle = 15
    case pushButton = 16
    case utilityWindowTitle = 17
    case alertHeader = 18
    case systemDetail = 19
    case emphasizedSystemDetail = 20
    case toolbar = 21
    case smallToolbar = 22
    case message = 23
    case palette = 24
    case toolTip = 25
    case controlContent = 26
    @available(*, deprecated, renamed: "none")
    public static var kCTFontNoFontType: CTFontUIFontType { .none }
    @available(*, deprecated, renamed: "user")
    public static var kCTFontUserFontType: CTFontUIFontType { .user }
    @available(*, deprecated, renamed: "userFixedPitch")
    public static var kCTFontUserFixedPitchFontType: CTFontUIFontType { .userFixedPitch }
    @available(*, deprecated, renamed: "system")
    public static var kCTFontSystemFontType: CTFontUIFontType { .system }
    @available(*, deprecated, renamed: "emphasizedSystem")
    public static var kCTFontEmphasizedSystemFontType: CTFontUIFontType { .emphasizedSystem }
    @available(*, deprecated, renamed: "smallSystem")
    public static var kCTFontSmallSystemFontType: CTFontUIFontType { .smallSystem }
    @available(*, deprecated, renamed: "smallEmphasizedSystem")
    public static var kCTFontSmallEmphasizedSystemFontType: CTFontUIFontType { .smallEmphasizedSystem }
    @available(*, deprecated, renamed: "miniSystem")
    public static var kCTFontMiniSystemFontType: CTFontUIFontType { .miniSystem }
    @available(*, deprecated, renamed: "miniEmphasizedSystem")
    public static var kCTFontMiniEmphasizedSystemFontType: CTFontUIFontType { .miniEmphasizedSystem }
    @available(*, deprecated, renamed: "views")
    public static var kCTFontViewsFontType: CTFontUIFontType { .views }
    @available(*, deprecated, renamed: "application")
    public static var kCTFontApplicationFontType: CTFontUIFontType { .application }
    @available(*, deprecated, renamed: "label")
    public static var kCTFontLabelFontType: CTFontUIFontType { .label }
    @available(*, deprecated, renamed: "menuTitle")
    public static var kCTFontMenuTitleFontType: CTFontUIFontType { .menuTitle }
    @available(*, deprecated, renamed: "menuItem")
    public static var kCTFontMenuItemFontType: CTFontUIFontType { .menuItem }
    @available(*, deprecated, renamed: "menuItemMark")
    public static var kCTFontMenuItemMarkFontType: CTFontUIFontType { .menuItemMark }
    @available(*, deprecated, renamed: "menuItemCmdKey")
    public static var kCTFontMenuItemCmdKeyFontType: CTFontUIFontType { .menuItemCmdKey }
    @available(*, deprecated, renamed: "windowTitle")
    public static var kCTFontWindowTitleFontType: CTFontUIFontType { .windowTitle }
    @available(*, deprecated, renamed: "pushButton")
    public static var kCTFontPushButtonFontType: CTFontUIFontType { .pushButton }
    @available(*, deprecated, renamed: "utilityWindowTitle")
    public static var kCTFontUtilityWindowTitleFontType: CTFontUIFontType { .utilityWindowTitle }
    @available(*, deprecated, renamed: "alertHeader")
    public static var kCTFontAlertHeaderFontType: CTFontUIFontType { .alertHeader }
    @available(*, deprecated, renamed: "systemDetail")
    public static var kCTFontSystemDetailFontType: CTFontUIFontType { .systemDetail }
    @available(*, deprecated, renamed: "emphasizedSystemDetail")
    public static var kCTFontEmphasizedSystemDetailFontType: CTFontUIFontType { .emphasizedSystemDetail }
    @available(*, deprecated, renamed: "toolbar")
    public static var kCTFontToolbarFontType: CTFontUIFontType { .toolbar }
    @available(*, deprecated, renamed: "smallToolbar")
    public static var kCTFontSmallToolbarFontType: CTFontUIFontType { .smallToolbar }
    @available(*, deprecated, renamed: "message")
    public static var kCTFontMessageFontType: CTFontUIFontType { .message }
    @available(*, deprecated, renamed: "palette")
    public static var kCTFontPaletteFontType: CTFontUIFontType { .palette }
    @available(*, deprecated, renamed: "toolTip")
    public static var kCTFontToolTipFontType: CTFontUIFontType { .toolTip }
    @available(*, deprecated, renamed: "controlContent")
    public static var kCTFontControlContentFontType: CTFontUIFontType { .controlContent }
}

public enum CTFramePathFillRule: UInt32, Sendable {
    case evenOdd = 0
    case windingNumber = 1
}

public enum CTFrameProgression: UInt32, Sendable {
    case topToBottom = 0
    case rightToLeft = 1
    case leftToRight = 2
}

public struct CTLineBoundsOptions: OptionSet, Hashable, Sendable {
    public var rawValue: CFOptionFlags
    public init(rawValue: CFOptionFlags) { self.rawValue = rawValue }
    public static let excludeTypographicLeading = CTLineBoundsOptions(rawValue: 1)
    public static let excludeTypographicShifts = CTLineBoundsOptions(rawValue: 2)
    public static let useHangingPunctuation = CTLineBoundsOptions(rawValue: 4)
    public static let useGlyphPathBounds = CTLineBoundsOptions(rawValue: 8)
    public static let useOpticalBounds = CTLineBoundsOptions(rawValue: 16)
    public static let includeLanguageExtents = CTLineBoundsOptions(rawValue: 32)
}

public enum CTLineBreakMode: UInt8, Sendable {
    case byWordWrapping = 0
    case byCharWrapping = 1
    case byClipping = 2
    case byTruncatingHead = 3
    case byTruncatingTail = 4
    case byTruncatingMiddle = 5
}

public enum CTLineTruncationType: UInt32, Sendable {
    case start = 0
    case end = 1
    case middle = 2
}

public struct CTParagraphStyleSetting {
    public var spec: CTParagraphStyleSpecifier
    public var valueSize: Int
    public var value: UnsafeRawPointer
    public init(spec: CTParagraphStyleSpecifier, valueSize: Int, value: UnsafeRawPointer) {
        self.spec = spec
        self.valueSize = valueSize
        self.value = value
    }
}

public enum CTParagraphStyleSpecifier: UInt32, Sendable {
    case alignment = 0
    case firstLineHeadIndent = 1
    case headIndent = 2
    case tailIndent = 3
    case tabStops = 4
    case defaultTabInterval = 5
    case lineBreakMode = 6
    case lineHeightMultiple = 7
    case maximumLineHeight = 8
    case minimumLineHeight = 9
    case paragraphSpacing = 11
    case paragraphSpacingBefore = 12
    case baseWritingDirection = 13
    case maximumLineSpacing = 14
    case minimumLineSpacing = 15
    case lineSpacingAdjustment = 16
    case lineBoundsOptions = 17
    case count = 18
}

public enum CTRubyAlignment: UInt8, Sendable {
    case invalid = 255
    case auto = 0
    case start = 1
    case center = 2
    case end = 3
    case distributeLetter = 4
    case distributeSpace = 5
    case lineEdge = 6
}

public enum CTRubyOverhang: UInt8, Sendable {
    case invalid = 255
    case auto = 0
    case start = 1
    case end = 2
    case none = 3
}

public enum CTRubyPosition: UInt8, Sendable {
    case before = 0
    case after = 1
    case interCharacter = 2
    case inline = 3
    case count = 4
}

public struct CTRunDelegateCallbacks: @unchecked Sendable {
    public var version: CFIndex
    public var dealloc: CTRunDelegateDeallocateCallback
    public var getAscent: CTRunDelegateGetAscentCallback
    public var getDescent: CTRunDelegateGetDescentCallback
    public var getWidth: CTRunDelegateGetWidthCallback
    public init(version: CFIndex, dealloc: @escaping CTRunDelegateDeallocateCallback, getAscent: @escaping CTRunDelegateGetAscentCallback,
                getDescent: @escaping CTRunDelegateGetDescentCallback, getWidth: @escaping CTRunDelegateGetWidthCallback) {
        self.version = version
        self.dealloc = dealloc
        self.getAscent = getAscent
        self.getDescent = getDescent
        self.getWidth = getWidth
    }
}

public typealias CTRunDelegateDeallocateCallback = (UnsafeMutableRawPointer) -> Void

public typealias CTRunDelegateGetAscentCallback = (UnsafeMutableRawPointer) -> CGFloat

public typealias CTRunDelegateGetDescentCallback = (UnsafeMutableRawPointer) -> CGFloat

public typealias CTRunDelegateGetWidthCallback = (UnsafeMutableRawPointer) -> CGFloat

public struct CTRunStatus: OptionSet, Hashable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let rightToLeft = CTRunStatus(rawValue: 1)
    public static let nonMonotonic = CTRunStatus(rawValue: 2)
    public static let hasNonIdentityMatrix = CTRunStatus(rawValue: 4)
}

public struct CTUnderlineStyle: OptionSet, Hashable, Sendable {
    public var rawValue: Int32
    public init(rawValue: Int32) { self.rawValue = rawValue }
    public static let single = CTUnderlineStyle(rawValue: 1)
    public static let thick = CTUnderlineStyle(rawValue: 2)
    public static let double = CTUnderlineStyle(rawValue: 9)
}

public struct CTUnderlineStyleModifiers: OptionSet, Hashable, Sendable {
    public var rawValue: Int32
    public init(rawValue: Int32) { self.rawValue = rawValue }
    public static let patternSolid = CTUnderlineStyleModifiers(rawValue: 0)
    public static let patternDot = CTUnderlineStyleModifiers(rawValue: 256)
    public static let patternDash = CTUnderlineStyleModifiers(rawValue: 512)
    public static let patternDashDot = CTUnderlineStyleModifiers(rawValue: 768)
    public static let patternDashDotDot = CTUnderlineStyleModifiers(rawValue: 1024)
}

public enum CTWritingDirection: Int8, Sendable {
    case natural = -1
    case leftToRight = 0
    case rightToLeft = 1
}
