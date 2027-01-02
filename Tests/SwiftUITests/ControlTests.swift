import Foundation
import Testing
import Rasterizer
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct TapCounter: View {
    @State var count = 0
    var body: some View {
        VStack {
            Text("Taps \(count)")
            Button("Add") { count += 1 }
        }
    }
}

private struct ToggleHost: View {
    @State var on = false
    var body: some View {
        VStack {
            Toggle("Wi-Fi", isOn: $on)
            Text(on ? "On" : "Off")
        }
    }
}

private struct FieldHost: View {
    @State var text = ""
    var body: some View {
        VStack {
            TextField("Name", text: $text)
            Text("Hello \(text)")
        }
    }
}

private struct SegmentHost: View {
    @State var choice = 1
    var body: some View {
        VStack {
            Picker("Size", selection: $choice) {
                Text("Small").tag(0)
                Text("Medium").tag(1)
                Text("Large").tag(2)
            }
            .pickerStyle(.segmented)
            Text("Choice \(choice)")
        }
    }
}

/// A UIKit view with a coordinator that counts what SwiftUI asks of it.
private struct CountingRepresentable: UIViewRepresentable {
    let value: Int
    final class Coordinator {
        var makes = 0
        var updates = 0
        var lastValue = -1
    }
    nonisolated(unsafe) static var coordinators: [Coordinator] = []

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator()
        Self.coordinators.append(coordinator)
        return coordinator
    }

    func makeUIView(context: Context) -> UILabel {
        context.coordinator.makes += 1
        return UILabel()
    }

    func updateUIView(_ label: UILabel, context: Context) {
        context.coordinator.updates += 1
        context.coordinator.lastValue = value
        label.text = "value \(value)"
    }
}

private struct RepresentableHost: View {
    @State var value = 0
    var body: some View {
        VStack {
            CountingRepresentable(value: value).frame(width: 100, height: 30)
            Button("Next") { value += 1 }
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ControlTests {
    @Test func buttonActionUpdatesState() async {
        let hosted = Hosted(TapCounter())
        #expect(hosted.texts.contains("Taps 0"))
        await hosted.tap(text: "Add")
        await hosted.tap(text: "Add")
        #expect(hosted.texts.contains("Taps 2"))
    }

    @Test func toggleWritesItsBinding() async {
        let hosted = Hosted(ToggleHost())
        let control = try! #require(hosted.all(UISwitch.self).first)
        #expect(control.isOn == false)
        control.setOn(true, animated: false)
        control.sendActions(for: .valueChanged)
        await hosted.settle()
        #expect(hosted.texts.contains("On"))
    }

    @Test func textFieldWritesItsBinding() async {
        let hosted = Hosted(FieldHost())
        let field = try! #require(hosted.all(UITextField.self).first)
        #expect(field.placeholder == "Name")
        field.text = "Ada"
        field.sendActions(for: .editingChanged)
        await hosted.settle()
        #expect(hosted.texts.contains("Hello Ada"))
    }

    @Test func segmentedPickerSelectsByTag() async {
        let hosted = Hosted(SegmentHost())
        let control = try! #require(hosted.all(UISegmentedControl.self).first)
        #expect(control.numberOfSegments == 3)
        #expect(control.selectedSegmentIndex == 1)
        control.selectedSegmentIndex = 2
        control.sendActions(for: .valueChanged)
        await hosted.settle()
        #expect(hosted.texts.contains("Choice 2"))
    }

    @Test func representableKeepsItsViewAndCoordinator() async {
        CountingRepresentable.coordinators = []
        let hosted = Hosted(RepresentableHost())
        #expect(CountingRepresentable.coordinators.count == 1)
        await hosted.tap(text: "Next")
        await hosted.tap(text: "Next")
        let coordinator = CountingRepresentable.coordinators[0]
        #expect(CountingRepresentable.coordinators.count == 1)
        #expect(coordinator.makes == 1)
        #expect(coordinator.lastValue == 2)
        #expect(coordinator.updates >= 3)
    }

    @Test func aDragThatStartsOnAButtonScrollsTheEnclosingUIScrollView() {
        // A hosting controller's view in a UIKit scroll view, as apps embed SwiftUI cards: on iOS a drag that
        // starts on a SwiftUI button scrolls the scroll view, and the button's action doesn't run.
        var taps = 0
        let hosted = Hosted(Text("root"), size: CGSize(width: 300, height: 400))
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        scroll.contentSize = CGSize(width: 300, height: 1200)
        let card = UIHostingController(rootView: Button { taps += 1 } label: { Color.red.frame(width: 300, height: 300) })
        card.view.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
        scroll.addSubview(card.view)
        hosted.window.addSubview(scroll)
        hosted.window.layoutIfNeeded()
        TouchIDs.next += 1
        let id = TouchIDs.next
        var time: TimeInterval = 9000
        func send(_ phase: TouchPhase, _ y: CGFloat) {
            let touch = PlatformTouch(id: id, phase: phase, x: 150, y: Float(y), timestamp: time)
            _TouchRouter.shared.handle([touch], windows: [hosted.window], scale: 1) { hosted.window.sendEvent($0) }
        }
        send(.began, 250)
        for step in 1...10 {
            time += 0.02
            send(.moved, 250 - CGFloat(step) * 20)
        }
        send(.ended, 50)
        #expect(scroll.contentOffset.y > 100)
        #expect(taps == 0)
        hosted.window.isHidden = true
    }

    @Test func scrollViewSizesContentAlongItsAxis() {
        let hosted = Hosted(ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<20) { i in Text("Row \(i)").frame(height: 50) }
            }
        }, size: CGSize(width: 300, height: 400))
        let scroll = try! #require(hosted.all(UIScrollView.self).first)
        #expect(scroll.contentSize.height == 1000)
        #expect(scroll.frame.height == 400)
        #expect(hosted.frame(of: "Row 19") != nil)
    }

