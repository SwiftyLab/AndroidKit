// Intents as apps declare them: parameters, a parameter summary with conditions, modes, results that open
// another intent, a protocol that wraps `perform()`, and what the requests that need the system do on Android.

import AppIntents
import Foundation
import Testing

/// A protocol that implements `perform()` around the conformer's own method, as apps do to log every intent.
protocol LoggedIntent: AppIntent where PerformResult == InnerResult {
    associatedtype InnerResult
    var log: IntentLog { get }
    func performLogged() async throws -> InnerResult
}

final class IntentLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storedEvents: [String] = []
    var events: [String] { lock.withLock { storedEvents } }
    func record(_ event: String) { lock.withLock { storedEvents.append(event) } }
}

extension LoggedIntent {
    func perform() async throws -> InnerResult {
        log.record("start \(Self.self)")
        do {
            let result = try await performLogged()
            log.record("finish")
            return result
        } catch {
            log.record("fail")
            throw error
        }
    }
}

struct OpenCatalogIntent: AppIntent, LoggedIntent {
    static let title: LocalizedStringResource = "Open Catalog"
    static let description = IntentDescription("Opens the catalog.")

    let log = IntentLog()

    func performLogged() async throws -> some IntentResult & OpensIntent {
        guard let url = URL(string: "https://example.org/catalog") else { throw CatalogError.badURL }
        return .result(opensIntent: OpenURLIntent(url))
    }
}

enum CatalogError: Error, CustomLocalizedStringResourceConvertible {
    case badURL

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .badURL: "The catalog couldn't be opened."
        }
    }
}

struct HoldBookIntent: AppIntent, ProgressReportingIntent, ForegroundContinuableIntent {
    static let title: LocalizedStringResource = "Hold a Book"
    static let description = IntentDescription("Puts a book on hold at the library.")

    static var parameterSummary: some ParameterSummary {
        When(\.$copies, .hasAnyValue) {
            When(\.$pickupDate, .hasAnyValue) {
                Summary("Hold \(\.$book) for \(\.$copies) on \(\.$pickupDate)") {
                    \.$searchTerm
                }
            } otherwise: {
                Summary("Hold \(\.$book) for \(\.$copies)") {
                    \.$pickupDate
                    \.$searchTerm
                }
            }
        } otherwise: {
            Summary("Hold \(\.$book)") {
                \.$copies
                \.$pickupDate
                \.$searchTerm
            }
        }
    }

    static let supportedModes: IntentModes = [.foreground(.dynamic)]
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    @Parameter(title: "Book")
    var book: BookEntity?

    @Parameter(title: "Copies", description: "How many copies to hold.")
    var copies: Int?

    @Parameter(title: "Pickup Date")
    var pickupDate: Date?

    @Parameter(title: "Search Term", inputConnectionBehavior: .never)
    var searchTerm: String?

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        progress.totalUnitCount = 2
        // A non-mutating method sets parameters: they're classes.
        if copies == nil { copies = 1 }
        guard let book else {
            throw needsToContinueInForegroundError("Open the app to pick a book?")
        }
        return .result(dialog: "Held \(book.title) for \(copies ?? 1).")
    }
}

struct OpenLinkIntent: AppIntent {
    static let title = LocalizedStringResource("Open Link", comment: "The name of an action.")
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: LocalizedStringResource("Link", comment: "A field's name."))
    var url: URL

    init() {}

    init(url: URL) {
        self.url = url
    }

    @MainActor
    func perform() async throws -> some IntentResult { .result() }
}

/// Asks for parameter values through a protocol, as apps do to test intents without the system's UI.
protocol ValueAsking {
    func requestValue<Value>(forParameter parameter: IntentParameter<Value>, dialog: LocalizedStringResource)
        async throws -> Value.ValueType
    func requestDisambiguation<Value>(
        forParameter parameter: IntentParameter<Value>, among values: [Value.ValueType],
        dialog: LocalizedStringResource
    ) async throws -> Value.ValueType
}

/// A snippet view, standing in for a SwiftUI view: AppIntents takes views of any type without SwiftUI.
struct LoanCard {
    let title: String
}

/// An intent with a defaulted parameter, whose results show a snippet or nothing, as `some ShowsSnippetView`.
struct RenewLoanIntent: AppIntent {
    static let title: LocalizedStringResource = "Renew a Loan"

    @Parameter(title: "Weeks", default: 2)
    var weeks: Int?

    @Parameter(title: "Note")
    var note: String?

