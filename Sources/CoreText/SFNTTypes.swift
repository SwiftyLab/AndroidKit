// The layouts of the TrueType and AAT font tables (SFNTTypes.h and SFNTLayoutTypes.h on iOS), and their constants:
// plain values, for code that reads tables from `CTFontCopyTable`.

import CoreGraphics
import Foundation

@available(*, deprecated)
public struct ALMXGlyphEntry: Sendable {
    public var GlyphIndexOffset: Int16
    public var HorizontalAdvance: Int16
    public var XOffsetToHOrigin: Int16
    public var VerticalAdvance: Int16
    public var YOffsetToVOrigin: Int16
    public init() {
        GlyphIndexOffset = 0
        HorizontalAdvance = 0
        XOffsetToHOrigin = 0
        VerticalAdvance = 0
        YOffsetToVOrigin = 0
    }
    public init(GlyphIndexOffset: Int16, HorizontalAdvance: Int16, XOffsetToHOrigin: Int16, VerticalAdvance: Int16, YOffsetToVOrigin: Int16) {
        self.GlyphIndexOffset = GlyphIndexOffset
        self.HorizontalAdvance = HorizontalAdvance
        self.XOffsetToHOrigin = XOffsetToHOrigin
        self.VerticalAdvance = VerticalAdvance
        self.YOffsetToVOrigin = YOffsetToVOrigin
    }
}

@available(*, deprecated)
public struct ALMXHeader: Sendable {
    public var Version: Fixed
    public var Flags: UInt16
    public var NMasters: UInt16
    public var FirstGlyph: UInt16
    public var LastGlyph: UInt16
    public var lookup: SFNTLookupTable
    public init() {
        Version = 0
        Flags = 0
        NMasters = 0
        FirstGlyph = 0
        LastGlyph = 0
        lookup = SFNTLookupTable()
    }
    public init(Version: Fixed, Flags: UInt16, NMasters: UInt16, FirstGlyph: UInt16, LastGlyph: UInt16, lookup: SFNTLookupTable) {
        self.Version = Version
        self.Flags = Flags
        self.NMasters = NMasters
        self.FirstGlyph = FirstGlyph
        self.LastGlyph = LastGlyph
        self.lookup = lookup
    }
}

public var ATSFONTREF_DEFINED: Int32 { 1 }

public typealias ATSFontRef = UInt32

public struct AnchorPoint: Sendable {
    public var x: Int16
    public var y: Int16
    public init() {
        x = 0
        y = 0
    }
    public init(x: Int16, y: Int16) {
        self.x = x
        self.y = y
    }
}

public struct AnchorPointTable: Sendable {
    public var nPoints: UInt32
    public var points: AnchorPoint
    public init() {
        nPoints = 0
        points = AnchorPoint()
    }
    public init(nPoints: UInt32, points: AnchorPoint) {
        self.nPoints = nPoints
        self.points = points
    }
}

public struct AnkrTable: Sendable {
    public var version: UInt16
    public var flags: UInt16
    public var lookupTableOffset: UInt32
    public var anchorPointTableOffset: UInt32
    public init() {
        version = 0
        flags = 0
        lookupTableOffset = 0
        anchorPointTableOffset = 0
    }
    public init(version: UInt16, flags: UInt16, lookupTableOffset: UInt32, anchorPointTableOffset: UInt32) {
        self.version = version
        self.flags = flags
        self.lookupTableOffset = lookupTableOffset
        self.anchorPointTableOffset = anchorPointTableOffset
    }
}

public typealias BslnBaselineClass = UInt32

public typealias BslnBaselineRecord = (Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed, Fixed)

public struct BslnFormat0Part: Sendable {
    public var deltas: (Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16)
    public init() {
        deltas = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }
    public init(deltas: (Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16)) {
        self.deltas = deltas
    }
}

public struct BslnFormat1Part: Sendable {
    public var deltas: (Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16)
    public var mappingData: SFNTLookupTable
    public init() {
        deltas = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        mappingData = SFNTLookupTable()
    }
    public init(deltas: (Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16), mappingData: SFNTLookupTable) {
        self.deltas = deltas
        self.mappingData = mappingData
    }
}

public struct BslnFormat2Part: Sendable {
    public var stdGlyph: UInt16
    public var ctlPoints: (Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16)
    public init() {
        stdGlyph = 0
        ctlPoints = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }
    public init(stdGlyph: UInt16, ctlPoints: (Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16)) {
        self.stdGlyph = stdGlyph
        self.ctlPoints = ctlPoints
    }
}

public struct BslnFormat3Part: Sendable {
    public var stdGlyph: UInt16
    public var ctlPoints: (Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16)
    public var mappingData: SFNTLookupTable
    public init() {
        stdGlyph = 0
        ctlPoints = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        mappingData = SFNTLookupTable()
    }
    public init(stdGlyph: UInt16, ctlPoints: (Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16, Int16), mappingData: SFNTLookupTable) {
        self.stdGlyph = stdGlyph
        self.ctlPoints = ctlPoints
        self.mappingData = mappingData
    }
}

public struct BslnFormatUnion: Sendable {
    public var fmt0Part: BslnFormat0Part
    public var fmt1Part: BslnFormat1Part
    public var fmt2Part: BslnFormat2Part
    public var fmt3Part: BslnFormat3Part
    public init() {
        fmt0Part = BslnFormat0Part()
        fmt1Part = BslnFormat1Part()
        fmt2Part = BslnFormat2Part()
        fmt3Part = BslnFormat3Part()
    }
    public init(fmt0Part: BslnFormat0Part) {
        self.init()
        self.fmt0Part = fmt0Part
    }
    public init(fmt1Part: BslnFormat1Part) {
        self.init()
        self.fmt1Part = fmt1Part
    }
    public init(fmt2Part: BslnFormat2Part) {
        self.init()
        self.fmt2Part = fmt2Part
    }
    public init(fmt3Part: BslnFormat3Part) {
        self.init()
        self.fmt3Part = fmt3Part
    }
}

public struct BslnTable: Sendable {
    public var version: Fixed
    public var format: BslnTableFormat
    public var defaultBaseline: UInt16
    public var parts: BslnFormatUnion
    public init() {
        version = 0
        format = 0
        defaultBaseline = 0
        parts = BslnFormatUnion()
    }
    public init(version: Fixed, format: BslnTableFormat, defaultBaseline: UInt16, parts: BslnFormatUnion) {
        self.version = version
        self.format = format
        self.defaultBaseline = defaultBaseline
        self.parts = parts
    }
}

public typealias BslnTableFormat = UInt16

public typealias BslnTablePtr = UnsafeMutablePointer<BslnTable>

public typealias FontLanguageCode = UInt32

public typealias FontNameCode = UInt32

public typealias FontPlatformCode = UInt32

public typealias FontScriptCode = UInt32

public struct FontVariation: Sendable {
    public var name: FourCharCode
    public var value: Fixed
    public init() {
        name = 0
        value = 0
    }
    public init(name: FourCharCode, value: Fixed) {
        self.name = name
        self.value = value
    }
}

public struct JustDirectionTable: Sendable {
    public var justClass: UInt16
    public var widthDeltaClusters: UInt16
    public var postcomp: UInt16
    public var lookup: SFNTLookupTable
    public init() {
        justClass = 0
        widthDeltaClusters = 0
        postcomp = 0
        lookup = SFNTLookupTable()
    }
    public init(justClass: UInt16, widthDeltaClusters: UInt16, postcomp: UInt16, lookup: SFNTLookupTable) {
        self.justClass = justClass
        self.widthDeltaClusters = widthDeltaClusters
        self.postcomp = postcomp
        self.lookup = lookup
    }
}

public struct JustPCAction: Sendable {
    public var actionCount: UInt32
    public var actions: JustPCActionSubrecord
    public init() {
        actionCount = 0
        actions = JustPCActionSubrecord()
    }
    public init(actionCount: UInt32, actions: JustPCActionSubrecord) {
        self.actionCount = actionCount
        self.actions = actions
    }
}

public struct JustPCActionSubrecord: Sendable {
    public var theClass: UInt16
    public var theType: JustPCActionType
    public var length: UInt32
    public var data: UInt32
    public init() {
        theClass = 0
        theType = 0
        length = 0
        data = 0
    }
    public init(theClass: UInt16, theType: JustPCActionType, length: UInt32, data: UInt32) {
        self.theClass = theClass
        self.theType = theType
        self.length = length
        self.data = data
    }
}

public typealias JustPCActionType = UInt16

public struct JustPCConditionalAddAction: Sendable {
    public var substThreshold: Fixed
    public var addGlyph: UInt16
    public var substGlyph: UInt16
    public init() {
        substThreshold = 0
        addGlyph = 0
        substGlyph = 0
    }
    public init(substThreshold: Fixed, addGlyph: UInt16, substGlyph: UInt16) {
        self.substThreshold = substThreshold
        self.addGlyph = addGlyph
        self.substGlyph = substGlyph
    }
}

public struct JustPCDecompositionAction: Sendable {
    public var lowerLimit: Fixed
    public var upperLimit: Fixed
    public var order: UInt16
    public var count: UInt16
    public var glyphs: UInt16
    public init() {
        lowerLimit = 0
        upperLimit = 0
        order = 0
        count = 0
        glyphs = 0
    }
    public init(lowerLimit: Fixed, upperLimit: Fixed, order: UInt16, count: UInt16, glyphs: UInt16) {
        self.lowerLimit = lowerLimit
        self.upperLimit = upperLimit
        self.order = order
        self.count = count
        self.glyphs = glyphs
    }
}

public struct JustPCDuctilityAction: Sendable {
    public var ductilityAxis: UInt32
    public var minimumLimit: Fixed
    public var noStretchValue: Fixed
    public var maximumLimit: Fixed
    public init() {
        ductilityAxis = 0
        minimumLimit = 0
        noStretchValue = 0
        maximumLimit = 0
    }
    public init(ductilityAxis: UInt32, minimumLimit: Fixed, noStretchValue: Fixed, maximumLimit: Fixed) {
        self.ductilityAxis = ductilityAxis
        self.minimumLimit = minimumLimit
        self.noStretchValue = noStretchValue
        self.maximumLimit = maximumLimit
    }
}

public struct JustPCGlyphRepeatAddAction: Sendable {
    public var flags: UInt16
    public var glyph: UInt16
    public init() {
        flags = 0
        glyph = 0
    }
    public init(flags: UInt16, glyph: UInt16) {
        self.flags = flags
        self.glyph = glyph
    }
}

public typealias JustPCUnconditionalAddAction = UInt16

public struct JustPostcompTable: Sendable {
    public var lookupTable: SFNTLookupTable
    public init() {
        lookupTable = SFNTLookupTable()
    }
    public init(lookupTable: SFNTLookupTable) {
        self.lookupTable = lookupTable
    }
}

public struct JustTable: Sendable {
    public var version: Fixed
    public var format: UInt16
    public var horizHeaderOffset: UInt16
    public var vertHeaderOffset: UInt16
    public init() {
        version = 0
        format = 0
        horizHeaderOffset = 0
        vertHeaderOffset = 0
    }
    public init(version: Fixed, format: UInt16, horizHeaderOffset: UInt16, vertHeaderOffset: UInt16) {
        self.version = version
        self.format = format
        self.horizHeaderOffset = horizHeaderOffset
        self.vertHeaderOffset = vertHeaderOffset
    }
}

public struct JustWidthDeltaEntry: Sendable {
    public var justClass: UInt32
    public var beforeGrowLimit: Fixed
    public var beforeShrinkLimit: Fixed
    public var afterGrowLimit: Fixed
    public var afterShrinkLimit: Fixed
    public var growFlags: JustificationFlags
    public var shrinkFlags: JustificationFlags
    public init() {
        justClass = 0
        beforeGrowLimit = 0
        beforeShrinkLimit = 0
        afterGrowLimit = 0
        afterShrinkLimit = 0
        growFlags = 0
        shrinkFlags = 0
    }
    public init(justClass: UInt32, beforeGrowLimit: Fixed, beforeShrinkLimit: Fixed, afterGrowLimit: Fixed, afterShrinkLimit: Fixed, growFlags: JustificationFlags, shrinkFlags: JustificationFlags) {
        self.justClass = justClass
        self.beforeGrowLimit = beforeGrowLimit
        self.beforeShrinkLimit = beforeShrinkLimit
        self.afterGrowLimit = afterGrowLimit
        self.afterShrinkLimit = afterShrinkLimit
        self.growFlags = growFlags
        self.shrinkFlags = shrinkFlags
    }
}

public struct JustWidthDeltaGroup: Sendable {
    public var count: UInt32
    public var entries: JustWidthDeltaEntry
    public init() {
        count = 0
        entries = JustWidthDeltaEntry()
    }
    public init(count: UInt32, entries: JustWidthDeltaEntry) {
        self.count = count
        self.entries = entries
    }
}

public typealias JustificationFlags = UInt16

public typealias KernArrayOffset = UInt16

