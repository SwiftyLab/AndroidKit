import Foundation
import Testing
@testable import SwiftUI

private struct ContrastReadout: View {
    @SceneStorage("appearance.highContrast") var highContrast = false
    var body: some View { Text(highContrast ? "High" : "Normal") }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct SceneStorageAndHDRColorTests {
    @Test func sceneBindingUpdatesMountedLabelAndRestoresTheSelection() async {
        let key = "scene.appearance.highContrast"
        let store = _SceneStorageStore.store
        defer { store.removeObject(forKey: key) }
        store.set("YeS", forKey: key)
        let readout = ContrastReadout()
        let host = Hosted(readout)
        #expect(host.texts == ["High"])
        let contrast = readout.$highContrast
        #expect(contrast.wrappedValue)
        contrast.wrappedValue = false
        await host.settle()
        #expect(host.texts == ["Normal"])
        #expect(!ContrastReadout().highContrast)
        store.set("TrUe", forKey: key)
        #expect(contrast.wrappedValue)
        store.set("no", forKey: key)
        #expect(!contrast.wrappedValue)
    }

    @Test func colorAnimationStartsWithUnitHeadroomAndPreservesLinearChannels() {
        let linear = Color.Resolved(linearRed: 0.25, linearGreen: 0.5, linearBlue: 0.75, opacity: 0.9)
        let standard = Color.ResolvedHDR(linear)
        let animation = standard.animatableData
        #expect(animation.second == 1)
        var bright = Color.ResolvedHDR(linear, headroom: 4)
        bright.linearBlue = 1
        bright.animatableData = animation
        #expect(bright == Color.ResolvedHDR(linear, headroom: 1))
        let tint = Color(bright)
        let drop = ShadowStyle.drop(color: tint, radius: 3, x: -2, y: 4)
        #expect(drop == .drop(color: tint, radius: 3, x: -2, y: 4))
        #expect(drop != .drop(color: tint, radius: 3, x: -2, y: 5))
        #expect(drop != .inner(color: tint, radius: 3, x: -2, y: 4))
    }
}
}
