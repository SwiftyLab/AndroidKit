import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct BarSheetAndTextStylingTests {
    private func same(_ a: UIColor?, _ b: UIColor) -> Bool {
        let light = UITraitCollection(userInterfaceStyle: .light)
        guard let a = a?.resolvedColor(with: light) else { return false }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        _ = a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        _ = b.resolvedColor(with: light).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return abs(r1 - r2) < 0.01 && abs(g1 - g2) < 0.01 && abs(b1 - b2) < 0.01 && abs(a1 - a2) < 0.01
    }

    private func topController(_ hosted: Hosted<some View>) throws -> UIViewController {
        let navigation = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        return try #require(navigation.topViewController)
    }

    // MARK: Bars

    @Test func toolbarBackgroundColorsThisScreensNavigationBar() async throws {
        let hosted = Hosted(NavigationStack {
            Text("Orders")
                .navigationTitle("Orders")
                .toolbarBackground(Color.indigo, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        })
        await hosted.settle()
        let item = try topController(hosted).navigationItem
        #expect(same(item.standardAppearance?.backgroundColor, UIColor(Color.indigo)))
        #expect(same(item.scrollEdgeAppearance?.backgroundColor, UIColor(Color.indigo)))
        let title = item.standardAppearance?.titleTextAttributes[.foregroundColor] as? UIColor
        #expect(same(title, UIColor.label.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))))
    }

    @Test func hiddenToolbarBackgroundLeavesTheBarClear() async throws {
        let hosted = Hosted(NavigationStack { Text("Map").toolbarBackground(.hidden, for: .navigationBar) })
        await hosted.settle()
        let item = try topController(hosted).navigationItem
        let appearance = try #require(item.standardAppearance)
        #expect(appearance.backgroundColor == nil && appearance.backgroundEffect == nil && appearance.shadowColor == nil)
        let plain = Hosted(NavigationStack { Text("Map") })
        await plain.settle()
        #expect(try topController(plain).navigationItem.standardAppearance == nil)
    }

    // MARK: Sheets

    @Test func presentationBackgroundContentFillsTheSheetBehindItsContent() async throws {
        let hosted = Hosted(Text("Home").sheet(isPresented: .constant(true)) {
            Text("Details")
                .presentationBackground { Text("Backdrop") }
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        })
        await hosted.settle()
        await hosted.finishTransitions()
        let sheet = try #require(hosted.controller.presentedViewController)
        await hosted.settle()
        let backdrop = try #require(hosted.frame(of: "Backdrop"))
        let details = try #require(hosted.frame(of: "Details"))
        // Both show, the backdrop centered in the sheet behind the content.
        let sheetFrame = sheet.view.convert(sheet.view.bounds, to: hosted.window)
        #expect(abs(backdrop.midX - sheetFrame.midX) < 1 && abs(details.midX - sheetFrame.midX) < 1)
        let views = sheet.view.subviews
        let backdropIndex = try #require(views.firstIndex { hosted.all(UILabel.self, in: $0).contains { $0.attributedText?.string == "Backdrop" } })
        let detailsIndex = try #require(views.firstIndex { hosted.all(UILabel.self, in: $0).contains { $0.attributedText?.string == "Details" } })
        #expect(backdropIndex < detailsIndex)
        #expect(sheet.sheetPresentationController?.largestUndimmedDetentIdentifier == .medium)
        hosted.controller.dismiss(animated: false)
    }

    // MARK: Scroll indicators

    @Test func scrollIndicatorsFlashWhenTheyAppearAndWhenTheTriggerChanges() async throws {
        func shownIndicators(_ scroll: UIScrollView) -> Int {
            scroll.subviews.filter { !$0.isHidden && $0.alpha > 0 && min($0.bounds.width, $0.bounds.height) <= 3 && max($0.bounds.width, $0.bounds.height) > 3 }.count
        }
        let rows = VStack { ForEach(0..<60) { Text("Line \($0)") } }
        let quiet = Hosted(ScrollView { rows })
        await quiet.settle()
        #expect(shownIndicators(try #require(quiet.all(UIScrollView.self).first)) == 0)
        let flashing = Hosted(ScrollView { rows }.scrollIndicatorsFlash(onAppear: true))
        await flashing.settle()
        #expect(shownIndicators(try #require(flashing.all(UIScrollView.self).first)) == 1)
        struct Triggered: View {
            @State var value = 0
            var body: some View {
                VStack {
                    Button("Bump") { value += 1 }
                    ScrollView { VStack { ForEach(0..<60) { Text("Row \($0)") } } }.scrollIndicatorsFlash(trigger: value)
                }
            }
        }
        let triggered = Hosted(Triggered())
        await triggered.settle()
        let scroll = try #require(triggered.all(UIScrollView.self).first)
        #expect(shownIndicators(scroll) == 0)
        await triggered.tap(text: "Bump")
        await triggered.settle()
        #expect(shownIndicators(scroll) == 1)
    }

    // MARK: Text

    @Test func selectableTextOffersCopyOnALongPress() async throws {
        let hosted = Hosted(VStack {
            Text("Order 4471").textSelection(.enabled)
            Text("Plain")
        })
        await hosted.settle()
        let order = try #require(hosted.label("Order 4471"))
        #expect(order.isUserInteractionEnabled)
        #expect(!(hosted.label("Plain")?.isUserInteractionEnabled ?? true))
        let interaction = try #require(order.interactions.compactMap { $0 as? UIEditMenuInteraction }.first)
        UIPasteboard.general.string = ""
        interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: 5, y: 5)))
        await hosted.finishTransitions()
        await hosted.tap(text: "Copy")
        await hosted.finishTransitions()
        #expect(UIPasteboard.general.string == "Order 4471")
    }

    @Test func allowsTighteningReachesTheTextInside() async throws {
        let hosted = Hosted(VStack { Text("Tight") }.allowsTightening(true))
        await hosted.settle()
        #expect(try #require(hosted.label("Tight")).allowsDefaultTighteningForTruncation)
    }
}
}