public struct KernFormatSpecificHeader: Sendable {
    public var orderedList: KernOrderedListHeader
    public var stateTable: KernStateHeader
    public var simpleArray: KernSimpleArrayHeader
    public var indexArray: KernIndexArrayHeader
    public init() {
        orderedList = KernOrderedListHeader()
        stateTable = KernStateHeader()
        simpleArray = KernSimpleArrayHeader()
        indexArray = KernIndexArrayHeader()
    }
    public init(orderedList: KernOrderedListHeader) {
        self.init()
        self.orderedList = orderedList
    }
    public init(stateTable: KernStateHeader) {
        self.init()
        self.stateTable = stateTable
    }
    public init(simpleArray: KernSimpleArrayHeader) {
        self.init()
        self.simpleArray = simpleArray
    }
    public init(indexArray: KernIndexArrayHeader) {
        self.init()
        self.indexArray = indexArray
    }
}

public struct KernIndexArrayHeader: Sendable {
    public var glyphCount: UInt16
    public var kernValueCount: UInt8
    public var leftClassCount: UInt8
    public var rightClassCount: UInt8
    public var flags: UInt8
    public var kernValue: Int16
    public var leftClass: UInt8
    public var rightClass: UInt8
    public var kernIndex: UInt8
    public init() {
        glyphCount = 0
        kernValueCount = 0
        leftClassCount = 0
        rightClassCount = 0
        flags = 0
        kernValue = 0
        leftClass = 0
        rightClass = 0
        kernIndex = 0
    }
    public init(glyphCount: UInt16, kernValueCount: UInt8, leftClassCount: UInt8, rightClassCount: UInt8, flags: UInt8, kernValue: Int16, leftClass: UInt8, rightClass: UInt8, kernIndex: UInt8) {
        self.glyphCount = glyphCount
        self.kernValueCount = kernValueCount
        self.leftClassCount = leftClassCount
        self.rightClassCount = rightClassCount
        self.flags = flags
        self.kernValue = kernValue
        self.leftClass = leftClass
        self.rightClass = rightClass
        self.kernIndex = kernIndex
    }
}

public struct KernKerningPair: Sendable {
    public var left: UInt16
    public var right: UInt16
    public init() {
        left = 0
        right = 0
    }
    public init(left: UInt16, right: UInt16) {
        self.left = left
        self.right = right
    }
}

public typealias KernKerningValue = Int16

public struct KernOffsetTable: Sendable {
    public var firstGlyph: UInt16
    public var nGlyphs: UInt16
    public var offsetTable: KernArrayOffset
    public init() {
        firstGlyph = 0
        nGlyphs = 0
        offsetTable = 0
    }
    public init(firstGlyph: UInt16, nGlyphs: UInt16, offsetTable: KernArrayOffset) {
        self.firstGlyph = firstGlyph
        self.nGlyphs = nGlyphs
        self.offsetTable = offsetTable
    }
}

public typealias KernOffsetTablePtr = UnsafeMutablePointer<KernOffsetTable>

public struct KernOrderedListEntry: Sendable {
    public var pair: KernKerningPair
    public var value: KernKerningValue
    public init() {
        pair = KernKerningPair()
        value = 0
    }
    public init(pair: KernKerningPair, value: KernKerningValue) {
        self.pair = pair
        self.value = value
    }
}

public typealias KernOrderedListEntryPtr = UnsafeMutablePointer<KernOrderedListEntry>

public struct KernOrderedListHeader: Sendable {
    public var nPairs: UInt16
    public var searchRange: UInt16
    public var entrySelector: UInt16
    public var rangeShift: UInt16
    public var table: UInt16
    public init() {
        nPairs = 0
        searchRange = 0
        entrySelector = 0
        rangeShift = 0
        table = 0
    }
    public init(nPairs: UInt16, searchRange: UInt16, entrySelector: UInt16, rangeShift: UInt16, table: UInt16) {
        self.nPairs = nPairs
        self.searchRange = searchRange
        self.entrySelector = entrySelector
        self.rangeShift = rangeShift
        self.table = table
    }
}

public struct KernSimpleArrayHeader: Sendable {
    public var rowWidth: UInt16
    public var leftOffsetTable: UInt16
    public var rightOffsetTable: UInt16
    public var theArray: KernArrayOffset
    public var firstTable: UInt16
    public init() {
        rowWidth = 0
        leftOffsetTable = 0
        rightOffsetTable = 0
        theArray = 0
        firstTable = 0
    }
    public init(rowWidth: UInt16, leftOffsetTable: UInt16, rightOffsetTable: UInt16, theArray: KernArrayOffset, firstTable: UInt16) {
        self.rowWidth = rowWidth
        self.leftOffsetTable = leftOffsetTable
        self.rightOffsetTable = rightOffsetTable
        self.theArray = theArray
        self.firstTable = firstTable
    }
}

public struct KernStateEntry: Sendable {
    public var newState: UInt16
    public var flags: UInt16
    public init() {
        newState = 0
        flags = 0
    }
    public init(newState: UInt16, flags: UInt16) {
        self.newState = newState
        self.flags = flags
    }
}

public struct KernStateHeader: Sendable {
    public var header: STHeader
    public var valueTable: UInt16
    public var firstTable: UInt8
    public init() {
        header = STHeader()
        valueTable = 0
        firstTable = 0
    }
    public init(header: STHeader, valueTable: UInt16, firstTable: UInt8) {
        self.header = header
        self.valueTable = valueTable
        self.firstTable = firstTable
    }
}

public struct KernSubtableHeader: Sendable {
    public var length: Int32
    public var stInfo: KernSubtableInfo
    public var tupleIndex: Int16
    public var fsHeader: KernFormatSpecificHeader
    public init() {
        length = 0
        stInfo = 0
        tupleIndex = 0
        fsHeader = KernFormatSpecificHeader()
    }
    public init(length: Int32, stInfo: KernSubtableInfo, tupleIndex: Int16, fsHeader: KernFormatSpecificHeader) {
        self.length = length
        self.stInfo = stInfo
        self.tupleIndex = tupleIndex
        self.fsHeader = fsHeader
    }
}

public typealias KernSubtableHeaderPtr = UnsafeMutablePointer<KernSubtableHeader>

public typealias KernSubtableInfo = UInt16

public typealias KernTableFormat = UInt8

public struct KernTableHeader: Sendable {
    public var version: Fixed
    public var nTables: Int32
    public var firstSubtable: UInt16
    public init() {
        version = 0
        nTables = 0
        firstSubtable = 0
    }
    public init(version: Fixed, nTables: Int32, firstSubtable: UInt16) {
        self.version = version
        self.nTables = nTables
        self.firstSubtable = firstSubtable
    }
}

public typealias KernTableHeaderHandle = UnsafeMutablePointer<KernTableHeaderPtr?>

public typealias KernTableHeaderPtr = UnsafeMutablePointer<KernTableHeader>

public struct KernVersion0Header: Sendable {
    public var version: UInt16
    public var nTables: UInt16
    public var firstSubtable: UInt16
    public init() {
        version = 0
        nTables = 0
        firstSubtable = 0
    }
    public init(version: UInt16, nTables: UInt16, firstSubtable: UInt16) {
        self.version = version
        self.nTables = nTables
        self.firstSubtable = firstSubtable
    }
}

public struct KernVersion0SubtableHeader: Sendable {
    public var version: UInt16
    public var length: UInt16
    public var stInfo: KernSubtableInfo
    public var fsHeader: KernFormatSpecificHeader
    public init() {
        version = 0
        length = 0
        stInfo = 0
        fsHeader = KernFormatSpecificHeader()
    }
    public init(version: UInt16, length: UInt16, stInfo: KernSubtableInfo, fsHeader: KernFormatSpecificHeader) {
        self.version = version
        self.length = length
        self.stInfo = stInfo
        self.fsHeader = fsHeader
    }
}

public struct KerxAnchorPointAction: Sendable {
    public var markAnchorPoint: UInt16
    public var currAnchorPoint: UInt16
    public init() {
        markAnchorPoint = 0
        currAnchorPoint = 0
    }
    public init(markAnchorPoint: UInt16, currAnchorPoint: UInt16) {
        self.markAnchorPoint = markAnchorPoint
        self.currAnchorPoint = currAnchorPoint
    }
}

public typealias KerxArrayOffset = UInt32

public struct KerxControlPointAction: Sendable {
    public var markControlPoint: UInt16
    public var currControlPoint: UInt16
    public init() {
        markControlPoint = 0
        currControlPoint = 0
    }
    public init(markControlPoint: UInt16, currControlPoint: UInt16) {
        self.markControlPoint = markControlPoint
        self.currControlPoint = currControlPoint
    }
}

public struct KerxControlPointEntry: Sendable {
    public var newState: UInt16
    public var flags: UInt16
    public var actionIndex: UInt16
    public init() {
        newState = 0
        flags = 0
        actionIndex = 0
    }
    public init(newState: UInt16, flags: UInt16, actionIndex: UInt16) {
        self.newState = newState
        self.flags = flags
        self.actionIndex = actionIndex
    }
}

public struct KerxControlPointHeader: Sendable {
    public var header: STXHeader
    public var flags: UInt32
    public var firstTable: UInt8
    public init() {
        header = STXHeader()
        flags = 0
        firstTable = 0
    }
    public init(header: STXHeader, flags: UInt32, firstTable: UInt8) {
        self.header = header
        self.flags = flags
        self.firstTable = firstTable
    }
}

public struct KerxCoordinateAction: Sendable {
    public var markX: UInt16
    public var markY: UInt16
    public var currX: UInt16
    public var currY: UInt16
    public init() {
        markX = 0
        markY = 0
        currX = 0
        currY = 0
    }
    public init(markX: UInt16, markY: UInt16, currX: UInt16, currY: UInt16) {
        self.markX = markX
        self.markY = markY
        self.currX = currX
        self.currY = currY
    }
}

public struct KerxFormatSpecificHeader: Sendable {
    public var orderedList: KerxOrderedListHeader
    public var stateTable: KerxStateHeader
    public var simpleArray: KerxSimpleArrayHeader
    public var indexArray: KerxIndexArrayHeader
    public var controlPoint: KerxControlPointHeader
    public init() {
        orderedList = KerxOrderedListHeader()
        stateTable = KerxStateHeader()
        simpleArray = KerxSimpleArrayHeader()
        indexArray = KerxIndexArrayHeader()
        controlPoint = KerxControlPointHeader()
    }
    public init(orderedList: KerxOrderedListHeader) {
        self.init()
        self.orderedList = orderedList
    }
    public init(stateTable: KerxStateHeader) {
        self.init()
        self.stateTable = stateTable
    }
    public init(simpleArray: KerxSimpleArrayHeader) {
        self.init()
        self.simpleArray = simpleArray
    }
    public init(indexArray: KerxIndexArrayHeader) {
        self.init()
        self.indexArray = indexArray
    }
    public init(controlPoint: KerxControlPointHeader) {
        self.init()
        self.controlPoint = controlPoint
    }
}

public struct KerxIndexArrayHeader: Sendable {
    public var flags: UInt32
    public var rowCount: UInt16
    public var columnCount: UInt16
    public var rowIndexTableOffset: UInt32
    public var columnIndexTableOffset: UInt32
    public var kerningArrayOffset: UInt32
    public var kerningVectorOffset: UInt32
    public init() {
        flags = 0
        rowCount = 0
        columnCount = 0
        rowIndexTableOffset = 0
        columnIndexTableOffset = 0
        kerningArrayOffset = 0
        kerningVectorOffset = 0
    }
    public init(flags: UInt32, rowCount: UInt16, columnCount: UInt16, rowIndexTableOffset: UInt32, columnIndexTableOffset: UInt32, kerningArrayOffset: UInt32, kerningVectorOffset: UInt32) {
        self.flags = flags
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.rowIndexTableOffset = rowIndexTableOffset
        self.columnIndexTableOffset = columnIndexTableOffset
        self.kerningArrayOffset = kerningArrayOffset
        self.kerningVectorOffset = kerningVectorOffset
    }
}

public struct KerxKerningPair: Sendable {
    public var left: UInt16
    public var right: UInt16
    public init() {
        left = 0
        right = 0
    }
    public init(left: UInt16, right: UInt16) {
        self.left = left
        self.right = right
    }
}

public struct KerxOrderedListEntry: Sendable {
    public var pair: KerxKerningPair
    public var value: KernKerningValue
    public init() {
        pair = KerxKerningPair()
        value = 0
    }
    public init(pair: KerxKerningPair, value: KernKerningValue) {
        self.pair = pair
        self.value = value
    }
}

public typealias KerxOrderedListEntryPtr = UnsafeMutablePointer<KerxOrderedListEntry>

public struct KerxOrderedListHeader: Sendable {
    public var nPairs: UInt32
    public var searchRange: UInt32
    public var entrySelector: UInt32
    public var rangeShift: UInt32
    public var table: UInt32
    public init() {
        nPairs = 0
        searchRange = 0
        entrySelector = 0
        rangeShift = 0
        table = 0
    }
    public init(nPairs: UInt32, searchRange: UInt32, entrySelector: UInt32, rangeShift: UInt32, table: UInt32) {
        self.nPairs = nPairs
        self.searchRange = searchRange
        self.entrySelector = entrySelector
        self.rangeShift = rangeShift
        self.table = table
    }
}

