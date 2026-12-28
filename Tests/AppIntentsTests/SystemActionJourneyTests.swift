@testable import AppIntents
import Foundation
import Testing

private struct StockWidget: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Stock widget"
}

private struct StockControl: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Stock control"
}

private struct CatalogRoute: TargetContentProvidingIntent, CustomIntentMigratedAppIntent {
    static let title: LocalizedStringResource = "Catalog"
    static let intentClassName = "LegacyCatalog"
}

private struct StockDetails: OpenIntent, TargetContentProvidingIntent {
    static let title: LocalizedStringResource = "Details"
    var target = RackEntity(id: "s2")
}

private struct SelectGenre: OpenIntent {
    static let title: LocalizedStringResource = "Select genre"
    var target = GenreEnum.fiction
}

private struct RemoveRacks: DeleteIntent {
    static let title: LocalizedStringResource = "Remove racks"
    var entities = [RackEntity(id: "s1"), RackEntity(id: "s4")]
    func perform() async throws -> some IntentResult & ReturnsValue<Int> { .result(value: target.count) }
}

private struct FindRacks: ShowInAppSearchResultsIntent {
    struct Receipt: IntentResult { var value: Never? { nil } }
    static let title: LocalizedStringResource = "Find racks"
    var criteria = EntityCollectionSearchCriteria(entities: EntityCollection<RackEntity>(identifiers: ["s1"]))
    let events = IntentLog()
    func perform() async throws -> Receipt {
        events.record("search")
        return Receipt()
    }
}

private struct PreviewClip: PlayVideoIntent {
    static let title: LocalizedStringResource = "Preview clip"
    static let supportedCategories: [VideoCategory] = [.freeform]
    var term = ""
    func perform() async throws -> some IntentResult & ReturnsValue<String> { .result(value: term) }
}

private struct WarehouseActions: AppIntentsPackage {}

private struct StockRefresh: LongRunningIntent, CancellableIntent {
    static let title: LocalizedStringResource = "Refresh"
    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        let count = try await performBackgroundTask(options: .requiresGPU) { 3 }
        return .result(value: count)
    }
}

@Suite struct SystemActionJourneyTests {
    @Test func configurationIntentsCannotBeRunAsOrdinaryActions() async throws {
        let activity = NSUserActivity(activityType: "inventory.widget")
        #expect(activity.widgetConfigurationIntent(of: StockWidget.self) == nil)
        await #expect(throws: AppIntentError.self) { try await StockWidget().perform() }
        await #expect(throws: AppIntentError.self) { try await StockControl().perform() }
        #expect(String(localized: Never.title).isEmpty)
        #expect(WarehouseActions.includedPackages.isEmpty)
        #expect(PlainIntent.description == nil)
        #expect(PlainIntent.parameterSummary is IntentParameterSummary<PlainIntent>)
        let targets: IntentExecutionTargets = [.main, .appIntentsExtension, .widgetKitExtension]
        #expect(PlainIntent.allowedExecutionTargets == targets && targets == .default)
        #expect(targets.rawValue == 7 && targets.subtracting(.main).rawValue == 6)
    }

    @Test func migratedAndTypedContentCanBeOpenedAndDeletedInProcess() async throws {
        let old = CatalogRoute()
        let current = StockDetails()
        let replacement = IntentDeprecation(replacedBy: StockDetails.self)
        #expect(replacement.replacedBy == StockDetails.self)
        let migration = IntentDeprecation(message: "Use details", replacedBy: StockDetails.self)
        #expect(String(localized: migration.message) == "Use details")
        #expect(old.contentIdentifier == "LegacyCatalog")
        #expect(current.contentIdentifier == StockDetails.persistentIdentifier)
        #expect(StockDetails.openAppWhenRun && SelectGenre.openAppWhenRun)
        _ = try await old.perform()
        _ = try await current.perform()
        _ = try await SelectGenre().perform()
        let deletion = RemoveRacks()
        #expect(deletion.target.map(\.id) == ["s1", "s4"])
        let removed = try await deletion(donate: false)
        #expect(removed == 2)
    }

    @Test func searchAndPlaybackActionsExposeTheForegroundExecutionContext() async throws {
        let query = FindRacks()
        try await query(donate: false)
        #expect(query.events.events == ["search"])
        let _: Void = FindRacks.searchScopes
        #expect(FindRacks.openAppWhenRun && PreviewClip.openAppWhenRun)
        #expect(StringSearchScope.persistentIdentifier == "StringSearchScope" && VideoCategory.persistentIdentifier == "VideoCategory")
        let context = query.systemContext
        #expect(context.locale == Locale.current && !context.isVoiceOnly && context.preciseTimestamp == nil)
        #expect(!IntentModes.foreground(.deferred).contains(.foreground))
        try await query.continueInForeground("Search", alwaysConfirm: false)
        let error = query.needsToContinueInForegroundError("Continue", alwaysConfirm: false)
        #expect(error.localizedDescription == "Continue")
        let decision = try await HoldBookIntent().requestToContinueInForeground("Continue") { "Ready" }
        #expect(decision == "Ready")
        var clip = PreviewClip()
        clip.term = "Workshop"
        let result = try await clip(donate: false)
        #expect(result == "Workshop")
    }

    @Test func cancelledRefreshReportsAUserCancellationToBothHandlers() async throws {
        let intent = StockRefresh()
        let count = try await intent(donate: false)
        #expect(count == 3 && LongRunningTaskOptions(rawValue: 1) == .requiresGPU)
        let log = IntentLog()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await intent.withIntentCancellationHandler {
                try await intent.performBackgroundTask(operation: {
                    try Task.checkCancellation()
                    return 2
                }, onCancel: { log.record($0 == .userCancelled ? "userCancelled" : "other") })
            } onCancel: { log.record($0 == .userCancelled ? "userCancelled" : "other") }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(log.events == ["userCancelled", "userCancelled"])
        #expect(IntentCancellationReason.timeout != .userCancelled)
    }

    @Test func customDescriptionsKeepTheOriginalErrorCategory() {
        let location = AppIntentError.PermissionRequired.location()
        let precise = AppIntentError.PermissionRequired.location(precise: true)
        let detailed = AppIntentError(predefinedError: precise, description: "Exact location required")
        #expect(location != precise && detailed == precise)
        #expect(detailed.localizedDescription == "Exact location required")
        let erased: any Error = detailed
        #expect(precise ~= erased)
        #expect(!(AppIntentError.restartPerform ~= erased))
        let issue = AppIntentError(description: "Offline")
        #expect(issue.localizedDescription == "Offline" && issue != detailed)
    }
}
