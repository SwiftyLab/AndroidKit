import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ParagraphEditingJourneyTests {
        private final class Handwriting: NSObject, UIScribbleInteractionDelegate, UIIndirectScribbleInteractionDelegate {}

        @Test func paragraphCopiesFreezeMetricsForLayoutAndDrawing() throws {
            useTestFonts()
            let draft = NSMutableParagraphStyle()
            draft.alignment = .center
            draft.lineBreakMode = .byWordWrapping
            draft.lineSpacing = 2
            draft.paragraphSpacing = 3
            draft.paragraphSpacingBefore = 4
            draft.lineHeightMultiple = 1.25
            draft.minimumLineHeight = 18
            draft.maximumLineHeight = 28
            draft.firstLineHeadIndent = 2
            draft.headIndent = 6
            draft.tailIndent = -8
            draft.hyphenationFactor = 0.5
            draft.defaultTabInterval = 12
            draft.baseWritingDirection = NSParagraphStyle.defaultWritingDirection(forLanguage: "en-GB")
            draft.allowsDefaultTighteningForTruncation = true
            draft.lineBreakStrategy = .pushOut
            draft.usesDefaultHyphenation = true
            let tab = NSTextTab(textAlignment: .right, location: 60)
            draft.tabStops = [tab]
            draft.addTabStop(NSTextTab(textAlignment: .left, location: 24))
            let style = try #require(draft.copy(with: nil) as? NSParagraphStyle)
            draft.removeTabStop(tab)
            #expect(style.tabStops.map(\.location) == [24, 60] && draft.tabStops.count == 1)
            #expect(style.alignment == .center && style.lineBreakMode == .byWordWrapping)
            #expect(style.lineSpacing == 2 && style.paragraphSpacing == 3 && style.paragraphSpacingBefore == 4)
            #expect(style.lineHeightMultiple == 1.25 && style.minimumLineHeight == 18 && style.maximumLineHeight == 28)
            #expect(style.firstLineHeadIndent == 2 && style.headIndent == 6 && style.tailIndent == -8)
            #expect(style.hyphenationFactor == draft.hyphenationFactor && style.defaultTabInterval == draft.defaultTabInterval)
            #expect(style.baseWritingDirection == draft.baseWritingDirection && style.baseWritingDirection == .leftToRight)
            #expect(NSParagraphStyle.defaultWritingDirection(forLanguage: "ar_EG") == .rightToLeft)
            #expect(style.allowsDefaultTighteningForTruncation && draft.allowsDefaultTighteningForTruncation)
            #expect(style.lineBreakStrategy == draft.lineBreakStrategy && style.usesDefaultHyphenation && draft.usesDefaultHyphenation)
            #expect(style.textBlocks.isEmpty && style.textLists.isEmpty)
            let revised = try #require(style.mutableCopy(with: nil) as? NSMutableParagraphStyle)
            #expect(Set([style, revised]).count == 1)
            revised.lineSpacing = 9
            #expect(style.lineSpacing == 2 && revised != style)

            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 15), .paragraphStyle: style]
            let caption = "Morning train"
            let rect = CGRect(x: 5, y: 3, width: 175, height: 65)
            let context = NSStringDrawingContext()
            let measured = caption.boundingRect(with: rect.size, options: .usesLineFragmentOrigin,
                                                attributes: attributes, context: context)
            #expect(measured.height > 0 && caption.size(withAttributes: attributes).width > 0)
            let image = UIGraphicsImageRenderer(size: CGSize(width: 190, height: 180)).image { _ in
                caption.draw(at: CGPoint(x: 0, y: 120), withAttributes: attributes)
                caption.draw(in: rect.offsetBy(dx: 0, dy: 65), withAttributes: attributes)
                caption.draw(with: rect, options: .usesLineFragmentOrigin, attributes: attributes, context: context)
            }
            #expect(image.cgImage != nil && context.totalBounds.origin == rect.origin)
        }

        @Test func attachingWritingInteractionsPreservesOriginalTextWhenServicesAreUnavailable() {
            let editor = UITextView(frame: CGRect(x: 0, y: 0, width: 260, height: 120))
            editor.text = "Early train"
            let range = NSRange(location: 0, length: 5)
            let text = NSMutableAttributedString(string: editor.text)
            let context = UIWritingToolsCoordinator.Context(attributedString: text, range: range)
            text.replaceCharacters(in: range, with: "Late")
            #expect(context.attributedString.string == "Early train")
            #expect(context.range == range && context.resolvedRange == range)
            let empty = UIWritingToolsCoordinator.Context()
            #expect(empty.attributedString.length == 0 && empty.identifier != context.identifier)

            let coordinator = UIWritingToolsCoordinator()
            let delegate = Handwriting()
            let direct = UIScribbleInteraction(delegate: delegate)
            let indirect = UIIndirectScribbleInteraction(delegate: delegate)
            editor.addInteraction(coordinator)
            editor.addInteraction(direct)
            editor.addInteraction(indirect)
            #expect(coordinator.view === editor && coordinator.delegate == nil)
            #expect(coordinator.effectContainerView === editor && coordinator.decorationContainerView === editor)
            let effects = UIView(), decorations = UIView()
            coordinator.effectContainerView = effects
            coordinator.decorationContainerView = decorations
            #expect(coordinator.effectContainerView === effects && coordinator.decorationContainerView === decorations)
            #expect(direct.delegate === delegate && indirect.delegate === delegate)
            #expect(direct.view === editor && indirect.view === editor)
            #expect(!direct.isHandlingWriting && !indirect.isHandlingWriting)
            #expect(UIScribbleInteraction().delegate == nil && UIIndirectScribbleInteraction<Handwriting>().delegate == nil)
            coordinator.updateRange(range, with: text, reason: .typing, forContextWithIdentifier: context.identifier)
            coordinator.updateForReflowedTextInContextWithIdentifier(context.identifier)
            let animation = coordinator.startTextAnimation(.insert, for: range, in: context, writingDirection: .leftToRight)
            #expect(animation == nil && !coordinator.showGrammarPresentation(for: range, in: context))
            let timing = UIWritingToolsCoordinator.AnimationParameters()
            #expect(timing.delay == 0 && timing.duration == 0)
            coordinator.cancelTextAnimations(identifiers: [context.identifier])
            coordinator.stopWritingTools()
            #expect(coordinator.behavior == .none && coordinator.resultOptions.isEmpty && coordinator.state == .inactive)
            #expect(editor.text == "Early train")
            editor.removeInteraction(direct)
            editor.removeInteraction(indirect)
            editor.removeInteraction(coordinator)
            #expect(direct.view == nil && indirect.view == nil && coordinator.view == nil)
        }
    }
}