public struct KerxSimpleArrayHeader: Sendable {
    public var rowWidth: UInt32
    public var leftOffsetTable: UInt32
    public var rightOffsetTable: UInt32
    public var theArray: KerxArrayOffset
    public var firstTable: UInt32
    public init() {
        rowWidth = 0
        leftOffsetTable = 0
        rightOffsetTable = 0
        theArray = 0
        firstTable = 0
    }
    public init(rowWidth: UInt32, leftOffsetTable: UInt32, rightOffsetTable: UInt32, theArray: KerxArrayOffset, firstTable: UInt32) {
        self.rowWidth = rowWidth
        self.leftOffsetTable = leftOffsetTable
        self.rightOffsetTable = rightOffsetTable
        self.theArray = theArray
        self.firstTable = firstTable
    }
}

public struct KerxStateEntry: Sendable {
    public var newState: UInt16
    public var flags: UInt16
    public var valueIndex: UInt16
    public init() {
        newState = 0
        flags = 0
        valueIndex = 0
    }
    public init(newState: UInt16, flags: UInt16, valueIndex: UInt16) {
        self.newState = newState
        self.flags = flags
        self.valueIndex = valueIndex
    }
}

public struct KerxStateHeader: Sendable {
    public var header: STXHeader
    public var valueTable: UInt32
    public var firstTable: UInt8
    public init() {
        header = STXHeader()
        valueTable = 0
        firstTable = 0
    }
    public init(header: STXHeader, valueTable: UInt32, firstTable: UInt8) {
        self.header = header
        self.valueTable = valueTable
        self.firstTable = firstTable
    }
}

public typealias KerxSubtableCoverage = UInt32

public struct KerxSubtableHeader: Sendable {
    public var length: UInt32
    public var stInfo: KerxSubtableCoverage
    public var tupleCount: UInt32
    public var fsHeader: KerxFormatSpecificHeader
    public init() {
        length = 0
        stInfo = 0
        tupleCount = 0
        fsHeader = KerxFormatSpecificHeader()
    }
    public init(length: UInt32, stInfo: KerxSubtableCoverage, tupleCount: UInt32, fsHeader: KerxFormatSpecificHeader) {
        self.length = length
        self.stInfo = stInfo
        self.tupleCount = tupleCount
        self.fsHeader = fsHeader
    }
}

public typealias KerxSubtableHeaderPtr = UnsafeMutablePointer<KerxSubtableHeader>

public struct KerxTableHeader: Sendable {
    public var version: Fixed
    public var nTables: UInt32
    public var firstSubtable: UInt32
    public init() {
        version = 0
        nTables = 0
        firstSubtable = 0
    }
    public init(version: Fixed, nTables: UInt32, firstSubtable: UInt32) {
        self.version = version
        self.nTables = nTables
        self.firstSubtable = firstSubtable
    }
}

public typealias KerxTableHeaderHandle = UnsafeMutablePointer<KerxTableHeaderPtr?>

public typealias KerxTableHeaderPtr = UnsafeMutablePointer<KerxTableHeader>

public struct LcarCaretClassEntry: Sendable {
    public var count: UInt16
    public var partials: UInt16
    public init() {
        count = 0
        partials = 0
    }
    public init(count: UInt16, partials: UInt16) {
        self.count = count
        self.partials = partials
    }
}

public struct LcarCaretTable: Sendable {
    public var version: Fixed
    public var format: UInt16
    public var lookup: SFNTLookupTable
    public init() {
        version = 0
        format = 0
        lookup = SFNTLookupTable()
    }
    public init(version: Fixed, format: UInt16, lookup: SFNTLookupTable) {
        self.version = version
        self.format = format
        self.lookup = lookup
    }
}

public typealias LcarCaretTablePtr = UnsafeMutablePointer<LcarCaretTable>

public struct LtagStringRange: Sendable {
    public var offset: UInt16
    public var length: UInt16
    public init() {
        offset = 0
        length = 0
    }
    public init(offset: UInt16, length: UInt16) {
        self.offset = offset
        self.length = length
    }
}

public struct LtagTable: Sendable {
    public var version: UInt32
    public var flags: UInt32
    public var numTags: UInt32
    public var tagRange: LtagStringRange
    public init() {
        version = 0
        flags = 0
        numTags = 0
        tagRange = LtagStringRange()
    }
    public init(version: UInt32, flags: UInt32, numTags: UInt32, tagRange: LtagStringRange) {
        self.version = version
        self.flags = flags
        self.numTags = numTags
        self.tagRange = tagRange
    }
}

public struct MortChain: Sendable {
    public var defaultFlags: MortSubtableMaskFlags
    public var length: UInt32
    public var nFeatures: UInt16
    public var nSubtables: UInt16
    public var featureEntries: MortFeatureEntry
    public init() {
        defaultFlags = 0
        length = 0
        nFeatures = 0
        nSubtables = 0
        featureEntries = MortFeatureEntry()
    }
    public init(defaultFlags: MortSubtableMaskFlags, length: UInt32, nFeatures: UInt16, nSubtables: UInt16, featureEntries: MortFeatureEntry) {
        self.defaultFlags = defaultFlags
        self.length = length
        self.nFeatures = nFeatures
        self.nSubtables = nSubtables
        self.featureEntries = featureEntries
    }
}

public struct MortContextualSubtable: Sendable {
    public var header: STHeader
    public var substitutionTableOffset: UInt16
    public init() {
        header = STHeader()
        substitutionTableOffset = 0
    }
    public init(header: STHeader, substitutionTableOffset: UInt16) {
        self.header = header
        self.substitutionTableOffset = substitutionTableOffset
    }
}

public struct MortFeatureEntry: Sendable {
    public var featureType: UInt16
    public var featureSelector: UInt16
    public var enableFlags: MortSubtableMaskFlags
    public var disableFlags: MortSubtableMaskFlags
    public init() {
        featureType = 0
        featureSelector = 0
        enableFlags = 0
        disableFlags = 0
    }
    public init(featureType: UInt16, featureSelector: UInt16, enableFlags: MortSubtableMaskFlags, disableFlags: MortSubtableMaskFlags) {
        self.featureType = featureType
        self.featureSelector = featureSelector
        self.enableFlags = enableFlags
        self.disableFlags = disableFlags
    }
}

public struct MortInsertionSubtable: Sendable {
    public var header: STHeader
    public init() {
        header = STHeader()
    }
    public init(header: STHeader) {
        self.header = header
    }
}

public typealias MortLigatureActionEntry = UInt32

public struct MortLigatureSubtable: Sendable {
    public var header: STHeader
    public var ligatureActionTableOffset: UInt16
    public var componentTableOffset: UInt16
    public var ligatureTableOffset: UInt16
    public init() {
        header = STHeader()
        ligatureActionTableOffset = 0
        componentTableOffset = 0
        ligatureTableOffset = 0
    }
    public init(header: STHeader, ligatureActionTableOffset: UInt16, componentTableOffset: UInt16, ligatureTableOffset: UInt16) {
        self.header = header
        self.ligatureActionTableOffset = ligatureActionTableOffset
        self.componentTableOffset = componentTableOffset
        self.ligatureTableOffset = ligatureTableOffset
    }
}

public struct MortRearrangementSubtable: Sendable {
    public var header: STHeader
    public init() {
        header = STHeader()
    }
    public init(header: STHeader) {
        self.header = header
    }
}

public struct MortSpecificSubtable: Sendable {
    public var rearrangement: MortRearrangementSubtable
    public var contextual: MortContextualSubtable
    public var ligature: MortLigatureSubtable
    public var swash: MortSwashSubtable
    public var insertion: MortInsertionSubtable
    public init() {
        rearrangement = MortRearrangementSubtable()
        contextual = MortContextualSubtable()
        ligature = MortLigatureSubtable()
        swash = MortSwashSubtable()
        insertion = MortInsertionSubtable()
    }
    public init(rearrangement: MortRearrangementSubtable) {
        self.init()
        self.rearrangement = rearrangement
    }
    public init(contextual: MortContextualSubtable) {
        self.init()
        self.contextual = contextual
    }
    public init(ligature: MortLigatureSubtable) {
        self.init()
        self.ligature = ligature
    }
    public init(swash: MortSwashSubtable) {
        self.init()
        self.swash = swash
    }
    public init(insertion: MortInsertionSubtable) {
        self.init()
        self.insertion = insertion
    }
}

public struct MortSubtable: Sendable {
    public var length: UInt16
    public var coverage: UInt16
    public var flags: MortSubtableMaskFlags
    public var u: MortSpecificSubtable
    public init() {
        length = 0
        coverage = 0
        flags = 0
        u = MortSpecificSubtable()
    }
    public init(length: UInt16, coverage: UInt16, flags: MortSubtableMaskFlags, u: MortSpecificSubtable) {
        self.length = length
        self.coverage = coverage
        self.flags = flags
        self.u = u
    }
}

public typealias MortSubtableMaskFlags = UInt32

public struct MortSwashSubtable: Sendable {
    public var lookup: SFNTLookupTable
    public init() {
        lookup = SFNTLookupTable()
    }
    public init(lookup: SFNTLookupTable) {
        self.lookup = lookup
    }
}

public struct MortTable: Sendable {
    public var version: Fixed
    public var nChains: UInt32
    public var chains: MortChain
    public init() {
        version = 0
        nChains = 0
        chains = MortChain()
    }
    public init(version: Fixed, nChains: UInt32, chains: MortChain) {
        self.version = version
        self.nChains = nChains
        self.chains = chains
    }
}

public struct MorxChain: Sendable {
    public var defaultFlags: MortSubtableMaskFlags
    public var length: UInt32
    public var nFeatures: UInt32
    public var nSubtables: UInt32
    public var featureEntries: MortFeatureEntry
    public init() {
        defaultFlags = 0
        length = 0
        nFeatures = 0
        nSubtables = 0
        featureEntries = MortFeatureEntry()
    }
    public init(defaultFlags: MortSubtableMaskFlags, length: UInt32, nFeatures: UInt32, nSubtables: UInt32, featureEntries: MortFeatureEntry) {
        self.defaultFlags = defaultFlags
        self.length = length
        self.nFeatures = nFeatures
        self.nSubtables = nSubtables
        self.featureEntries = featureEntries
    }
}

public struct MorxContextualSubtable: Sendable {
    public var header: STXHeader
    public var substitutionTableOffset: UInt32
    public init() {
        header = STXHeader()
        substitutionTableOffset = 0
    }
    public init(header: STXHeader, substitutionTableOffset: UInt32) {
        self.header = header
        self.substitutionTableOffset = substitutionTableOffset
    }
}

public struct MorxInsertionSubtable: Sendable {
    public var header: STXHeader
    public var insertionGlyphTableOffset: UInt32
    public init() {
        header = STXHeader()
        insertionGlyphTableOffset = 0
    }
    public init(header: STXHeader, insertionGlyphTableOffset: UInt32) {
        self.header = header
        self.insertionGlyphTableOffset = insertionGlyphTableOffset
    }
}

public struct MorxLigatureSubtable: Sendable {
    public var header: STXHeader
    public var ligatureActionTableOffset: UInt32
    public var componentTableOffset: UInt32
    public var ligatureTableOffset: UInt32
    public init() {
        header = STXHeader()
        ligatureActionTableOffset = 0
        componentTableOffset = 0
        ligatureTableOffset = 0
    }
    public init(header: STXHeader, ligatureActionTableOffset: UInt32, componentTableOffset: UInt32, ligatureTableOffset: UInt32) {
        self.header = header
        self.ligatureActionTableOffset = ligatureActionTableOffset
        self.componentTableOffset = componentTableOffset
        self.ligatureTableOffset = ligatureTableOffset
    }
}

public struct MorxRearrangementSubtable: Sendable {
    public var header: STXHeader
    public init() {
        header = STXHeader()
    }
    public init(header: STXHeader) {
        self.header = header
    }
}

public struct MorxSpecificSubtable: Sendable {
    public var rearrangement: MorxRearrangementSubtable
    public var contextual: MorxContextualSubtable
    public var ligature: MorxLigatureSubtable
    public var swash: MortSwashSubtable
    public var insertion: MorxInsertionSubtable
    public init() {
        rearrangement = MorxRearrangementSubtable()
        contextual = MorxContextualSubtable()
        ligature = MorxLigatureSubtable()
        swash = MortSwashSubtable()
        insertion = MorxInsertionSubtable()
    }
    public init(rearrangement: MorxRearrangementSubtable) {
        self.init()
        self.rearrangement = rearrangement
    }
    public init(contextual: MorxContextualSubtable) {
        self.init()
        self.contextual = contextual
    }
    public init(ligature: MorxLigatureSubtable) {
        self.init()
        self.ligature = ligature
    }
    public init(swash: MortSwashSubtable) {
        self.init()
        self.swash = swash
    }
    public init(insertion: MorxInsertionSubtable) {
        self.init()
        self.insertion = insertion
    }
}

