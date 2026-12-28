import CoreText
import Testing

/// SFNT records are constructed when decoding binary font tables. A marker in each argument
/// distinguishes swapped fields, including nested lookup records and the alternatives of a union.
@Suite struct SFNTRecordTests {
    private func marked<T, N: FixedWidthInteger>(_ record: T, _ field: WritableKeyPath<T, N>, _ number: Int) -> T {
        var value = record
        value[keyPath: field] = N(number)
        return value
    }

    private func markers(_ value: Any) -> [Int] {
        if let number = value as? any BinaryInteger { return Int(number) == 0 ? [] : [Int(number)] }
        return Mirror(reflecting: value).children.flatMap { markers($0.value) }
    }

    private func verify<T>(_ empty: T, _ record: T, only field: String? = nil, at location: SourceLocation = #_sourceLocation) {
        #expect(markers(empty).isEmpty, "\(T.self) defaults", sourceLocation: location)
        for (offset, child) in Mirror(reflecting: record).children.enumerated() {
            let expected = field == nil || field == child.label ? [offset + 1] : []
            #expect(markers(child.value) == expected, "\(T.self).\(child.label ?? "?")", sourceLocation: location)
        }
    }

    @Test func alignment() {
        verify(ALMXGlyphEntry(), .init(
            GlyphIndexOffset: 1,
            HorizontalAdvance: 2,
            XOffsetToHOrigin: 3,
            VerticalAdvance: 4,
            YOffsetToVOrigin: 5))
        verify(ALMXHeader(), .init(
            Version: 1,
            Flags: 2,
            NMasters: 3,
            FirstGlyph: 4,
            LastGlyph: 5,
            lookup: marked(.init(), \.format, 6)))
        verify(AnchorPoint(), .init(x: 1, y: 2))
        verify(AnchorPointTable(), .init(nPoints: 1, points: marked(.init(), \.x, 2)))
        verify(AnkrTable(), .init(version: 1, flags: 2, lookupTableOffset: 3, anchorPointTableOffset: 4))
    }

    @Test func baselines() {
        var points = BslnFormat0Part().deltas
        points.0 = 1
        var modifiedPoints = points
        modifiedPoints.0 = 2
        verify(BslnFormat0Part(), .init(deltas: points))
        verify(BslnFormat1Part(), .init(deltas: points, mappingData: marked(.init(), \.format, 2)))
        verify(BslnFormat2Part(), .init(stdGlyph: 1, ctlPoints: modifiedPoints))
        verify(BslnFormat3Part(), .init(stdGlyph: 1, ctlPoints: modifiedPoints, mappingData: marked(.init(), \.format, 3)))
        verify(BslnFormatUnion(), .init(fmt0Part: marked(.init(), \.deltas.0, 1)), only: "fmt0Part")
        verify(BslnFormatUnion(), .init(fmt1Part: marked(.init(), \.deltas.0, 2)), only: "fmt1Part")
        verify(BslnFormatUnion(), .init(fmt2Part: marked(.init(), \.stdGlyph, 3)), only: "fmt2Part")
        verify(BslnFormatUnion(), .init(fmt3Part: marked(.init(), \.stdGlyph, 4)), only: "fmt3Part")
        verify(BslnTable(), .init(version: 1, format: 2, defaultBaseline: 3, parts: marked(.init(), \.fmt0Part.deltas.0, 4)))
    }

