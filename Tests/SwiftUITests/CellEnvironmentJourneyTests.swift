import Combine
import Foundation
import Observation
import QuartzCore
import Testing
@testable import SwiftUI
@testable import UIKit

private final class CounterStore: ObservableObject {
    @Published var value = 0
}

private final class IdentifiedItem: Observable, Identifiable {
    let id = 12
    var quantity = 1
}

private struct CounterPanel: View {
    @EnvironmentObject var store: CounterStore
    @Environment(\.navigationLinkIndicatorVisibility) var visibility
    var update: (Int) -> Void
    var feedback: (Int, Int) -> Void
    var confirm: () -> Void

    var body: some View {
        let value = $store.value
        VStack {
            Button("Increment") { value.wrappedValue += 1 }
            Text("Count \(store.value)")
            Text(visibility == .hidden ? "Hidden" : "Visible")
        }
        .onChange(of: store.value, perform: update)
        .sensoryFeedback(trigger: store.value) { confirm(); return nil }
        .sensoryFeedback(trigger: store.value) { old, new in feedback(old, new); return nil }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct CellEnvironmentJourneyTests {
    @Test func environmentBindingChangesTriggerFeedbackAndLifecycleHandlers() async {
        let observed = ObservedObject(initialValue: CounterStore())
        var updates: [Int] = []
        var pairs: [[Int]] = []
        var count = 0
        let panel = CounterPanel(update: { updates.append($0) }, feedback: { pairs.append([$0, $1]) }, confirm: { count += 1 })
        let hosted = Hosted(panel.environmentObject(observed.wrappedValue).navigationLinkIndicatorVisibility(.hidden))
        await hosted.settle()
        #expect(hosted.texts.contains("Hidden"))
        await hosted.tap(text: "Increment")
        await hosted.settle()
        #expect(observed.wrappedValue.value == 1 && hosted.texts.contains("Count 1"))
        #expect(pairs == [[0, 1]] && updates == [1] && count == 1)
    }

    @Test func observableProjectionAndEnvironmentDefaultsHaveStableIdentity() {
        let item = IdentifiedItem()
        var projected = Bindable(projectedValue: Bindable(item).projectedValue)
        projected.update()
        projected.quantity.wrappedValue = 4
        #expect(item.quantity == 4 && projected.id == item.id)
        let selected = State<Int?>()
        #expect(selected.wrappedValue == nil)
        let env = EnvironmentValues()
        #expect(env.accessibilityShowButtonShapes == UIAccessibility.buttonShapesEnabled)
        #expect(env.buttonRepeatBehavior == .automatic)
        #expect(env.keyboardShortcut == nil)
        #expect(env.navigationLinkIndicatorVisibility == .automatic)
        #expect(LayoutDirection(UITraitEnvironmentLayoutDirection(LayoutDirection.rightToLeft)) == .rightToLeft)
        #expect(ColorSchemeContrast(UIAccessibilityContrast.high) == .increased)
    }

    @Test func cellConfigurationRetainsMarginsBackgroundAndMinimumSize() async throws {
        let original = UIHostingConfiguration { Text("Edition") }
            .margins(.all, 5).minSize(width: 140, height: 60)
        var state = UICellConfigurationState(traitCollection: UITraitCollection())
        state.isSelected = true
        let selected = original.background(Color.blue).updated(for: state)
        let highlighted = selected.background { Color.red }
        #expect(highlighted.margins.leading == 5)
        #expect(highlighted.minWidth == 140 && highlighted.minHeight == 60)
        let hosted = Hosted(highlighted.rootView)
        await hosted.settle()
        #expect(hosted.texts.contains("Edition"))
        let background = try #require(hosted.shapeFrames().first)
        #expect(background.width >= 140 && background.height >= 60)
    }

    @Test func builderBranchesAndLazyStacksKeepTheirContentOrder() async throws {
        let pair = TupleView((Text("Start"), Text("End")))
        let optional = ViewBuilder.buildIf(Optional(Text("Choice")))
        let visible = ViewBuilder.buildLimitedAvailability(Text("Available"))
        let rows = ViewBuilder.buildArray([Text("Line A"), Text("Line B")])
        let identity = EmptyModifier.identity.environment(\.isEnabled, true)
        let hosted = Hosted(LazyVStack(alignment: .leading, spacing: 8) {
            LazyHStack(alignment: .center, spacing: 4) { pair }.frame(height: 32)
            optional
            visible.modifier(identity)
            rows
            ViewBuilder.buildBlock()
        })
        await hosted.settle()
        let a = try #require(hosted.frame(of: "Line A"))
        let b = try #require(hosted.frame(of: "Line B"))
        #expect(a.midY < b.midY)
        let start = try #require(hosted.frame(of: "Start"))
        let end = try #require(hosted.frame(of: "End"))
        #expect(start.midX < end.midX)
        #expect(hosted.texts.contains("Choice") && hosted.texts.contains("Available"))
    }

    @Test func listAndPickerOverloadsMountExpandableRows() async {
        let selected = State<Int?>()
        let open = State(initialValue: true)
        let hosted = Hosted(List(selection: selected.projectedValue) {
            Section(LocalizedStringKey("Chapters"), isExpanded: open.projectedValue) {
                Text("Chapter one")
            }
            Section(LocalizedStringResource("Options"), isExpanded: open.projectedValue) {
                Stepper(onIncrement: {}, onDecrement: {}) { Text("Pages") }
                Picker(selection: Binding.constant(1), label: Text("Theme")) {
                    Text("Light").tag(1)
                    Text("Dark").tag(2)
                }
            }
        })
        await hosted.settle()
        #expect(hosted.texts.contains("Chapter one"))
        #expect(hosted.texts.contains("Pages"))
        #expect(hosted.texts.contains("Theme"))
    }

    @Test func visualEffectsUseProjectedTranslationAndPreserveLayout() throws {
        var matrix = CATransform3DIdentity
        matrix.m41 = 12
        matrix.m42 = 10
        matrix.m14 = 0.1
        let projection = ProjectionTransform(matrix)
        #expect(!projection.isAffine && projection.m31 == 12 && projection.m32 == 10)
        let hosted = Hosted(Color.green.frame(width: 60, height: 40)
            .visualEffect { content, _ in
                content.transformEffect(projection)
                    .rotation3DEffect(.zero, axis: (0, 0, 1))
                    .blendMode(.multiply)
            })
        let frame = try #require(hosted.shapeFrames().first)
        #expect(frame.size == CGSize(width: 60, height: 40))
        let drag = DragGesture.Value(time: .distantPast, location: .zero, startLocation: .zero, translation: .zero,
                                     velocity: .zero, predictedEndLocation: .zero, predictedEndTranslation: .zero)
        var moved = drag
        moved.translation = CGSize(width: 12, height: 10)
        #expect(moved != drag)
        let turn = RotateGesture.Value(time: drag.time, rotation: .zero, velocity: .zero, startAnchor: .center, startLocation: .zero)
        var rotated = turn
        rotated.rotation = .degrees(90)
        #expect(rotated != turn)
    }
}
}
