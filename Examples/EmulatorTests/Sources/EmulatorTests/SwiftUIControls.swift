import SwiftUI
import UIKit

@MainActor
func showSwiftUIControls(in window: UIWindow, done: @escaping @MainActor () -> Void) {
    Task { @MainActor in
        do {
            let host = ControlHost(window: window)
            try host.fields()
            try host.cards()
            try host.rows()
            host.show(WorkshopOptions {
                DispatchQueue.main.async {
                    host.show(WorkshopDays {
                        DispatchQueue.main.async {
                            host.show(WorkshopEditor { DispatchQueue.main.async { done() } })
                        }
                    })
                }
            })
        } catch {
            report("FAIL \(error)")
        }
    }
}

/// Mount each fixture in the app's actual window. Field edits use UIKit's input APIs so the same tests
/// can cover secure input and delegate callbacks without depending on the emulator's keyboard layout.
@MainActor
private struct ControlHost {
    unowned let window: UIWindow

    func show<Content: View>(_ content: Content) {
        let controller = UIHostingController(rootView: content)
        controller.safeAreaRegions = []
        window.rootViewController = controller
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }

    private func descendants<T: UIView>(_ type: T.Type) -> [T] {
        var result: [T] = []
        func visit(_ view: UIView) {
            if let match = view as? T { result.append(match) }
            for child in view.subviews { visit(child) }
        }
        visit(window.rootViewController!.view)
        return result
    }

    private var labels: [String] {
        descendants(UILabel.self).compactMap { $0.attributedText?.string ?? $0.text }
    }

    func fields() throws {
        var name = "", code = "", notes = ""
        var submitted = false
        let first = Date(timeIntervalSince1970: 1_893_456_000)
        let last = first.addingTimeInterval(86_400)
        var date = first
        var tint = UIColor.red.cgColor
        show(Form {
            Section("Guest") {
                TextField("Name", text: Binding(get: { name }, set: { name = $0 }))
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.done)
                    .onSubmit { submitted = true }
                SecureField("Code", text: Binding(get: { code }, set: { code = $0 }))
                    .keyboardType(.numberPad)
                TextEditor(text: Binding(get: { notes }, set: { notes = $0 })).frame(height: 70)
            }
            Section("Preferences") {
                DatePicker("Arrival", selection: Binding(get: { date }, set: { date = $0 }),
                           in: first...last, displayedComponents: .date)
                    .datePickerStyle(.compact)
                ColorPicker("Ink", selection: Binding(get: { tint }, set: { tint = $0 }), supportsOpacity: false)
            }
        }.formStyle(.grouped))

