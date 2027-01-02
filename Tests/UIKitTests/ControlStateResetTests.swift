import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct ControlStateResetTests {
        @Test func reusingARefreshControlClearsStaleAccessibleTextAndKeepsOneTooltipInteraction() throws {
            useTestFonts()
            let control = UIRefreshControl()
            control.toolTip = nil
            #expect(control.toolTipInteraction == nil)
            control.toolTip = "Reload"
            control.attributedTitle = NSAttributedString(string: "Checking arrivals")
            let hint = try #require(control.toolTipInteraction)
            #expect(control.accessibilityLabel == "Checking arrivals")
            #expect(hint.defaultToolTip == "Reload")
            control.attributedTitle = nil
            control.toolTip = nil
            #expect(control.accessibilityLabel == nil && hint.defaultToolTip == nil)
            control.toolTip = "Refresh timetable"
            #expect(control.toolTipInteraction === hint && hint.defaultToolTip == "Refresh timetable")
            #expect(control.interactions.filter { $0 is UIToolTipInteraction }.count == 1)
        }
    }
}

extension SharedStateTests.ControlStateResetTests {
    @Test func swipeActionsCenterAnIconAndAddSpaceForAnOptionalCaption() throws {
        useTestFonts()
        let action = UIContextualAction(style: .normal, title: nil) { _, _, complete in complete(true) }
        action.image = .checkmark
        action.accessibilityLabel = "Confirm"
        let style = UITheme.material.controls.list
        let iconOnly = _UISwipeActionButton(action: action, style: style)
        iconOnly.frame = CGRect(x: 0, y: 0, width: iconOnly.preferredWidth, height: 72)
        iconOnly.layoutIfNeeded()
        #expect(iconOnly.preferredWidth == 74)
        let image = try #require(iconOnly.subviews.compactMap { $0 as? UIImageView }.first)
        #expect(image.frame.midY == iconOnly.bounds.midY)
        #expect(iconOnly.accessibilityLabel == "Confirm")
        action.title = "Confirm arrival"
        let labeled = _UISwipeActionButton(action: action, style: style)
        labeled.frame = CGRect(x: 0, y: 0, width: labeled.preferredWidth, height: 72)
        labeled.layoutIfNeeded()
        let label = try #require(labeled.subviews.compactMap { $0 as? UILabel }.first)
        let symbol = try #require(labeled.subviews.compactMap { $0 as? UIImageView }.first)
        #expect(label.frame.minY - symbol.frame.maxY == 4)
        #expect(label.text == action.title && labeled.preferredWidth > iconOnly.bounds.width)
    }

    @Test func clearingListArtworkRestoresInheritedStrokeAndBackgroundColors() {
        var content = UIListContentConfiguration.cell()
        var background = UIBackgroundConfiguration.clear()
        background.backgroundColor = nil
        background.strokeColor = nil
        #expect(background.resolvedBackgroundColor(for: .red) == .red)
        #expect(background.resolvedStrokeColor(for: .blue) == .blue)
        content.imageProperties.strokeColor = .blue
        #expect(content.imageProperties.resolvedStrokeColor(for: .red) == .blue)
        content.imageProperties.strokeColor = nil
        #expect(content.imageProperties.resolvedStrokeColor(for: .red) == .red)
    }
}

extension SharedStateTests.ControlStateResetTests {
    private final class NeutralProgress: UIProgressView {
        override var tintColor: UIColor! {
            get { nil }
            set { super.tintColor = newValue }
        }
    }

    @Test func progressReturnsToTheThemeColorWhenAnExplicitTintIsRemoved() throws {
        let bar = NeutralProgress(frame: CGRect(x: 0, y: 0, width: 180, height: 8))
        bar.progress = 0.5
        bar.layoutIfNeeded()
        let fill = try #require(bar.subviews.compactMap { $0 as? UIImageView }.last)
        let initial = try #require(fill.backgroundColor)
        #expect(!fill.isHidden && fill.frame.width > 0)
        bar.progressTintColor = .red
        #expect(fill.backgroundColor == .red)
        bar.progressTintColor = nil
        #expect(fill.backgroundColor == initial)
    }

