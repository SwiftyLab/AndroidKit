import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ListAppearanceJourneyTests {
        private final class Row: UIView, UIContentView {
            var configuration: any UIContentConfiguration = UIListContentConfiguration.cell()
        }

        @Test func reusingAListContentViewKeepsEachPresetsTitleAndSizing() throws {
            useTestFonts()
            let presets: [UIListContentConfiguration] = [
                .sidebarSubtitleCell(), .accompaniedSidebarCell(), .accompaniedSidebarSubtitleCell(),
                .plainHeader(), .plainFooter(), .groupedFooter(), .header(), .footer(),
                .prominentInsetGroupedHeader(), .extraProminentInsetGroupedHeader()
            ]
            let cell = try #require(UIListContentView(coder: NSCoder()))
            cell.frame = CGRect(x: 0, y: 0, width: 260, height: 72)
            let row = Row()
            #expect(!row.supports(UIContentUnavailableConfiguration.empty()))
            for (index, preset) in presets.enumerated() {
                var content = preset
                let title = "Platform \(index)"
                content.text = title
                content.secondaryText = "Next departure"
                #expect(row.supports(content))
                cell.configuration = content
                cell.layoutIfNeeded()
                let applied = try #require(cell.configuration as? UIListContentConfiguration)
                #expect(applied.text == title && cell.intrinsicContentSize.height > 0)
            }
            #expect(UIListContentConfiguration.ImageProperties.standardDimension < 0)
            var state = UICellConfigurationState(traitCollection: UITraitCollection())
            state.isSelected = true
            #expect(state.isSelected && !state.isHighlighted)
        }

        @Test func changingTheSidebarShadowAndStrokeDoesNotMutateTheBaseStyle() {
            let source = UIColor(red: 0.8, green: 0.25, blue: 0, alpha: 0.5)
            let gray = UIConfigurationColorTransformer.grayscale(source)
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            gray.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            #expect(red == green && green == blue && alpha == 0.5)
            var image = UIListContentConfiguration.cell().imageProperties
            image.strokeColor = source
            image.strokeColorTransformer = .monochromeTint
            #expect(image.resolvedStrokeColor(for: .black) == gray)
            image.strokeColorTransformer = .preferredTint
            #expect(image.resolvedStrokeColor(for: .black) == source)

            let bases: [UIBackgroundConfiguration] = [
                .listAccompaniedSidebarCell(), .listSidebarHeader(), .listHeader(), .listFooter()
            ]
            for base in bases {
                var highlighted = base
                highlighted.shadowProperties.opacity = 0.6
                highlighted.shadowProperties.radius = 5
                let shadow = highlighted.shadowProperties
                #expect(Set([base, highlighted, highlighted]).count == 2)
                #expect(Set([base.shadowProperties, shadow]).count == 2)
                #expect(shadow.radius == 5 && shadow.opacity == 0.6)
            }
        }

        @Test func noResultsViewAppliesTheQueryAndBothRecoveryActions() throws {
            useTestFonts()
            var state = UIContentUnavailableConfigurationState(traitCollection: UITraitCollection())
            let key = UIConfigurationStateCustomKey("scope")
            state[key] = "routes"
            state.searchText = "Central"
            #expect(state[key] as? String == "routes" && state.searchText == "Central")
            let original = UIContentUnavailableConfiguration.search()
            var message = original.updated(for: state)
            message.button.title = "Search again"
            message.secondaryButton.title = "Clear filters"
            message.buttonProperties.isEnabled = false
            message.imageProperties.cornerRadius = 4
            let view = UIContentUnavailableView(coder: NSCoder())
            #expect(view.supports(message) && !view.supports(UIListContentConfiguration.cell()))
            view.configuration = message
            let size = CGSize(width: 320, height: 480)
            view.frame = CGRect(origin: .zero, size: size)
            view.layoutIfNeeded()
            #expect(view.sizeThatFits(size) == size)
            let applied = try #require(view.configuration as? UIContentUnavailableConfiguration)
            #expect(applied.button.title == "Search again" && applied.secondaryButton.title == "Clear filters")
            #expect(applied.text?.contains("Central") == true && !applied.buttonProperties.isEnabled)
            #expect(Set([original, applied, message]).count == 2)
            #expect(Set([original.buttonProperties, applied.buttonProperties]).count == 2)
            #expect(Set([original.imageProperties, applied.imageProperties]).count == 2)
        }
    }
}
