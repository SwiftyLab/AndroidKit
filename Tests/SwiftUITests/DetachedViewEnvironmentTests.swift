import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct InitialStyleProbe: View {
    @Environment(\.self) var values
    var report: (EnvironmentValues) -> Void

    var body: some View {
        let _ = report(values)
        Text(values.lineLimit == 2 ? "Summary" : "Full entry")
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct DetachedViewEnvironmentTests {
    private func expectUnset<K: EnvironmentKey, V>(_ key: K.Type, in values: EnvironmentValues,
                                                    sourceLocation: SourceLocation = #_sourceLocation) where K.Value == V? {
        #expect(K.defaultValue == nil, sourceLocation: sourceLocation)
        #expect(values[key] == nil, sourceLocation: sourceLocation)
    }

    @Test func localTextAndImageOverridesStayOutOfTheUnstyledRow() async {
        var plain = EnvironmentValues()
        var styled = EnvironmentValues()
        let hosted = Hosted(VStack {
            InitialStyleProbe { plain = $0 }
            InitialStyleProbe { styled = $0 }
                .font(.headline)
                .lineLimit(2)
                .lineHeight(.normal)
                .symbolColorRenderingMode(.gradient)
                .symbolVariableValueMode(.draw)
                .allowedDynamicRange(.high)
                .writingToolsBehavior(.disabled)
        })
        await hosted.settle()
        #expect(hosted.texts == ["Full entry", "Summary"])
        expectUnset(_FontKey.self, in: plain)
        expectUnset(_LineLimitKey.self, in: plain)
        expectUnset(_LineHeightKey.self, in: plain)
        expectUnset(_TextCaseKey.self, in: plain)
        expectUnset(_SymbolColorRenderingModeKey.self, in: plain)
        expectUnset(_SymbolVariableValueModeKey.self, in: plain)
        expectUnset(_AllowedDynamicRangeKey.self, in: plain)
        expectUnset(_WritingToolsBehaviorKey.self, in: plain)
        #expect(styled.font == .headline && styled.lineLimit == 2)
        #expect(styled.lineHeight == .normal)
        #expect(styled.symbolColorRenderingMode == .gradient && styled.symbolVariableValueMode == .draw)
        #expect(styled.allowedDynamicRange == .high && styled.writingToolsBehavior == .disabled)
        #expect(plain[_TextAlignmentStrategyKey.self] == .default)
        #expect(plain[_WritingDirectionStrategyKey.self] == .default)
        #expect(plain[_TypesettingLanguageKey.self] == .automatic)
        #expect(plain[_HoverEffectsEnabledKey.self])
        #expect(plain[_SearchDictationBehaviorKey.self] == .automatic)
        #expect(plain[_PaletteSelectionEffectKey.self] == .automatic)
    }

    @Test func detachedControlsHaveNoInheritedStyleOrEditingSession() {
        let plain = EnvironmentValues()
        expectUnset(_ButtonStyleKey.self, in: plain)
        expectUnset(_PrimitiveButtonStyleKey.self, in: plain)
        expectUnset(_LabelStyleKey.self, in: plain)
        expectUnset(_LabelSpacingKey.self, in: plain)
        expectUnset(_LabelIconWidthKey.self, in: plain)
        expectUnset(_ToggleStyleKey.self, in: plain)
        expectUnset(_ControlStyleKey<GaugeStyleConfiguration>.self, in: plain)
        expectUnset(_TextContentTypeKey.self, in: plain)
        expectUnset(_AutocorrectionKey.self, in: plain)
        expectUnset(_AutocapitalizationKey.self, in: plain)
        expectUnset(_EditModeKey.self, in: plain)
        expectUnset(_RenameActionKey.self, in: plain)
        expectUnset(_FindNavigatorPresentedKey.self, in: plain)
        expectUnset(_SearchContextKey.self, in: plain)
        expectUnset(_FocusLinkKey.self, in: plain)
        expectUnset(_DefaultAppStorageKey.self, in: plain)
        expectUnset(_ForegroundStyleKey.self, in: plain)
        expectUnset(_BackgroundStyleKey.self, in: plain)
        expectUnset(_TintKey.self, in: plain)
        expectUnset(_HostTintKey.self, in: plain)
        #expect(!plain.isFocused && !plain.isPresented && !plain.isSearching)
        plain.dismiss()
        #expect(!plain.presentationMode.wrappedValue.isPresented)
    }

    @Test func navigationAndListScopesStartEmptyBeforeAHostSuppliesTraits() {
        var values = EnvironmentValues()
        expectUnset(_ScrollCurrentOffsetKey.self, in: values)
        expectUnset(_ScrollTargetBehaviorKey.self, in: values)
        expectUnset(_TabViewBottomAccessoryPlacementKey.self, in: values)
        expectUnset(_TabViewBottomAccessoryKey.self, in: values)
        expectUnset(_NavigationContextKey.self, in: values)
        expectUnset(_DefaultMinListRowHeightKey.self, in: values)
        expectUnset(_SectionActionsKey.self, in: values)
        expectUnset(_ListItemTintKey.self, in: values)
        expectUnset(_ContainerShapeKey.self, in: values)
        expectUnset(_SplitArrangementAxisKey.self, in: values)
        expectUnset(_RefreshActionKey.self, in: values)
        expectUnset(_TraitCollectionKey.self, in: values)
        #expect(values.refresh == nil && values.hostTraits == nil)
        #expect(values[_AdaptableTabBarPlacementKey.self] == .automatic)
        #expect(values[_TabBarMinimizeBehaviorKey.self] == .automatic)
        #expect(values[_ToolbarLabelStyleKey.self] == .automatic)
        #expect(values.colorSchemeContrast == .standard && values.displayScale == 1)
        #expect(_LegibilityWeightKey.defaultValue == .regular)
        let traits = UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: .unspecified),
            UITraitCollection(horizontalSizeClass: .unspecified),
            UITraitCollection(verticalSizeClass: .unspecified)
        ])
        values.adopt(traits)
        #expect(values.hostTraits === traits)
        #expect(values.colorScheme == .light)
        #expect(values.horizontalSizeClass == _HorizontalSizeClassKey.defaultValue)
        #expect(values.verticalSizeClass == _VerticalSizeClassKey.defaultValue)
    }

    @Test func formatArgumentsPreserveWidthsAndSignsInRenderedText() {
        func label<N: _FormatSpecifiable>(_ value: N) -> Text {
            Text(verbatim: String(format: value._specifier, arguments: [value._arg]))
        }
        let signed = Hosted(VStack {
            label(Int(-5000000000))
            label(Int8.min)
            label(Int16.min)
            label(Int32.min)
            label(Int64.min)
        })
        #expect(signed.texts == ["-5000000000", "-128", "-32768", "-2147483648", "-9223372036854775808"])
        let unsigned = Hosted(VStack {
            label(UInt(5000000000))
            label(UInt8.max)
            label(UInt16.max)
            label(UInt32.max)
            label(UInt64.max)
        })
        #expect(unsigned.texts == ["5000000000", "255", "65535", "4294967295", "18446744073709551615"])
        let fractional = Hosted(VStack {
            label(Float(-0.5))
            label(Double(1.125))
            label(CGFloat(3.25))
        })
        #expect(fractional.texts == ["-0.500000", "1.125000", "3.250000"])
    }
}
}
