@testable import AppIntents
import Foundation
import Testing

private struct SeatPicker: AppIntent {
    static let title: LocalizedStringResource = "Choose a seat"
    @Parameter(title: "Section") var section: String
    func perform() async throws -> some IntentResult { .result() }
}

private struct SeatOptions: DynamicOptionsProvider {
    var index = 0
    init() {}
    init(_ index: Int) { self.index = index }
    func results() async throws -> [String] { ["Section \(index)"] }
}

@Suite struct ShortcutBuilderJourneyTests {
    typealias Intent = PlainIntent
    typealias Summary = IntentParameterSummary<Intent>
    typealias Choice = ParameterSummaryCaseCondition<Intent, Int, Summary>

    // Each arity has its own overload. Verify that none loses or reorders a middle section.
    @Test func collectionsKeepTheSectionsInDeclarationOrder() {
        typealias Options = AppShortcutOptionsCollectionSpecificationBuilder<String>
        let o = (0..<15).map { AppShortcutOptionsCollection(SeatOptions($0), title: "Section") }
        func check(_ options: some AppShortcutOptionsCollectionSpecification<String>, _ count: Int) {
            let order = options.compactMap { ($0.dynamicOptionsProvider as? SeatOptions)?.index }
            #expect(order == Array(0..<count))
        }
        check(Options.buildBlock(o[0]), 1)
        check(Options.buildBlock(o[0], o[1]), 2)
        check(Options.buildBlock(o[0], o[1], o[2]), 3)
        check(Options.buildBlock(o[0], o[1], o[2], o[3]), 4)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4]), 5)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5]), 6)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6]), 7)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7]), 8)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8]), 9)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9]), 10)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9], o[10]), 11)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9], o[10], o[11]), 12)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9], o[10], o[11], o[12]), 13)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9], o[10], o[11], o[12], o[13]), 14)
        check(Options.buildBlock(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9], o[10], o[11], o[12], o[13], o[14]), 15)
    }

    @Test func summaryCasesPreserveTheFallbackAtEverySupportedArity() {
        typealias Cases = ParameterSummaryCaseBuilder<Intent, Int>
        let s = (0..<15).map { number in
            Cases.buildExpression(Choice(number) { Summary(ParameterSummaryString("Section " + String(number)), table: "Seats") })
        }
        let fallback = ParameterSummaryDefaultCaseCondition<Intent, Int, Summary> { Summary("Choose a section") }
        let pair = Choice([2, 3]) { Summary("Balcony") }
        #expect(pair.values == [2, 3] && pair.summary.string?.format == "Balcony")
        func checkCases<T>(_ group: ParameterSummaryTupleCaseCondition<Intent, Int, T>, _ count: Int) {
            let items = Array(Mirror(reflecting: group.cases).children.map(\.value))
            let values = items.compactMap { ($0 as? Choice)?.values.first }
            #expect(items.count == count + 1 && values == Array(0..<count))
            let last = items.last as? ParameterSummaryDefaultCaseCondition<Intent, Int, Summary>
            #expect(last?.summary.string?.format == "Choose a section")
        }
        checkCases(Cases.buildBlock(s[0], fallback), 1)
        checkCases(Cases.buildBlock(s[0], s[1], fallback), 2)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], fallback), 3)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], fallback), 4)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], fallback), 5)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], fallback), 6)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], fallback), 7)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], fallback), 8)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], fallback), 9)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], fallback), 10)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10], fallback), 11)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10], s[11], fallback), 12)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10], s[11], s[12], fallback), 13)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10], s[11], s[12], s[13], fallback), 14)
        checkCases(Cases.buildBlock(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10], s[11], s[12], s[13], s[14], fallback), 15)
        typealias When = ParameterSummaryWhenCondition<Intent, Summary, Summary>
        let compact = When(widgetFamily: .equalTo, .systemSmall) { pair.summary } otherwise: { fallback.summary }
        let large = When(widgetFamily: .oneOf, [.systemLarge, .systemMedium]) { s[0].summary } otherwise: { fallback.summary }
        #expect(compact.whenSummary.string?.format == "Balcony" && large.whenSummary.table == "Seats")
        #expect(large.otherwiseSummary.string?.format == compact.otherwiseSummary.string?.format)
        let paths = IntentParameterSummary<SeatPicker> { \SeatPicker.$section }
        #expect(paths.additionalParameterKeyPaths.count == 1)
    }

    @available(*, deprecated)
    @Test func shortcutPhrasesTitlesAndParameterizedChoicesRetainTheirPresentation() {
        struct Empty: AppShortcutsContent {}
        struct Provider: AppShortcutsProvider {
            static var appShortcuts: [AppShortcut] {}
        }
        #expect(Empty().appShortcuts.isEmpty && Provider.shortcutTileColor == .blue && Provider.appShortcuts.isEmpty)
        typealias Parameter = IntentParameter<String>
        typealias Path = KeyPath<SeatPicker, Parameter>
        typealias Label = AppShortcutParameterPresentationTitleString<SeatPicker, String, Parameter, Path>
        typealias Description = AppShortcutParameterPresentationSummaryString<SeatPicker, String, Parameter, Path>
        let path: Path = \SeatPicker.$section
        let label: Label = "Book \(path)"
        let title = AppShortcutParameterPresentationTitle(specific: label, generic: "Book", table: "Seats")
        let generic: Label = "Book"
        let description: Description = "Select"
        #expect(title.specific.format == "Book ${0}" && generic.format == Label(String("Book")).format)
        #expect(description.format == Description(String("Select")).format)
        let phrase: AppShortcutPhrase<SeatPicker> = "Choose"
        let first = AppShortcut(intent: SeatPicker(), phrases: [phrase])
        let second = AppShortcut(intent: SeatPicker(), phrases: [AppShortcutPhrase(String("Pick"))])
        let combined = AppShortcutsBuilder.buildArray([AppShortcutsBuilder.buildEither(first: [first]),
                                                       AppShortcutsBuilder.buildEither(second: [second])])
        #expect(combined.flatMap(\.phrases) == ["Choose", "Pick"])
    }

    @Test func intentAndEntityTraitsSupportTheSameSetOperations() {
        func exercise<T: SetAlgebra>(_ member: T) where T.Element == T {
            var set = T()
            let original = set
            let inserted = set.insert(member)
            #expect(inserted.inserted && inserted.memberAfterInsert == member)
            #expect(set.union(original) == member && set.intersection(member) == member)
            #expect(set.symmetricDifference(member) == original)
            let previous = set.update(with: member)
            #expect(previous == member)
            set.formSymmetricDifference(member)
            set.formUnion(member)
            set.formIntersection(member)
            let removed = set.remove(member)
            #expect(removed == member && set == original)
        }
        exercise(AppIntentTraits.tool)
        exercise(AppEntityTraits.generable)
        #expect(!PhotoAssetEntity.isAssistantOnly && !AssetKind.isAssistantOnly)
    }

    @Test func dependencyOverridesStayLocalWhileProvidersLoad() async throws {
        let manager = AppDependencyManager()
        let fallback = AppDependency<String>(key: "label", manager: manager, default: "Unknown")
        #expect(fallback.projectedValue === fallback && fallback.wrappedValue == "Unknown")
        let label: @Sendable () throws -> String = { "Balcony" }
        manager.add(key: "label", dependency: label)
        #expect(fallback.wrappedValue == "Balcony")
        fallback.wrappedValue = "Garden"
        let another = AppDependency<String>(key: "label", manager: manager, default: "None")
        #expect(fallback.wrappedValue == "Garden" && another.wrappedValue == "Balcony")
        let number: @Sendable () async throws -> Int = { 8 }
        manager.add(key: "row", dependency: number)
        let row = AppDependency<Int>(key: "row", manager: manager, default: 0)
        try await row.load()
        #expect(row.wrappedValue == 8)
        let pending = AppDependency<Int>(key: "other", manager: manager, default: { () async throws -> Int in 5 })
        try await pending.load()
        #expect(pending.wrappedValue == 5)
    }
}