public struct MorxSubtable: Sendable {
    public var length: UInt32
    public var coverage: UInt32
    public var flags: MortSubtableMaskFlags
    public var u: MorxSpecificSubtable
    public init() {
        length = 0
        coverage = 0
        flags = 0
        u = MorxSpecificSubtable()
    }
    public init(length: UInt32, coverage: UInt32, flags: MortSubtableMaskFlags, u: MorxSpecificSubtable) {
        self.length = length
        self.coverage = coverage
        self.flags = flags
        self.u = u
    }
}

public struct MorxTable: Sendable {
    public var version: Fixed
    public var nChains: UInt32
    public var chains: MorxChain
    public init() {
        version = 0
        nChains = 0
        chains = MorxChain()
    }
    public init(version: Fixed, nChains: UInt32, chains: MorxChain) {
        self.version = version
        self.nChains = nChains
        self.chains = chains
    }
}

public struct OpbdSideValues: Sendable {
    public var leftSideShift: Int16
    public var topSideShift: Int16
    public var rightSideShift: Int16
    public var bottomSideShift: Int16
    public init() {
        leftSideShift = 0
        topSideShift = 0
        rightSideShift = 0
        bottomSideShift = 0
    }
    public init(leftSideShift: Int16, topSideShift: Int16, rightSideShift: Int16, bottomSideShift: Int16) {
        self.leftSideShift = leftSideShift
        self.topSideShift = topSideShift
        self.rightSideShift = rightSideShift
        self.bottomSideShift = bottomSideShift
    }
}

public struct OpbdTable: Sendable {
    public var version: Fixed
    public var format: OpbdTableFormat
    public var lookupTable: SFNTLookupTable
    public init() {
        version = 0
        format = 0
        lookupTable = SFNTLookupTable()
    }
    public init(version: Fixed, format: OpbdTableFormat, lookupTable: SFNTLookupTable) {
        self.version = version
        self.format = format
        self.lookupTable = lookupTable
    }
}

public typealias OpbdTableFormat = UInt16

public typealias PropCharProperties = UInt16

public struct PropLookupSegment: Sendable {
    public var lastGlyph: UInt16
    public var firstGlyph: UInt16
    public var value: UInt16
    public init() {
        lastGlyph = 0
        firstGlyph = 0
        value = 0
    }
    public init(lastGlyph: UInt16, firstGlyph: UInt16, value: UInt16) {
        self.lastGlyph = lastGlyph
        self.firstGlyph = firstGlyph
        self.value = value
    }
}

public struct PropLookupSingle: Sendable {
    public var glyph: UInt16
    public var props: PropCharProperties
    public init() {
        glyph = 0
        props = 0
    }
    public init(glyph: UInt16, props: PropCharProperties) {
        self.glyph = glyph
        self.props = props
    }
}

public struct PropTable: Sendable {
    public var version: Fixed
    public var format: UInt16
    public var defaultProps: PropCharProperties
    public var lookup: SFNTLookupTable
    public init() {
        version = 0
        format = 0
        defaultProps = 0
        lookup = SFNTLookupTable()
    }
    public init(version: Fixed, format: UInt16, defaultProps: PropCharProperties, lookup: SFNTLookupTable) {
        self.version = version
        self.format = format
        self.defaultProps = defaultProps
        self.lookup = lookup
    }
}

@available(*, deprecated)
public struct ROTAGlyphEntry: Sendable {
    public var GlyphIndexOffset: Int16
    public var HBaselineOffset: Int16
    public var VBaselineOffset: Int16
    public init() {
        GlyphIndexOffset = 0
        HBaselineOffset = 0
        VBaselineOffset = 0
    }
    public init(GlyphIndexOffset: Int16, HBaselineOffset: Int16, VBaselineOffset: Int16) {
        self.GlyphIndexOffset = GlyphIndexOffset
        self.HBaselineOffset = HBaselineOffset
        self.VBaselineOffset = VBaselineOffset
    }
}

@available(*, deprecated)
public struct ROTAHeader: Sendable {
    public var Version: Fixed
    public var Flags: UInt16
    public var NMasters: UInt16
    public var FirstGlyph: UInt16
    public var LastGlyph: UInt16
    public var lookup: SFNTLookupTable
    public init() {
        Version = 0
        Flags = 0
        NMasters = 0
        FirstGlyph = 0
        LastGlyph = 0
        lookup = SFNTLookupTable()
    }
    public init(Version: Fixed, Flags: UInt16, NMasters: UInt16, FirstGlyph: UInt16, LastGlyph: UInt16, lookup: SFNTLookupTable) {
        self.Version = Version
        self.Flags = Flags
        self.NMasters = NMasters
        self.FirstGlyph = FirstGlyph
        self.LastGlyph = LastGlyph
        self.lookup = lookup
    }
}

public struct SFNTLookupArrayHeader: Sendable {
    public var lookupValues: SFNTLookupValue
    public init() {
        lookupValues = 0
    }
    public init(lookupValues: SFNTLookupValue) {
        self.lookupValues = lookupValues
    }
}

public struct SFNTLookupBinarySearchHeader: Sendable {
    public var unitSize: UInt16
    public var nUnits: UInt16
    public var searchRange: UInt16
    public var entrySelector: UInt16
    public var rangeShift: UInt16
    public init() {
        unitSize = 0
        nUnits = 0
        searchRange = 0
        entrySelector = 0
        rangeShift = 0
    }
    public init(unitSize: UInt16, nUnits: UInt16, searchRange: UInt16, entrySelector: UInt16, rangeShift: UInt16) {
        self.unitSize = unitSize
        self.nUnits = nUnits
        self.searchRange = searchRange
        self.entrySelector = entrySelector
        self.rangeShift = rangeShift
    }
}

public struct SFNTLookupFormatSpecificHeader: Sendable {
    public var theArray: SFNTLookupArrayHeader
    public var segment: SFNTLookupSegmentHeader
    public var single: SFNTLookupSingleHeader
    public var trimmedArray: SFNTLookupTrimmedArrayHeader
    public var vector: SFNTLookupVectorHeader
    public init() {
        theArray = SFNTLookupArrayHeader()
        segment = SFNTLookupSegmentHeader()
        single = SFNTLookupSingleHeader()
        trimmedArray = SFNTLookupTrimmedArrayHeader()
        vector = SFNTLookupVectorHeader()
    }
    public init(theArray: SFNTLookupArrayHeader) {
        self.init()
        self.theArray = theArray
    }
    public init(segment: SFNTLookupSegmentHeader) {
        self.init()
        self.segment = segment
    }
    public init(single: SFNTLookupSingleHeader) {
        self.init()
        self.single = single
    }
    public init(trimmedArray: SFNTLookupTrimmedArrayHeader) {
        self.init()
        self.trimmedArray = trimmedArray
    }
    public init(vector: SFNTLookupVectorHeader) {
        self.init()
        self.vector = vector
    }
}

public typealias SFNTLookupKind = UInt32

public typealias SFNTLookupOffset = UInt16

public struct SFNTLookupSegment: Sendable {
    public var lastGlyph: UInt16
    public var firstGlyph: UInt16
    public var value: UInt16
    public init() {
        lastGlyph = 0
        firstGlyph = 0
        value = 0
    }
    public init(lastGlyph: UInt16, firstGlyph: UInt16, value: UInt16) {
        self.lastGlyph = lastGlyph
        self.firstGlyph = firstGlyph
        self.value = value
    }
}

public struct SFNTLookupSegmentHeader: Sendable {
    public var binSearch: SFNTLookupBinarySearchHeader
    public var segments: SFNTLookupSegment
    public init() {
        binSearch = SFNTLookupBinarySearchHeader()
        segments = SFNTLookupSegment()
    }
    public init(binSearch: SFNTLookupBinarySearchHeader, segments: SFNTLookupSegment) {
        self.binSearch = binSearch
        self.segments = segments
    }
}

public struct SFNTLookupSingle: Sendable {
    public var glyph: UInt16
    public var value: UInt16
    public init() {
        glyph = 0
        value = 0
    }
    public init(glyph: UInt16, value: UInt16) {
        self.glyph = glyph
        self.value = value
    }
}

public struct SFNTLookupSingleHeader: Sendable {
    public var binSearch: SFNTLookupBinarySearchHeader
    public var entries: SFNTLookupSingle
    public init() {
        binSearch = SFNTLookupBinarySearchHeader()
        entries = SFNTLookupSingle()
    }
    public init(binSearch: SFNTLookupBinarySearchHeader, entries: SFNTLookupSingle) {
        self.binSearch = binSearch
        self.entries = entries
    }
}

public struct SFNTLookupTable: Sendable {
    public var format: SFNTLookupTableFormat
    public var fsHeader: SFNTLookupFormatSpecificHeader
    public init() {
        format = 0
        fsHeader = SFNTLookupFormatSpecificHeader()
    }
    public init(format: SFNTLookupTableFormat, fsHeader: SFNTLookupFormatSpecificHeader) {
        self.format = format
        self.fsHeader = fsHeader
    }
}

public typealias SFNTLookupTableFormat = UInt16

public typealias SFNTLookupTableHandle = UnsafeMutablePointer<SFNTLookupTablePtr?>

public typealias SFNTLookupTablePtr = UnsafeMutablePointer<SFNTLookupTable>

public struct SFNTLookupTrimmedArrayHeader: Sendable {
    public var firstGlyph: UInt16
    public var count: UInt16
    public var valueArray: SFNTLookupValue
    public init() {
        firstGlyph = 0
        count = 0
        valueArray = 0
    }
    public init(firstGlyph: UInt16, count: UInt16, valueArray: SFNTLookupValue) {
        self.firstGlyph = firstGlyph
        self.count = count
        self.valueArray = valueArray
    }
}

public typealias SFNTLookupValue = UInt16

public struct SFNTLookupVectorHeader: Sendable {
    public var valueSize: UInt16
    public var firstGlyph: UInt16
    public var count: UInt16
    public var values: UInt8
    public init() {
        valueSize = 0
        firstGlyph = 0
        count = 0
        values = 0
    }
    public init(valueSize: UInt16, firstGlyph: UInt16, count: UInt16, values: UInt8) {
        self.valueSize = valueSize
        self.firstGlyph = firstGlyph
        self.count = count
        self.values = values
    }
}

public typealias STClass = UInt8

public struct STClassTable: Sendable {
    public var firstGlyph: UInt16
    public var nGlyphs: UInt16
    public var classes: STClass
    public init() {
        firstGlyph = 0
        nGlyphs = 0
        classes = 0
    }
    public init(firstGlyph: UInt16, nGlyphs: UInt16, classes: STClass) {
        self.firstGlyph = firstGlyph
        self.nGlyphs = nGlyphs
        self.classes = classes
    }
}

public typealias STEntryIndex = UInt8

public struct STEntryOne: Sendable {
    public var newState: UInt16
    public var flags: UInt16
    public var offset1: UInt16
    public init() {
        newState = 0
        flags = 0
        offset1 = 0
    }
    public init(newState: UInt16, flags: UInt16, offset1: UInt16) {
        self.newState = newState
        self.flags = flags
        self.offset1 = offset1
    }
}

public struct STEntryTwo: Sendable {
    public var newState: UInt16
    public var flags: UInt16
    public var offset1: UInt16
    public var offset2: UInt16
    public init() {
        newState = 0
        flags = 0
        offset1 = 0
        offset2 = 0
    }
    public init(newState: UInt16, flags: UInt16, offset1: UInt16, offset2: UInt16) {
        self.newState = newState
        self.flags = flags
        self.offset1 = offset1
        self.offset2 = offset2
    }
}

public struct STEntryZero: Sendable {
    public var newState: UInt16
    public var flags: UInt16
    public init() {
        newState = 0
        flags = 0
    }
    public init(newState: UInt16, flags: UInt16) {
        self.newState = newState
        self.flags = flags
    }
}

public struct STHeader: Sendable {
    public var filler: UInt8
    public var nClasses: STClass
    public var classTableOffset: UInt16
    public var stateArrayOffset: UInt16
    public var entryTableOffset: UInt16
    public init() {
        filler = 0
        nClasses = 0
        classTableOffset = 0
        stateArrayOffset = 0
        entryTableOffset = 0
    }
    public init(filler: UInt8, nClasses: STClass, classTableOffset: UInt16, stateArrayOffset: UInt16, entryTableOffset: UInt16) {
        self.filler = filler
        self.nClasses = nClasses
        self.classTableOffset = classTableOffset
        self.stateArrayOffset = stateArrayOffset
        self.entryTableOffset = entryTableOffset
    }
}

public typealias STXClass = UInt16

public typealias STXClassTable = SFNTLookupTable

public typealias STXEntryIndex = UInt16

public struct STXEntryOne: Sendable {
    public var newState: STXStateIndex
    public var flags: UInt16
    public var index1: UInt16
    public init() {
        newState = 0
        flags = 0
        index1 = 0
    }
    public init(newState: STXStateIndex, flags: UInt16, index1: UInt16) {
        self.newState = newState
        self.flags = flags
        self.index1 = index1
    }
}