    @Test func miscellaneous() {
        verify(FontVariation(), .init(name: 1, value: 2))
        verify(LcarCaretClassEntry(), .init(count: 1, partials: 2))
        verify(LcarCaretTable(), .init(version: 1, format: 2, lookup: marked(.init(), \.format, 3)))
        verify(LtagStringRange(), .init(offset: 1, length: 2))
        verify(LtagTable(), .init(version: 1, flags: 2, numTags: 3, tagRange: marked(.init(), \.offset, 4)))
        verify(OpbdSideValues(), .init(leftSideShift: 1, topSideShift: 2, rightSideShift: 3, bottomSideShift: 4))
        verify(OpbdTable(), .init(version: 1, format: 2, lookupTable: marked(.init(), \.format, 3)))
        verify(PropLookupSegment(), .init(lastGlyph: 1, firstGlyph: 2, value: 3))
        verify(PropLookupSingle(), .init(glyph: 1, props: 2))
        verify(PropTable(), .init(version: 1, format: 2, defaultProps: 3, lookup: marked(.init(), \.format, 4)))
        verify(ROTAGlyphEntry(), .init(GlyphIndexOffset: 1, HBaselineOffset: 2, VBaselineOffset: 3))
        verify(ROTAHeader(), .init(
            Version: 1,
            Flags: 2,
            NMasters: 3,
            FirstGlyph: 4,
            LastGlyph: 5,
            lookup: marked(.init(), \.format, 6)))
        verify(TrakTable(), .init(version: 1, format: 2, horizOffset: 3, vertOffset: 4))
        verify(TrakTableData(), .init(nTracks: 1, nSizes: 2, sizeTableOffset: 3, trakTable: marked(.init(), \.track, 4)))
        verify(TrakTableEntry(), .init(track: 1, nameTableIndex: 2, sizesOffset: 3))
    }

    @Test func justification() {
        verify(JustDirectionTable(), .init(
            justClass: 1,
            widthDeltaClusters: 2,
            postcomp: 3,
            lookup: marked(.init(), \.format, 4)))
        verify(JustPCAction(), .init(actionCount: 1, actions: marked(.init(), \.theClass, 2)))
        verify(JustPCActionSubrecord(), .init(theClass: 1, theType: 2, length: 3, data: 4))
        verify(JustPCConditionalAddAction(), .init(substThreshold: 1, addGlyph: 2, substGlyph: 3))
        verify(JustPCDecompositionAction(), .init(lowerLimit: 1, upperLimit: 2, order: 3, count: 4, glyphs: 5))
        verify(JustPCDuctilityAction(), .init(ductilityAxis: 1, minimumLimit: 2, noStretchValue: 3, maximumLimit: 4))
        verify(JustPCGlyphRepeatAddAction(), .init(flags: 1, glyph: 2))
        verify(JustPostcompTable(), .init(lookupTable: marked(.init(), \.format, 1)))
        verify(JustTable(), .init(version: 1, format: 2, horizHeaderOffset: 3, vertHeaderOffset: 4))
        verify(JustWidthDeltaEntry(), .init(
            justClass: 1,
            beforeGrowLimit: 2,
            beforeShrinkLimit: 3,
            afterGrowLimit: 4,
            afterShrinkLimit: 5,
            growFlags: 6,
            shrinkFlags: 7))
        verify(JustWidthDeltaGroup(), .init(count: 1, entries: marked(.init(), \.justClass, 2)))
    }

    @Test func kerning() {
        verify(KernFormatSpecificHeader(), .init(orderedList: marked(.init(), \.nPairs, 1)), only: "orderedList")
        verify(KernFormatSpecificHeader(), .init(stateTable: marked(.init(), \.header.filler, 2)), only: "stateTable")
        verify(KernFormatSpecificHeader(), .init(simpleArray: marked(.init(), \.rowWidth, 3)), only: "simpleArray")
        verify(KernFormatSpecificHeader(), .init(indexArray: marked(.init(), \.glyphCount, 4)), only: "indexArray")
        verify(KernIndexArrayHeader(), .init(
            glyphCount: 1,
            kernValueCount: 2,
            leftClassCount: 3,
            rightClassCount: 4,
            flags: 5,
            kernValue: 6,
            leftClass: 7,
            rightClass: 8,
            kernIndex: 9))
        verify(KernKerningPair(), .init(left: 1, right: 2))
        verify(KernOffsetTable(), .init(firstGlyph: 1, nGlyphs: 2, offsetTable: 3))
        verify(KernOrderedListEntry(), .init(pair: marked(.init(), \.left, 1), value: 2))
        verify(KernOrderedListHeader(), .init(nPairs: 1, searchRange: 2, entrySelector: 3, rangeShift: 4, table: 5))
        verify(KernSimpleArrayHeader(), .init(rowWidth: 1, leftOffsetTable: 2, rightOffsetTable: 3, theArray: 4, firstTable: 5))
        verify(KernStateEntry(), .init(newState: 1, flags: 2))
        verify(KernStateHeader(), .init(header: marked(.init(), \.filler, 1), valueTable: 2, firstTable: 3))
        verify(KernSubtableHeader(), .init(
            length: 1,
            stInfo: 2,
            tupleIndex: 3,
            fsHeader: marked(.init(), \.orderedList.nPairs, 4)))
        verify(KernTableHeader(), .init(version: 1, nTables: 2, firstSubtable: 3))
        verify(KernVersion0Header(), .init(version: 1, nTables: 2, firstSubtable: 3))
        verify(KernVersion0SubtableHeader(), .init(
            version: 1,
            length: 2,
            stInfo: 3,
            fsHeader: marked(.init(), \.orderedList.nPairs, 4)))
    }

