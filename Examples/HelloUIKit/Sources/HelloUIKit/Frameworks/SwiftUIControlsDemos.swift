import SwiftUI
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var swiftUIControls: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Gauges and progress", subtitle: "Gauge labels, ProgressView labels and a timer") {
                swiftUIControlsHosting { SwiftUIControlsGaugeDemo() }
            },
            FrameworkDemo(title: "Grouped content", subtitle: "GroupBox, LabeledContent, ControlGroup and a collapsible Section") {
                swiftUIControlsHosting { SwiftUIControlsGroupingDemo() }
            },
            FrameworkDemo(title: "Dates", subtitle: "DatePicker components and MultiDatePicker") {
                swiftUIControlsHosting { SwiftUIControlsDatesDemo() }
            },
            FrameworkDemo(title: "Editable list", subtitle: "EditButton, onDelete and onMove") {
                swiftUIControlsHosting { SwiftUIControlsEditingDemo() }
            },
            FrameworkDemo(title: "Outline", subtitle: "OutlineGroup over a tree of folders") {
                swiftUIControlsHosting { SwiftUIControlsOutlineDemo() }
            },
            FrameworkDemo(title: "Custom container", subtitle: "ForEach(subviews:) and Group(subviews:)") {
                swiftUIControlsHosting { SwiftUIControlsContainerDemo() }
            },
            FrameworkDemo(title: "Menu styles and date formats", subtitle: "A custom MenuStyle, menu control groups, timer and offset formats") {
                swiftUIControlsHosting { SwiftUIControlsMenuStyleDemo() }
            },
        ]
    }
}

/// The view in a hosting controller, on systems that have every API these demos use.
@MainActor private func swiftUIControlsHosting<V: View>(_ make: () -> V) -> UIViewController {
    if #available(iOS 18.0, *) {
        return UIHostingController(rootView: make())
    }
    return UIViewController()
}

@available(iOS 18.0, *)
private struct SwiftUIControlsGaugeDemo: View {
    @State private var level = 0.4
    @State private var start = Date()

    var body: some View {
        Form {
            Section("Gauge") {
                Gauge(value: level) { Text("Level") } currentValueLabel: { Text("\(Int(level * 100))%") }
                Gauge(value: level, in: 0...1) { Text("Capacity") } currentValueLabel: { Text("\(Int(level * 100))") } minimumValueLabel: { Text("0") } maximumValueLabel: { Text("100") }
                Slider(value: $level, in: 0...1, step: 0.05) { Text("Level") }
            }
            Section("Progress") {
                ProgressView(value: level) { Text("Downloading") } currentValueLabel: { Text("\(Int(level * 100))%") }
                ProgressView(timerInterval: start...start.addingTimeInterval(60), countsDown: true) { Text("One minute") }
                ProgressView("Working")
            }
        }
    }
}

@available(iOS 18.0, *)
private struct SwiftUIControlsGroupingDemo: View {
    @State private var expanded = true
    @State private var bold = false

    var body: some View {
        List {
            Section {
                GroupBox("Account") {
                    LabeledContent("Name", value: "Sample User")
                    LabeledContent("Plan") { Text("Basic").foregroundStyle(.secondary) }
                    LabeledContent("Storage", value: 0.72, format: .percent)
                }
                ControlGroup {
                    Button("Cut") {}
                    Button("Copy") {}
                    Button("Paste") {}
                }
                Toggle("Bold", isOn: $bold)
            }
            Section(isExpanded: $expanded) {
                Text("Tap the header to fold this section.")
                Text("Its rows hide while it is collapsed.")
            } header: {
                Text("Collapsible section")
            }
        }
    }
}

@available(iOS 18.0, *)
private struct SwiftUIControlsDatesDemo: View {
    @State private var date = Date()
    @State private var days: Set<DateComponents> = []

    var body: some View {
        Form {
            Section("DatePicker") {
                DatePicker("Date and time", selection: $date)
                DatePicker("Time only", selection: $date, displayedComponents: .hourAndMinute)
                DatePicker("Date only", selection: $date, displayedComponents: .date)
            }
            Section("MultiDatePicker") {
                MultiDatePicker("Days", selection: $days)
                Text("\(days.count) days chosen")
            }
        }
    }
}

@available(iOS 18.0, *)
private struct SwiftUIControlsEditingDemo: View {
    @State private var fruits = ["Apples", "Bananas", "Cherries", "Dates", "Elderberries"]

    var body: some View {
        List {
            HStack {
                Text("\(fruits.count) fruits")
                Spacer()
                EditButton()
            }
            ForEach(fruits, id: \.self) { Text($0) }
                .onDelete { fruits.remove(atOffsets: $0) }
                .onMove { fruits.move(fromOffsets: $0, toOffset: $1) }
        }
    }
}

private struct SwiftUIControlsTreeItem: Identifiable {
    let id: String
    var children: [SwiftUIControlsTreeItem]?
}

@available(iOS 18.0, *)
private struct SwiftUIControlsOutlineDemo: View {
    private let tree = [
        SwiftUIControlsTreeItem(id: "Documents", children: [
            SwiftUIControlsTreeItem(id: "Notes.txt"),
            SwiftUIControlsTreeItem(id: "Projects", children: [SwiftUIControlsTreeItem(id: "Plan.md")]),
        ]),
        SwiftUIControlsTreeItem(id: "Pictures", children: [SwiftUIControlsTreeItem(id: "Beach.png")]),
        SwiftUIControlsTreeItem(id: "Readme.txt"),
    ]

    var body: some View {
        List {
            OutlineGroup(tree, children: \.children) { item in
                Label(item.id, systemImage: item.children == nil ? "doc" : "folder")
            }
        }
    }
}

@available(iOS 18.0, *)
private struct SwiftUIControlsCardStack<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 12) {
            Group(subviews: content) { subviews in
                Text("\(subviews.count) cards").font(.headline)
            }
            ForEach(subviews: content) { subview in
                subview
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.blue.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding()
    }
}

@available(iOS 18.0, *)
private struct SwiftUIControlsContainerDemo: View {
    var body: some View {
        ScrollView {
            SwiftUIControlsCardStack {
                Text("First card")
                Text("Second card")
                ForEach(1..<4) { Text("Generated card \($0)") }
            }
        }
    }
}