public struct STXEntryTwo: Sendable {
    public var newState: STXStateIndex
    public var flags: UInt16
    public var index1: UInt16
    public var index2: UInt16
    public init() {
        newState = 0
        flags = 0
        index1 = 0
        index2 = 0
    }
    public init(newState: STXStateIndex, flags: UInt16, index1: UInt16, index2: UInt16) {
        self.newState = newState
        self.flags = flags
        self.index1 = index1
        self.index2 = index2
    }
}

public struct STXEntryZero: Sendable {
    public var newState: STXStateIndex
    public var flags: UInt16
    public init() {
        newState = 0
        flags = 0
    }
    public init(newState: STXStateIndex, flags: UInt16) {
        self.newState = newState
        self.flags = flags
    }
}

public struct STXHeader: Sendable {
    public var nClasses: UInt32
    public var classTableOffset: UInt32
    public var stateArrayOffset: UInt32
    public var entryTableOffset: UInt32
    public init() {
        nClasses = 0
        classTableOffset = 0
        stateArrayOffset = 0
        entryTableOffset = 0
    }
    public init(nClasses: UInt32, classTableOffset: UInt32, stateArrayOffset: UInt32, entryTableOffset: UInt32) {
        self.nClasses = nClasses
        self.classTableOffset = classTableOffset
        self.stateArrayOffset = stateArrayOffset
        self.entryTableOffset = entryTableOffset
    }
}

public typealias STXStateIndex = UInt16

public struct TrakTable: Sendable {
    public var version: Fixed
    public var format: UInt16
    public var horizOffset: UInt16
    public var vertOffset: UInt16
    public init() {
        version = 0
        format = 0
        horizOffset = 0
        vertOffset = 0
    }
    public init(version: Fixed, format: UInt16, horizOffset: UInt16, vertOffset: UInt16) {
        self.version = version
        self.format = format
        self.horizOffset = horizOffset
        self.vertOffset = vertOffset
    }
}

public struct TrakTableData: Sendable {
    public var nTracks: UInt16
    public var nSizes: UInt16
    public var sizeTableOffset: UInt32
    public var trakTable: TrakTableEntry
    public init() {
        nTracks = 0
        nSizes = 0
        sizeTableOffset = 0
        trakTable = TrakTableEntry()
    }
    public init(nTracks: UInt16, nSizes: UInt16, sizeTableOffset: UInt32, trakTable: TrakTableEntry) {
        self.nTracks = nTracks
        self.nSizes = nSizes
        self.sizeTableOffset = sizeTableOffset
        self.trakTable = trakTable
    }
}

public struct TrakTableEntry: Sendable {
    public var track: Fixed
    public var nameTableIndex: UInt16
    public var sizesOffset: UInt16
    public init() {
        track = 0
        nameTableIndex = 0
        sizesOffset = 0
    }
    public init(track: Fixed, nameTableIndex: UInt16, sizesOffset: UInt16) {
        self.track = track
        self.nameTableIndex = nameTableIndex
        self.sizesOffset = sizesOffset
    }
}

public typealias TrakValue = Int16

public var cmapFontTableTag: Int { 1668112752 }

public var descriptorFontTableTag: Int { 1717859171 }

public var featureFontTableTag: Int { 1717920116 }

public var kANKRCurrentVersion: Int { 0 }

public var kAbbrevSquaredLigaturesOffSelector: Int { 15 }

public var kAbbrevSquaredLigaturesOnSelector: Int { 14 }

public var kAllCapsSelector: Int { 1 }

public var kAllLowerCaseSelector: Int { 2 }

public var kAllTypeFeaturesOffSelector: Int { 1 }

public var kAllTypeFeaturesOnSelector: Int { 0 }

public var kAllTypographicFeaturesType: Int { 0 }

public var kAltHalfWidthTextSelector: Int { 6 }

public var kAltProportionalTextSelector: Int { 5 }

public var kAlternateHorizKanaOffSelector: Int { 1 }

public var kAlternateHorizKanaOnSelector: Int { 0 }

public var kAlternateKanaType: Int { 34 }

public var kAlternateVertKanaOffSelector: Int { 3 }

public var kAlternateVertKanaOnSelector: Int { 2 }

public var kAnnotationType: Int { 24 }

public var kAsteriskToMultiplyOffSelector: Int { 3 }

public var kAsteriskToMultiplyOnSelector: Int { 2 }

public var kBSLNControlPointFormatNoMap: Int { 2 }

public var kBSLNControlPointFormatWithMap: Int { 3 }

public var kBSLNCurrentVersion: Int { 65536 }

public var kBSLNDistanceFormatNoMap: Int { 0 }

public var kBSLNDistanceFormatWithMap: Int { 1 }

public var kBSLNHangingBaseline: Int { 3 }

public var kBSLNIdeographicCenterBaseline: Int { 1 }

public var kBSLNIdeographicHighBaseline: Int { 5 }

public var kBSLNIdeographicLowBaseline: Int { 2 }

public var kBSLNLastBaseline: Int { 31 }

public var kBSLNMathBaseline: Int { 4 }

public var kBSLNNoBaseline: Int { 255 }

public var kBSLNNoBaselineOverride: Int { 255 }

public var kBSLNNumBaselineClasses: Int { 32 }

public var kBSLNRomanBaseline: Int { 0 }

public var kBSLNTag: Int { 1651731566 }

public var kBoxAnnotationSelector: Int { 1 }

public var kCJKItalicRomanOffSelector: Int { 3 }

public var kCJKItalicRomanOnSelector: Int { 2 }

public var kCJKItalicRomanSelector: Int { 1 }

public var kCJKRomanSpacingType: Int { 103 }

public var kCJKSymbolAltFiveSelector: Int { 5 }

public var kCJKSymbolAltFourSelector: Int { 4 }

public var kCJKSymbolAltOneSelector: Int { 1 }

public var kCJKSymbolAltThreeSelector: Int { 3 }

public var kCJKSymbolAltTwoSelector: Int { 2 }

public var kCJKSymbolAlternativesType: Int { 29 }

public var kCJKVerticalRomanCenteredSelector: Int { 0 }

public var kCJKVerticalRomanHBaselineSelector: Int { 1 }

public var kCJKVerticalRomanPlacementType: Int { 31 }

public var kCanonicalCompositionOffSelector: Int { 1 }

public var kCanonicalCompositionOnSelector: Int { 0 }

public var kCaseSensitiveLayoutOffSelector: Int { 1 }

public var kCaseSensitiveLayoutOnSelector: Int { 0 }

public var kCaseSensitiveLayoutType: Int { 33 }

public var kCaseSensitiveSpacingOffSelector: Int { 3 }

public var kCaseSensitiveSpacingOnSelector: Int { 2 }

public var kCharacterAlternativesType: Int { 17 }

public var kCharacterShapeType: Int { 20 }

public var kCircleAnnotationSelector: Int { 3 }

public var kCommonLigaturesOffSelector: Int { 3 }

public var kCommonLigaturesOnSelector: Int { 2 }

public var kCompatibilityCompositionOffSelector: Int { 3 }

public var kCompatibilityCompositionOnSelector: Int { 2 }

public var kContextualAlternatesOffSelector: Int { 1 }

public var kContextualAlternatesOnSelector: Int { 0 }

public var kContextualAlternatesType: Int { 36 }

public var kContextualLigaturesOffSelector: Int { 19 }

public var kContextualLigaturesOnSelector: Int { 18 }

public var kContextualSwashAlternatesOffSelector: Int { 5 }

public var kContextualSwashAlternatesOnSelector: Int { 4 }

public var kCursiveConnectionType: Int { 2 }

public var kCursiveSelector: Int { 2 }

public var kDecomposeDiacriticsSelector: Int { 2 }

public var kDecorativeBordersSelector: Int { 4 }

public var kDefaultCJKRomanSelector: Int { 2 }

public var kDefaultLowerCaseSelector: Int { 0 }

public var kDefaultUpperCaseSelector: Int { 0 }

public var kDesignComplexityType: Int { 18 }

public var kDesignLevel1Selector: Int { 0 }

public var kDesignLevel2Selector: Int { 1 }

public var kDesignLevel3Selector: Int { 2 }

public var kDesignLevel4Selector: Int { 3 }

public var kDesignLevel5Selector: Int { 4 }

public var kDiacriticsType: Int { 9 }

public var kDiagonalFractionsSelector: Int { 2 }

public var kDiamondAnnotationSelector: Int { 8 }

public var kDingbatsSelector: Int { 1 }

public var kDiphthongLigaturesOffSelector: Int { 11 }

public var kDiphthongLigaturesOnSelector: Int { 10 }

public var kDisplayTextSelector: Int { 1 }

public var kEngravedTextSelector: Int { 2 }

public var kExpertCharactersSelector: Int { 10 }

public var kExponentsOffSelector: Int { 9 }

public var kExponentsOnSelector: Int { 8 }

public var kFleuronsSelector: Int { 3 }

public var kFontAlbanianLanguage: Int { 36 }

public var kFontAmharicLanguage: Int { 85 }

public var kFontAmharicScript: Int { 28 }

public var kFontArabicLanguage: Int { 12 }

public var kFontArabicScript: Int { 4 }

public var kFontArmenianLanguage: Int { 51 }

public var kFontArmenianScript: Int { 24 }

public var kFontAssameseLanguage: Int { 68 }

public var kFontAymaraLanguage: Int { 134 }

public var kFontAzerbaijanArLanguage: Int { 50 }

public var kFontAzerbaijaniLanguage: Int { 49 }

public var kFontBasqueLanguage: Int { 129 }

public var kFontBengaliLanguage: Int { 67 }

public var kFontBengaliScript: Int { 13 }

public var kFontBulgarianLanguage: Int { 44 }

public var kFontBurmeseLanguage: Int { 77 }

public var kFontBurmeseScript: Int { 19 }

public var kFontByelorussianLanguage: Int { 46 }

public var kFontCatalanLanguage: Int { 130 }

public var kFontChewaLanguage: Int { 92 }

public var kFontChineseScript: Int { 2 }

public var kFontCopyrightName: Int { 0 }

public var kFontCroatianLanguage: Int { 18 }

public var kFontCustom16BitScript: Int { 2 }

public var kFontCustom816BitScript: Int { 1 }

public var kFontCustom8BitScript: Int { 0 }

public var kFontCustomPlatform: Int { 4 }

public var kFontCyrillicScript: Int { 7 }

public var kFontCzechLanguage: Int { 38 }

public var kFontDanishLanguage: Int { 7 }

public var kFontDescriptionName: Int { 10 }

public var kFontDesignerName: Int { 9 }

public var kFontDesignerURLName: Int { 12 }

public var kFontDevanagariScript: Int { 9 }

public var kFontDutchLanguage: Int { 4 }

public var kFontDzongkhaLanguage: Int { 137 }

public var kFontEastEuropeanRomanScript: Int { 29 }

public var kFontEnglishLanguage: Int { 0 }

public var kFontEsperantoLanguage: Int { 94 }

public var kFontEstonianLanguage: Int { 27 }

public var kFontEthiopicScript: Int { 28 }

public var kFontExtendedArabicScript: Int { 31 }

public var kFontFaeroeseLanguage: Int { 30 }

public var kFontFamilyName: Int { 1 }

public var kFontFarsiLanguage: Int { 31 }

public var kFontFinnishLanguage: Int { 13 }

public var kFontFlemishLanguage: Int { 34 }

public var kFontFrenchLanguage: Int { 1 }

public var kFontFullName: Int { 4 }

public var kFontGallaLanguage: Int { 87 }

public var kFontGeezScript: Int { 28 }

public var kFontGeorgianLanguage: Int { 52 }

public var kFontGeorgianScript: Int { 23 }

public var kFontGermanLanguage: Int { 2 }

public var kFontGreekLanguage: Int { 14 }

public var kFontGreekScript: Int { 6 }

public var kFontGuaraniLanguage: Int { 133 }

public var kFontGujaratiLanguage: Int { 69 }

public var kFontGujaratiScript: Int { 11 }

public var kFontGurmukhiScript: Int { 10 }

public var kFontHebrewLanguage: Int { 10 }

public var kFontHebrewScript: Int { 5 }

public var kFontHindiLanguage: Int { 21 }

public var kFontHungarianLanguage: Int { 26 }

public var kFontISO10646_1993Semantics: Int { 2 }

public var kFontIcelandicLanguage: Int { 15 }

public var kFontIndonesianLanguage: Int { 81 }

public var kFontIrishLanguage: Int { 35 }

public var kFontItalianLanguage: Int { 3 }

public var kFontJapaneseLanguage: Int { 11 }

public var kFontJapaneseScript: Int { 1 }

public var kFontJavaneseRomLanguage: Int { 138 }

public var kFontKannadaLanguage: Int { 73 }

public var kFontKannadaScript: Int { 16 }

public var kFontKashmiriLanguage: Int { 61 }

public var kFontKazakhLanguage: Int { 48 }

public var kFontKhmerLanguage: Int { 78 }

public var kFontKhmerScript: Int { 20 }

public var kFontKirghizLanguage: Int { 54 }

public var kFontKoreanLanguage: Int { 23 }

