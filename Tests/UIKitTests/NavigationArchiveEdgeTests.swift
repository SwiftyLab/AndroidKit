import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct NavigationArchiveEdgeTests {
        @Test func navigationBarRebuildsTheTitleAndBadgeFromSavedState() throws {
            useTestFonts()
            let archive = NSKeyedArchiver(requiringSecureCoding: true)
            archive.encode("Inbox", forKey: "back")
            archive.encode(12, forKey: "count")
            archive.finishEncoding()
            let coder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            defer { coder.finishDecoding() }
            let title = try #require(coder.decodeObject(of: NSString.self, forKey: "back")) as String
            let count = coder.decodeInteger(forKey: "count")
            let item = UIBarItem()
            item.title = title
            let back = try #require(_BackButton(coder: coder))
            back._titleAttributes = [.font: UIFont.systemFont(ofSize: 16)]
            let arrowWidth = back._width(for: nil)
            back._setTitle(item.title)
            let fit = back.sizeThatFits(CGSize(width: 300, height: 44))
            #expect(back._title == "Inbox" && fit.width > arrowWidth)
            let badge = try #require(_BarBadgeView(coder: coder))
            let style = UITheme.current._control(\.navigationBar.buttons.badge)
            badge.apply(.count(count), style: style)
            #expect(!badge.isDot && badge.text == "12")
            #expect(badge.bounds.width >= badge.bounds.height)
            badge.apply(.indicator(), style: style)
            #expect(badge.isDot && badge.bounds.width == style.dotSize)
            let group = try #require(_GlassCapsuleView(coder: coder))
            group._fill = .red
            group.frame = CGRect(x: 0, y: 0, width: fit.width + 30, height: 40)
            group.addSubview(back)
            group.addSubview(badge)
            group.layoutIfNeeded()
            #expect(group.layer.cornerRadius == 20 && group.backgroundColor == .red)
            let background = try #require(_BarBackgroundView(coder: coder))
            let appearance = UIBarAppearance(coder: coder)
            appearance.configureWithTransparentBackground()
            #expect(!appearance._hasBackground)
            appearance.backgroundColor = .blue
            #expect(appearance._hasBackground)
            background.frame = CGRect(x: 0, y: 0, width: 340, height: 52)
            background.apply(appearance)
            background.addSubview(group)
            background.layoutIfNeeded()
            #expect(background.bounds.contains(group.frame))
            let editor = try #require(_RenameField(coder: coder))
            editor.text = "Draft"
            group.addSubview(editor)
            #expect(!editor.textFieldShouldReturn(editor))
            #expect(editor.superview == nil && back._title == "Inbox")
        }

        @Test func aRestoredMoreListShowsOnlyOverflowAndClearsTheReturningSelection() throws {
            useTestFonts()
            let tabs = UITabBarController()
            let pages = (1...10).map { i in
                let page = UIViewController()
                page.title = "Section \(i)"
                page.tabBarItem = UITabBarItem(title: page.title, image: nil, tag: i)
                return page
            }
            tabs.viewControllers = pages
            let more = try #require(_MoreListViewController(coder: NSCoder()))
            more._owner = tabs
            let table = try #require(more.view as? UITableView)
            table.frame = CGRect(x: 0, y: 0, width: 350, height: 320)
            more.viewWillAppear(false)
            table.layoutIfNeeded()
            let count = more.tableView(table, numberOfRowsInSection: 0)
            try #require(count == 3 || count == 6)
            let end = IndexPath(row: count - 1, section: 0)
            let last = more.tableView(table, cellForRowAt: end)
            #expect(last.textLabel?.text == "Section 10" && last.accessoryType == .disclosureIndicator)
            table.selectRow(at: end, animated: false, scrollPosition: .none)
            more.viewWillAppear(false)
            #expect(table.indexPathForSelectedRow == nil)
        }

        @Test func browserButtonsRespectTheRestoredCreationPolicy() throws {
            let browser = UIDocumentBrowserViewController(forOpening: nil)
            let list = try #require(_DocumentBrowserList(coder: NSCoder()))
            list.browser = browser
            browser.localizedCreateDocumentActionTitle = "New note"
            list._updateItems()
            let items = try #require(list.navigationItem.rightBarButtonItems)
            #expect(items.count == 2 && items.first?.accessibilityLabel == "New note")
            browser.allowsDocumentCreation = false
            list._updateItems()
            #expect(list.navigationItem.rightBarButtonItems?.count == 1)
        }

        @Test func restoredDotsReverseReadingDirectionAndLoseTheirLabelWhenEmpty() throws {
            let pages = try #require(_PageDotsView(coder: NSCoder()))
            pages.frame = CGRect(x: 0, y: 0, width: 200, height: 37)
            pages.semanticContentAttribute = .forceRightToLeft
            pages.numberOfPages = 4
            pages.currentPage = 2
            pages.layoutIfNeeded()
            #expect(pages.accessibilityValue == "Page 3 of 4")
            let first = try #require(pages.subviews.first)
            let last = try #require(pages.subviews.last)
            #expect(first.frame.midX > last.frame.midX)
            #expect(first.frame.midX + last.frame.midX == pages.bounds.width)
            pages.numberOfPages = 0
            #expect(pages.accessibilityValue == nil && pages.subviews.isEmpty)
        }
    }
}
