import CoreText
import Testing

/// Pin the raw numbers a client sees, including aliases and gaps between successive identifiers.
@Suite struct CoreTextPublicConstantTests {
    @Test func fontAttributesAndTables() {
        let values0: [(Int, Int)] = [
            (kCTWritingDirectionEmbedding, 0), (kCTRunDelegateCurrentVersion, 1), (kCTRunDelegateVersion1, 1),
            (kCTWritingDirectionOverride, 2), (kCTFontClassMaskShift, 28), (kCTFontPrioritySystem, 10000),
            (kCTFontPriorityNetwork, 20000), (kCTFontPriorityComputer, 30000), (kCTFontPriorityUser, 40000),
            (kCTFontPriorityDynamic, 50000), (kCTFontPriorityProcess, 60000), (kCTFontTableBASE, 1111577413),
            (kCTFontTableCBDT, 1128416340), (kCTFontTableCBLC, 1128418371), (kCTFontTableCFF, 1128678944),
            (kCTFontTableCFF2, 1128678962), (kCTFontTableCOLR, 1129270354), (kCTFontTableCPAL, 1129333068),
            (kCTFontTableDSIG, 1146308935), (kCTFontTableEBDT, 1161970772), (kCTFontTableEBLC, 1161972803),
            (kCTFontTableEBSC, 1161974595), (kCTFontTableGDEF, 1195656518), (kCTFontTableGPOS, 1196445523),
        ]
        for (actual, expected) in values0 { #expect(actual == expected) }
        let values24: [(Int, Int)] = [
            (kCTFontTableGSUB, 1196643650), (kCTFontTableHVAR, 1213612370), (kCTFontTableJSTF, 1246975046),
            (kCTFontTableLTSH, 1280594760), (kCTFontTableMATH, 1296127048), (kCTFontTableMERG, 1296388679),
            (kCTFontTableMVAR, 1297498450), (kCTFontTableOS2, 1330851634), (kCTFontTablePCLT, 1346587732),
            (kCTFontTableSTAT, 1398030676), (kCTFontTableSVG, 1398163232), (kCTFontTableVDMX, 1447316824),
            (kCTFontTableVORG, 1448038983), (kCTFontTableVVAR, 1448493394), (kCTFontTableZapf, 1516335206),
            (kCTFontTableAcnt, 1633906292), (kCTFontTableAnkr, 1634626418), (kCTFontTableAvar, 1635148146),
            (kCTFontTableBdat, 1650745716), (kCTFontTableBhed, 1651008868), (kCTFontTableBloc, 1651273571),
            (kCTFontTableBsln, 1651731566), (kCTFontTableCidg, 1667851367), (kCTFontTableCmap, 1668112752),
        ]
        for (actual, expected) in values24 { #expect(actual == expected) }
        let values48: [(Int, Int)] = [
            (kCTFontTableCvar, 1668702578), (kCTFontTableCvt, 1668707360), (kCTFontTableFdsc, 1717859171),
            (kCTFontTableFeat, 1717920116), (kCTFontTableFmtx, 1718449272), (kCTFontTableFond, 1718578788),
            (kCTFontTableFpgm, 1718642541), (kCTFontTableFvar, 1719034226), (kCTFontTableGasp, 1734439792),
            (kCTFontTableGlyf, 1735162214), (kCTFontTableGvar, 1735811442), (kCTFontTableHdmx, 1751412088),
            (kCTFontTableHead, 1751474532), (kCTFontTableHhea, 1751672161), (kCTFontTableHmtx, 1752003704),
            (kCTFontTableHsty, 1752396921), (kCTFontTableJust, 1786082164), (kCTFontTableKern, 1801810542),
            (kCTFontTableKerx, 1801810552), (kCTFontTableLcar, 1818452338), (kCTFontTableLoca, 1819239265),
            (kCTFontTableLtag, 1819566439), (kCTFontTableMaxp, 1835104368), (kCTFontTableMeta, 1835365473),
        ]
        for (actual, expected) in values48 { #expect(actual == expected) }
        let values72: [(Int, Int)] = [
            (kCTFontTableMort, 1836020340), (kCTFontTableMorx, 1836020344), (kCTFontTableName, 1851878757),
            (kCTFontTableOpbd, 1869636196), (kCTFontTablePost, 1886352244), (kCTFontTablePrep, 1886545264),
            (kCTFontTableProp, 1886547824), (kCTFontTableSbit, 1935829364), (kCTFontTableSbix, 1935829368),
            (kCTFontTableTrak, 1953653099), (kCTFontTableVhea, 1986553185), (kCTFontTableVmtx, 1986884728),
            (kCTFontTableXref, 2020762982),
        ]
        for (actual, expected) in values72 { #expect(actual == expected) }
    }

    @Test func fontVersions() {
        let values0: [(Int32, Int32)] = [
            (kCTVersionNumber10_5, 131072), (kCTVersionNumber10_5_2, 131073), (kCTVersionNumber10_5_3, 131074),
            (kCTVersionNumber10_5_5, 131075), (kCTVersionNumber10_6, 196608), (kCTVersionNumber10_7, 262144),
            (kCTVersionNumber10_8, 327680), (kCTVersionNumber10_9, 393216), (kCTVersionNumber10_10, 458752),
            (kCTVersionNumber10_11, 524288), (kCTVersionNumber10_12, 589824), (kCTVersionNumber10_13, 655360),
            (kCTVersionNumber10_14, 720896), (kCTVersionNumber10_15, 786432), (kCTVersionNumber11_0, 851968),
        ]
        for (actual, expected) in values0 { #expect(actual == expected) }
    }

    @Test func fontTableFlags() {
        let values0: [(Int32, Int32)] = [
            (ATSFONTREF_DEFINED, 1),
        ]
        for (actual, expected) in values0 { #expect(actual == expected) }
    }

    @Test func layoutFeatureSelectorsAndTags() {
        let codes41: [Int] = [
            kStylisticAltTwentyOffSelector, kFontSerbianLanguage, kFontMacedonianLanguage, kFontBulgarianLanguage,
            kFontUkrainianLanguage, kFontByelorussianLanguage, kFontUzbekLanguage, kFontKazakhLanguage,
            kFontAzerbaijaniLanguage, kFontAzerbaijanArLanguage, kFontArmenianLanguage, kFontGeorgianLanguage,
            kFontMoldavianLanguage, kFontKirghizLanguage, kFontTajikiLanguage, kFontTurkmenLanguage,
            kFontMongolianLanguage, kFontMongolianCyrLanguage, kFontPashtoLanguage, kFontKurdishLanguage,
            kFontKashmiriLanguage, kFontSindhiLanguage, kFontTibetanLanguage,
        ]
        #expect(codes41 == Array(41...63))
        let codes64: [Int] = [
            kMORTIsSplitVowelPiece, kFontSanskritLanguage, kFontMarathiLanguage, kFontBengaliLanguage,
            kFontAssameseLanguage, kFontGujaratiLanguage, kFontPunjabiLanguage, kFontOriyaLanguage,
            kFontMalayalamLanguage, kFontKannadaLanguage, kFontTamilLanguage, kFontTeluguLanguage,
            kFontSinhaleseLanguage, kFontBurmeseLanguage, kFontKhmerLanguage, kFontLaoLanguage,
            kFontVietnameseLanguage, kFontIndonesianLanguage, kFontTagalogLanguage, kFontMalayRomanLanguage,
            kFontMalayArabicLanguage, kFontAmharicLanguage, kFontTigrinyaLanguage, kFontGallaLanguage,
        ]
        #expect(codes64 == Array(64...87))
        let codes87: [Int] = [
            kFontOromoLanguage, kFontSomaliLanguage, kFontSwahiliLanguage, kFontRuandaLanguage, kFontRundiLanguage,
            kFontChewaLanguage, kFontMalagasyLanguage, kFontEsperantoLanguage,
        ]
        #expect(codes87 == Array(87...94))
        let codes128: [Int] = [
            kPROPRightConnectMask, kFontBasqueLanguage, kFontCatalanLanguage, kFontLatinLanguage,
            kFontQuechuaLanguage, kFontGuaraniLanguage, kFontAymaraLanguage, kFontTatarLanguage, kFontUighurLanguage,
            kFontDzongkhaLanguage, kFontJavaneseRomLanguage, kFontSundaneseRomLanguage,
        ]
        #expect(codes128 == Array(128...139))
        let aliases0: [Int] = [
            kANKRCurrentVersion, kAllTypeFeaturesOnSelector, kAllTypographicFeaturesType,
            kAlternateHorizKanaOnSelector, kBSLNDistanceFormatNoMap, kBSLNRomanBaseline,
            kCJKVerticalRomanCenteredSelector, kCanonicalCompositionOnSelector, kCaseSensitiveLayoutOnSelector,
            kContextualAlternatesOnSelector, kDefaultLowerCaseSelector, kDefaultUpperCaseSelector,
            kDesignLevel1Selector, kFontCopyrightName, kFontCustom8BitScript, kFontEnglishLanguage,
            kFontMicrosoftSymbolScript, kFontRomanScript, kFontUnicodeDefaultSemantics, kFontUnicodePlatform,
            kFullWidthIdeographsSelector, kFullWidthKanaSelector, kHalfWidthCJKRomanSelector,
            kHyphenToMinusOnSelector, kHyphensToEmDashOnSelector, kJUSTKashidaPriority, kJUSTStandardFormat,
            kJUSTpcDecompositionAction, kKERNOrderedList, kKERXOrderedList, kLCARLinearFormat,
            kLinguisticRearrangementOnSelector, kLowerCaseNumbersSelector, kMORTCurrJustTableCountShift,
            kMORTMarkInsertCountShift, kMORTRearrangementType, kMORTraNoAction, kMonospacedNumbersSelector,
            kNoAlternatesSelector, kNoAnnotationSelector, kNoCJKItalicRomanSelector, kNoCJKSymbolAlternativesSelector,
            kNoFractionsSelector, kNoIdeographicAlternativesSelector, kNoOrnamentsSelector, kNoRubyKanaSelector,
            kNoStyleOptionsSelector, kNoStylisticAlternatesSelector, kNoTransliterationSelector,
            kNormalPositionSelector, kOPBDDistanceFormat, kPROPLDirectionClass, kPreventOverlapOnSelector,
            kProportionalTextSelector, kRequiredLigaturesOnSelector, kSFNTLookupSimpleArray, kSTClassEndOfText,
            kShowDiacriticsSelector, kSubstituteVerticalFormsOnSelector, kTRAKUniformFormat,
            kTraditionalCharactersSelector, kUnconnectedSelector, kUpperAndLowerCaseSelector,
            kWordInitialSwashesOnSelector,
        ]
        #expect(aliases0.allSatisfy { $0 == 0 })
        let aliases1: [Int] = [
            kAllCapsSelector, kAllTypeFeaturesOffSelector, kAlternateHorizKanaOffSelector, kBSLNDistanceFormatWithMap,
            kBSLNIdeographicCenterBaseline, kBoxAnnotationSelector, kCJKItalicRomanSelector, kCJKSymbolAltOneSelector,
            kCJKVerticalRomanHBaselineSelector, kCanonicalCompositionOffSelector, kCaseSensitiveLayoutOffSelector,
            kContextualAlternatesOffSelector, kDesignLevel2Selector, kDingbatsSelector, kDisplayTextSelector,
            kFontCustom816BitScript, kFontFamilyName, kFontFrenchLanguage, kFontJapaneseScript,
            kFontMacintoshPlatform, kFontMicrosoftStandardScript, kFontUnicodeV1_1Semantics, kHanjaToHangulSelector,
            kHideDiacriticsSelector, kHyphenToMinusOffSelector, kHyphensToEmDashOffSelector,
            kIdeographicAltOneSelector, kJUSTSpacePriority, kJUSTpcUnconditionalAddAction, kKERNLineStart,
            kKERNNoStakeNote, kKERNNotApplied, kKERNStateTable, kKERXLineStart, kKERXNoStakeNote, kKERXNotApplied,
            kKERXStateTable, kKERXValuesAreLong, kLCARCtlPointFormat, kLTAGCurrentVersion, kLigaturesType,
            kLinguisticRearrangementOffSelector, kLowerCaseSmallCapsSelector, kMORTContextualType, kMORTraxA,
            kMonospacedTextSelector, kOPBDControlPointFormat, kPROPRDirectionClass, kPartiallyConnectedSelector,
            kPreventOverlapOffSelector, kProportionalCJKRomanSelector, kProportionalIdeographsSelector,
            kProportionalKanaSelector, kProportionalNumbersSelector, kRequiredLigaturesOffSelector, kRubyKanaSelector,
            kSTClassOutOfBounds, kSimplifiedCharactersSelector, kSubstituteVerticalFormsOffSelector,
            kSuperiorsSelector, kUpperCaseNumbersSelector, kUpperCaseSmallCapsSelector, kVerticalFractionsSelector,
            kWordInitialSwashesOffSelector,
        ]
        #expect(aliases1.allSatisfy { $0 == 1 })
        let aliases2: [Int] = [
            kAllLowerCaseSelector, kAlternateVertKanaOnSelector, kAsteriskToMultiplyOnSelector,
            kBSLNControlPointFormatNoMap, kBSLNIdeographicLowBaseline, kCJKItalicRomanOnSelector,
            kCJKSymbolAltTwoSelector, kCaseSensitiveSpacingOnSelector, kCommonLigaturesOnSelector,
            kCompatibilityCompositionOnSelector, kCursiveConnectionType, kCursiveSelector,
            kDecomposeDiacriticsSelector, kDefaultCJKRomanSelector, kDesignLevel3Selector, kDiagonalFractionsSelector,
            kEngravedTextSelector, kFontChineseScript, kFontCustom16BitScript, kFontGermanLanguage,
            kFontISO10646_1993Semantics, kFontReservedPlatform, kFontStyleName, kFontTraditionalChineseScript,
            kHalfWidthIdeographsSelector, kHalfWidthTextSelector, kHiraganaToKatakanaSelector,
            kHyphenToEnDashOnSelector, kIdeographicAltTwoSelector, kInferiorsSelector, kJIS1978CharactersSelector,
            kJUSTLetterPriority, kJUSTpcConditionalAddAction, kKERNCrossStreamResetNote, kKERNLineEndKerning,
            kKERNSimpleArray, kKERXCrossStreamResetNote, kKERXLineEndKerning, kKERXSimpleArray,
            kLowerCasePetiteCapsSelector, kMORTLigFormOffsetShift, kMORTLigatureType, kMORTraDx,
            kPROPALDirectionClass, kPiCharactersSelector, kRoundedBoxAnnotationSelector, kRubyKanaOnSelector,
            kSFNTLookupSegmentSingle, kSTClassDeletedGlyph, kStylisticAltOneOnSelector, kSwashAlternatesOnSelector,
            kThirdWidthNumbersSelector, kUpperCasePetiteCapsSelector, kWordFinalSwashesOnSelector,
        ]
        #expect(aliases2.allSatisfy { $0 == 2 })
        let aliases3: [Int] = [
            kAlternateVertKanaOffSelector, kAsteriskToMultiplyOffSelector, kBSLNControlPointFormatWithMap,
            kBSLNHangingBaseline, kCJKItalicRomanOffSelector, kCJKSymbolAltThreeSelector,
            kCaseSensitiveSpacingOffSelector, kCircleAnnotationSelector, kCommonLigaturesOffSelector,
            kCompatibilityCompositionOffSelector, kDesignLevel4Selector, kFleuronsSelector, kFontItalianLanguage,
            kFontKoreanScript, kFontMicrosoftPlatform, kFontUnicodeV2_0BMPOnlySemantics, kFontUniqueName,
            kFullWidthCJKRomanSelector, kHyphenToEnDashOffSelector, kIdeographicAltThreeSelector,
            kIlluminatedCapsSelector, kJIS1983CharactersSelector, kJUSTNullPriority, kJUSTPriorityMask,
            kJUSTpcGlyphStretchAction, kKERNIndexArray, kKatakanaToHiraganaSelector, kLetterCaseType, kMORTraDxA,
            kOrdinalsSelector, kPROPENDirectionClass, kQuarterWidthNumbersSelector, kRubyKanaOffSelector,
            kSTClassEndOfLine, kSmallCapsSelector, kStylisticAltOneOffSelector, kSwashAlternatesOffSelector,
            kThirdWidthTextSelector, kWordFinalSwashesOffSelector,
        ]
        #expect(aliases3.allSatisfy { $0 == 3 })
        let aliases4: [Int] = [
            kBSLNMathBaseline, kCJKSymbolAltFourSelector, kContextualSwashAlternatesOnSelector,
            kDecorativeBordersSelector, kDesignLevel5Selector, kFontArabicScript, kFontCustomPlatform,
            kFontDutchLanguage, kFontFullName, kFontUnicodeV2_0FullCoverageSemantics, kIdeographicAltFourSelector,
            kInitialCapsSelector, kInvertedCircleAnnotationSelector, kJIS1990CharactersSelector, kJUSTPriorityCount,
            kJUSTpcDuctilityAction, kKERNNoCrossKerning, kKERXControlPoint, kKERXNoCrossKerning,
            kKanaToRomanizationSelector, kLineInitialSwashesOnSelector, kMORTSwashType, kMORTraxAB,
            kPROPESDirectionClass, kQuarterWidthTextSelector, kRareLigaturesOnSelector, kSFNTLookupSegmentArray,
            kScientificInferiorsSelector, kSlashToDivideOnSelector, kSlashedZeroOnSelector,
            kStylisticAltTwoOnSelector, kTitlingCapsSelector, kTranscodingCompositionOnSelector,
            kVerticalSubstitutionType, sizeof_sfntCMapHeader, sizeof_sfntInstance,
        ]
        #expect(aliases4.allSatisfy { $0 == 4 })
        let aliases5: [Int] = [
            kAltProportionalTextSelector, kBSLNIdeographicHighBaseline, kCJKSymbolAltFiveSelector,
            kContextualSwashAlternatesOffSelector, kFontHebrewScript, kFontSwedishLanguage,
            kFontUnicodeV4_0VariationSequenceSemantics, kFontVersionName, kIdeographicAltFiveSelector,
            kInitialCapsAndSmallCapsSelector, kInternationalSymbolsSelector, kJUSTpcGlyphRepeatAddAction,
            kLineInitialSwashesOffSelector, kLinguisticRearrangementType, kMORTCurrInsertCountShift,
            kMORTInsertionType, kMORTraxBA, kPROPETDirectionClass, kParenthesisAnnotationSelector,
            kRareLigaturesOffSelector, kRomanizationToHiraganaSelector, kSlashToDivideOffSelector,
            kSlashedZeroOffSelector, kStylisticAltTwoOffSelector, kTallCapsSelector, kTraditionalAltOneSelector,
            kTranscodingCompositionOffSelector,
        ]
        #expect(aliases5.allSatisfy { $0 == 5 })
        let aliases6: [Int] = [
            kAltHalfWidthTextSelector, kFontGreekScript, kFontPostscriptName, kFontSpanishLanguage,
            kFontUnicode_FullRepertoire, kFormInterrobangOnSelector, kInequalityLigaturesOnSelector, kKERXIndexArray,
            kLineFinalSwashesOnSelector, kLogosOnSelector, kMORTraCDx, kMathSymbolsSelector, kNumberSpacingType,
            kPROPANDirectionClass, kPeriodAnnotationSelector, kRomanizationToKatakanaSelector, kSFNTLookupSingleTable,
            kStylisticAltThreeOnSelector, kTraditionalAltTwoSelector, sizeof_sfntCMapSubHeader, sizeof_sfntNameHeader,
        ]
        #expect(aliases6.allSatisfy { $0 == 6 })
        let aliases7: [Int] = [
            kFontCyrillicScript, kFontDanishLanguage, kFontRussian, kFontTrademarkName, kFormInterrobangOffSelector,
            kHanjaToHangulAltOneSelector, kInequalityLigaturesOffSelector, kLineFinalSwashesOffSelector,
            kLogosOffSelector, kMORTMarkJustTableCountShift, kMORTraDCx, kPROPCSDirectionClass, kPROPPairOffsetSign,
            kRomanNumeralAnnotationSelector, kStylisticAltThreeOffSelector, kTraditionalAltThreeSelector,
        ]
        #expect(aliases7.allSatisfy { $0 == 7 })
        let aliases8: [Int] = [
            kDiamondAnnotationSelector, kExponentsOnSelector, kFontManufacturerName, kFontPortugueseLanguage,
            kFontRSymbolScript, kHanjaToHangulAltTwoSelector, kKERNNotesRequested, kKERXNotesRequested, kMORTraCDxA,
            kNonFinalSwashesOnSelector, kPROPPSDirectionClass, kPROPPairOffsetShift, kRebusPicturesOnSelector,
            kSFNTLookupTrimmedArray, kSmartQuotesOnSelector, kSmartSwashType, kStylisticAltFourOnSelector,
            kTraditionalAltFourSelector, sizeof_sfntCMapEncoding, sizeof_sfntDescriptorHeader,
        ]
        #expect(aliases8.allSatisfy { $0 == 8 })
        let aliases9: [Int] = [
            kDiacriticsType, kExponentsOffSelector, kFontDesignerName, kFontDevanagariScript, kFontNorwegianLanguage,
            kHanjaToHangulAltThreeSelector, kInvertedBoxAnnotationSelector, kMORTraDCxA, kNonFinalSwashesOffSelector,
            kPROPSDirectionClass, kRebusPicturesOffSelector, kSmartQuotesOffSelector, kStylisticAltFourOffSelector,
            kTraditionalAltFiveSelector,
        ]
        #expect(aliases9.allSatisfy { $0 == 9 })
        let aliases10: [Int] = [
            kDiphthongLigaturesOnSelector, kExpertCharactersSelector, kFontDescriptionName, kFontGurmukhiScript,
            kFontHebrewLanguage, kFontMicrosoftUCS4Script, kInvertedRoundedBoxAnnotationSelector, kMORTraDxAB,
            kMathematicalGreekOnSelector, kPROPWSDirectionClass, kPeriodsToEllipsisOnSelector, kSFNTLookupVector,
            kStylisticAltFiveOnSelector, kVerticalPositionType,
        ]
        #expect(aliases10.allSatisfy { $0 == 10 })
        let aliases11: [Int] = [
            kDiphthongLigaturesOffSelector, kFontGujaratiScript, kFontJapaneseLanguage, kFontVendorURLName,
            kFractionsType, kJIS2004CharactersSelector, kMORTraDxBA, kMathematicalGreekOffSelector,
            kPROPONDirectionClass, kPeriodsToEllipsisOffSelector, kStylisticAltFiveOffSelector,
        ]
        #expect(aliases11.allSatisfy { $0 == 11 })
        let aliases12: [Int] = [
            kFontArabicLanguage, kFontDesignerURLName, kFontOriyaScript, kHojoCharactersSelector, kMORTraCDxAB,
            kPROPSENDirectionClass, kSquaredLigaturesOnSelector, kStylisticAltSixOnSelector,
            sizeof_sfntCMapExtendedSubHeader, sizeof_sfntDirectory, sizeof_sfntNameRecord,
        ]
        #expect(aliases12.allSatisfy { $0 == 12 })
        let aliases13: [Int] = [
            kFontBengaliScript, kFontFinnishLanguage, kFontLicenseDescriptionName, kMORTraCDxBA,
            kNLCCharactersSelector, kOverlappingCharactersType, kPROPLREDirectionClass, kSquaredLigaturesOffSelector,
            kStylisticAltSixOffSelector,
        ]
        #expect(aliases13.allSatisfy { $0 == 13 })
        let aliases14: [Int] = [
            kAbbrevSquaredLigaturesOnSelector, kFontGreekLanguage, kFontLicenseInfoURLName, kFontTamilScript,
            kMORTraDCxAB, kPROPLRODirectionClass, kStylisticAltSevenOnSelector, kTraditionalNamesCharactersSelector,
            kTypographicExtrasType,
        ]
        #expect(aliases14.allSatisfy { $0 == 14 })
        let aliases15: [Int] = [
            kAbbrevSquaredLigaturesOffSelector, kFontIcelandicLanguage, kFontTeluguScript, kMORTCoverTypeMask,
            kMORTraDCxBA, kMathematicalExtrasType, kPROPRLEDirectionClass, kSTRearrVerbMask,
            kStylisticAltSevenOffSelector,
        ]
        #expect(aliases15.allSatisfy { $0 == 15 })
        let aliases16: [Int] = [
            kFontKannadaScript, kFontMalteseLanguage, kFontPreferredFamilyName, kOrnamentSetsType,
            kPROPRLODirectionClass, kStylisticAltEightOnSelector, kSymbolLigaturesOnSelector,
            sizeof_sfntVariationHeader,
        ]
        #expect(aliases16.allSatisfy { $0 == 16 })
        let aliases17: [Int] = [
            kCharacterAlternativesType, kFontMalayalamScript, kFontPreferredSubfamilyName, kFontTurkishLanguage,
            kPROPPDFDirectionClass, kStylisticAltEightOffSelector, kSymbolLigaturesOffSelector,
        ]
        #expect(aliases17.allSatisfy { $0 == 17 })
        let aliases18: [Int] = [
            kContextualLigaturesOnSelector, kDesignComplexityType, kFontCroatianLanguage, kFontMacCompatibleFullName,
            kFontSinhaleseScript, kPROPNSMDirectionClass, kStylisticAltNineOnSelector,
        ]
        #expect(aliases18.allSatisfy { $0 == 18 })
        let aliases19: [Int] = [
            kContextualLigaturesOffSelector, kFontBurmeseScript, kFontSampleTextName, kFontTradChineseLanguage,
            kPROPBNDirectionClass, kStyleOptionsType, kStylisticAltNineOffSelector,
        ]
        #expect(aliases19.allSatisfy { $0 == 19 })
        let aliases20: [Int] = [
            kCharacterShapeType, kFontKhmerScript, kFontPostScriptCIDName, kFontUrduLanguage,
            kHistoricalLigaturesOnSelector, kPROPNumDirectionClasses, kStylisticAltTenOnSelector,
            sizeof_sfntVariationAxis,
        ]
        #expect(aliases20.allSatisfy { $0 == 20 })
        let aliases21: [Int] = [
            kFontHindiLanguage, kFontThaiScript, kHistoricalLigaturesOffSelector, kNumberCaseType,
            kStylisticAltTenOffSelector,
        ]
        #expect(aliases21.allSatisfy { $0 == 21 })
        let aliases22: [Int] = [
            kFontLaotianScript, kFontThaiLanguage, kStylisticAltElevenOnSelector, kTextSpacingType,
        ]
        #expect(aliases22.allSatisfy { $0 == 22 })
        let aliases23: [Int] = [
            kFontGeorgianScript, kFontKoreanLanguage, kStylisticAltElevenOffSelector, kTransliterationType,
        ]
        #expect(aliases23.allSatisfy { $0 == 23 })
        let aliases24: [Int] = [
            kAnnotationType, kFontArmenianScript, kFontLithuanianLanguage, kStylisticAltTwelveOnSelector,
        ]
        #expect(aliases24.allSatisfy { $0 == 24 })
        let aliases25: [Int] = [
            kFontPolishLanguage, kFontSimpleChineseScript, kKanaSpacingType, kStylisticAltTwelveOffSelector,
        ]
        #expect(aliases25.allSatisfy { $0 == 25 })
        let aliases26: [Int] = [
            kFontHungarianLanguage, kFontTibetanScript, kIdeographicSpacingType, kStylisticAltThirteenOnSelector,
        ]
        #expect(aliases26.allSatisfy { $0 == 26 })
        let aliases27: [Int] = [
            kFontEstonianLanguage, kFontMongolianScript, kStylisticAltThirteenOffSelector, kUnicodeDecompositionType,
        ]
        #expect(aliases27.allSatisfy { $0 == 27 })
        let aliases28: [Int] = [
            kFontAmharicScript, kFontEthiopicScript, kFontGeezScript, kFontLatvianLanguage, kFontLettishLanguage,
            kRubyKanaType, kStylisticAltFourteenOnSelector,
        ]
        #expect(aliases28.allSatisfy { $0 == 28 })
        let aliases29: [Int] = [
            kCJKSymbolAlternativesType, kFontEastEuropeanRomanScript, kFontLappishLanguage, kFontSaamiskLanguage,
            kFontSlavicScript, kStylisticAltFourteenOffSelector,
        ]
        #expect(aliases29.allSatisfy { $0 == 29 })
        let aliases30: [Int] = [
            kFontFaeroeseLanguage, kFontVietnameseScript, kIdeographicAlternativesType,
            kStylisticAltFifteenOnSelector,
        ]
        #expect(aliases30.allSatisfy { $0 == 30 })
        let aliases31: [Int] = [
            kBSLNLastBaseline, kCJKVerticalRomanPlacementType, kFontExtendedArabicScript, kFontFarsiLanguage,
            kFontPersianLanguage, kFontSindhiScript, kMORTMarkInsertCountMask, kPROPDirectionMask,
            kStylisticAltFifteenOffSelector,
        ]
        #expect(aliases31.allSatisfy { $0 == 31 })
        let aliases32: [Int] = [
            kBSLNNumBaselineClasses, kFontRussianLanguage, kFontUninterpretedScript, kItalicCJKRomanType,
            kStylisticAltSixteenOnSelector,
        ]
        #expect(aliases32.allSatisfy { $0 == 32 })
        let aliases255: [Int] = [
            kBSLNNoBaseline, kBSLNNoBaselineOverride, kFontLastReservedName, kKERNFormatMask, kKERXFormatMask,
            kMORXCoverTypeMask,
        ]
        #expect(aliases255.allSatisfy { $0 == 255 })
        let aliases8192: [Int] = [
            kJUSTOverrideUnlimited, kKERNVariation, kMORTCoverIgnoreVertical, kMORTCurrInsertKashidaLike,
            kPROPCanHangRBMask, kSTKCrossStreamReset, kSTMarkEnd, kSTXHasLigAction,
        ]
        #expect(aliases8192.allSatisfy { $0 == 8192 })
        let aliases16384: [Int] = [
            kJUSTOverrideLimits, kKERNCrossStream, kMORTCoverDescending, kPROPCanHangLTMask, kSTNoAdvance,
        ]
        #expect(aliases16384.allSatisfy { $0 == 16384 })
        let aliases32768: [Int] = [
            kJUSTOverridePriority, kKERNResetCrossStream, kKERNVertical, kKERXResetCrossStream, kMORTCoverVertical,
            kPROPIsFloaterMask, kSTSetMark,
        ]
        #expect(aliases32768.allSatisfy { $0 == 32768 })
        let aliases65536: [Int] = [
            kBSLNCurrentVersion, kJUSTCurrentVersion, kKERNCurrentVersion, kLCARCurrentVersion, kMORTCurrentVersion,
            kOPBDCurrentVersion, kTRAKCurrentVersion,
        ]
        #expect(aliases65536.allSatisfy { $0 == 65536 })
        let values0: [(Int, Int)] = [
            (kKERXVertical, -2147483648), (kMORTLigLastAction, -2147483648), (kMORXCoverVertical, -2147483648),
            (kLastFeatureType, -1), (kCaseSensitiveLayoutType, 33), (kFontSimpChineseLanguage, 33),
            (kStylisticAltSixteenOffSelector, 33), (kAlternateKanaType, 34), (kFontFlemishLanguage, 34),
            (kStylisticAltSeventeenOnSelector, 34), (kFontIrishLanguage, 35), (kStylisticAltSeventeenOffSelector, 35),
            (kStylisticAlternativesType, 35), (kContextualAlternatesType, 36), (kFontAlbanianLanguage, 36),
            (kStylisticAltEighteenOnSelector, 36), (kFontRomanianLanguage, 37), (kLowerCaseType, 37),
            (kStylisticAltEighteenOffSelector, 37), (kFontCzechLanguage, 38), (kStylisticAltNineteenOnSelector, 38),
            (kUpperCaseType, 38), (kFontSlovakLanguage, 39), (kLanguageTagType, 39),
        ]
        for (actual, expected) in values0 { #expect(actual == expected) }
        let values24: [(Int, Int)] = [
            (kStylisticAltNineteenOffSelector, 39), (kFontSlovenianLanguage, 40), (kStylisticAltTwentyOnSelector, 40),
            (kFontYiddishLanguage, 41), (kMORTInsertionsCountMask, 63), (kFontNepaliLanguage, 64),
            (kPROPZeroReserved, 96), (kCJKRomanSpacingType, 103), (kMORTCurrJustTableCountMask, 127),
            (kFontWelshLanguage, 128), (kMORTDoInsertionsBefore, 128), (kMORTCurrInsertCountMask, 992),
            (kMORTMarkInsertBefore, 1024), (kMORTCurrInsertBefore, 2048), (kPROPPairOffsetMask, 3840),
            (kJUSTUnlimited, 4096), (kMORTMarkInsertKashidaLike, 4096), (kPROPUseRLPairMask, 4096),
            (kKERNUnusedBits, 7936), (kMORTMarkJustTableCountMask, 16256), (kSTLigActionMask, 16383),
            (kJUSTnoGlyphcode, 65535), (nonGlyphID, 65535), (kKERXCurrentVersion, 131072),
        ]
        for (actual, expected) in values24 { #expect(actual == expected) }
        let values48: [(Int, Int)] = [
            (kMORXCurrentVersion, 131072), (kPROPCurrentVersion, 196608), (kKERXUnusedBits, 268435200),
            (kKERXDescending, 268435456), (kMORXCoverLogicalOrder, 268435456), (kKERXVariation, 536870912),
            (kMORXCoverIgnoreVertical, 536870912), (kMORTLigFormOffsetMask, 1073741823),
            (kKERXCrossStream, 1073741824), (kMORTLigStoreLigature, 1073741824), (kMORXCoverDescending, 1073741824),
            (os2FontTableTag, 1330851634), (kBSLNTag, 1651731566), (cmapFontTableTag, 1668112752),
            (descriptorFontTableTag, 1717859171), (featureFontTableTag, 1717920116),
            (variationFontTableTag, 1719034226), (kJUSTTag, 1786082164), (kKERNTag, 1801810542),
            (kKERXTag, 1801810552), (kLCARTag, 1818452338), (kMORTTag, 1836020340), (kMORXTag, 1836020344),
            (nameFontTableTag, 1851878757),
        ]
        for (actual, expected) in values48 { #expect(actual == expected) }
        let values72: [(Int, Int)] = [
            (kOPBDTag, 1869636196), (kPROPTag, 1886547824), (kTRAKTag, 1953653099),
        ]
        for (actual, expected) in values72 { #expect(actual == expected) }
    }

    @Test func fontTableMasks() {
        let aliases4294967295: [UInt32] = [
            kFontNoLanguageCode, kFontNoNameCode, kFontNoPlatformCode, kFontNoScriptCode,
        ]
        #expect(aliases4294967295.allSatisfy { $0 == 4294967295 })
        let values0: [(UInt32, UInt32)] = [
            (kKERXActionTypeControlPoints, 0), (kKERXActionOffsetMask, 16777215), (kKERXUnusedFlags, 1056964608),
            (kKERXActionTypeAnchorPoints, 1073741824), (kKERXActionTypeCoordinates, 2147483648),
            (kKERXActionTypeMask, 3221225472),
        ]
        for (actual, expected) in values0 { #expect(actual == expected) }
    }
}