        let inputs = descendants(UITextField.self)
        try check("SwiftUI.Form", !descendants(UIScrollView.self).isEmpty && inputs.count == 2)
        let field = inputs.first { $0.placeholder == "Name" }
        field?.insertText("Morgan")
        field?.deleteBackward()
        field?.insertText("\n")
        try check("SwiftUI.TextField", name == "Morga" && submitted && field?.returnKeyType == .done)
        let secure = inputs.first { $0.isSecureTextEntry }
        secure?.insertText("17")
        try check("SwiftUI.SecureField", code == "17" && secure?.keyboardType == .numberPad)
        let editor = descendants(UITextView.self).first
        editor?.insertText("Clay\nInk")
        try check("SwiftUI.TextEditor", notes == "Clay\nInk" && editor?.text == notes)
        let picker = descendants(UIDatePicker.self).first
        picker?.setDate(last, animated: false)
        picker?.sendActions(for: .valueChanged)
        try check("SwiftUI.DatePicker", date == last && picker?.minimumDate == first && picker?.datePickerMode == .date)
        let well = descendants(UIColorWell.self).first
        well?.selectedColor = .blue
        well?.sendActions(for: .valueChanged)
        try check("SwiftUI.ColorPicker", well?.supportsAlpha == false && UIColor(cgColor: tint).isEqual(UIColor.blue))
    }

    func cards() throws {
        var opened: URL?
        let route = URL(string: "workshop://guide")!
        show(VStack(spacing: 12) {
            GroupBox("Class details") {
                LabeledContent("Duration", value: "90 minutes")
                Divider()
                Gauge(value: 0.75) { Text("Capacity") }.gaugeStyle(.linearCapacity)
                ProgressView(value: 3, total: 4) { Text("Reserved") } currentValueLabel: { Text("75%") }
            }
            Label("Tools included", systemImage: "checkmark")
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Supplies")
                .accessibilityHint("Provided by the studio")
                .accessibilityIdentifier("materials")
            ControlGroup {
                Link("Guide", destination: route)
                ShareLink(item: "Clay workshop") { Text("Invite") }
            }
            ContentUnavailableView {
                Text("No other sessions")
            } description: {
                Text("Try another day")
            }
            .frame(height: 128)
        }
        .frame(width: 310)
        .environment(\.openURL, OpenURLAction { url in
            opened = url
            return .handled
        }))

        let texts = labels
        try check("SwiftUI.GroupBox", texts.contains("Class details"))
        try check("SwiftUI.LabeledContent", texts.contains("Duration") && texts.contains("90 minutes"))
        try check("SwiftUI.Gauge", texts.contains("Capacity"))
        try check("SwiftUI.ProgressView", texts.contains("Reserved") && texts.contains("75%")
                  && descendants(UIProgressView.self).contains { $0.progress == 0.75 })
        let element = descendants(UIView.self).first { $0.accessibilityIdentifier == "materials" }
        try check("SwiftUI.Label", texts.contains("Tools included") && element?.isAccessibilityElement == true
                  && element?.accessibilityLabel == "Supplies" && element?.accessibilityHint == "Provided by the studio")
        let controls = descendants(UIControl.self)
        let link = controls.first { $0.accessibilityLabel == "Guide" }
        try check("SwiftUI.ControlGroup", texts.contains("Guide") && texts.contains("Invite") && controls.count >= 2)
        link?.sendActions(for: .touchUpInside)
        try check("SwiftUI.Link", opened == route)
        try check("SwiftUI.ShareLink", controls.contains { $0 !== link && $0.isEnabled && !$0.bounds.isEmpty })
        try check("SwiftUI.ContentUnavailableView", texts.contains("No other sessions") && texts.contains("Try another day"))
    }

    private struct Topic: Identifiable {
        let id: String
        var children: [Topic]?
    }

    func rows() throws {
        let topics = [Topic(id: "Printing", children: [Topic(id: "Woodcuts")]), Topic(id: "Ceramics")]
        show(List {
            Section {
                OutlineGroup(topics, children: \.children) { Text($0.id) }
            } header: { Text("Agenda") }
            ForEach(0..<24) { Text("Session \($0)") }
        })
        let rows = labels
        try check("SwiftUI.List", rows.contains("Session 0") && rows.contains("Session 23")
                  && descendants(UIScrollView.self).contains { $0.contentSize.height > $0.bounds.height })
        try check("SwiftUI.Section", rows.contains { $0.lowercased() == "agenda" })
        try check("SwiftUI.OutlineGroup", rows.contains("Printing") && rows.contains("Ceramics") && !rows.contains("Woodcuts"))
        show(Table(topics) {
            TableColumn("Topic", value: \.id)
            TableColumn("Tracks") { Text("\($0.children?.count ?? 0) tracks") }
        }.environment(\.horizontalSizeClass, .regular))
        let columns = labels
        try check("SwiftUI.Table", columns.contains("Topic") && columns.contains("Printing") && columns.contains("1 tracks"))
    }
}

/// The runner advances only after SwiftUI has observed the new value of each binding.
private func changed(_ control: String, _ accepted: Bool, screen: String) {
    guard accepted else { report("FAIL SwiftUI.\(control)"); return }
    report("PASS SwiftUI.\(control)")
    report("screen swift-\(screen)")
}

