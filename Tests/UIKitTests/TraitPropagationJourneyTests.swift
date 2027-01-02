import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct TraitPropagationJourneyTests {
    private enum Accent: UITraitDefinition {
        static var defaultValue: Int { 7 }
    }

    private func propagate<T: UITraitDefinition>(
        _ type: T.Type, named name: String, key: String, color: Bool,
        _ assign: (inout any UIMutableTraits, T.Value) -> Void,
        _ read: (any UIMutableTraits) -> T.Value,
        _ override: WritableKeyPath<UITraitOverrides, T.Value>, value: T.Value
    ) where T.Value: Equatable {
        #expect(type.identifier == key && type.name == name && type.affectsColorAppearance == color)
        let settings = UITraitCollection { traits in
            #expect(read(traits) == T.defaultValue)
            assign(&traits, value)
            #expect(read(traits) == value)
        }
        #expect(settings[type] == value)
        let parent = UIView()
        let child = UIView()
        parent.addSubview(child)
        let inherited = child.traitCollection[type]
        parent.traitOverrides[keyPath: override] = value
        let overrides = parent.traitOverrides
        #expect(overrides.contains(type) && overrides[keyPath: override] == value)
        #expect(child.traitCollection[type] == value)
        parent.traitOverrides.remove(type)
        #expect(child.traitCollection[type] == inherited)
        #expect(!parent.traitOverrides.contains(type) && overrides.contains(type))
    }

    @Test func namedOverridesReachChildrenAndRevertToTheInheritedValue() {
        propagate(UITraitAccessibilityContrast.self, named: "accessibilityContrast", key: "UIKit.AccessibilityContrast", color: true,
                  { $0.accessibilityContrast = $1 }, { $0.accessibilityContrast }, \.accessibilityContrast, value: .high)
        propagate(UITraitActiveAppearance.self, named: "activeAppearance", key: "UIKit.ActiveAppearance", color: true,
                  { $0.activeAppearance = $1 }, { $0.activeAppearance }, \.activeAppearance, value: .active)
        propagate(UITraitDisplayGamut.self, named: "displayGamut", key: "UIKit.DisplayGamut", color: false,
                  { $0.displayGamut = $1 }, { $0.displayGamut }, \.displayGamut, value: .P3)
        propagate(UITraitDisplayScale.self, named: "displayScale", key: "UIKit.DisplayScale", color: false,
                  { $0.displayScale = $1 }, { $0.displayScale }, \.displayScale, value: 2)
        propagate(UITraitForceTouchCapability.self, named: "forceTouchCapability", key: "UIKit.ForceTouchCapability", color: false,
                  { $0.forceTouchCapability = $1 }, { $0.forceTouchCapability }, \.forceTouchCapability, value: .available)
        propagate(UITraitHDRHeadroomUsageLimit.self, named: "headroomUsageLimit", key: "UIKit.HDRHeadroomUsageLimit", color: false,
                  { $0.headroomUsageLimit = $1 }, { $0.headroomUsageLimit }, \.headroomUsageLimit, value: .active)
        propagate(UITraitHorizontalSizeClass.self, named: "horizontalSizeClass", key: "UIKit.HorizontalSizeClass", color: false,
                  { $0.horizontalSizeClass = $1 }, { $0.horizontalSizeClass }, \.horizontalSizeClass, value: .regular)
        propagate(UITraitImageDynamicRange.self, named: "imageDynamicRange", key: "UIKit.ImageDynamicRange", color: false,
                  { $0.imageDynamicRange = $1 }, { $0.imageDynamicRange }, \.imageDynamicRange, value: .high)
        propagate(UITraitLayoutDirection.self, named: "layoutDirection", key: "UIKit.LayoutDirection", color: false,
                  { $0.layoutDirection = $1 }, { $0.layoutDirection }, \.layoutDirection, value: .rightToLeft)
        propagate(UITraitLegibilityWeight.self, named: "legibilityWeight", key: "UIKit.LegibilityWeight", color: false,
                  { $0.legibilityWeight = $1 }, { $0.legibilityWeight }, \.legibilityWeight, value: .bold)
        propagate(UITraitListEnvironment.self, named: "listEnvironment", key: "UIKit.ListEnvironment", color: false,
                  { $0.listEnvironment = $1 }, { $0.listEnvironment }, \.listEnvironment, value: .grouped)
        propagate(UITraitNavigationTitleAlignment.self, named: "navigationTitleAlignment", key: "UIKit.NavigationTitleAlignment", color: false,
                  { $0.navigationTitleAlignment = $1 }, { $0.navigationTitleAlignment }, \.navigationTitleAlignment, value: .center)
        propagate(UITraitPreferredContentSizeCategory.self, named: "preferredContentSizeCategory", key: "UIKit.PreferredContentSizeCategory", color: false,
                  { $0.preferredContentSizeCategory = $1 }, { $0.preferredContentSizeCategory }, \.preferredContentSizeCategory, value: .extraLarge)
        propagate(UITraitSceneCaptureState.self, named: "sceneCaptureState", key: "UIKit.SceneCaptureState", color: false,
                  { $0.sceneCaptureState = $1 }, { $0.sceneCaptureState }, \.sceneCaptureState, value: .active)
        propagate(UITraitSplitViewControllerLayoutEnvironment.self, named: "splitViewControllerLayoutEnvironment", key: "UIKit.SplitViewControllerLayoutEnvironment", color: false,
                  { $0.splitViewControllerLayoutEnvironment = $1 }, { $0.splitViewControllerLayoutEnvironment }, \.splitViewControllerLayoutEnvironment, value: .expanded)
        propagate(UITraitSystemPrefersReducedResourceUsage.self, named: "systemPrefersReducedResourceUsage", key: "UIKit.SystemPrefersReducedResourceUsage", color: false,
                  { $0.systemPrefersReducedResourceUsage = $1 }, { $0.systemPrefersReducedResourceUsage }, \.systemPrefersReducedResourceUsage, value: true)
        propagate(UITraitTabAccessoryEnvironment.self, named: "tabAccessoryEnvironment", key: "UIKit.TabAccessoryEnvironment", color: false,
                  { $0.tabAccessoryEnvironment = $1 }, { $0.tabAccessoryEnvironment }, \.tabAccessoryEnvironment, value: .inline)
        propagate(UITraitToolbarItemPresentationSize.self, named: "toolbarItemPresentationSize", key: "UIKit.ToolbarItemPresentationSize", color: false,
                  { $0.toolbarItemPresentationSize = $1 }, { $0.toolbarItemPresentationSize }, \.toolbarItemPresentationSize, value: .large)
        propagate(UITraitTypesettingLanguage.self, named: "typesettingLanguage", key: "UIKit.TypesettingLanguage", color: false,
                  { $0.typesettingLanguage = $1 }, { $0.typesettingLanguage }, \.typesettingLanguage, value: Locale.Language(identifier: "fr"))
        propagate(UITraitUserInterfaceIdiom.self, named: "userInterfaceIdiom", key: "UIKit.UserInterfaceIdiom", color: false,
                  { $0.userInterfaceIdiom = $1 }, { $0.userInterfaceIdiom }, \.userInterfaceIdiom, value: .pad)
        propagate(UITraitUserInterfaceLevel.self, named: "userInterfaceLevel", key: "UIKit.UserInterfaceLevel", color: true,
                  { $0.userInterfaceLevel = $1 }, { $0.userInterfaceLevel }, \.userInterfaceLevel, value: .elevated)
        propagate(UITraitUserInterfaceStyle.self, named: "userInterfaceStyle", key: "UIKit.UserInterfaceStyle", color: true,
                  { $0.userInterfaceStyle = $1 }, { $0.userInterfaceStyle }, \.userInterfaceStyle, value: .dark)
        propagate(UITraitVerticalSizeClass.self, named: "verticalSizeClass", key: "UIKit.VerticalSizeClass", color: false,
                  { $0.verticalSizeClass = $1 }, { $0.verticalSizeClass }, \.verticalSizeClass, value: .compact)
    }

    @Test func optionalAndCustomTraitsDistinguishAbsenceFromFalse() {
        let parent = UIView(), child = UIView()
        parent.addSubview(child)
        #expect(Accent.name == "Accent" && Accent.identifier.hasSuffix(".Accent") && !Accent.affectsColorAppearance)
        let trait = UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self
        #expect(trait.defaultValue == nil && !trait.affectsColorAppearance)
        #expect(trait.name == "resolvesNaturalAlignmentWithBaseWritingDirection")
        #expect(trait.identifier.hasPrefix("UIKit."))
        let collection = UITraitCollection { traits in
            #expect(!traits.resolvesNaturalAlignmentWithBaseWritingDirection)
            traits.resolvesNaturalAlignmentWithBaseWritingDirection = true
            #expect(traits[trait] == true)
        }
        parent.traitOverrides.resolvesNaturalAlignmentWithBaseWritingDirection = true
        parent.traitOverrides[Accent.self] = 9
        child.traitOverrides.resolvesNaturalAlignmentWithBaseWritingDirection = false
        #expect(child.traitCollection[trait] == false && child.traitCollection[Accent.self] == 9)
        child.traitOverrides.remove(trait)
        #expect(parent.traitOverrides.resolvesNaturalAlignmentWithBaseWritingDirection)
        #expect(child.traitCollection[trait] == collection[trait])
    }
}
}
