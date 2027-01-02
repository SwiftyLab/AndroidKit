import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct SettingsProbe: View {
    @Environment(\.self) private var settings
    let capture: (EnvironmentValues) -> Void

    var body: some View {
        let _ = capture(settings)
        Text(settings.isEnabled ? "Enabled" : "Disabled")
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct EnvironmentModifierJourneyTests {
    @Test func buttonAndLabelModifiersStayInTheirSubtree() async {
        var sibling = EnvironmentValues()
        var child = EnvironmentValues()
        let hosted = Hosted(VStack {
            SettingsProbe { sibling = $0 }
            SettingsProbe { child = $0 }
                .disabled(true)
                .badgeProminence(.increased)
                .environment(\.backgroundProminence, .increased)
                .buttonSizing(.flexible)
                .lineHeight(.normal)
                .materialActiveAppearance(.active)
                .springLoadingBehavior(.enabled)
                .symbolColorRenderingMode(.gradient)
                .symbolVariableValueMode(.draw)
        })
        await hosted.settle()
        #expect(hosted.texts == ["Enabled", "Disabled"])
        #expect(sibling.badgeProminence == .standard)
        #expect(child.badgeProminence == .increased)
        #expect(sibling.backgroundProminence == .standard)
        #expect(child.backgroundProminence == .increased)
        #expect(sibling.buttonSizing == .automatic)
        #expect(child.buttonSizing == .flexible)
        #expect(sibling.lineHeight == nil)
        #expect(child.lineHeight == .normal)
        #expect(sibling.materialActiveAppearance == .automatic)
        #expect(child.materialActiveAppearance == .active)
        #expect(sibling.springLoadingBehavior == .automatic)
        #expect(child.springLoadingBehavior == .enabled)
        #expect(sibling.symbolColorRenderingMode == nil)
        #expect(child.symbolColorRenderingMode == .gradient)
        #expect(sibling.symbolVariableValueMode == nil)
        #expect(child.symbolVariableValueMode == .draw)
    }

    @Test func textAndSidebarModifiersStayInTheirSubtree() async {
        var sibling = EnvironmentValues()
        var child = EnvironmentValues()
        let hosted = Hosted(VStack {
            SettingsProbe { sibling = $0 }
            SettingsProbe { child = $0 }
                .disabled(true)
                .textSelectionAffinity(.upstream)
                .toolbarTitleAlignment(.leading)
                .allowedDynamicRange(.high)
                .writingToolsBehavior(.disabled)
                .environment(\.sidebarRowSize, .large)
                .environment(\.splitArrangementAxis, .vertical)
        })
        await hosted.settle()
        #expect(hosted.texts == ["Enabled", "Disabled"])
        #expect(sibling.textSelectionAffinity == .automatic)
        #expect(child.textSelectionAffinity == .upstream)
        #expect(sibling.toolbarTitleAlignment == .automatic)
        #expect(child.toolbarTitleAlignment == .leading)
        #expect(sibling.allowedDynamicRange == nil)
        #expect(child.allowedDynamicRange == .high)
        #expect(sibling.writingToolsBehavior == nil)
        #expect(child.writingToolsBehavior == .disabled)
        #expect(sibling.sidebarRowSize == .medium)
        #expect(child.sidebarRowSize == .large)
        #expect(sibling.splitArrangementAxis == nil)
        #expect(child.splitArrangementAxis == .vertical)
    }

    @Test func displayAndRenderingPreferencesStayInTheirSubtree() async {
        var sibling = EnvironmentValues()
        var child = EnvironmentValues()
        let hosted = Hosted(VStack {
            SettingsProbe { sibling = $0 }
            SettingsProbe { child = $0 }
                .disabled(true)
                .transformEnvironment(\.self) { settings in
                    settings.systemPrefersReducedResourceUsage = true
                    settings.appearsActive = false
                    settings.isLuminanceReduced = true
                    settings.isSceneCaptured = true
                    settings.allowsTightening = true
                    settings.contentTransition = .opacity
                    settings.contentTransitionAddsDrawingGroup = true
                    settings.defaultMinListHeaderHeight = 50
                    settings.headerProminence = .increased
                }
        })
        await hosted.settle()
        #expect(hosted.texts == ["Enabled", "Disabled"])
        #expect(sibling.systemPrefersReducedResourceUsage == false)
        #expect(child.systemPrefersReducedResourceUsage == true)
        #expect(sibling.appearsActive == true)
        #expect(child.appearsActive == false)
        #expect(sibling.isLuminanceReduced == false)
        #expect(child.isLuminanceReduced == true)
        #expect(sibling.isSceneCaptured == false)
        #expect(child.isSceneCaptured == true)
        #expect(sibling.allowsTightening == false)
        #expect(child.allowsTightening == true)
        #expect(sibling.contentTransition == .identity)
        #expect(child.contentTransition == .opacity)
        #expect(sibling.contentTransitionAddsDrawingGroup == false)
        #expect(child.contentTransitionAddsDrawingGroup == true)
        #expect(sibling.defaultMinListHeaderHeight == nil)
        #expect(child.defaultMinListHeaderHeight == 50)
        #expect(sibling.headerProminence == .standard)
        #expect(child.headerProminence == .increased)
    }

    @Test func menuAndInputPreferencesStayInTheirSubtree() async {
        var sibling = EnvironmentValues()
        var child = EnvironmentValues()
        let hosted = Hosted(VStack {
            SettingsProbe { sibling = $0 }
            SettingsProbe { child = $0 }
                .disabled(true)
                .transformEnvironment(\.self) { settings in
                    settings.isFocusEffectEnabled = false
                    settings.isHoverEffectEnabled = false
                    settings.menuIndicatorVisibility = .hidden
                    settings.menuOrder = .fixed
                    settings.overlayArrangementZIndex = 4
                    settings.symbolRenderingMode = .multicolor
                    settings.symbolVariants = .fill
                    settings.horizontalScrollIndicatorVisibility = .hidden
                    settings.disableAutocorrection = true
                }
        })
        await hosted.settle()
        #expect(hosted.texts == ["Enabled", "Disabled"])
        #expect(sibling.isFocusEffectEnabled == true)
        #expect(child.isFocusEffectEnabled == false)
        #expect(sibling.isHoverEffectEnabled == true)
        #expect(child.isHoverEffectEnabled == false)
        #expect(sibling.menuIndicatorVisibility == .automatic)
        #expect(child.menuIndicatorVisibility == .hidden)
        #expect(sibling.menuOrder == .automatic)
        #expect(child.menuOrder == .fixed)
        #expect(sibling.overlayArrangementZIndex == 0)
        #expect(child.overlayArrangementZIndex == 4)
        #expect(sibling.symbolRenderingMode == nil)
        #expect(child.symbolRenderingMode == .multicolor)
        #expect(sibling.symbolVariants == .none)
        #expect(child.symbolVariants == .fill)
        #expect(sibling.horizontalScrollIndicatorVisibility == .automatic)
        #expect(child.horizontalScrollIndicatorVisibility == .hidden)
        #expect(sibling.disableAutocorrection == nil)
        #expect(child.disableAutocorrection == true)
    }

    @Test func scrollAndAccessibilityPreferencesAreInheritedByChildren() async {
        var settings = EnvironmentValues()
        let hosted = Hosted(VStack {
            SettingsProbe { settings = $0 }
        }.transformEnvironment(\.self) {
            $0.verticalScrollIndicatorVisibility = .hidden
            $0.verticalScrollBounceBehavior = .basedOnSize
            $0.horizontalScrollBounceBehavior = .basedOnSize
            $0.scrollDismissesKeyboardMode = .immediately
            $0.backgroundMaterial = .thinMaterial
            $0.accessibilityPrefersCrossFadeTransitions = true
        })
        await hosted.settle()
        #expect(hosted.texts == ["Enabled"])
        #expect(settings.verticalScrollIndicatorVisibility == .hidden)
        #expect(!settings.horizontalScrollBounceBehavior.always)
        #expect(!settings.verticalScrollBounceBehavior.always)
        #expect(settings.scrollDismissesKeyboardMode.mode == .onDrag)
        #expect(settings.backgroundMaterial?.alpha == Material.thinMaterial.alpha)
        #expect(settings.accessibilityPrefersCrossFadeTransitions)
        #expect(settings.accessibilityPlayAnimatedImages)
        #expect(!settings.accessibilityAssistiveAccessEnabled)
        #expect(!settings.accessibilityDimFlashingLights)
        #expect(!settings.accessibilityLargeContentViewerEnabled)
        #expect(!settings.accessibilityQuickActionsEnabled)
        #expect(!settings.accessibilityReduceHighlightingEffects)
        #expect(!settings.accessibilityShowBorders)
        #expect(settings.isUserAuthenticationEnabled)
        #expect(!settings.isTabBarShowingSections)
        #expect(!settings.isTabViewSidebarAvailable)
        #expect(settings.undoManager != nil)
    }
}
}