    @Test func anUnstyledAttributedCaptionCanShrinkWithoutMutatingTheSource() throws {
        useTestFonts()
        let caption = UILabel(frame: CGRect(x: 0, y: 0, width: 55, height: 34))
        caption.font = nil
        caption.textColor = .black
        caption.isEnabled = false
        caption.adjustsFontSizeToFitWidth = true
        caption.minimumScaleFactor = 0.65
        caption.numberOfLines = 1
        caption.lineBreakMode = .byTruncatingTail
        let text = NSAttributedString(string: "The connecting train has been delayed.")
        caption.attributedText = text
        let line = caption._drawnBlock(in: caption.bounds)
        #expect(line.lineCount == 1 && line.isTruncated)
        #expect(caption.font.pointSize == 17)
        let output = UIGraphicsImageRenderer(size: caption.bounds.size).image { _ in caption.drawText(in: caption.bounds) }
        let pixels = try #require(output.cgImage?.bitmap.pixels)
        #expect(pixels.contains { $0 > 0 })
        #expect(text.attribute(.font, at: 0, effectiveRange: nil) == nil)
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
    }

    @Test func aScrollGuideMovedToAPlainHostResetsItsSizeAndReleasesConstraintsOnRemoval() {
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 180, height: 80))
        scroll.contentSize = CGSize(width: 420, height: 95)
        let guide = scroll.contentLayoutGuide
        #expect(guide.layoutFrame.size == scroll.contentSize)
        let host = UIView(frame: scroll.frame)
        let root = UIView(frame: host.frame)
        root.addSubview(host)
        host.addLayoutGuide(guide)
        #expect(guide.owningView === host && guide.layoutFrame.size == .zero)
        let marker = UIView()
        marker.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(marker)
        let width = marker.widthAnchor.constraint(equalTo: guide.widthAnchor)
        NSLayoutConstraint.activate([
            width, marker.heightAnchor.constraint(equalToConstant: 5),
            marker.topAnchor.constraint(equalTo: host.topAnchor),
            marker.leadingAnchor.constraint(equalTo: host.leadingAnchor)
        ])
        root.layoutIfNeeded()
        #expect(marker.frame.width == 0)
        host.removeLayoutGuide(guide)
        #expect(!width.isActive && guide.owningView == nil)
    }
}

extension SharedStateTests.ControlStateResetTests {
    private final class DeferredSelectionField: UISearchTextField {
        override var selectedTextRange: UITextRange? {
            get { nil }
            set { super.selectedTextRange = newValue }
        }
        override func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? { nil }
    }

    @Test func unavailableTextSelectionDoesNotDeleteSearchTokensOrExposeAStaleRange() {
        useTestFonts()
        let field = DeferredSelectionField(frame: CGRect(x: 0, y: 0, width: 300, height: 50))
        field.leftView = nil
        let token = UISearchToken(icon: nil, text: "City")
        field.insertToken(token, at: 0)
        field.layoutIfNeeded()
        let range = field.textualRange
        #expect(range.isEmpty)
        #expect(field.tokens(in: range).first === token)
        #expect(field.accessibilityValue == "City")
        field.deleteBackward()
        field.deleteBackward()
        #expect(field.tokens.count == 1 && field.tokens.first === token)
        field.removeToken(at: 0)
        #expect(field.tokens.isEmpty)
    }

    @Test func scopeBarExpandsInAWindowAndClosesAfterItsChoicesChange() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 520))
        let search = UISearchBar(frame: CGRect(x: 0, y: 80, width: 360, height: 110))
        window.addSubview(search)
        search.scopeButtonTitles = ["All", "Local", "Express"]
        search.selectedScopeButtonIndex = 2
        search.setShowsScope(true, animated: true)
        window.layoutIfNeeded()
        #expect(search.showsScopeBar && search._scopeBarHeight > 0)
        search.scopeButtonTitles = ["All"]
        #expect(search.selectedScopeButtonIndex == 0 && search._scopeBarHeight == 0)
        search.setShowsScope(false, animated: true)
        #expect(!search.showsScopeBar)
    }

    @Test func sparseThemesResolveTypographyAndElevatedFocusColorsIndependently() {
        var type = UITheme.Typography(styles: [:])
        #expect(type[.headline].size == 17)
        type[.body] = .init(size: 20)
        #expect(type[.headline].size == 20)
        type[.headline] = .init(size: 26)
        #expect(type[.headline].size == 26 && type[.caption1].size == 20)
        let colors = UITheme.Color(light: .white, dark: .black, elevatedDark: .blue)
        var state = UITheme.StateColor(UITheme.StyleColor(colors))
        let elevated = UITraitCollection {
            $0.userInterfaceStyle = .dark
            $0.userInterfaceLevel = .elevated
        }
        #expect(state[.focused] == state.normal)
        #expect(state[.focused].resolved(with: elevated) == .blue)
        #expect(state[.normal].resolved(with: UITraitCollection(userInterfaceStyle: .dark)) == .black)
        state.focused = UITheme.StyleColor(UITheme.Color(.red))
        #expect(state[.focused].resolved(with: elevated) == .red)
        #expect(state[.normal].resolved(with: elevated) == .blue)
    }
}