    @Test func extendedKerning() {
        verify(KerxAnchorPointAction(), .init(markAnchorPoint: 1, currAnchorPoint: 2))
        verify(KerxControlPointAction(), .init(markControlPoint: 1, currControlPoint: 2))
        verify(KerxControlPointEntry(), .init(newState: 1, flags: 2, actionIndex: 3))
        verify(KerxControlPointHeader(), .init(header: marked(.init(), \.nClasses, 1), flags: 2, firstTable: 3))
        verify(KerxCoordinateAction(), .init(markX: 1, markY: 2, currX: 3, currY: 4))
        verify(KerxFormatSpecificHeader(), .init(orderedList: marked(.init(), \.nPairs, 1)), only: "orderedList")
        verify(KerxFormatSpecificHeader(), .init(stateTable: marked(.init(), \.header.nClasses, 2)), only: "stateTable")
        verify(KerxFormatSpecificHeader(), .init(simpleArray: marked(.init(), \.rowWidth, 3)), only: "simpleArray")
        verify(KerxFormatSpecificHeader(), .init(indexArray: marked(.init(), \.flags, 4)), only: "indexArray")
        verify(KerxFormatSpecificHeader(), .init(controlPoint: marked(.init(), \.header.nClasses, 5)), only: "controlPoint")
        verify(KerxIndexArrayHeader(), .init(
            flags: 1,
            rowCount: 2,
            columnCount: 3,
            rowIndexTableOffset: 4,
            columnIndexTableOffset: 5,
            kerningArrayOffset: 6,
            kerningVectorOffset: 7))
        verify(KerxKerningPair(), .init(left: 1, right: 2))
        verify(KerxOrderedListEntry(), .init(pair: marked(.init(), \.left, 1), value: 2))
        verify(KerxOrderedListHeader(), .init(nPairs: 1, searchRange: 2, entrySelector: 3, rangeShift: 4, table: 5))
        verify(KerxSimpleArrayHeader(), .init(rowWidth: 1, leftOffsetTable: 2, rightOffsetTable: 3, theArray: 4, firstTable: 5))
        verify(KerxStateEntry(), .init(newState: 1, flags: 2, valueIndex: 3))
        verify(KerxStateHeader(), .init(header: marked(.init(), \.nClasses, 1), valueTable: 2, firstTable: 3))
        verify(KerxSubtableHeader(), .init(
            length: 1,
            stInfo: 2,
            tupleCount: 3,
            fsHeader: marked(.init(), \.orderedList.nPairs, 4)))
        verify(KerxTableHeader(), .init(version: 1, nTables: 2, firstSubtable: 3))
    }

