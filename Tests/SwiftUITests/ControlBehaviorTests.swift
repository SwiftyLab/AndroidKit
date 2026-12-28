// lint-allow: description: Axis's description is the case name, as on iOS.
import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct Node: Identifiable {
    let id: String
    var children: [Node]?
}

private struct ExpandableSectionHost: View {
    @State var open = false
    var body: some View {
        List {
            Section(isExpanded: $open) {
                Text("Hidden row")
            } header: {
                Text("Header")
            }
        }
    }
}

private struct CardStack<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack {
            ForEach(subviews: content) { subview in
                subview
            }
            Group(subviews: content) { subviews in
                Text("Count \(subviews.count)")
            }
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ControlBehaviorTests {
    @Test func collectionMoveAndRemoveOffsets() {
        var letters = ["a", "b", "c", "d", "e"]
        letters.move(fromOffsets: IndexSet([0, 1]), toOffset: 4)
        #expect(letters == ["c", "d", "a", "b", "e"])
        letters.remove(atOffsets: IndexSet([0, 4]))
        #expect(letters == ["d", "a", "b"])
    }

    @Test func editActionsCombine() {
        let all = EditActions<[Int]>.all
        #expect(all.contains(.delete) && all.contains(.move))
        #expect(EditMode.active.isEditing && !EditMode.inactive.isEditing && EditMode.transient.isEditing)
    }

    @Test func datePickerComponentsChooseTheMode() {
        #expect(DatePickerComponents.date.mode == .date)
        #expect(DatePickerComponents.hourAndMinute.mode == .time)
        #expect(DatePickerComponents([.date, .hourAndMinute]).mode == .dateAndTime)
    }

    @Test func multiDatePickerTogglesDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let day = _MultiDateCalendar.day(Date(timeIntervalSince1970: 86_400 * 10), in: calendar)
        var selection: Set<DateComponents> = []
        _MultiDateCalendar.toggle(&selection, day)
        #expect(_MultiDateCalendar.contains(selection, day))
        _MultiDateCalendar.toggle(&selection, day)
        #expect(!_MultiDateCalendar.contains(selection, day))
    }

    @Test func timerTextAndFraction() {
        #expect(_timerText(65, showsHours: false) == "1:05")
        #expect(_timerText(3_725, showsHours: false) == "1:02:05")
        #expect(_timerText(5, showsHours: true) == "0:00:05")
        let key: LocalizedStringKey = "\(3.14159, specifier: "%.2f")"
        #expect(key.arguments == ["3.14"])
    }

    @Test func sliderTicksBuildSortedValues() {
        @SliderTickBuilder<Double> func marks() -> some SliderTickContent<Double> {
            SliderTick(0.5)
            SliderTick(0.0)
            SliderTick("Full", 1.0)
        }
        #expect(marks()._tickValues == [0.0, 0.5, 1.0])
    }

    @Test func groupBoxAndLabeledContentShowTheirParts() {
        let hosted = Hosted(VStack {
            GroupBox("Settings") { Text("Inside") }
            LabeledContent("Name", value: "Value")
            Gauge(value: 0.5) { Text("Level") }
        })
        #expect(hosted.texts.contains("Settings"))
        #expect(hosted.texts.contains("Inside"))
        #expect(hosted.texts.contains("Name"))
        #expect(hosted.texts.contains("Value"))
        #expect(hosted.texts.contains("Level"))
    }

    @Test func styleModifiersKeepTheContent() {
        let hosted = Hosted(VStack {
            Gauge(value: 0.5) { Text("Level") }.gaugeStyle(.linearCapacity)
            GroupBox("Box") { Text("Inside") }.groupBoxStyle(.automatic)
            LabeledContent("Name", value: "Value").labeledContentStyle(.automatic)
            Form { Text("Row") }.formStyle(.grouped)
        }.renameAction {})
        for text in ["Level", "Box", "Inside", "Name", "Value", "Row"] { #expect(hosted.texts.contains(text), "\(text)") }
    }

    @Test func editModeIsTheEnvironmentsBinding() {
        var environment = EnvironmentValues()
        #expect(environment.editMode == nil)
        var mode = EditMode.active
        environment.editMode = Binding(get: { mode }, set: { mode = $0 })
        #expect(environment.editMode?.wrappedValue == .active)
        environment.editMode?.wrappedValue = .inactive
        #expect(mode == .inactive)
    }

    @Test func progressViewShowsItsLabels() {
        let hosted = Hosted(ProgressView(value: 3, total: 4) { Text("Copying") } currentValueLabel: { Text("75%") })
        #expect(hosted.texts.contains("Copying"))
        #expect(hosted.texts.contains("75%"))
    }

    @Test func outlineGroupShowsRootsAndExpandsChildren() async {
        let tree = [Node(id: "Root", children: [Node(id: "Leaf", children: nil)])]
        let hosted = Hosted(VStack { OutlineGroup(tree, children: \.children) { Text($0.id) } })
        #expect(hosted.texts.contains("Root"))
        #expect(!hosted.texts.contains("Leaf"))
    }

    @Test func customContainerSeesEachSubview() {
        let hosted = Hosted(CardStack {
            Text("First")
            Text("Second")
            Text("Third")
        })
        #expect(hosted.texts.contains("First"))
        #expect(hosted.texts.contains("Third"))
        #expect(hosted.texts.contains("Count 3"))
    }

    @Test func collapsedSectionHidesItsRows() async {
        let hosted = Hosted(ExpandableSectionHost())
        #expect(hosted.texts.contains("Header"))
        #expect(!hosted.texts.contains("Hidden row"))
        await hosted.tap(text: "Header")
        await hosted.settle()
        #expect(hosted.texts.contains("Hidden row"))
    }

    @Test func toggleOverSourcesWritesEveryBinding() {
        var a = false, b = true
        let sources = [Binding(get: { a }, set: { a = $0 }), Binding(get: { b }, set: { b = $0 })]
        let mixed = _sourcesBinding(sources, \.self)
        #expect(!mixed.wrappedValue)
        mixed.wrappedValue = true
        #expect(a && b)
    }

    @Test func formatterBindingParsesNumbers() {
        var number = 1
        let formatter = NumberFormatter()
        let text = _formatterBinding(Binding(get: { number }, set: { number = $0 }), formatter)
        #expect(text.wrappedValue == "1")
        text.wrappedValue = "42"
        #expect(number == 42)
    }

    @Test func smallValueAdditions() {
        #expect(ContentSizeCategory.small < .large)
        #expect(ContentSizeCategory.accessibilityLarge >= .extraLarge)
        #expect(ContentSizeCategory(UIContentSizeCategory.large) == .large)
        #expect(Axis.horizontal.description == "horizontal")
        var rect = CGRect(x: 1, y: 2, width: 3, height: 4)
        rect.animatableData = AnimatablePair(AnimatablePair(5, 6), AnimatablePair(7, 8))
        #expect(rect == CGRect(x: 5, y: 6, width: 7, height: 8))
        #expect(Text.LineStyle(nsUnderlineStyle: [.single, .patternDash])?.pattern == .dash)
        #expect(Text.LineStyle(nsUnderlineStyle: []) == nil)
        #expect(KeyboardShortcut("s", modifiers: .command, localization: .custom) == KeyboardShortcut("s"))
    }
}
}