public var kFontKoreanScript: Int { 3 }

public var kFontKurdishLanguage: Int { 60 }

public var kFontLaoLanguage: Int { 79 }

public var kFontLaotianScript: Int { 22 }

public var kFontLappishLanguage: Int { 29 }

public var kFontLastReservedName: Int { 255 }

public var kFontLatinLanguage: Int { 131 }

public var kFontLatvianLanguage: Int { 28 }

public var kFontLettishLanguage: Int { 28 }

public var kFontLicenseDescriptionName: Int { 13 }

public var kFontLicenseInfoURLName: Int { 14 }

public var kFontLithuanianLanguage: Int { 24 }

public var kFontMacCompatibleFullName: Int { 18 }

public var kFontMacedonianLanguage: Int { 43 }

public var kFontMacintoshPlatform: Int { 1 }

public var kFontMalagasyLanguage: Int { 93 }

public var kFontMalayArabicLanguage: Int { 84 }

public var kFontMalayRomanLanguage: Int { 83 }

public var kFontMalayalamLanguage: Int { 72 }

public var kFontMalayalamScript: Int { 17 }

public var kFontMalteseLanguage: Int { 16 }

public var kFontManufacturerName: Int { 8 }

public var kFontMarathiLanguage: Int { 66 }

public var kFontMicrosoftPlatform: Int { 3 }

public var kFontMicrosoftStandardScript: Int { 1 }

public var kFontMicrosoftSymbolScript: Int { 0 }

public var kFontMicrosoftUCS4Script: Int { 10 }

public var kFontMoldavianLanguage: Int { 53 }

public var kFontMongolianCyrLanguage: Int { 58 }

public var kFontMongolianLanguage: Int { 57 }

public var kFontMongolianScript: Int { 27 }

public var kFontNepaliLanguage: Int { 64 }

public var kFontNoLanguageCode: UInt32 { 4294967295 }

public var kFontNoNameCode: UInt32 { 4294967295 }

public var kFontNoPlatformCode: UInt32 { 4294967295 }

public var kFontNoScriptCode: UInt32 { 4294967295 }

public var kFontNorwegianLanguage: Int { 9 }

public var kFontOriyaLanguage: Int { 71 }

public var kFontOriyaScript: Int { 12 }

public var kFontOromoLanguage: Int { 87 }

public var kFontPashtoLanguage: Int { 59 }

public var kFontPersianLanguage: Int { 31 }

public var kFontPolishLanguage: Int { 25 }

public var kFontPortugueseLanguage: Int { 8 }

public var kFontPostScriptCIDName: Int { 20 }

public var kFontPostscriptName: Int { 6 }

public var kFontPreferredFamilyName: Int { 16 }

public var kFontPreferredSubfamilyName: Int { 17 }

public var kFontPunjabiLanguage: Int { 70 }

public var kFontQuechuaLanguage: Int { 132 }

public var kFontRSymbolScript: Int { 8 }

public var kFontReservedPlatform: Int { 2 }

public var kFontRomanScript: Int { 0 }

public var kFontRomanianLanguage: Int { 37 }

public var kFontRuandaLanguage: Int { 90 }

public var kFontRundiLanguage: Int { 91 }

public var kFontRussian: Int { 7 }

public var kFontRussianLanguage: Int { 32 }

public var kFontSaamiskLanguage: Int { 29 }

public var kFontSampleTextName: Int { 19 }

public var kFontSanskritLanguage: Int { 65 }

public var kFontSerbianLanguage: Int { 42 }

public var kFontSimpChineseLanguage: Int { 33 }

public var kFontSimpleChineseScript: Int { 25 }

public var kFontSindhiLanguage: Int { 62 }

public var kFontSindhiScript: Int { 31 }

public var kFontSinhaleseLanguage: Int { 76 }

public var kFontSinhaleseScript: Int { 18 }

public var kFontSlavicScript: Int { 29 }

public var kFontSlovakLanguage: Int { 39 }

public var kFontSlovenianLanguage: Int { 40 }

public var kFontSomaliLanguage: Int { 88 }

public var kFontSpanishLanguage: Int { 6 }

public var kFontStyleName: Int { 2 }

public var kFontSundaneseRomLanguage: Int { 139 }

public var kFontSwahiliLanguage: Int { 89 }

public var kFontSwedishLanguage: Int { 5 }

public var kFontTagalogLanguage: Int { 82 }

public var kFontTajikiLanguage: Int { 55 }

public var kFontTamilLanguage: Int { 74 }

public var kFontTamilScript: Int { 14 }

public var kFontTatarLanguage: Int { 135 }

public var kFontTeluguLanguage: Int { 75 }

public var kFontTeluguScript: Int { 15 }

public var kFontThaiLanguage: Int { 22 }

public var kFontThaiScript: Int { 21 }

public var kFontTibetanLanguage: Int { 63 }

public var kFontTibetanScript: Int { 26 }

public var kFontTigrinyaLanguage: Int { 86 }

public var kFontTradChineseLanguage: Int { 19 }

public var kFontTrademarkName: Int { 7 }

public var kFontTraditionalChineseScript: Int { 2 }

public var kFontTurkishLanguage: Int { 17 }

public var kFontTurkmenLanguage: Int { 56 }

public var kFontUighurLanguage: Int { 136 }

public var kFontUkrainianLanguage: Int { 45 }

public var kFontUnicodeDefaultSemantics: Int { 0 }

public var kFontUnicodePlatform: Int { 0 }

public var kFontUnicodeV1_1Semantics: Int { 1 }

public var kFontUnicodeV2_0BMPOnlySemantics: Int { 3 }

public var kFontUnicodeV2_0FullCoverageSemantics: Int { 4 }

public var kFontUnicodeV4_0VariationSequenceSemantics: Int { 5 }

public var kFontUnicode_FullRepertoire: Int { 6 }

public var kFontUninterpretedScript: Int { 32 }

public var kFontUniqueName: Int { 3 }

public var kFontUrduLanguage: Int { 20 }

public var kFontUzbekLanguage: Int { 47 }

public var kFontVendorURLName: Int { 11 }

public var kFontVersionName: Int { 5 }

public var kFontVietnameseLanguage: Int { 80 }

public var kFontVietnameseScript: Int { 30 }

public var kFontWelshLanguage: Int { 128 }

public var kFontYiddishLanguage: Int { 41 }

public var kFormInterrobangOffSelector: Int { 7 }

public var kFormInterrobangOnSelector: Int { 6 }

public var kFractionsType: Int { 11 }

public var kFullWidthCJKRomanSelector: Int { 3 }

public var kFullWidthIdeographsSelector: Int { 0 }

public var kFullWidthKanaSelector: Int { 0 }

public var kHalfWidthCJKRomanSelector: Int { 0 }

public var kHalfWidthIdeographsSelector: Int { 2 }

public var kHalfWidthTextSelector: Int { 2 }

public var kHanjaToHangulAltOneSelector: Int { 7 }

public var kHanjaToHangulAltThreeSelector: Int { 9 }

public var kHanjaToHangulAltTwoSelector: Int { 8 }

public var kHanjaToHangulSelector: Int { 1 }

public var kHideDiacriticsSelector: Int { 1 }

public var kHiraganaToKatakanaSelector: Int { 2 }

public var kHistoricalLigaturesOffSelector: Int { 21 }

public var kHistoricalLigaturesOnSelector: Int { 20 }

public var kHojoCharactersSelector: Int { 12 }

public var kHyphenToEnDashOffSelector: Int { 3 }

public var kHyphenToEnDashOnSelector: Int { 2 }

public var kHyphenToMinusOffSelector: Int { 1 }

public var kHyphenToMinusOnSelector: Int { 0 }

public var kHyphensToEmDashOffSelector: Int { 1 }

public var kHyphensToEmDashOnSelector: Int { 0 }

public var kIdeographicAltFiveSelector: Int { 5 }

public var kIdeographicAltFourSelector: Int { 4 }

public var kIdeographicAltOneSelector: Int { 1 }

public var kIdeographicAltThreeSelector: Int { 3 }

public var kIdeographicAltTwoSelector: Int { 2 }

public var kIdeographicAlternativesType: Int { 30 }

public var kIdeographicSpacingType: Int { 26 }

public var kIlluminatedCapsSelector: Int { 3 }

public var kInequalityLigaturesOffSelector: Int { 7 }

public var kInequalityLigaturesOnSelector: Int { 6 }

public var kInferiorsSelector: Int { 2 }

public var kInitialCapsAndSmallCapsSelector: Int { 5 }

public var kInitialCapsSelector: Int { 4 }

public var kInternationalSymbolsSelector: Int { 5 }

public var kInvertedBoxAnnotationSelector: Int { 9 }

public var kInvertedCircleAnnotationSelector: Int { 4 }

public var kInvertedRoundedBoxAnnotationSelector: Int { 10 }

public var kItalicCJKRomanType: Int { 32 }

public var kJIS1978CharactersSelector: Int { 2 }

public var kJIS1983CharactersSelector: Int { 3 }

public var kJIS1990CharactersSelector: Int { 4 }

public var kJIS2004CharactersSelector: Int { 11 }

public var kJUSTCurrentVersion: Int { 65536 }

public var kJUSTKashidaPriority: Int { 0 }

public var kJUSTLetterPriority: Int { 2 }

public var kJUSTNullPriority: Int { 3 }

public var kJUSTOverrideLimits: Int { 16384 }

public var kJUSTOverridePriority: Int { 32768 }

public var kJUSTOverrideUnlimited: Int { 8192 }

public var kJUSTPriorityCount: Int { 4 }

public var kJUSTPriorityMask: Int { 3 }

public var kJUSTSpacePriority: Int { 1 }

public var kJUSTStandardFormat: Int { 0 }

public var kJUSTTag: Int { 1786082164 }

public var kJUSTUnlimited: Int { 4096 }

public var kJUSTnoGlyphcode: Int { 65535 }

public var kJUSTpcConditionalAddAction: Int { 2 }

public var kJUSTpcDecompositionAction: Int { 0 }

public var kJUSTpcDuctilityAction: Int { 4 }

public var kJUSTpcGlyphRepeatAddAction: Int { 5 }

public var kJUSTpcGlyphStretchAction: Int { 3 }

public var kJUSTpcUnconditionalAddAction: Int { 1 }

public var kKERNCrossStream: Int { 16384 }

public var kKERNCrossStreamResetNote: Int { 2 }

public var kKERNCurrentVersion: Int { 65536 }

public var kKERNFormatMask: Int { 255 }

public var kKERNIndexArray: Int { 3 }

public var kKERNLineEndKerning: Int { 2 }

public var kKERNLineStart: Int { 1 }

public var kKERNNoCrossKerning: Int { 4 }

public var kKERNNoStakeNote: Int { 1 }

public var kKERNNotApplied: Int { 1 }

public var kKERNNotesRequested: Int { 8 }

public var kKERNOrderedList: Int { 0 }

public var kKERNResetCrossStream: Int { 32768 }

public var kKERNSimpleArray: Int { 2 }

public var kKERNStateTable: Int { 1 }

public var kKERNTag: Int { 1801810542 }

public var kKERNUnusedBits: Int { 7936 }

public var kKERNVariation: Int { 8192 }

public var kKERNVertical: Int { 32768 }

public var kKERXActionOffsetMask: UInt32 { 16777215 }

public var kKERXActionTypeAnchorPoints: UInt32 { 1073741824 }

public var kKERXActionTypeControlPoints: UInt32 { 0 }

public var kKERXActionTypeCoordinates: UInt32 { 2147483648 }

public var kKERXActionTypeMask: UInt32 { 3221225472 }

public var kKERXControlPoint: Int { 4 }

public var kKERXCrossStream: Int { 1073741824 }

public var kKERXCrossStreamResetNote: Int { 2 }

public var kKERXCurrentVersion: Int { 131072 }

public var kKERXDescending: Int { 268435456 }

public var kKERXFormatMask: Int { 255 }

public var kKERXIndexArray: Int { 6 }

public var kKERXLineEndKerning: Int { 2 }

public var kKERXLineStart: Int { 1 }

public var kKERXNoCrossKerning: Int { 4 }

public var kKERXNoStakeNote: Int { 1 }

public var kKERXNotApplied: Int { 1 }

public var kKERXNotesRequested: Int { 8 }

public var kKERXOrderedList: Int { 0 }

public var kKERXResetCrossStream: Int { 32768 }

public var kKERXSimpleArray: Int { 2 }

public var kKERXStateTable: Int { 1 }

public var kKERXTag: Int { 1801810552 }

public var kKERXUnusedBits: Int { 268435200 }

public var kKERXUnusedFlags: UInt32 { 1056964608 }

public var kKERXValuesAreLong: Int { 1 }

public var kKERXVariation: Int { 536870912 }

public var kKERXVertical: Int { -2147483648 }

public var kKanaSpacingType: Int { 25 }

public var kKanaToRomanizationSelector: Int { 4 }

public var kKatakanaToHiraganaSelector: Int { 3 }

public var kLCARCtlPointFormat: Int { 1 }

public var kLCARCurrentVersion: Int { 65536 }