    @Test func morphology() {
        verify(MortChain(), .init(
            defaultFlags: 1,
            length: 2,
            nFeatures: 3,
            nSubtables: 4,
            featureEntries: marked(.init(), \.featureType, 5)))
        verify(MortContextualSubtable(), .init(header: marked(.init(), \.filler, 1), substitutionTableOffset: 2))
        verify(MortFeatureEntry(), .init(featureType: 1, featureSelector: 2, enableFlags: 3, disableFlags: 4))
        verify(MortInsertionSubtable(), .init(header: marked(.init(), \.filler, 1)))
        verify(MortLigatureSubtable(), .init(
            header: marked(.init(), \.filler, 1),
            ligatureActionTableOffset: 2,
            componentTableOffset: 3,
            ligatureTableOffset: 4))
        verify(MortRearrangementSubtable(), .init(header: marked(.init(), \.filler, 1)))
        verify(MortSpecificSubtable(), .init(rearrangement: marked(.init(), \.header.filler, 1)), only: "rearrangement")
        verify(MortSpecificSubtable(), .init(contextual: marked(.init(), \.header.filler, 2)), only: "contextual")
        verify(MortSpecificSubtable(), .init(ligature: marked(.init(), \.header.filler, 3)), only: "ligature")
        verify(MortSpecificSubtable(), .init(swash: marked(.init(), \.lookup.format, 4)), only: "swash")
        verify(MortSpecificSubtable(), .init(insertion: marked(.init(), \.header.filler, 5)), only: "insertion")
        verify(MortSubtable(), .init(length: 1, coverage: 2, flags: 3, u: marked(.init(), \.rearrangement.header.filler, 4)))
        verify(MortSwashSubtable(), .init(lookup: marked(.init(), \.format, 1)))
        verify(MortTable(), .init(version: 1, nChains: 2, chains: marked(.init(), \.defaultFlags, 3)))
    }

    @Test func extendedMorphology() {
        verify(MorxChain(), .init(
            defaultFlags: 1,
            length: 2,
            nFeatures: 3,
            nSubtables: 4,
            featureEntries: marked(.init(), \.featureType, 5)))
        verify(MorxContextualSubtable(), .init(header: marked(.init(), \.nClasses, 1), substitutionTableOffset: 2))
        verify(MorxInsertionSubtable(), .init(header: marked(.init(), \.nClasses, 1), insertionGlyphTableOffset: 2))
        verify(MorxLigatureSubtable(), .init(
            header: marked(.init(), \.nClasses, 1),
            ligatureActionTableOffset: 2,
            componentTableOffset: 3,
            ligatureTableOffset: 4))
        verify(MorxRearrangementSubtable(), .init(header: marked(.init(), \.nClasses, 1)))
        verify(MorxSpecificSubtable(), .init(rearrangement: marked(.init(), \.header.nClasses, 1)), only: "rearrangement")
        verify(MorxSpecificSubtable(), .init(contextual: marked(.init(), \.header.nClasses, 2)), only: "contextual")
        verify(MorxSpecificSubtable(), .init(ligature: marked(.init(), \.header.nClasses, 3)), only: "ligature")
        verify(MorxSpecificSubtable(), .init(swash: marked(.init(), \.lookup.format, 4)), only: "swash")
        verify(MorxSpecificSubtable(), .init(insertion: marked(.init(), \.header.nClasses, 5)), only: "insertion")
        verify(MorxSubtable(), .init(length: 1, coverage: 2, flags: 3, u: marked(.init(), \.rearrangement.header.nClasses, 4)))
        verify(MorxTable(), .init(version: 1, nChains: 2, chains: marked(.init(), \.defaultFlags, 3)))
    }

    @Test func lookup() {
        verify(SFNTLookupArrayHeader(), .init(lookupValues: 1))
        verify(SFNTLookupBinarySearchHeader(), .init(unitSize: 1, nUnits: 2, searchRange: 3, entrySelector: 4, rangeShift: 5))
        verify(SFNTLookupFormatSpecificHeader(), .init(theArray: marked(.init(), \.lookupValues, 1)), only: "theArray")
        verify(SFNTLookupFormatSpecificHeader(), .init(segment: marked(.init(), \.binSearch.unitSize, 2)), only: "segment")
        verify(SFNTLookupFormatSpecificHeader(), .init(single: marked(.init(), \.binSearch.unitSize, 3)), only: "single")
        verify(SFNTLookupFormatSpecificHeader(), .init(trimmedArray: marked(.init(), \.firstGlyph, 4)), only: "trimmedArray")
        verify(SFNTLookupFormatSpecificHeader(), .init(vector: marked(.init(), \.valueSize, 5)), only: "vector")
        verify(SFNTLookupSegment(), .init(lastGlyph: 1, firstGlyph: 2, value: 3))
        verify(SFNTLookupSegmentHeader(), .init(
            binSearch: marked(.init(), \.unitSize, 1),
            segments: marked(.init(), \.lastGlyph, 2)))
        verify(SFNTLookupSingle(), .init(glyph: 1, value: 2))
        verify(SFNTLookupSingleHeader(), .init(binSearch: marked(.init(), \.unitSize, 1), entries: marked(.init(), \.glyph, 2)))
        verify(SFNTLookupTable(), .init(format: 1, fsHeader: marked(.init(), \.theArray.lookupValues, 2)))
        verify(SFNTLookupTrimmedArrayHeader(), .init(firstGlyph: 1, count: 2, valueArray: 3))
        verify(SFNTLookupVectorHeader(), .init(valueSize: 1, firstGlyph: 2, count: 3, values: 4))
    }

