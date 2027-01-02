import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

/// Records what the views below ran, for actions that outlive the test's locals.
@MainActor private final class ActionLog {
    var entries: [String] = []
}

/// Counts refreshes from a `@Sendable` refresh action.
private actor RefreshCount {
    var value = 0
    func add() { value += 1 }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct SearchSelectionAndListStyleTests {
    private func same(_ a: UIColor?, _ b: UIColor) -> Bool {
        let light = UITraitCollection(userInterfaceStyle: .light)
        guard let a = a?.resolvedColor(with: light) else { return false }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        _ = a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        _ = b.resolvedColor(with: light).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return abs(r1 - r2) < 0.01 && abs(g1 - g2) < 0.01 && abs(b1 - b2) < 0.01 && abs(a1 - a2) < 0.01
    }

    private func offsets(of range: UITextRange?, in field: UITextField) -> (Int, Int)? {
        guard let range else { return nil }
        return (field.offset(from: field.beginningOfDocument, to: range.start), field.offset(from: range.start, to: range.end))
    }

    // MARK: Search

    @Test func searchSelectionFollowsTheFieldAndMovesIt() async throws {
        let query = State(initialValue: "red shoes")
        let selection = State<TextSelection?>(initialValue: nil)
        let hosted = Hosted(Text("Shop")
            .searchable(text: query.projectedValue)
            .searchSelection(selection.projectedValue))
        await hosted.settle()
        let bar = try #require(hosted.all(UISearchBar.self).first)
        let field = bar.searchTextField
        #expect(field.becomeFirstResponder())
        let start = try #require(field.position(from: field.beginningOfDocument, offset: 4))
        let end = try #require(field.position(from: start, offset: 5))
        field.selectedTextRange = field.textRange(from: start, to: end)
        let text = query.wrappedValue
        let chosen = try #require(selection.wrappedValue)
        #expect(chosen == TextSelection(range: text.index(text.startIndex, offsetBy: 4)..<text.endIndex))
        // Setting the binding moves the field's selection.
        selection.wrappedValue = TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: 3))
        let coordinator = try #require(bar.delegate as? _SearchCoordinator)
        coordinator.node?.syncController()
        let shown = try #require(offsets(of: field.selectedTextRange, in: field))
        #expect(shown.0 == 3 && shown.1 == 0)
        field.resignFirstResponder()
    }

    @Test func avoidHidingContentKeepsTheNavigationBarWhileSearching() async throws {
        func controller(_ behavior: SearchPresentationToolbarBehavior?) async throws -> UISearchController {
            let base = Text("Results").searchable(text: .constant(""))
            let content = behavior.map { AnyView(base.searchPresentationToolbarBehavior($0)) } ?? AnyView(base)
            let hosted = Hosted(NavigationStack { content })
            await hosted.settle()
            let navigation = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
            return try #require(navigation.topViewController?.navigationItem.searchController)
        }
        #expect(try await controller(nil).hidesNavigationBarDuringPresentation)
        #expect(try await !controller(.avoidHidingContent).hidesNavigationBarDuringPresentation)
    }

    // MARK: Context menus

    @Test func contextMenuShowsItsButtonsAndRunsTheChosenOne() async throws {
        let log = ActionLog()
        let hosted = Hosted(VStack {
            Text("Photo").contextMenu {
                Button("Copy") { log.entries.append("copy") }
                Button("Remove", role: .destructive) { log.entries.append("remove") }
            }
            Text("Plain")
            Text("Off").contextMenu { Button("Hidden") {} }.disabled(true)
        })
        await hosted.settle()
        let interactions = hosted.all(UIView.self).flatMap(\.interactions).compactMap { $0 as? UIContextMenuInteraction }
        #expect(interactions.count == 1)
        let interaction = try #require(interactions.first)
        let photo = try #require(hosted.frame(of: "Photo"))
        let owner = try #require(interaction.view)
        #expect(owner.convert(owner.bounds, to: hosted.window).contains(CGPoint(x: photo.midX, y: photo.midY)))
        #expect(interaction._presentWithoutTouch(asControlMenu: false))
        await hosted.settle()
        #expect(hosted.frame(of: "Remove") != nil)
        await hosted.tap(text: "Copy")
        await hosted.finishTransitions()
        #expect(log.entries == ["copy"])
        #expect(hosted.frame(of: "Remove") == nil)
    }

    @Test func aNilContextMenuShowsNone() async {
        let menu: ContextMenu<Button<Text>>? = nil
        let hosted = Hosted(Text("Card").contextMenu(menu))
        await hosted.settle()
        #expect(hosted.all(UIView.self).flatMap(\.interactions).compactMap { $0 as? UIContextMenuInteraction }.isEmpty)
    }

    // MARK: Refresh

    @Test func refreshableListsPullToRefreshAndStopWhenTheActionEnds() async throws {
        let count = RefreshCount()
        let hosted = Hosted(List { Text("Headline") }.refreshable { await count.add() })
        await hosted.settle()
        let scroll = try #require(hosted.all(UIScrollView.self).first { $0.refreshControl != nil })
        let control = try #require(scroll.refreshControl)
        control.beginRefreshing()
        control.sendActions(for: .valueChanged)
        await hosted.settle(until: { !control.isRefreshing })
        #expect(await count.value == 1)
        #expect(!control.isRefreshing)
        // Without the modifier there's no control, and a scroll view inside a refreshable one doesn't get one too.
        let plain = Hosted(ScrollView { Text("Story") })
        #expect(plain.all(UIScrollView.self).allSatisfy { $0.refreshControl == nil })
        let nested = Hosted(ScrollView { ScrollView(.horizontal) { Text("Row") }; ScrollView { Text("Inner") } }.refreshable {})
        #expect(nested.all(UIScrollView.self).filter { $0.refreshControl != nil }.count == 1)
    }

    // MARK: List styling

    @Test func hiddenScrollContentBackgroundShowsWhatsBehindTheList() async {
        /// The opaque fills that cover the whole list.
        func fills(_ visibility: Visibility) -> [UIColor] {
            let hosted = Hosted(List { Text("Item") }.listStyle(.insetGrouped).scrollContentBackground(visibility))
            return hosted.all(_ShapeHostView.self)
                .filter { $0.bounds.width >= 399 && $0.bounds.height >= 700 }
                .compactMap { $0.shapeLayer.fillColor }
                .filter { $0.alpha > 0 }
                .map { UIColor(cgColor: $0) }
        }
        #expect(fills(.automatic).contains { same($0, .systemGroupedBackground) })
        #expect(fills(.hidden).isEmpty)
    }

    @Test func rowSpacingSeparatesRowsAndSectionSpacingSeparatesSections() async throws {
        func gap(_ list: some View, _ first: String, _ second: String) throws -> CGFloat {
            let hosted = Hosted(list)
            let a = try #require(hosted.frame(of: first)), b = try #require(hosted.frame(of: second))
            return b.midY - a.midY
        }
        let rows = try gap(List { Text("One"); Text("Two") }.listStyle(.insetGrouped), "One", "Two")
        let spaced = try gap(List { Text("One"); Text("Two") }.listStyle(.insetGrouped).listRowSpacing(12), "One", "Two")
        #expect(abs(spaced - rows - 12) < 1.5)
        let sections = try gap(List { Section { Text("One") }; Section { Text("Two") } }.listStyle(.insetGrouped), "One", "Two")
        let wide = try gap(List { Section { Text("One") }; Section { Text("Two") } }.listStyle(.insetGrouped).listSectionSpacing(60), "One", "Two")
        #expect(wide > sections)
        let compact = try gap(List { Section { Text("One") }; Section { Text("Two") } }.listStyle(.insetGrouped).listSectionSpacing(.compact), "One", "Two")
        #expect(compact < wide)
    }

    @Test func separatorTintColorsTheRowsSeparator() async {
        let hosted = Hosted(List {
            Text("Top").listRowSeparatorTint(.green)
            Text("Bottom")
        }.listStyle(.plain))
        await hosted.settle()
        let thin = hosted.all(UIView.self).filter { $0.bounds.height > 0 && $0.bounds.height <= 1 && $0.bounds.width > 100 }
        #expect(thin.contains { same($0.backgroundColor, UIColor(Color.green)) })
    }

    @Test func increasedHeaderProminenceMakesSectionHeadersLarger() async throws {
        func headerSize(_ prominence: Prominence) throws -> CGFloat {
            let hosted = Hosted(List { Section("Recent") { Text("Row") } }.listStyle(.plain).headerProminence(prominence))
            let label = try #require(hosted.labels().first { $0.attributedText?.string.lowercased() == "recent" })
            let font = label.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
            return font?.pointSize ?? label.font.pointSize
        }
        #expect(try headerSize(.increased) > headerSize(.standard))
    }

    // MARK: Text styling around views

    @Test func textDecorationsOnAContainerReachTheTextInside() async throws {
        let hosted = Hosted(VStack {
            Text("Sale")
            Text("Plain").underline(false)
        }
        .underline(color: .red)
        .strikethrough()
        .kerning(2)
        .baselineOffset(3))
        await hosted.settle()
        let sale = try #require(hosted.label("Sale")?.attributedText)
        #expect(sale.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(same(sale.attribute(.underlineColor, at: 0, effectiveRange: nil) as? UIColor, UIColor(Color.red)))
        #expect(sale.attribute(.strikethroughStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(sale.attribute(.kern, at: 0, effectiveRange: nil) as? CGFloat == 2)
        #expect(sale.attribute(.baselineOffset, at: 0, effectiveRange: nil) as? CGFloat == 3)
        // A text's own modifier, inside, wins.
        let plain = try #require(hosted.label("Plain")?.attributedText)
        #expect((plain.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int ?? 0) == 0)
    }

    // MARK: Scroll clipping and event modifiers

    @Test func scrollClipDisabledLetsContentDrawOutsideTheScrollView() async throws {
        let clipped = Hosted(ScrollView { Text("Card") })
        #expect(try #require(clipped.all(UIScrollView.self).first).clipsToBounds)
        let open = Hosted(ScrollView { Text("Card") }.scrollClipDisabled())
        #expect(try !#require(open.all(UIScrollView.self).first).clipsToBounds)
    }

    @Test func eventModifiersHaveTheirIOSValues() {
        #expect(EventModifiers.capsLock.rawValue == 1)
        #expect(EventModifiers.shift.rawValue == 2)
        #expect(EventModifiers.control.rawValue == 4)
        #expect(EventModifiers.option.rawValue == 8)
        #expect(EventModifiers.command.rawValue == 16)
        #expect(EventModifiers.numericPad.rawValue == 32)
    }

    @Test func aRepeatingButtonRunsWhileHeldAndOnceForATap() async throws {
        var steps = 0, plain = 0
        let hosted = Hosted(VStack {
            Button("Step") { steps += 1 }.buttonRepeatBehavior(.enabled)
            Button("Plain") { plain += 1 }
        })
        await hosted.settle()
        func hold(_ text: String) throws {
            let frame = try #require(hosted.frame(of: text))
            hosted.press(CGPoint(x: frame.midX, y: frame.midY)) {
                // A second and a half of frames with the finger down.
                var t = CACurrentMediaTime()
                for _ in 0..<90 { t += 1.0 / 60; CADisplayLink._tick(timestamp: t, duration: 1.0 / 60) }
            }
        }
        // Half a second, then ten times a second: 0.5, 0.6 ... 1.4; lifting the finger adds none.
        try hold("Step")
        #expect(steps == 10)
        await hosted.tap(text: "Step")
        #expect(steps == 11)
        // Without the behavior, holding runs the action once, on release.
        try hold("Plain")
        #expect(plain == 1)
    }
}
}
