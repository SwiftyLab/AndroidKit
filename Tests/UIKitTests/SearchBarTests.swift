import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

@MainActor private final class SearchRecorder: NSObject, UISearchBarDelegate {
    var calls: [String] = []
    var allowBegin = true
    var allowChange = true

    func searchBarShouldBeginEditing(_ searchBar: UISearchBar) -> Bool { calls.append("shouldBegin"); return allowBegin }
    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) { calls.append("didBegin") }
    func searchBarShouldEndEditing(_ searchBar: UISearchBar) -> Bool { calls.append("shouldEnd"); return true }
    func searchBarTextDidEndEditing(_ searchBar: UISearchBar) { calls.append("didEnd") }
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) { calls.append("text \(searchText)") }
    func searchBar(_ searchBar: UISearchBar, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool { allowChange }
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { calls.append("search") }
    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) { calls.append("cancel") }
    func searchBarBookmarkButtonClicked(_ searchBar: UISearchBar) { calls.append("bookmark") }
    func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) { calls.append("scope \(selectedScope)") }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct SearchBarTests {
    let platform = HeadlessPlatform()

    private func makeBar() -> (UIWindow, UISearchBar, SearchRecorder) {
        Platforms.current = platform
        _ = UIResponder._firstResponder?.resignFirstResponder()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 700))
        window.isHidden = false
        let bar = UISearchBar()
        let recorder = SearchRecorder()
        bar.delegate = recorder
        bar.sizeToFit()
        bar.frame = CGRect(x: 0, y: 0, width: 375, height: bar.frame.height)
        window.addSubview(bar)
        window.layoutIfNeeded()
        return (window, bar, recorder)
    }

    @Test func defaultsAndSize() {
        let (_, bar, _) = makeBar()
        #expect(bar.frame.height == 56)
        #expect(bar.placeholder == nil)
        #expect(bar.searchTextField.placeholder == "Search")
        #expect(bar.returnKeyType == .search)
        #expect(bar.searchBarStyle == .default)
        #expect(bar.barPosition == .any)
        #expect(bar.searchTextField.frame.height == 36)
        #expect(bar.searchTextField.frame.minX == 8)
        #expect(bar.searchTextField.leftView != nil)
        bar.placeholder = "Find fruit"
        #expect(bar.searchTextField.placeholder == "Find fruit")
        bar.prompt = "Prompt"
        #expect(bar.sizeThatFits(CGSize(width: 375, height: 0)).height == 76)
        bar.scopeButtonTitles = ["All", "Fruit"]
        #expect(bar.sizeThatFits(CGSize(width: 375, height: 0)).height == 76)
        bar.showsScopeBar = true
        #expect(bar.sizeThatFits(CGSize(width: 375, height: 0)).height == 120)
        // Traits go to the field.
        bar.keyboardType = .emailAddress
        #expect(bar.searchTextField.keyboardType == .emailAddress)
    }

    @Test func editingGoesThroughTheDelegate() {
        let (_, bar, recorder) = makeBar()
        #expect(bar.becomeFirstResponder())
        #expect(bar.isFirstResponder)
        #expect(bar.searchTextField.isEditing)
        bar.searchTextField.insertText("ki")
        bar.searchTextField.insertText("wi")
        #expect(bar.text == "kiwi")
        recorder.allowChange = false
        bar.searchTextField.insertText("x")
        #expect(bar.text == "kiwi")
        bar.searchTextField.insertText("\n")
        #expect(bar.isFirstResponder)
        #expect(bar.resignFirstResponder())
        #expect(recorder.calls == ["shouldBegin", "didBegin", "text ki", "text kiwi", "search", "shouldEnd", "didEnd"])
        // Setting the text in code doesn't call the delegate.
        bar.text = "apple"
        #expect(recorder.calls.last == "didEnd")
    }

    @Test func refusingToBeginKeepsTheKeyboardAway() {
        let (_, bar, recorder) = makeBar()
        recorder.allowBegin = false
        #expect(!bar.becomeFirstResponder())
        #expect(!bar.isFirstResponder)
    }

    @Test func cancelBookmarkAndScopeButtons() {
        let (_, bar, recorder) = makeBar()
        bar.setShowsCancelButton(true, animated: false)
        bar.layoutIfNeeded()
        let cancel = bar.subviews.compactMap { $0 as? UIButton }.first { $0.currentTitle == "Cancel" }!
        #expect(!cancel.isHidden)
        #expect(bar.searchTextField.frame.maxX < cancel.frame.minX)
        cancel.sendActions(for: .touchUpInside)
        #expect(recorder.calls == ["cancel"])
        bar.showsCancelButton = false
        bar.layoutIfNeeded()
        #expect(abs(bar.searchTextField.frame.maxX - (375 - 8)) < 0.01)

        bar.showsBookmarkButton = true
        let bookmark = bar.searchTextField.rightView as? UIControl
        #expect(bookmark != nil)
        bookmark?.sendActions(for: .touchUpInside)
        #expect(recorder.calls.last == "bookmark")
        bar.text = "x"
        #expect(bar.searchTextField.rightViewMode == .never)

        bar.scopeButtonTitles = ["All", "Fruit", "Vegetables"]
        bar.showsScopeBar = true
        bar.layoutIfNeeded()
        let scope = bar.subviews.compactMap { $0 as? _SearchScopeBar }.first!
        #expect(!scope.isHidden)
        scope.select(2)
        #expect(bar.selectedScopeButtonIndex == 2)
        #expect(recorder.calls.last == "scope 2")
        // Setting it in code doesn't call the delegate.
        bar.selectedScopeButtonIndex = 0
        #expect(recorder.calls.last == "scope 2")
        #expect((scope.accessibilityElements ?? []).count == 3)
    }

    @Test func tokensSitBeforeTheTextAndDeleteInTwoSteps() {
        Platforms.current = platform
        let field = UISearchTextField(frame: CGRect(x: 0, y: 0, width: 300, height: 36))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        window.isHidden = false
        window.addSubview(field)
        let token = UISearchToken(icon: nil, text: "Fruit")
        token.representedObject = 1
        field.insertToken(token, at: 0)
        field.insertToken(UISearchToken(icon: nil, text: "Red"), at: 1)
        #expect(field.tokens.count == 2)
        field.layoutIfNeeded()
        let plain = UISearchTextField(frame: field.frame)
        #expect(field.textRect(forBounds: field.bounds).minX > plain.textRect(forBounds: plain.bounds).minX + 40)
        #expect(field.becomeFirstResponder())
        field.insertText("ap")
        field.deleteBackward()
        #expect(field.text == "a")
        field.deleteBackward()
        #expect(field.text == "")
        // At the start: the first Delete selects the last token, the second removes it.
        field.deleteBackward()
        #expect(field.tokens.count == 2)
        field.deleteBackward()
        #expect(field.tokens.map { $0.text } == ["Fruit"])
        #expect(field.tokens(in: field.textualRange).count == 1)
        field.replaceTextualPortion(of: field.textualRange, with: UISearchToken(icon: nil, text: "Green"), at: 1)
        #expect(field.tokens.map { $0.text } == ["Fruit", "Green"])
        #expect(field.accessibilityValue == "Fruit, Green")
        field.removeToken(at: 0)
        #expect(field.tokens.count == 1)
        _ = field.resignFirstResponder()
    }

    @Test func worksAsATableHeader() {
        let (window, _, _) = makeBar()
        let table = UITableView(frame: window.bounds, style: .plain)
        let bar = UISearchBar()
        bar.sizeToFit()
        table.tableHeaderView = bar
        window.addSubview(table)
        window.layoutIfNeeded()
        #expect(bar.frame.height == 56)
        #expect(bar.frame.width == table.bounds.width)
    }
}
}