    @Test func stateTables() {
        verify(STClassTable(), .init(firstGlyph: 1, nGlyphs: 2, classes: 3))
        verify(STEntryOne(), .init(newState: 1, flags: 2, offset1: 3))
        verify(STEntryTwo(), .init(newState: 1, flags: 2, offset1: 3, offset2: 4))
        verify(STEntryZero(), .init(newState: 1, flags: 2))
        verify(STHeader(), .init(filler: 1, nClasses: 2, classTableOffset: 3, stateArrayOffset: 4, entryTableOffset: 5))
        verify(STXEntryOne(), .init(newState: 1, flags: 2, index1: 3))
        verify(STXEntryTwo(), .init(newState: 1, flags: 2, index1: 3, index2: 4))
        verify(STXEntryZero(), .init(newState: 1, flags: 2))
        verify(STXHeader(), .init(nClasses: 1, classTableOffset: 2, stateArrayOffset: 3, entryTableOffset: 4))
    }

    @Test func directory() {
        verify(sfntCMapEncoding(), .init(platformID: 1, scriptID: 2, offset: 3))
        verify(sfntCMapExtendedSubHeader(), .init(format: 1, reserved: 2, length: 3, language: 4))
        verify(sfntCMapHeader(), .init(version: 1, numTables: 2, encoding: marked(.init(), \.platformID, 3)))
        verify(sfntCMapSubHeader(), .init(format: 1, length: 2, languageID: 3))
        verify(sfntDescriptorHeader(), .init(version: 1, descriptorCount: 2, descriptor: marked(.init(), \.name, 3)))
        verify(sfntDirectory(), .init(
            format: 1,
            numOffsets: 2,
            searchRange: 3,
            entrySelector: 4,
            rangeShift: 5,
            table: marked(.init(), \.tableTag, 6)))
        verify(sfntDirectoryEntry(), .init(tableTag: 1, checkSum: 2, offset: 3, length: 4))
        verify(sfntFeatureHeader(), .init(
            version: 1,
            featureNameCount: 2,
            featureSetCount: 3,
            reserved: 4,
            names: marked(.init(), \.featureType, 5),
            settings: marked(.init(), \.setting, 6),
            runs: marked(.init(), \.featureType, 7)))
        verify(sfntFeatureName(), .init(featureType: 1, settingCount: 2, offsetToSettings: 3, featureFlags: 4, nameID: 5))
        verify(sfntFontDescriptor(), .init(name: 1, value: 2))
        verify(sfntFontFeatureSetting(), .init(setting: 1, nameID: 2))
        verify(sfntFontRunFeature(), .init(featureType: 1, setting: 2))
        verify(sfntInstance(), .init(nameID: 1, flags: 2, coord: 3))
        verify(sfntNameHeader(), .init(format: 1, count: 2, stringOffset: 3, rec: marked(.init(), \.platformID, 4)))
        verify(sfntNameRecord(), .init(platformID: 1, scriptID: 2, languageID: 3, nameID: 4, length: 5, offset: 6))
        verify(sfntVariationAxis(), .init(axisTag: 1, minValue: 2, defaultValue: 3, maxValue: 4, flags: 5, nameID: 6))
        verify(sfntVariationHeader(), .init(
            version: 1,
            offsetToData: 2,
            countSizePairs: 3,
            axisCount: 4,
            axisSize: 5,
            instanceCount: 6,
            instanceSize: 7,
            axis: marked(.init(), \.axisTag, 8),
            instance: marked(.init(), \.nameID, 9)))
    }
}