private struct WorkshopOptions: View {
    @State private var reminder = false
    @State private var session = 0
    @State private var places = 1
    @State private var placeEdits: [Bool] = []
    @State private var level = 0.0
    @State private var applied = false
    @State private var expanded = false
    let next: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Toggle("Reminder", isOn: $reminder)
                .frame(width: 300, height: 64)
                .onChange(of: reminder) { _, on in changed("Toggle", on, screen: "toggle") }
            Picker("Session", selection: $session) {
                Text("Early").tag(0)
                Text("Noon").tag(1)
                Text("Late").tag(2)
            }
            .pickerStyle(.segmented)
            .frame(width: 300, height: 64)
            .onChange(of: session) { _, index in changed("Picker", index == 2, screen: "picker") }
            Stepper(value: $places, in: 1...2, label: { Text("Places \(places)") }, onEditingChanged: { editing in
                placeEdits.append(editing)
            })
                .frame(width: 300, height: 64)
                .onChange(of: places) { _, count in changed("Stepper", count == 2, screen: "stepper") }
            Slider(value: $level, in: 0...1, label: { Text("Experience") }, ticks: {
                SliderTick(0.0)
                SliderTick(0.5)
                SliderTick(0.75)
                SliderTick(1.0)
            })
            .frame(width: 300, height: 64)
            .onChange(of: level) { _, value in changed("Slider", value == 0.75, screen: "slider") }
            Menu {
                Button("Reset") { applied = false }
            } label: {
                Text(applied ? "Saved" : "Save options").frame(width: 240, height: 44)
            } primaryAction: {
                applied = true
            }
            .frame(width: 300, height: 64)
            .onChange(of: applied) { _, saved in changed("Menu", saved, screen: "menu") }
            DisclosureGroup("Details", isExpanded: $expanded) {
                Text("Bring an apron")
            }
            .frame(width: 300, height: 64)
            .onChange(of: expanded) { _, open in changed("DisclosureGroup", open, screen: "details") }
            Button {
                guard reminder, session == 2, places == 2, placeEdits == [true, false], level == 0.75, applied, expanded else {
                    report("FAIL SwiftUI.Button lost options")
                    return
                }
                report("PASS SwiftUI.Button")
                next()
            } label: {
                Text("Pick a day").frame(width: 240, height: 44)
            }
            .buttonStyle(.borderedProminent)
            .frame(width: 300, height: 64)
        }
        .onAppear { report("screen swift-options") }
    }
}

private struct WorkshopDays: View {
    @State private var days: Set<DateComponents> = []
    let next: () -> Void

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    var body: some View {
        // A fixed lower bound makes the calendar start in January 2100, a six-week month.
        MultiDatePicker("Day", selection: $days, in: Date(timeIntervalSince1970: 4_102_444_800)...)
            .environment(\.calendar, calendar)
            .environment(\.locale, Locale(identifier: "en_US"))
            .frame(width: 315)
            .onAppear { report("screen swift-calendar") }
            .onChange(of: days) { _, selection in
                guard selection.count == 1, let day = selection.first, day.year == 2100, day.month == 1, day.day == 13 else {
                    report("FAIL SwiftUI.MultiDatePicker \(selection)")
                    return
                }
                report("PASS SwiftUI.MultiDatePicker")
                next()
            }
    }
}

private struct WorkshopEditor: View {
    @State private var mode = EditMode.inactive
    @State private var name = "Draft"
    let done: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            EditButton()
                .environment(\.editMode, $mode)
                .frame(width: 300, height: 64)
                .onChange(of: mode) { _, mode in changed("EditButton", mode.isEditing, screen: "edited") }
            RenameButton()
                .renameAction { if mode.isEditing { name = "Clay workshop" } }
                .frame(width: 300, height: 64)
                .onChange(of: name) { _, name in changed("RenameButton", name == "Clay workshop", screen: "renamed") }
            GroupBox("Saved workshop") { Text(name) }.frame(width: 300, height: 256)
            Button {
                guard mode.isEditing, name == "Clay workshop" else { report("FAIL SwiftUI edits"); return }
                done()
            } label: {
                Text("Done").frame(width: 240, height: 44)
            }
            .buttonStyle(.borderedProminent)
            .frame(width: 300, height: 64)
        }
        .onAppear { report("screen swift-editing") }
    }
}