    func perform() async throws -> some IntentResult & ShowsSnippetView {
        guard let weeks else { throw CatalogError.badURL }
        try await requestConfirmation(actionName: .continue, dialog: "Renew?", showDialogAsPrompt: false) {
            LoanCard(title: "\(weeks) weeks")
        }
        return .result(dialog: "Renewed.", view: LoanCard(title: "\(weeks) weeks"))
    }

    func emptySnippet() -> some IntentResult & ShowsSnippetView {
        .result()
    }

    func cardOnly() -> some IntentResult & ShowsSnippetView {
        .result(view: LoanCard(title: "Card"))
    }

    func cardFromClosure() -> some IntentResult & ShowsSnippetView {
        .result(dialog: "Here.") { LoanCard(title: "Closure") }
    }
}

struct SystemValueAsker: ValueAsking {
    func requestValue<Value>(forParameter parameter: IntentParameter<Value>, dialog: LocalizedStringResource)
        async throws -> Value.ValueType
    {
        try await parameter.requestValue(IntentDialog(dialog))
    }

    func requestDisambiguation<Value>(
        forParameter parameter: IntentParameter<Value>, among values: [Value.ValueType],
        dialog: LocalizedStringResource
    ) async throws -> Value.ValueType {
        try await parameter.requestDisambiguation(among: values, dialog: IntentDialog(dialog))
    }
}

final class CannedValueAsker: ValueAsking, @unchecked Sendable {
    private var answers: [ObjectIdentifier: [Any]] = [:]

    func provide<Value>(_ values: Value.ValueType..., forParameter parameter: IntentParameter<Value>) {
        answers[ObjectIdentifier(parameter), default: []] += values.map { $0 as Any }
    }

    func requestValue<Value>(forParameter parameter: IntentParameter<Value>, dialog: LocalizedStringResource)
        async throws -> Value.ValueType
    {
        guard var queued = answers[ObjectIdentifier(parameter)], let next = queued.first as? Value.ValueType else {
            throw CatalogError.badURL
        }
        queued.removeFirst()
        answers[ObjectIdentifier(parameter)] = queued
        return next
    }

    func requestDisambiguation<Value>(
        forParameter parameter: IntentParameter<Value>, among values: [Value.ValueType],
        dialog: LocalizedStringResource
    ) async throws -> Value.ValueType {
        guard let first = values.first else { throw CatalogError.badURL }
        return first
    }
}

@Suite struct IntentShapeTests {
    @Test func parametersStartUnsetAndKeepWhatTheyreSet() {
        let intent = HoldBookIntent()
        #expect(intent.copies == nil)
        #expect(intent.$copies.valueState == .unset)
        #expect(intent.$copies.isOptional)
        #expect(String(localized: intent.$copies.title) == "Copies")
        intent.copies = 3
        #expect(intent.copies == 3)
        #expect(intent.$copies.valueState == .set(3))
        #expect(intent.$searchTerm.inputConnectionBehavior == .never)
    }

    @Test func nonOptionalParameterSetInInit() {
        let url = URL(string: "https://example.org/a")!
        let intent = OpenLinkIntent(url: url)
        #expect(intent.url == url)
        #expect(!intent.$url.isOptional)
        #expect(OpenLinkIntent.supportedModes == .foreground)
        #expect(!OpenLinkIntent.isDiscoverable)
    }

    @Test func defaultsOfTheIntentProtocol() {
        #expect(OpenCatalogIntent.supportedModes == .background)
        #expect(OpenCatalogIntent.authenticationPolicy == .alwaysAllowed)
        #expect(OpenCatalogIntent.isDiscoverable)
        #expect(OpenCatalogIntent.persistentIdentifier == "OpenCatalogIntent")
        #expect(HoldBookIntent.supportedModes == [.foreground(.dynamic)])
        #expect(String(localized: HoldBookIntent.description.descriptionText) == "Puts a book on hold at the library.")
    }

    @Test func wrappedPerformRunsTheInnerOne() async throws {
        let intent = OpenCatalogIntent()
        let result = try await intent.perform()
        #expect(intent.log.events == ["start OpenCatalogIntent", "finish"])
        let container = result as? IntentResultContainer<Never, Never, Never, Never>
        #expect((container?.nextIntent as? OpenURLIntent)?.url.absoluteString == "https://example.org/catalog")
    }

    @Test func performSetsParametersAndReturnsItsDialog() async throws {
        let intent = HoldBookIntent()
        intent.book = BookEntity(id: "b1", title: "Gardens", rating: nil)
        let result = try await intent.perform()
        #expect(intent.copies == 1)
        let container = result as? IntentResultContainer<Never, Never, Never, IntentDialog>
        #expect(container?.dialog.map { String(localized: $0.full) } == "Held Gardens for 1.")
    }