    @Test func accessibilityModifiersSetOneElement() {
        let hosted = Hosted(HStack {
            Image(systemName: "star")
            Text("Five")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Rating")
        .accessibilityHint("Shows reviews")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("rating"))
        let element = try! #require(hosted.all(_AccessibilityView.self).first)
        #expect(hosted.all(_AccessibilityView.self).count == 1)
        #expect(element.isAccessibilityElement)
        #expect(element.accessibilityLabel == "Rating")
        #expect(element.accessibilityHint == "Shows reviews")
        #expect(element.accessibilityIdentifier == "rating")
        #expect(element.accessibilityTraits.contains(.button))
    }

    @Test func accessibilityHiddenHidesElements() {
        let hosted = Hosted(Text("Decoration").accessibilityHidden(true))
        let element = try! #require(hosted.all(_AccessibilityView.self).first)
        #expect(element.accessibilityElementsHidden)
        #expect(!element.isAccessibilityElement)
    }

    @Test func asyncImageShowsLoadedImageAndFailure() async {
        // The loader serves a one-byte "image" that the test platform decodes as a bitmap that wide.
        let png = Data([4])
        let saved = _AsyncImageLoader.load
        defer { _AsyncImageLoader.load = saved }
        _AsyncImageLoader.load = { url in
            if url.lastPathComponent == "good.png" { return png }
            throw URLError(.fileDoesNotExist)
        }
        // The decoder is in place before the views exist, so no load can finish before it.
        let platform = HeadlessPlatform()
        platform.imageDecoder = { Bitmap(width: Int($0[0]), height: 1) }
        let hosted = Hosted(VStack {
            AsyncImage(url: URL(string: "https://example.invalid/good.png")) { phase in
                if phase.image != nil { Text("Loaded") } else if phase.error != nil { Text("Failed") } else { Text("Loading") }
            }
            AsyncImage(url: URL(string: "https://example.invalid/bad.png")) { phase in
                if phase.image != nil { Text("Loaded 2") } else if phase.error != nil { Text("Failed 2") } else { Text("Loading 2") }
            }
        }, platform: platform)
        #expect(hosted.texts.contains("Loading"))
        await hosted.settle { hosted.texts.contains("Loaded") && hosted.texts.contains("Failed 2") }
        #expect(hosted.texts.contains("Loaded"))
        #expect(hosted.texts.contains("Failed 2"))
    }
}
}
