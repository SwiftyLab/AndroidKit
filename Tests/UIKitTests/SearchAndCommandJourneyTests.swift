import Foundation
import Symbols
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct SearchAndCommandJourneyTests {
        @Test func searchFieldUsesBarInputPolicy() {
            let bar = UISearchBar()
            bar.scopeButtonTitles = ["All", "Nearby"]
            bar.setShowsScope(true, animated: true)
            let field = bar.searchTextField
            #expect(bar.showsScopeBar && bar.canBecomeFirstResponder == field.canBecomeFirstResponder)
            let accessory = UIToolbar()
            bar.inputAccessoryView = accessory
            #expect(bar.inputAccessoryView === accessory)
            bar.autocapitalizationType = .words
            bar.autocorrectionType = .no
            bar.spellCheckingType = .yes
            bar.smartQuotesType = .no
            bar.smartDashesType = .no
            bar.smartInsertDeleteType = .yes
            bar.inlinePredictionType = .yes
            bar.mathExpressionCompletionType = .no
            bar.grammarCheckingType = .yes
            #expect(field.autocapitalizationType == .words && bar.autocorrectionType == .no)
            #expect(bar.spellCheckingType == .yes && bar.smartQuotesType == .no)
            #expect(bar.smartDashesType == .no && bar.smartInsertDeleteType == .yes)
            #expect(bar.inlinePredictionType == .yes && bar.mathExpressionCompletionType == .no)
            #expect(bar.grammarCheckingType == .yes)
            bar.keyboardType = .emailAddress
            bar.keyboardAppearance = .dark
            bar.returnKeyType = .go
            bar.enablesReturnKeyAutomatically = true
            bar.allowsNumberPadPopover = false
            #expect(bar.keyboardType == .emailAddress && bar.keyboardAppearance == .dark)
            #expect(field.returnKeyType == .go && bar.enablesReturnKeyAutomatically && !bar.allowsNumberPadPopover)
            bar.isSecureTextEntry = true
            bar.textContentType = .password
            let rules = UITextInputPasswordRules(descriptor: "minlength: 10;")
            bar.passwordRules = rules
            bar.conversationContext = nil
            bar.writingToolsBehavior = .none
            bar.allowedWritingToolsResultOptions = .plainText
            #expect(bar.isSecureTextEntry && bar.textContentType == .password && bar.passwordRules === rules)
            #expect(bar.conversationContext == nil && bar.writingToolsBehavior == .none)
            #expect(bar.allowedWritingToolsResultOptions == .plainText)
            bar.setShowsScope(false, animated: false)
            #expect(!bar.showsScopeBar)
        }

        @Test func searchTabProvidesSidebarCell() {
            let controller = UIViewController()
            let tab = UISearchTab { _ in controller }
            #expect(tab.identifier == UISearchTab.identifier && tab.viewController === controller)
            #expect(!UISearchTab().automaticallyActivatesSearch)
            let custom = UISearchTab(title: "Lookup", image: nil, identifier: "lookup")
            let cell = UITabSidebarItem(request: .init(_content: .tab(custom)))
            guard case .tab(let tabContent) = cell.content else {
                Issue.record("Expected the search tab")
                return
            }
            #expect(tabContent === custom && cell.defaultContentConfiguration().text == "Lookup")
            #expect((cell.contentConfiguration as? UIListContentConfiguration)?.text == custom.title)
            #expect(!cell.configurationState.isSelected)
            #expect(cell.backgroundConfiguration == cell.defaultBackgroundConfiguration())
            let actionCell = UITabSidebarItem(request: .init())
            #expect(actionCell.defaultContentConfiguration().text == "")
            #expect(UITabAccessory().contentView.superview == nil)
            #expect(UINavigationItem.SearchBarPlacement.inline == .integrated)
            #expect(UIScreen.OverscanCompensation.insetApplicationFrame == .none)
        }

        @Test func toolbarGroupsAndMetricOverrides() {
            let icon = UIImage()
            let item = UIBarButtonItem(image: icon, landscapeImagePhone: icon, style: .plain, target: nil, action: nil)
            #expect(item.landscapeImagePhone === icon)
            item.accessibilityTraits = [.button, .selected]
            #expect(item.accessibilityTraits.contains(.selected))
            item.setTitleTextAttributes([.kern: 2], for: .selected)
            #expect(item.titleTextAttributes(for: .selected)?[.kern] as? Int == 2)
            let traits = UITraitCollection.current
            #expect(UIBarButtonItem.appearance(for: traits) !==
                    UIBarButtonItem.appearance(for: traits, whenContainedInInstancesOf: [UIToolbar.self]))
            let metrics = UIBarMetrics.landscapePhonePrompt
            #expect(metrics == .compactPrompt)
            item.setBackgroundImage(icon, for: .normal, barMetrics: metrics)
            item.setBackgroundImage(icon, for: .selected, style: .done, barMetrics: metrics)
            #expect(item.backgroundImage(for: .normal, barMetrics: metrics) === icon)
            #expect(item.backgroundImage(for: .selected, style: .done, barMetrics: metrics) === icon)
            let offset = UIOffset(horizontal: 3, vertical: 1)
            item.setBackgroundVerticalPositionAdjustment(4, for: metrics)
            item.setTitlePositionAdjustment(offset, for: metrics)
            #expect(item.backgroundVerticalPositionAdjustment(for: metrics) == 4)
            #expect(item.titlePositionAdjustment(for: metrics) == offset)
            item.setBackButtonBackgroundImage(icon, for: .normal, barMetrics: metrics)
            item.setBackButtonBackgroundVerticalPositionAdjustment(2, for: metrics)
            item.setBackButtonTitlePositionAdjustment(offset, for: metrics)
            #expect(item.backButtonBackgroundImage(for: .normal, barMetrics: metrics) === icon)
            #expect(item.backButtonBackgroundVerticalPositionAdjustment(for: metrics) == 2)
            #expect(item.backButtonTitlePositionAdjustment(for: metrics) == offset)
            var badge = UIBarButtonItem.Badge.count(2)
            badge.font = .systemFont(ofSize: 11)
            badge.backgroundColor = .red
            badge.foregroundColor = .white
            item.badge = badge
            #expect(item.badge?.font?.pointSize == 11)
            #expect(item.badge?.foregroundColor == .white && item.badge?.backgroundColor == .red)
            let groups = [item.creatingFixedGroup(), item.creatingMovableGroup(customizationIdentifier: "move"),
                          item.creatingOptionalGroup(customizationIdentifier: "hide", isInDefaultCustomization: false)]
            for group in groups {
                #expect(!group.isDisplayingRepresentativeItem && group.barButtonItems.first === item)
            }
            #expect(UIBarButtonItemGroup().barButtonItems.isEmpty && UIBarButtonItemGroup(coder: NSCoder()) != nil)
            #expect(UIBarButtonItemGroup.fixedSpace().barButtonItems.first?.width == UIBarButtonItem.fixedSpace().width)
        }

        private func playOnce<Effect: SymbolEffect & DiscreteSymbolEffect>(_ effect: Effect, on item: UIBarButtonItem) {
            item.addSymbolEffect(effect)
            item.removeSymbolEffect(ofType: effect)
        }

        @Test func alternateCommandsAndDeferredMenuItems() {
            let alternate = UICommandAlternate(title: "Save As", action: "saveAs:", modifierFlags: .alternate)
            let save = UICommand(title: "Save", subtitle: "Here", action: "save:", alternates: [alternate])
            #expect(save.alternates.first?.title == "Save As" && alternate.action == "saveAs:")
            #expect(alternate.modifierFlags == .alternate && save.sender == nil && save.presentationSourceItem == nil)
            let image = UIImage()
            save.image = image
            save.title = "Save now"
            let pin = UICommand(title: "Pin", subtitle: "Keep", selectedImage: image, action: "pin:")
            let key = UIKeyCommand(input: "s", modifierFlags: .command, action: "save:", discoverabilityTitle: "Save")
            key.title = save.title
            key.image = save.image
            #expect(key.title == "Save now" && key.image === image && key.propertyList == nil && key.alternates.isEmpty)
            let menu = UIMenu(title: "Edit", subtitle: "Draft", children: [save, pin])
            let list = UIMenu(title: "File", subtitle: "Options", preferredElementSize: .large, children: [menu, key])
            let item = UIBarButtonItem(title: "Edit", image: nil, target: nil, action: nil, menu: list)
            #expect(item.menu?.children.first === menu && menu.children.last === pin)
            item.addSymbolEffect(.pulse)
            item.removeSymbolEffect(ofType: .pulse)
            item.addSymbolEffect(.scale)
            item.removeSymbolEffect(ofType: .scale)
            playOnce(.bounce, on: item)
            item.removeAllSymbolEffects()
            item.setSymbolImage(image, contentTransition: .replace)
            #expect(item.image === image)
            let deferred = UIDeferredMenuElement.usingFocus(identifier: .init("file"), shouldCacheItems: false)
            #expect(deferred.identifier.rawValue == "file")
            let provider = UIDeferredMenuElement.Provider { callback in callback([save]) }
            var loaded: [UIMenuElement] = []
            provider._provider? { loaded = $0 }
            #expect(loaded.first === save && UIDeferredMenuElement.Provider()._provider == nil)
        }

        @Test func decodedCommandsStartWithoutAlternates() {
            let decoder = NSCoder()
            #expect(UICommand(coder: decoder)?.alternates.isEmpty == true)
            #expect(UIKeyCommand(coder: decoder)?.image == nil && UIMenu(coder: decoder)?.children.isEmpty == true)
            #expect(UICommandAlternate().title.isEmpty && UICommandAlternate(coder: decoder)?.modifierFlags == [])
            #expect(UIMenuDisplayPreferences(coder: decoder) != nil)
            #expect(UIMenuDisplayPreferences() !== UIMenuDisplayPreferences())
        }
    }
}