    @Test func continuingInTheForegroundEndsPerform() async {
        let intent = HoldBookIntent()
        await #expect(throws: AppIntentError.self) { try await intent.perform() }
        #expect(intent.systemContext.currentMode == .foreground)
        #expect(!intent.systemContext.currentMode.canContinueInForeground)
    }

    @Test func requestsThatNeedTheSystemThrow() async {
        let intent = HoldBookIntent()
        let asker: any ValueAsking = SystemValueAsker()
        await #expect(throws: AppIntentError.self) {
            _ = try await asker.requestValue(forParameter: intent.$copies, dialog: "How many?")
        }
        await #expect(throws: AppIntentError.self) {
            _ = try await asker.requestDisambiguation(forParameter: intent.$book, among: [], dialog: "Which one?")
        }
        await #expect(throws: AppIntentError.self) { try await intent.requestConfirmation(dialog: "Sure?") }
        await #expect(throws: AppIntentError.self) { _ = try await intent.$copies.requestConfirmation(for: 2) }
    }

    @Test func answersKeyedByParameterIdentity() async throws {
        let intent = HoldBookIntent()
        let asker = CannedValueAsker()
        asker.provide(4, forParameter: intent.$copies)
        let copies: Int = try await asker.requestValue(forParameter: intent.$copies, dialog: "How many?")
        #expect(copies == 4)
        await #expect(throws: CatalogError.self) {
            _ = try await asker.requestValue(forParameter: HoldBookIntent().$copies, dialog: "How many?")
        }
    }

    @Test func parameterSummaryKeepsItsSentence() {
        let summary = IntentParameterSummary<HoldBookIntent>("Hold \(\.$book) for \(\.$copies)") { \.$searchTerm }
        #expect(summary.string?.format == "Hold ${0} for ${1}")
        let book: PartialKeyPath<HoldBookIntent> = \.$book
        let copies: PartialKeyPath<HoldBookIntent> = \.$copies
        let searchTerm: PartialKeyPath<HoldBookIntent> = \.$searchTerm
        #expect(summary.string?.parameterKeyPaths == [book, copies])
        #expect(summary.additionalParameterKeyPaths == [searchTerm])
        _ = HoldBookIntent.parameterSummary
    }

    @Test func resultFactories() {
        let value: IntentResultContainer<Int, Never, Never, Never> = .result(value: 3)
        #expect(value.value == 3)
        let dialog: IntentResultContainer<String, Never, Never, IntentDialog> = .result(value: "a", dialog: "Done")
        #expect(dialog.value == "a")
        #expect(String(localized: dialog.dialog!.full) == "Done")
        let both = IntentDialog(full: "Long", supporting: "Short")
        #expect(String(localized: both.supporting!) == "Short")
    }

    @Test func clearingAParameterUnsetsIt() {
        let intent = RenewLoanIntent()
        #expect(intent.weeks == 2)
        #expect(intent.$weeks.valueState == .unset)
        intent.weeks = 5
        #expect(intent.$weeks.valueState == .set(5))
        intent.weeks = nil
        #expect(intent.$weeks.valueState == .unset)
        #expect(intent.weeks == 2)
        intent.note = "Soon"
        intent.note = nil
        #expect(intent.$note.valueState == .unset)
        #expect(intent.note == nil)
    }

    @Test func snippetResultsWithoutSwiftUI() async throws {
        let intent = RenewLoanIntent()
        await #expect(throws: AppIntentError.self) { _ = try await intent.perform() }
        let empty = intent.emptySnippet() as? IntentResultContainer<Never, Never, Never, Never>
        #expect(empty != nil)
        let card = intent.cardOnly() as? IntentResultContainer<Never, Never, _SnippetViewContainer, Never>
        #expect((card?.snippetView?.view as? LoanCard)?.title == "Card")
        let closure = intent.cardFromClosure() as? IntentResultContainer<Never, Never, _SnippetViewContainer, IntentDialog>
        #expect((closure?.snippetView?.view as? LoanCard)?.title == "Closure")
        #expect(closure?.dialog.map { String(localized: $0.full) } == "Here.")
    }

    @Test func errorsDescribeThemselves() {
        #expect(String(localized: CatalogError.badURL.localizedStringResource) == "The catalog couldn't be opened.")
        let error: any Error = HoldBookIntent().needsToContinueInForegroundError("Open?")
        #expect((error as? AppIntentError)?.dialog.map { String(localized: $0.full) } == "Open?")
    }
}
