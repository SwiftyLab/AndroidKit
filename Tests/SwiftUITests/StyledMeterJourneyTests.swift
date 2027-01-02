import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct ForwardingProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View { ProgressView(configuration) }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct StyledMeterJourneyTests {
    @Test func gaugesExposeOnlyTheValuesTheirStyleDisplays() {
        let gauge = Gauge(value: 7.0, in: 2...12) {
            Text("Fuel")
        } currentValueLabel: {
            Text("7")
        } minimumValueLabel: {
            Text("2")
        } maximumValueLabel: {
            Text("12")
        }
        #expect(gauge.fraction == 0.5)
        let styles: [(AnyView, Set<String>)] = [
            (AnyView(gauge.gaugeStyle(.automatic)), ["Fuel", "7", "2", "12"]),
            (AnyView(gauge.gaugeStyle(.accessoryLinear)), ["7", "2", "12"]),
            (AnyView(gauge.gaugeStyle(.accessoryLinearCapacity)), ["Fuel", "7"]),
            (AnyView(gauge.gaugeStyle(.accessoryCircular)), ["7", "2", "12"]),
            (AnyView(gauge.gaugeStyle(.accessoryCircularCapacity)), ["7"])
        ]
        for (style, expected) in styles {
            let host = Hosted(style)
            #expect(Set(host.texts) == expected)
            #expect(host.frames(of: "7").count == 1)
        }
    }

    @Test func determinateProgressKeepsTheFractionAndIndeterminateStylesShowSpinners() {
        let progress = Progress(totalUnitCount: 20)
        progress.completedUnitCount = 5
        let known = Hosted(VStack {
            ProgressView(progress).progressViewStyle(.automatic)
            ProgressView(value: 6.0, total: 8).progressViewStyle(LinearProgressViewStyle(tint: .blue))
            ProgressView(value: 2.0) { Text("Complete") }.progressViewStyle(ForwardingProgressStyle())
            ProgressView().progressViewStyle(.linear)
        })
        #expect(known.all(UIProgressView.self).map(\.progress) == [0.25, 0.75, 1, 0])
        #expect(known.texts == ["Complete"])
        let pending = Hosted(VStack {
            ProgressView(LocalizedStringKey("Export")).progressViewStyle(.circular)
            ProgressView(LocalizedStringResource("Import")).progressViewStyle(CircularProgressViewStyle(tint: .red))
            ProgressView { Text("Save") }.progressViewStyle(.automatic)
        })
        let spinners = pending.all(UIActivityIndicatorView.self)
        #expect(spinners.count == 3 && spinners.allSatisfy { $0.isAnimating })
        #expect(pending.texts == ["Export", "Import", "Save"])
    }

    @Test func finishedTimerIntervalsRenderBothDirectionsAtTheirEndpoints() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let interval = start...start.addingTimeInterval(65)
        let host = Hosted(VStack {
            ProgressView(timerInterval: interval, countsDown: false)
            ProgressView(timerInterval: interval) { Text("Left") }
            ProgressView(timerInterval: interval, countsDown: false) {
                Text("Status")
            } currentValueLabel: {
                Text("Ready")
            }
        })
        #expect(host.all(UIProgressView.self).map(\.progress) == [1, 0, 1])
        #expect(host.texts.contains("0:00") && host.texts.contains("1:05"))
        #expect(host.texts.contains("Left") && host.texts.contains("Ready"))
    }

    @Test func pickerStylesAgreeOnSelectionAndPaletteWritesTheSelectedTag() throws {
        let value = State(initialValue: 22)
        let picker = Picker("Color", selection: value.projectedValue) {
            Text("Red").tag(11)
            Text("Blue").tag(22)
        }
        let variants = [
            AnyView(picker.pickerStyle(.automatic)), AnyView(picker.pickerStyle(.menu)),
            AnyView(picker.pickerStyle(.wheel)), AnyView(picker.pickerStyle(.inline)),
            AnyView(picker.pickerStyle(.navigationLink))
        ]
        for variant in variants {
            let host = Hosted(variant)
            #expect(host.texts.contains("Color") && host.texts.contains("Blue"))
            #expect(!host.texts.contains("Red"))
        }
        let host = Hosted(picker.pickerStyle(.palette))
        let segments = try #require(host.all(UISegmentedControl.self).first)
        #expect(segments.numberOfSegments == 2 && segments.selectedSegmentIndex == 1)
        segments.selectedSegmentIndex = 0
        segments.sendActions(for: .valueChanged)
        #expect(value.wrappedValue == 11)
    }

    @Test func rebuildingAStyleConfigurationRetainsLabelsAndToggleBindings() async throws {
        let title = LabelStyleConfiguration.Title(view: Text("Title"))
        let icon = LabelStyleConfiguration.Icon(view: Text("Icon"))
        let label = Label(LabelStyleConfiguration(title: title, icon: icon))
        let labels = Hosted(VStack {
            label.labelStyle(.automatic)
            label.labelStyle(.titleOnly)
            label.labelStyle(.iconOnly)
            label.labelStyle(.titleAndIcon)
        })
        #expect(labels.texts == ["Icon", "Title", "Title", "Icon", "Icon", "Title"])
        let enabled = State(initialValue: false)
        let configuration = ToggleStyleConfiguration(label: .init(view: Text("Enable")), binding: enabled.projectedValue)
        #expect(!configuration.isMixed)
        let toggle = Toggle(configuration)
        let button = Hosted(toggle.toggleStyle(.button))
        await button.tap(text: "Enable")
        #expect(enabled.wrappedValue)
        let switches = Hosted(VStack {
            toggle.toggleStyle(.switch)
            toggle.toggleStyle(SwitchToggleStyle(tint: .green))
        })
        let controls = switches.all(UISwitch.self)
        try #require(controls.count == 2)
        #expect(controls.allSatisfy { $0.isOn })
        controls[1].setOn(false, animated: false)
        controls[1].sendActions(for: .valueChanged)
        #expect(!enabled.wrappedValue && !configuration.isOn)
    }

    @Test func tickBuildersRetainEveryMarkInNumericOrder() {
        typealias Builder = SliderTickBuilder<Double>
        let marks = (0...9).map { SliderTick(Double($0)) }
        let last = SliderTick(LocalizedStringResource("High"), 9.0)
        #expect(marks[9] == last && marks[9].id == last.id)
        #expect(marks[0] < last)
        let generated = SliderTickContentForEach([3.0, 1.0, 2.0], id: \.self) { SliderTick($0) }
        #expect(generated._tickValues == [1, 2, 3])
        let missing: SliderTick<Double>? = nil
        #expect(Builder.buildIf(missing)._tickValues.isEmpty)
        #expect(Builder.buildIf(Optional(last))._tickValues == [9])
        let results: [[Double]] = [
            Builder.buildBlock()._tickValues,
            Builder.buildBlock(marks[0])._tickValues,
            Builder.buildBlock(marks[1], marks[0])._tickValues,
            Builder.buildBlock(marks[0], marks[1], marks[2], marks[3], marks[4])._tickValues,
            Builder.buildBlock(marks[0], marks[1], marks[2], marks[3], marks[4], marks[5])._tickValues,
            Builder.buildBlock(marks[0], marks[1], marks[2], marks[3], marks[4], marks[5], marks[6])._tickValues,
            Builder.buildBlock(marks[0], marks[1], marks[2], marks[3], marks[4], marks[5], marks[6], marks[7])._tickValues,
            Builder.buildBlock(marks[0], marks[1], marks[2], marks[3], marks[4], marks[5], marks[6], marks[7], marks[8])._tickValues,
            Builder.buildBlock(marks[0], marks[1], marks[2], marks[3], marks[4], marks[5], marks[6], marks[7], marks[8], last)._tickValues
        ]
        for (values, count) in zip(results, [0, 1, 2, 5, 6, 7, 8, 9, 10]) {
            #expect(values == (0..<count).map { Double($0) })
        }
    }
}
}
