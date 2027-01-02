import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct InsetTitle: ViewModifier {
    func body(content: Content) -> some View { content.padding(6) }
}

@MainActor private final class TaskHistory {
    var loads: [Int] = []
    var appearances = 0
}

private struct PagedTitle: View {
    var page: Int
    var history: TaskHistory
    var body: some View {
        Text("Page \(page)")
            .task(name: "Initial", file: #fileID, line: #line) { @MainActor in history.appearances += 1 }
            .task(id: page, name: "Load", file: #fileID, line: #line) { @MainActor in history.loads.append(page) }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ListTransactionJourneyTests {
    @Test func stylesPreserveOrderAndHonorIndividualInsets() throws {
        let picked = State<Set<Int>>(initialValue: [1])
        let leading = EdgeInsets(top: 4, leading: 64, bottom: 4, trailing: 8)
        let item = Text("File").tag(1).listRowInsets(leading)
            .listRowSeparator(.hidden, edges: .bottom).listRowSeparatorTint(.red)
            .deleteDisabled(true).moveDisabled(true).selectionDisabled()
        let list = List(selection: picked.projectedValue) {
            Section(header: Text("First"), footer: Text("End")) { item }
            Section { Text("Next") }
            Section(header: Text("Second")) { Text("Item") }
            Section { Text("Other") } footer: { Text("After") }
            Section(footer: Text("Total")) { Text("Last") }
        }
        let decorated = list.listRowSpacing(4).listSectionSpacing(8 as CGFloat).headerProminence(.increased)
            .listSectionSeparator(.hidden).listSectionIndexVisibility(.visible)
            .sectionIndexLabel(Text("A")).sectionIndexLabel(String("B"))
            .listSectionSeparatorTint(.green).listSectionMargins(.horizontal, 8)
            .scrollIndicatorsFlash(onAppear: true).scrollIndicatorsFlash(trigger: 1)
            .invalidatableContent().menuActionDismissBehavior(.automatic)
            .itemProvider { nil }.layoutDirectionBehavior(.fixed)
        let styles = [
            AnyView(decorated.listStyle(.automatic)), AnyView(decorated.listStyle(.grouped)),
            AnyView(decorated.listStyle(.inset)), AnyView(decorated.listStyle(.sidebar))
        ]
        for style in styles {
            let host = Hosted(style)
            let file = try #require(host.frame(of: "File"))
            let next = try #require(host.frame(of: "Next"))
            let last = try #require(host.frame(of: "Last"))
            #expect(file.minX > next.minX)
            #expect(file.maxY < next.minY && next.maxY < last.minY)
            #expect(host.texts.filter { ["File", "Next", "Item", "Other", "Last"].contains($0) }
                == ["File", "Next", "Item", "Other", "Last"])
            #expect(picked.wrappedValue == [1])
        }
    }

    @Test func platformSpecificScrollAnnouncementsPreserveTheAccessibleLabel() throws {
        let name = "Archive"
        let key = LocalizedStringKey("Archive")
        let status = LocalizedStringResource("Archive")
        let title = Text(name).accessibilityLabel(name)
            .accessibilityInputLabels([Text(name)], isEnabled: true)
            .accessibilityInputLabels([key], isEnabled: true)
            .accessibilityInputLabels([name], isEnabled: false)
            .accessibilityActivationPoint(UnitPoint.center).accessibilityActivationPoint(CGPoint.zero)
            .accessibilityActivationPoint(UnitPoint.top, isEnabled: false)
            .accessibilityActivationPoint(CGPoint.zero, isEnabled: true)
        let host = Hosted(title.accessibilityScrollStatus(Text(name), isEnabled: true)
            .accessibilityScrollStatus(name, isEnabled: true)
            .accessibilityScrollStatus(key, isEnabled: true)
            .accessibilityScrollStatus(status, isEnabled: false))
        let element = try #require(host.all(_AccessibilityView.self).first)
        #expect(element.isAccessibilityElement && element.accessibilityLabel == name)
        #expect(host.texts == [name])
    }

    @Test func animationCompletionObservesTheNewPage() async {
        var transition = Transaction()
        #expect(transition.dismissBehavior.raw == DismissBehavior.interactive.raw)
        #expect(transition.scrollTargetAnchor == nil && !transition.scrollPositionUpdatePreservesVelocity)
        transition.dismissBehavior = .destructive
        transition.scrollTargetAnchor = .center
        transition.scrollPositionUpdatePreservesVelocity = true
        #expect(transition.dismissBehavior.raw == DismissBehavior.destructive.raw)
        #expect(transition.scrollTargetAnchor == .center && transition.scrollPositionUpdatePreservesVelocity)
        let page = State(initialValue: 1)
        var completed: [Int] = []
        transition.addAnimationCompletion { completed.append(page.wrappedValue) }
        let binding = page.projectedValue.transaction(transition)
        binding.wrappedValue = 2
        #expect(completed.isEmpty)
        let inset = InsetTitle().animation(.default).transaction { $0.disablesAnimations = true }
        let host = Hosted(Text("Page \(page.wrappedValue)").modifier(inset)
            .transaction(value: page.wrappedValue) { $0.disablesAnimations = true }
            .transaction({ $0.disablesAnimations = true }, body: { $0.padding(8) })
            .ignoresSafeArea(.all, edges: .top, alignment: .top))
        await host.settle(until: { !completed.isEmpty })
        #expect(host.texts == ["Page 2"])
        #expect(completed == [2])
    }

    @Test func namedTasksOnlyReloadWhenTheirIdentifierChanges() async {
        let history = TaskHistory()
        let host = Hosted(PagedTitle(page: 1, history: history))
        await host.settle(until: { history.appearances == 1 && history.loads == [1] })
        host.controller.rootView = PagedTitle(page: 1, history: history)
        await host.settle()
        host.controller.rootView = PagedTitle(page: 2, history: history)
        await host.settle(until: { history.loads.count >= 2 })
        #expect(history.appearances == 1 && history.loads == [1, 2])
        #expect(host.texts == ["Page 2"])
    }
}
}
