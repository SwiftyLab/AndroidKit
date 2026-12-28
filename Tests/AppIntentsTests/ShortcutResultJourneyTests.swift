@testable import AppIntents
import Foundation
import Testing

private struct ShowRack: AppIntent {
    static let title: LocalizedStringResource = "Show rack"
    @Parameter(title: "Rack") var shelf: RackEntity
    @Parameter(title: "Row") var row: Int

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let dependency = IntentParameterDependency<ShowRack>(\.$shelf, \.$row)
        guard let projection = dependency.wrappedValue else { throw AppIntentError(description: "Missing rack") }
        return .result(value: "\(projection.shelf.id)/\(projection.row)")
    }
}

@Suite struct ShortcutResultJourneyTests {
    private let dialog = IntentDialog(full: "Shelf available", supporting: "Open", systemImageName: "book")

    private func makeIntent(_ id: String = "s7", _ row: Int = 3) -> ShowRack {
        let action = ShowRack()
        action.shelf = RackEntity(id: id)
        action.row = row
        return action
    }

    private func verify(_ intent: (any AppIntent)?) async throws {
        let action = try #require(intent as? ShowRack)
        let row = try await action(donate: false)
        #expect(row == "s7/3")
    }

    @Test func typedAndErasedNextActionsRetainTheirInputs() async throws {
        let show = makeIntent()
        let plain: IntentResultContainer<Never, ShowRack, Never, Never> = .result(opensIntent: show)
        let typed: IntentResultContainer<Int, ShowRack, Never, Never> = .result(value: 3, opensIntent: show)
        let erased: IntentResultContainer<Int, Never, Never, Never> = .result(value: 3, opensIntent: show)
        let action: IntentResultContainer<Never, ShowRack, Never, IntentDialog> = .result(opensIntent: show, dialog: dialog)
        let next: IntentResultContainer<Never, Never, Never, IntentDialog> = .result(opensIntent: show, dialog: dialog)
        let first: IntentResultContainer<Int, ShowRack, Never, IntentDialog> = .result(value: 3, opensIntent: show, dialog: dialog)
        let second: IntentResultContainer<Int, Never, Never, IntentDialog> = .result(value: 3, opensIntent: show, dialog: dialog)
        #expect([typed.value, erased.value, first.value, second.value] == [3, 3, 3, 3])
        #expect(action.dialog?.systemImageName == "book" && next.dialog?.systemImageName == "book")
        #expect(first.dialog?.supporting.map { String(localized: $0) } == "Open")
        #expect(second.dialog.map { String(localized: $0.full) } == "Shelf available")
        let actions: [(any AppIntent)?] = [plain.opensIntent, typed.opensIntent, erased.nextIntent, action.opensIntent,
                                           next.nextIntent, first.opensIntent, second.nextIntent]
        for item in actions { try await verify(item) }
    }

    @Test func actionButtonsPreserveActivityRoutingWithoutBecomingNextActions() async throws {
        let show = makeIntent()
        let text = IntentDialog(full: "Open shelf", systemImageName: "book")
        let labeled: IntentResultContainer<Never, Never, Never, IntentDialog> = .result(actionButtonIntent: show, dialog: text)
        let linked: IntentResultContainer<Never, Never, Never, Never> = .result(actionButtonIntent: show, activityIdentifier: "s7")
        let both: IntentResultContainer<Never, Never, Never, IntentDialog> =
            .result(actionButtonIntent: show, activityIdentifier: "s7", dialog: text)
        let value: IntentResultContainer<Int, Never, Never, Never> = .result(value: 3, actionButtonIntent: show)
        let spoken: IntentResultContainer<Int, Never, Never, IntentDialog> = .result(value: 3, actionButtonIntent: show, dialog: text)
        let route: IntentResultContainer<Int, Never, Never, Never> = .result(value: 3, actionButtonIntent: show, activityIdentifier: "s7")
        #expect(labeled.activityIdentifier == nil && value.nextIntent == nil)
        #expect([linked.activityIdentifier, both.activityIdentifier, route.activityIdentifier] == ["s7", "s7", "s7"])
        #expect([value.value, spoken.value, route.value] == [3, 3, 3])
        #expect(spoken.dialog?.systemImageName == "book" && both.dialog?.supporting == nil)
        for button in [labeled.actionButtonIntent, linked.actionButtonIntent, both.actionButtonIntent,
                       value.actionButtonIntent, spoken.actionButtonIntent, route.actionButtonIntent] {
            try await verify(button)
        }
    }

    @Test func finishingASnippetPreservesTheReturnedValueAndNextAction() async throws {
        typealias Result<V: _IntentValue, D> = IntentResultContainer<V, Never, _SnippetIntentContainer, D>
        let finish = EmptySnippetIntent()
        let show = makeIntent()
        let a: Result<Never, Never> = .result(snippetIntent: finish)
        let b: Result<Never, IntentDialog> = .result(dialog: dialog, snippetIntent: finish)
        let c: Result<Int, Never> = .result(value: 3, snippetIntent: finish)
        let d: Result<Int, IntentDialog> = .result(value: 3, dialog: dialog, snippetIntent: finish)
        let e: Result<Never, IntentDialog> = .result(opensIntent: show, dialog: dialog, snippetIntent: finish)
        let f: Result<Int, Never> = .result(value: 3, opensIntent: show, snippetIntent: finish)
        #expect([c.value, d.value, f.value] == [3, 3, 3])
        #expect(b.dialog?.systemImageName == "book" && d.dialog?.systemImageName == "book")
        try await verify(e.nextIntent)
        try await verify(f.nextIntent)
        for box in [a.snippetIntent, b.snippetIntent, c.snippetIntent, d.snippetIntent, e.snippetIntent, f.snippetIntent] {
            let snippet = try #require(box?.intent as? EmptySnippetIntent)
            let result = try await snippet.perform()
            #expect(result.snippetIntent == nil && result.nextIntent == nil)
        }
        EmptySnippetIntent.reload()
        #expect(EmptySnippetIntent.parameterSummary.additionalParameterKeyPaths.isEmpty)
    }

    @Test func projectionsAreScopedToExecutionAndDonationDeletionHonorsIdentity() async throws {
        let dependency = IntentParameterDependency<ShowRack>(\.$shelf, \.$row)
        let same = IntentParameterDependency<ShowRack>(\.$shelf, \.$row)
        let other = IntentParameterDependency<ShowRack>(\.$row, \.$shelf)
        #expect(Set([dependency, same, other]).count == 2)
        let first = makeIntent("s-\(UUID())")
        let second = makeIntent("s-\(UUID())")
        #expect(dependency.wrappedValue == nil)
        await #expect(throws: AppIntentError.self) { try await first.perform() }
        let result = try await first._run(donate: false)
        #expect(result.value == "\(first.shelf.id)/3" && dependency.wrappedValue == nil)
        let manager = IntentDonationManager.shared
        let a = first.donate()
        let b = try await manager.donate(intent: first, result: result)
        let c = second.donate()
        let d = first.donate(result: result)
        let ids = try await manager.deleteDonations(matching: .donationIdentifiers([d, a]))
        #expect(ids == [a, d])
        let entity = try await manager.deleteDonations(matching: .entityIdentifier(EntityIdentifier(for: first.shelf)))
        #expect(entity == [b])
        let group = try await manager.deleteDonations(matching: .entityIdentifiers([EntityIdentifier(for: first.shelf),
                                                                                  EntityIdentifier(for: second.shelf)]))
        #expect(group == [c])
    }
}
