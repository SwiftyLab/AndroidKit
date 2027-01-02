import Foundation
import Testing
import Rasterizer
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private final class PublishedCounter: ObservableObject {
    @Published var count = 0
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct SmallAdditionsTests {
    @Test func orderedEnvironmentValuesCompareInTheirOrder() {
        #expect(DynamicTypeSize.small < .large)
        #expect(!(DynamicTypeSize.accessibility5 < .xSmall))
        #expect(ScenePhase.background < .inactive)
        #expect(ScenePhase.inactive < .active)
        #expect(TimelineViewDefaultContext.Cadence.live < .minutes)
        #expect([ScenePhase.active, .background, .inactive].sorted() == [.background, .inactive, .active])
    }

    @Test func autocorrectionDisabledIsInTheEnvironment() {
        var environment = EnvironmentValues()
        #expect(environment.autocorrectionDisabled == false)
        environment.autocorrectionDisabled = true
        #expect(environment.autocorrectionDisabled)
        #expect(environment.labelIconToTitleSpacing == nil)
    }

    @Test func uikitTraitsComeFromEnvironmentValues() {
        #expect(UIAccessibilityContrast(ColorSchemeContrast.increased) == .high)
        #expect(UIAccessibilityContrast(ColorSchemeContrast.standard) == .normal)
        #expect(UIAccessibilityContrast(nil) == .unspecified)
        #expect(UILegibilityWeight(LegibilityWeight.bold) == .bold)
        #expect(UILegibilityWeight(nil) == .unspecified)
    }

    @Test func shapesAnimateTheirCornersAndStrokes() {
        var rounded = RoundedRectangle(cornerRadius: 4)
        rounded.animatableData = AnimatablePair(10, 12)
        #expect(rounded.cornerSize == CGSize(width: 10, height: 12))

        var uneven = UnevenRoundedRectangle(topLeadingRadius: 1)
        uneven.animatableData.second.second = 6
        #expect(uneven.cornerRadii.topLeading == 1)
        #expect(uneven.cornerRadii.topTrailing == 6)

        var stroke = StrokeStyle(lineWidth: 2, dashPhase: 3)
        #expect(stroke.animatableData.first == 2)
        stroke.animatableData.second.second = 5
        #expect(stroke.dashPhase == 5)

        let inset: Rectangle.InsetShape = Rectangle().inset(by: 2)
        #expect(inset.path(in: CGRect(x: 0, y: 0, width: 10, height: 10)).boundingRect == CGRect(x: 2, y: 2, width: 6, height: 6))
    }

    @Test func objectWrappersMakeBindingsToProperties() {
        let counter = PublishedCounter()
        let wrapper = ObservedObject(wrappedValue: counter).projectedValue
        let binding: Binding<Int> = wrapper.count
        binding.wrappedValue = 3
        #expect(counter.count == 3)
        let fromState: ObservedObject<PublishedCounter>.Wrapper = StateObject(wrappedValue: counter).projectedValue
        #expect(fromState.count.wrappedValue == 3)
    }

    @Test func defaultToggleStyleIsTheAutomaticStyle() {
        let style: DefaultToggleStyle = .automatic
        _ = style
        let hosted = Hosted(Toggle("Wi-Fi", isOn: .constant(true)).toggleStyle(DefaultToggleStyle()))
        #expect(hosted.texts.contains("Wi-Fi"))
    }

    @Test func asyncImageLoadsARequest() async {
        let saved = _AsyncImageLoader.loadRequest
        defer { _AsyncImageLoader.loadRequest = saved }
        _AsyncImageLoader.loadRequest = { request in
            if request.value(forHTTPHeaderField: "Authorization") == "token" { return Data([4]) }
            throw URLError(.userAuthenticationRequired)
        }
        var good = URLRequest(url: URL(string: "https://example.invalid/image.png")!)
        good.setValue("token", forHTTPHeaderField: "Authorization")
        let bad = URLRequest(url: URL(string: "https://example.invalid/image.png")!)
        let platform = HeadlessPlatform()
        platform.imageDecoder = { Bitmap(width: Int($0[0]), height: 1) }
        let hosted = Hosted(VStack {
            AsyncImage(request: good) { _ in Text("Loaded") } placeholder: { Text("Waiting") }
            AsyncImage(request: bad, transaction: Transaction()) { phase in
                if phase.error != nil { Text("Refused") } else { Text("Loading") }
            }
        }, platform: platform)
        await hosted.settle { hosted.texts.contains("Loaded") && hosted.texts.contains("Refused") }
        #expect(hosted.texts.contains("Loaded"))
        #expect(hosted.texts.contains("Refused"))
    }

    @Test func imagesFromBitmapsKeepTheirLabels() {
        let bitmap = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 2)).image { _ in }
        let cgImage = try! #require(bitmap.cgImage)
        let image = Image(cgImage, scale: 2, orientation: .up, label: Text("Chart"))
        #expect(image.label == "Chart")
        #expect(Image("logo", variableValue: 0.5).label == "logo")
    }
}
}
