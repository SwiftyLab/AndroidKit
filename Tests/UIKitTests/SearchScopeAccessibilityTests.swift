import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SearchScopeAccessibilityTests {
        private final class SearchDelegate: NSObject, UISearchBarDelegate {
            var events: [String] = []
            func searchBarResultsListButtonClicked(_ searchBar: UISearchBar) { events.append("list") }
            func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) {
                events.append("scope \(selectedScope)")
            }
        }

        @Test func accessibleSearchScopesSwitchResultsAndPreserveTheQuery() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 500))
            window.isHidden = false
            defer { window.isHidden = true }
            let bar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 360, height: 120))
            window.addSubview(bar)
            let delegate = SearchDelegate()
            bar.delegate = delegate
            bar.scopeButtonTitles = ["All", "Nearby", "Saved"]
            bar.setScopeBarButtonTitleTextAttributes([.foregroundColor: UIColor.orange], for: .normal)
            bar.setScopeBarButtonTitleTextAttributes([.foregroundColor: UIColor.blue], for: .selected)
            bar.setShowsScope(true, animated: true)
            bar.showsSearchResultsButton = true
            bar.placeholder = nil
            bar.isSearchResultsButtonSelected = true
            window.layoutIfNeeded()
            let results = try #require(bar.searchTextField.rightView as? _SearchIconButton)
            #expect(results.isSelected && results.intrinsicContentSize.width > 0)
            #expect(results._defaultActionIsSingleTap && results._hasMinimumTouchTarget)
            results.sendActions(for: .touchUpInside)
            bar.text = "Harbor"
            #expect(bar.searchTextField.rightViewMode == .never)
            let scope = try #require(bar.subviews.compactMap { $0 as? _SearchScopeBar }.first)
            let saved = try #require(scope.accessibilityElements?.last as? UIAccessibilityElement)
            #expect(saved.accessibilityLabel == "Saved" && saved.accessibilityValue == "3 of 3")
            #expect(saved.accessibilityActivate())
            #expect(bar.selectedScopeButtonIndex == 2 && bar.text == "Harbor")
            #expect(delegate.events == ["list", "scope 2"])
            let selected = try #require(scope.accessibilityElements?.last as? UIAccessibilityElement)
            #expect(selected.accessibilityTraits.contains(.selected))
            for theme in [UITheme.iOS, .material] {
                bar.traitOverrides.theme = theme
                window.layoutIfNeeded()
                let rendered = UIGraphicsImageRenderer(size: scope.bounds.size).image { _ in scope.draw(scope.bounds) }
                #expect(rendered.size.width > 0)
            }
            bar.scopeButtonTitles = nil
            #expect(bar.selectedScopeButtonIndex == 0)
        }
    }
}
