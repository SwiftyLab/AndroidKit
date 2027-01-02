import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct BarStyleListEdgeTests {
        @Test func aButtonCombinesBarDefaultsScopedTitleAttributesAndLocalOverrides() throws {
            useTestFonts()
            defer { _Appearance._reset() }
            let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 540, height: 56))
            let standard = UIBarButtonItem.appearance()
            standard.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.orange], for: .normal)
            let scoped = UIBarButtonItem.appearance(whenContainedInInstancesOf: [UINavigationBar.self])
            scoped.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.red], for: .normal)
            scoped.setTitleTextAttributes([.foregroundColor: UIColor.blue], for: .highlighted)
            let appearance = UINavigationBarAppearance()
            appearance.buttonAppearance.normal.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 10)]
            appearance.buttonAppearance.highlighted.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 11)]
            bar.standardAppearance = appearance
            let previous = UINavigationItem(title: "All")
            let current = UINavigationItem(title: "Today")
            let title = UILabel()
            title.text = "Upcoming"
            let subtitle = UILabel()
            subtitle.text = "Friday"
            current.titleView = title
            current.subtitleView = subtitle
            let item = UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)
            item.setTitleTextAttributes([.foregroundColor: UIColor.green], for: .normal)
            item.setTitleTextAttributes([.foregroundColor: UIColor.purple], for: .highlighted)
            current.rightBarButtonItem = item
            bar.items = [previous, current]
            bar.layoutIfNeeded()

            let back = try #require(bar._content?.backButton)
            #expect(back.sizeThatFits(bar.bounds.size).width > 0)
            #expect((back._titleAttributes[.font] as? UIFont)?.pointSize == 14)
            #expect(subtitle.frame.minY == title.frame.maxY && subtitle.frame.height > 0)
            let button = try #require(item._view as? UIButton)
            let normal = try #require(button.attributedTitle(for: .normal))
            let pressed = try #require(button.attributedTitle(for: .highlighted))
            #expect(normal.string == "Edit" && pressed.string == "Edit")
            #expect(normal.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .green)
            #expect(pressed.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .purple)
            #expect((pressed.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize == 14)
        }

        @Test func tabEdgeAppearanceUsesCustomShadowHeightAndCanBeOverriddenPerItem() throws {
            defer { _Appearance._reset() }
            let edge = UITabBarAppearance()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 3), format: format)
            let stripe = renderer.image { context in
                UIColor.blue.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 1, height: 3))
            }
            edge.shadowImage = stripe
            UITabBarItem.appearance().scrollEdgeAppearance = edge
            let search = UITabBarItem(title: "Find", image: _BarGlyphs.magnifier, tag: 1)
            #expect(search.image?.size == CGSize(width: 16, height: 16))
            #expect(_BarItemAppearance.entries.contains { $0.proxy is UITabBarItem })
            let inherited = try #require(search._shownScrollEdgeAppearance)
            let background = _BarBackgroundView(frame: CGRect(x: 0, y: 0, width: 360, height: 48))
            background.shadowAtTop = true
            background.apply(inherited)
            background.layoutIfNeeded()
            let shadow = try #require(background.subviews.compactMap { $0 as? UIImageView }.first { $0.image != nil })
            #expect(shadow.frame == CGRect(x: 0, y: -stripe.size.height, width: 360, height: stripe.size.height))
            let local = UITabBarAppearance()
            local.shadowImage = UIImage()
            search.scrollEdgeAppearance = local
            let override = try #require(search._shownScrollEdgeAppearance)
            background.apply(override)
            #expect(shadow.isHidden)
            #expect(inherited.shadowImage === stripe)
        }
    }
}