public var kLCARLinearFormat: Int { 0 }

public var kLCARTag: Int { 1818452338 }

public var kLTAGCurrentVersion: Int { 1 }

public var kLanguageTagType: Int { 39 }

public var kLastFeatureType: Int { -1 }

public var kLetterCaseType: Int { 3 }

public var kLigaturesType: Int { 1 }

public var kLineFinalSwashesOffSelector: Int { 7 }

public var kLineFinalSwashesOnSelector: Int { 6 }

public var kLineInitialSwashesOffSelector: Int { 5 }

public var kLineInitialSwashesOnSelector: Int { 4 }

public var kLinguisticRearrangementOffSelector: Int { 1 }

public var kLinguisticRearrangementOnSelector: Int { 0 }

public var kLinguisticRearrangementType: Int { 5 }

public var kLogosOffSelector: Int { 7 }

public var kLogosOnSelector: Int { 6 }

public var kLowerCaseNumbersSelector: Int { 0 }

public var kLowerCasePetiteCapsSelector: Int { 2 }

public var kLowerCaseSmallCapsSelector: Int { 1 }

public var kLowerCaseType: Int { 37 }

public var kMORTContextualType: Int { 1 }

public var kMORTCoverDescending: Int { 16384 }

public var kMORTCoverIgnoreVertical: Int { 8192 }

public var kMORTCoverTypeMask: Int { 15 }

public var kMORTCoverVertical: Int { 32768 }

public var kMORTCurrInsertBefore: Int { 2048 }

public var kMORTCurrInsertCountMask: Int { 992 }

public var kMORTCurrInsertCountShift: Int { 5 }

public var kMORTCurrInsertKashidaLike: Int { 8192 }

public var kMORTCurrJustTableCountMask: Int { 127 }

public var kMORTCurrJustTableCountShift: Int { 0 }

public var kMORTCurrentVersion: Int { 65536 }

public var kMORTDoInsertionsBefore: Int { 128 }

public var kMORTInsertionType: Int { 5 }

public var kMORTInsertionsCountMask: Int { 63 }

public var kMORTIsSplitVowelPiece: Int { 64 }

public var kMORTLigFormOffsetMask: Int { 1073741823 }

public var kMORTLigFormOffsetShift: Int { 2 }

public var kMORTLigLastAction: Int { -2147483648 }

public var kMORTLigStoreLigature: Int { 1073741824 }

public var kMORTLigatureType: Int { 2 }

public var kMORTMarkInsertBefore: Int { 1024 }

public var kMORTMarkInsertCountMask: Int { 31 }

public var kMORTMarkInsertCountShift: Int { 0 }

public var kMORTMarkInsertKashidaLike: Int { 4096 }

public var kMORTMarkJustTableCountMask: Int { 16256 }

public var kMORTMarkJustTableCountShift: Int { 7 }

public var kMORTRearrangementType: Int { 0 }

public var kMORTSwashType: Int { 4 }

public var kMORTTag: Int { 1836020340 }

public var kMORTraCDx: Int { 6 }

public var kMORTraCDxA: Int { 8 }

public var kMORTraCDxAB: Int { 12 }

public var kMORTraCDxBA: Int { 13 }

public var kMORTraDCx: Int { 7 }

public var kMORTraDCxA: Int { 9 }

public var kMORTraDCxAB: Int { 14 }

public var kMORTraDCxBA: Int { 15 }

public var kMORTraDx: Int { 2 }

public var kMORTraDxA: Int { 3 }

public var kMORTraDxAB: Int { 10 }

public var kMORTraDxBA: Int { 11 }

public var kMORTraNoAction: Int { 0 }

public var kMORTraxA: Int { 1 }

public var kMORTraxAB: Int { 4 }

public var kMORTraxBA: Int { 5 }

public var kMORXCoverDescending: Int { 1073741824 }

public var kMORXCoverIgnoreVertical: Int { 536870912 }

public var kMORXCoverLogicalOrder: Int { 268435456 }

public var kMORXCoverTypeMask: Int { 255 }

public var kMORXCoverVertical: Int { -2147483648 }

public var kMORXCurrentVersion: Int { 131072 }

public var kMORXTag: Int { 1836020344 }

public var kMathSymbolsSelector: Int { 6 }

public var kMathematicalExtrasType: Int { 15 }

public var kMathematicalGreekOffSelector: Int { 11 }

public var kMathematicalGreekOnSelector: Int { 10 }

public var kMonospacedNumbersSelector: Int { 0 }

public var kMonospacedTextSelector: Int { 1 }

public var kNLCCharactersSelector: Int { 13 }

public var kNoAlternatesSelector: Int { 0 }

public var kNoAnnotationSelector: Int { 0 }

public var kNoCJKItalicRomanSelector: Int { 0 }

public var kNoCJKSymbolAlternativesSelector: Int { 0 }

public var kNoFractionsSelector: Int { 0 }

public var kNoIdeographicAlternativesSelector: Int { 0 }

public var kNoOrnamentsSelector: Int { 0 }

public var kNoRubyKanaSelector: Int { 0 }

public var kNoStyleOptionsSelector: Int { 0 }

public var kNoStylisticAlternatesSelector: Int { 0 }

public var kNoTransliterationSelector: Int { 0 }

public var kNonFinalSwashesOffSelector: Int { 9 }

public var kNonFinalSwashesOnSelector: Int { 8 }

public var kNormalPositionSelector: Int { 0 }

public var kNumberCaseType: Int { 21 }

public var kNumberSpacingType: Int { 6 }

public var kOPBDControlPointFormat: Int { 1 }

public var kOPBDCurrentVersion: Int { 65536 }

public var kOPBDDistanceFormat: Int { 0 }

public var kOPBDTag: Int { 1869636196 }

public var kOrdinalsSelector: Int { 3 }

public var kOrnamentSetsType: Int { 16 }

public var kOverlappingCharactersType: Int { 13 }

public var kPROPALDirectionClass: Int { 2 }

public var kPROPANDirectionClass: Int { 6 }

public var kPROPBNDirectionClass: Int { 19 }

public var kPROPCSDirectionClass: Int { 7 }

public var kPROPCanHangLTMask: Int { 16384 }

public var kPROPCanHangRBMask: Int { 8192 }

public var kPROPCurrentVersion: Int { 196608 }

public var kPROPDirectionMask: Int { 31 }

public var kPROPENDirectionClass: Int { 3 }

public var kPROPESDirectionClass: Int { 4 }

public var kPROPETDirectionClass: Int { 5 }

public var kPROPIsFloaterMask: Int { 32768 }

public var kPROPLDirectionClass: Int { 0 }

public var kPROPLREDirectionClass: Int { 13 }

public var kPROPLRODirectionClass: Int { 14 }

public var kPROPNSMDirectionClass: Int { 18 }

public var kPROPNumDirectionClasses: Int { 20 }

public var kPROPONDirectionClass: Int { 11 }

public var kPROPPDFDirectionClass: Int { 17 }

public var kPROPPSDirectionClass: Int { 8 }

public var kPROPPairOffsetMask: Int { 3840 }

public var kPROPPairOffsetShift: Int { 8 }

public var kPROPPairOffsetSign: Int { 7 }

public var kPROPRDirectionClass: Int { 1 }

public var kPROPRLEDirectionClass: Int { 15 }

public var kPROPRLODirectionClass: Int { 16 }

public var kPROPRightConnectMask: Int { 128 }

public var kPROPSDirectionClass: Int { 9 }

public var kPROPSENDirectionClass: Int { 12 }

public var kPROPTag: Int { 1886547824 }

public var kPROPUseRLPairMask: Int { 4096 }

public var kPROPWSDirectionClass: Int { 10 }

public var kPROPZeroReserved: Int { 96 }

public var kParenthesisAnnotationSelector: Int { 5 }

public var kPartiallyConnectedSelector: Int { 1 }

public var kPeriodAnnotationSelector: Int { 6 }

public var kPeriodsToEllipsisOffSelector: Int { 11 }

public var kPeriodsToEllipsisOnSelector: Int { 10 }

public var kPiCharactersSelector: Int { 2 }

public var kPreventOverlapOffSelector: Int { 1 }

public var kPreventOverlapOnSelector: Int { 0 }

public var kProportionalCJKRomanSelector: Int { 1 }

public var kProportionalIdeographsSelector: Int { 1 }

public var kProportionalKanaSelector: Int { 1 }

public var kProportionalNumbersSelector: Int { 1 }

public var kProportionalTextSelector: Int { 0 }

public var kQuarterWidthNumbersSelector: Int { 3 }

public var kQuarterWidthTextSelector: Int { 4 }

public var kRareLigaturesOffSelector: Int { 5 }

public var kRareLigaturesOnSelector: Int { 4 }

public var kRebusPicturesOffSelector: Int { 9 }

public var kRebusPicturesOnSelector: Int { 8 }

public var kRequiredLigaturesOffSelector: Int { 1 }

public var kRequiredLigaturesOnSelector: Int { 0 }

public var kRomanNumeralAnnotationSelector: Int { 7 }

public var kRomanizationToHiraganaSelector: Int { 5 }

public var kRomanizationToKatakanaSelector: Int { 6 }

public var kRoundedBoxAnnotationSelector: Int { 2 }

public var kRubyKanaOffSelector: Int { 3 }

public var kRubyKanaOnSelector: Int { 2 }

public var kRubyKanaSelector: Int { 1 }

public var kRubyKanaType: Int { 28 }

public var kSFNTLookupSegmentArray: Int { 4 }

public var kSFNTLookupSegmentSingle: Int { 2 }

public var kSFNTLookupSimpleArray: Int { 0 }

public var kSFNTLookupSingleTable: Int { 6 }

public var kSFNTLookupTrimmedArray: Int { 8 }

public var kSFNTLookupVector: Int { 10 }

public var kSTClassDeletedGlyph: Int { 2 }

public var kSTClassEndOfLine: Int { 3 }

public var kSTClassEndOfText: Int { 0 }

public var kSTClassOutOfBounds: Int { 1 }

public var kSTKCrossStreamReset: Int { 8192 }

public var kSTLigActionMask: Int { 16383 }

public var kSTMarkEnd: Int { 8192 }

public var kSTNoAdvance: Int { 16384 }

public var kSTRearrVerbMask: Int { 15 }

public var kSTSetMark: Int { 32768 }

public var kSTXHasLigAction: Int { 8192 }

public var kScientificInferiorsSelector: Int { 4 }

public var kShowDiacriticsSelector: Int { 0 }

public var kSimplifiedCharactersSelector: Int { 1 }

public var kSlashToDivideOffSelector: Int { 5 }

public var kSlashToDivideOnSelector: Int { 4 }

public var kSlashedZeroOffSelector: Int { 5 }

public var kSlashedZeroOnSelector: Int { 4 }

public var kSmallCapsSelector: Int { 3 }

public var kSmartQuotesOffSelector: Int { 9 }

public var kSmartQuotesOnSelector: Int { 8 }

public var kSmartSwashType: Int { 8 }

public var kSquaredLigaturesOffSelector: Int { 13 }

public var kSquaredLigaturesOnSelector: Int { 12 }

public var kStyleOptionsType: Int { 19 }

public var kStylisticAltEightOffSelector: Int { 17 }

public var kStylisticAltEightOnSelector: Int { 16 }

public var kStylisticAltEighteenOffSelector: Int { 37 }

public var kStylisticAltEighteenOnSelector: Int { 36 }

public var kStylisticAltElevenOffSelector: Int { 23 }

public var kStylisticAltElevenOnSelector: Int { 22 }

public var kStylisticAltFifteenOffSelector: Int { 31 }

public var kStylisticAltFifteenOnSelector: Int { 30 }

public var kStylisticAltFiveOffSelector: Int { 11 }

public var kStylisticAltFiveOnSelector: Int { 10 }

public var kStylisticAltFourOffSelector: Int { 9 }

public var kStylisticAltFourOnSelector: Int { 8 }

public var kStylisticAltFourteenOffSelector: Int { 29 }

public var kStylisticAltFourteenOnSelector: Int { 28 }

public var kStylisticAltNineOffSelector: Int { 19 }

public var kStylisticAltNineOnSelector: Int { 18 }

public var kStylisticAltNineteenOffSelector: Int { 39 }

public var kStylisticAltNineteenOnSelector: Int { 38 }

public var kStylisticAltOneOffSelector: Int { 3 }

public var kStylisticAltOneOnSelector: Int { 2 }

public var kStylisticAltSevenOffSelector: Int { 15 }

public var kStylisticAltSevenOnSelector: Int { 14 }

public var kStylisticAltSeventeenOffSelector: Int { 35 }

public var kStylisticAltSeventeenOnSelector: Int { 34 }

public var kStylisticAltSixOffSelector: Int { 13 }

public var kStylisticAltSixOnSelector: Int { 12 }

public var kStylisticAltSixteenOffSelector: Int { 33 }

public var kStylisticAltSixteenOnSelector: Int { 32 }

public var kStylisticAltTenOffSelector: Int { 21 }

public var kStylisticAltTenOnSelector: Int { 20 }

public var kStylisticAltThirteenOffSelector: Int { 27 }

public var kStylisticAltThirteenOnSelector: Int { 26 }

public var kStylisticAltThreeOffSelector: Int { 7 }

public var kStylisticAltThreeOnSelector: Int { 6 }

public var kStylisticAltTwelveOffSelector: Int { 25 }

public var kStylisticAltTwelveOnSelector: Int { 24 }

public var kStylisticAltTwentyOffSelector: Int { 41 }

public var kStylisticAltTwentyOnSelector: Int { 40 }

public var kStylisticAltTwoOffSelector: Int { 5 }

public var kStylisticAltTwoOnSelector: Int { 4 }

public var kStylisticAlternativesType: Int { 35 }

public var kSubstituteVerticalFormsOffSelector: Int { 1 }

public var kSubstituteVerticalFormsOnSelector: Int { 0 }

public var kSuperiorsSelector: Int { 1 }

public var kSwashAlternatesOffSelector: Int { 3 }

public var kSwashAlternatesOnSelector: Int { 2 }

public var kSymbolLigaturesOffSelector: Int { 17 }

public var kSymbolLigaturesOnSelector: Int { 16 }

public var kTRAKCurrentVersion: Int { 65536 }

public var kTRAKTag: Int { 1953653099 }

public var kTRAKUniformFormat: Int { 0 }

public var kTallCapsSelector: Int { 5 }

public var kTextSpacingType: Int { 22 }

public var kThirdWidthNumbersSelector: Int { 2 }

public var kThirdWidthTextSelector: Int { 3 }

public var kTitlingCapsSelector: Int { 4 }

public var kTraditionalAltFiveSelector: Int { 9 }

public var kTraditionalAltFourSelector: Int { 8 }

public var kTraditionalAltOneSelector: Int { 5 }

public var kTraditionalAltThreeSelector: Int { 7 }

public var kTraditionalAltTwoSelector: Int { 6 }

public var kTraditionalCharactersSelector: Int { 0 }

public var kTraditionalNamesCharactersSelector: Int { 14 }

public var kTranscodingCompositionOffSelector: Int { 5 }

public var kTranscodingCompositionOnSelector: Int { 4 }

public var kTransliterationType: Int { 23 }

public var kTypographicExtrasType: Int { 14 }

public var kUnconnectedSelector: Int { 0 }

public var kUnicodeDecompositionType: Int { 27 }

public var kUpperAndLowerCaseSelector: Int { 0 }

public var kUpperCaseNumbersSelector: Int { 1 }

public var kUpperCasePetiteCapsSelector: Int { 2 }

public var kUpperCaseSmallCapsSelector: Int { 1 }

public var kUpperCaseType: Int { 38 }

public var kVerticalFractionsSelector: Int { 1 }

public var kVerticalPositionType: Int { 10 }

public var kVerticalSubstitutionType: Int { 4 }

public var kWordFinalSwashesOffSelector: Int { 3 }

public var kWordFinalSwashesOnSelector: Int { 2 }

public var kWordInitialSwashesOffSelector: Int { 1 }

public var kWordInitialSwashesOnSelector: Int { 0 }

public var nameFontTableTag: Int { 1851878757 }

public var nonGlyphID: Int { 65535 }

public var os2FontTableTag: Int { 1330851634 }

public struct sfntCMapEncoding: Sendable {
    public var platformID: UInt16
    public var scriptID: UInt16
    public var offset: UInt32
    public init() {
        platformID = 0
        scriptID = 0
        offset = 0
    }
    public init(platformID: UInt16, scriptID: UInt16, offset: UInt32) {
        self.platformID = platformID
        self.scriptID = scriptID
        self.offset = offset
    }
}

public struct sfntCMapExtendedSubHeader: Sendable {
    public var format: UInt16
    public var reserved: UInt16
    public var length: UInt32
    public var language: UInt32
    public init() {
        format = 0
        reserved = 0
        length = 0
        language = 0
    }
    public init(format: UInt16, reserved: UInt16, length: UInt32, language: UInt32) {
        self.format = format
        self.reserved = reserved
        self.length = length
        self.language = language
    }
}

public struct sfntCMapHeader: Sendable {
    public var version: UInt16
    public var numTables: UInt16
    public var encoding: sfntCMapEncoding
    public init() {
        version = 0
        numTables = 0
        encoding = sfntCMapEncoding()
    }
    public init(version: UInt16, numTables: UInt16, encoding: sfntCMapEncoding) {
        self.version = version
        self.numTables = numTables
        self.encoding = encoding
    }
}

public struct sfntCMapSubHeader: Sendable {
    public var format: UInt16
    public var length: UInt16
    public var languageID: UInt16
    public init() {
        format = 0
        length = 0
        languageID = 0
    }
    public init(format: UInt16, length: UInt16, languageID: UInt16) {
        self.format = format
        self.length = length
        self.languageID = languageID
    }
}

public struct sfntDescriptorHeader: Sendable {
    public var version: Fixed
    public var descriptorCount: Int32
    public var descriptor: sfntFontDescriptor
    public init() {
        version = 0
        descriptorCount = 0
        descriptor = sfntFontDescriptor()
    }
    public init(version: Fixed, descriptorCount: Int32, descriptor: sfntFontDescriptor) {
        self.version = version
        self.descriptorCount = descriptorCount
        self.descriptor = descriptor
    }
}

public struct sfntDirectory: Sendable {
    public var format: FourCharCode
    public var numOffsets: UInt16
    public var searchRange: UInt16
    public var entrySelector: UInt16
    public var rangeShift: UInt16
    public var table: sfntDirectoryEntry
    public init() {
        format = 0
        numOffsets = 0
        searchRange = 0
        entrySelector = 0
        rangeShift = 0
        table = sfntDirectoryEntry()
    }
    public init(format: FourCharCode, numOffsets: UInt16, searchRange: UInt16, entrySelector: UInt16, rangeShift: UInt16, table: sfntDirectoryEntry) {
        self.format = format
        self.numOffsets = numOffsets
        self.searchRange = searchRange
        self.entrySelector = entrySelector
        self.rangeShift = rangeShift
        self.table = table
    }
}

public struct sfntDirectoryEntry: Sendable {
    public var tableTag: FourCharCode
    public var checkSum: UInt32
    public var offset: UInt32
    public var length: UInt32
    public init() {
        tableTag = 0
        checkSum = 0
        offset = 0
        length = 0
    }
    public init(tableTag: FourCharCode, checkSum: UInt32, offset: UInt32, length: UInt32) {
        self.tableTag = tableTag
        self.checkSum = checkSum
        self.offset = offset
        self.length = length
    }
}

public struct sfntFeatureHeader: Sendable {
    public var version: Int32
    public var featureNameCount: UInt16
    public var featureSetCount: UInt16
    public var reserved: Int32
    public var names: sfntFeatureName
    public var settings: sfntFontFeatureSetting
    public var runs: sfntFontRunFeature
    public init() {
        version = 0
        featureNameCount = 0
        featureSetCount = 0
        reserved = 0
        names = sfntFeatureName()
        settings = sfntFontFeatureSetting()
        runs = sfntFontRunFeature()
    }
    public init(version: Int32, featureNameCount: UInt16, featureSetCount: UInt16, reserved: Int32, names: sfntFeatureName, settings: sfntFontFeatureSetting, runs: sfntFontRunFeature) {
        self.version = version
        self.featureNameCount = featureNameCount
        self.featureSetCount = featureSetCount
        self.reserved = reserved
        self.names = names
        self.settings = settings
        self.runs = runs
    }
}

public struct sfntFeatureName: Sendable {
    public var featureType: UInt16
    public var settingCount: UInt16
    public var offsetToSettings: Int32
    public var featureFlags: UInt16
    public var nameID: Int16
    public init() {
        featureType = 0
        settingCount = 0
        offsetToSettings = 0
        featureFlags = 0
        nameID = 0
    }
    public init(featureType: UInt16, settingCount: UInt16, offsetToSettings: Int32, featureFlags: UInt16, nameID: Int16) {
        self.featureType = featureType
        self.settingCount = settingCount
        self.offsetToSettings = offsetToSettings
        self.featureFlags = featureFlags
        self.nameID = nameID
    }
}

public struct sfntFontDescriptor: Sendable {
    public var name: FourCharCode
    public var value: Fixed
    public init() {
        name = 0
        value = 0
    }
    public init(name: FourCharCode, value: Fixed) {
        self.name = name
        self.value = value
    }
}

public struct sfntFontFeatureSetting: Sendable {
    public var setting: UInt16
    public var nameID: Int16
    public init() {
        setting = 0
        nameID = 0
    }
    public init(setting: UInt16, nameID: Int16) {
        self.setting = setting
        self.nameID = nameID
    }
}

public struct sfntFontRunFeature: Sendable {
    public var featureType: UInt16
    public var setting: UInt16
    public init() {
        featureType = 0
        setting = 0
    }
    public init(featureType: UInt16, setting: UInt16) {
        self.featureType = featureType
        self.setting = setting
    }
}

public struct sfntInstance: Sendable {
    public var nameID: Int16
    public var flags: Int16
    public var coord: Fixed
    public init() {
        nameID = 0
        flags = 0
        coord = 0
    }
    public init(nameID: Int16, flags: Int16, coord: Fixed) {
        self.nameID = nameID
        self.flags = flags
        self.coord = coord
    }
}

public struct sfntNameHeader: Sendable {
    public var format: UInt16
    public var count: UInt16
    public var stringOffset: UInt16
    public var rec: sfntNameRecord
    public init() {
        format = 0
        count = 0
        stringOffset = 0
        rec = sfntNameRecord()
    }
    public init(format: UInt16, count: UInt16, stringOffset: UInt16, rec: sfntNameRecord) {
        self.format = format
        self.count = count
        self.stringOffset = stringOffset
        self.rec = rec
    }
}

public struct sfntNameRecord: Sendable {
    public var platformID: UInt16
    public var scriptID: UInt16
    public var languageID: UInt16
    public var nameID: UInt16
    public var length: UInt16
    public var offset: UInt16
    public init() {
        platformID = 0
        scriptID = 0
        languageID = 0
        nameID = 0
        length = 0
        offset = 0
    }
    public init(platformID: UInt16, scriptID: UInt16, languageID: UInt16, nameID: UInt16, length: UInt16, offset: UInt16) {
        self.platformID = platformID
        self.scriptID = scriptID
        self.languageID = languageID
        self.nameID = nameID
        self.length = length
        self.offset = offset
    }
}

public struct sfntVariationAxis: Sendable {
    public var axisTag: FourCharCode
    public var minValue: Fixed
    public var defaultValue: Fixed
    public var maxValue: Fixed
    public var flags: Int16
    public var nameID: Int16
    public init() {
        axisTag = 0
        minValue = 0
        defaultValue = 0
        maxValue = 0
        flags = 0
        nameID = 0
    }
    public init(axisTag: FourCharCode, minValue: Fixed, defaultValue: Fixed, maxValue: Fixed, flags: Int16, nameID: Int16) {
        self.axisTag = axisTag
        self.minValue = minValue
        self.defaultValue = defaultValue
        self.maxValue = maxValue
        self.flags = flags
        self.nameID = nameID
    }
}

public struct sfntVariationHeader: Sendable {
    public var version: Fixed
    public var offsetToData: UInt16
    public var countSizePairs: UInt16
    public var axisCount: UInt16
    public var axisSize: UInt16
    public var instanceCount: UInt16
    public var instanceSize: UInt16
    public var axis: sfntVariationAxis
    public var instance: sfntInstance
    public init() {
        version = 0
        offsetToData = 0
        countSizePairs = 0
        axisCount = 0
        axisSize = 0
        instanceCount = 0
        instanceSize = 0
        axis = sfntVariationAxis()
        instance = sfntInstance()
    }
    public init(version: Fixed, offsetToData: UInt16, countSizePairs: UInt16, axisCount: UInt16, axisSize: UInt16, instanceCount: UInt16, instanceSize: UInt16, axis: sfntVariationAxis, instance: sfntInstance) {
        self.version = version
        self.offsetToData = offsetToData
        self.countSizePairs = countSizePairs
        self.axisCount = axisCount
        self.axisSize = axisSize
        self.instanceCount = instanceCount
        self.instanceSize = instanceSize
        self.axis = axis
        self.instance = instance
    }
}

public var sizeof_sfntCMapEncoding: Int { 8 }

public var sizeof_sfntCMapExtendedSubHeader: Int { 12 }

public var sizeof_sfntCMapHeader: Int { 4 }

public var sizeof_sfntCMapSubHeader: Int { 6 }

public var sizeof_sfntDescriptorHeader: Int { 8 }

public var sizeof_sfntDirectory: Int { 12 }

public var sizeof_sfntInstance: Int { 4 }

public var sizeof_sfntNameHeader: Int { 6 }

public var sizeof_sfntNameRecord: Int { 12 }

public var sizeof_sfntVariationAxis: Int { 20 }

public var sizeof_sfntVariationHeader: Int { 16 }

public var variationFontTableTag: Int { 1719034226 }
