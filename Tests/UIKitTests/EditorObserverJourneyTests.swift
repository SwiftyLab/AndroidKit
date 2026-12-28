import Foundation
import QuartzCore
import Testing
import UniformTypeIdentifiers
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct EditorObserverJourneyTests {
        @Test func changingDocumentTypesReplacesInferredMetadataButKeepsExplicitChoices() {
            let browser = UIDocumentBrowserViewController(forOpening: [.pdf, .plainText])
            let sort = UIBarButtonItem(title: "Sort", style: .plain, target: nil, action: nil)
            let filter = UIBarButtonItem(title: "Filter", style: .plain, target: nil, action: nil)
            browser.additionalLeadingNavigationBarButtonItems = [sort]
            browser.additionalTrailingNavigationBarButtonItems = [filter]
            browser.shouldShowFileExtensions = true
            let navigation = browser._list.navigationItem
            #expect(navigation.leftBarButtonItems == [sort])
            #expect(navigation.rightBarButtonItems?.last === filter && navigation.rightBarButtonItems?.count == 3)
            browser.allowsDocumentCreation = false
            #expect(navigation.rightBarButtonItems?.count == 2 && browser.shouldShowFileExtensions)
            let file = UIDocumentInteractionController(url: URL(fileURLWithPath: "/tmp/timetable.pdf"))
            #expect(file.name == "timetable.pdf" && file.uti == UTType.pdf.identifier)
            file.url = URL(fileURLWithPath: "/tmp/timetable.txt")
            #expect(file.name == "timetable.txt" && file.uti == UTType.plainText.identifier)
            file.name = "Departures"
            file.uti = UTType.text.identifier
            file.url = nil
            #expect(file.name == "Departures" && file.uti == UTType.text.identifier)
        }

        @Test func replacingCursorAndHandlesDetachesThePreviousSelectionViews() {
            let interaction = UITextSelectionDisplayInteraction()
            let container = UIView(frame: CGRect(x: 0, y: 0, width: 240, height: 160))
            let old: [UIView] = [interaction.cursorView, interaction.highlightView] + interaction.handleViews.map { $0 as UIView }
            for view in old { container.addSubview(view) }
            let cursor = UIStandardTextCursorView(frame: .zero)
            cursor.isBlinking = false
            let other = UITextSelectionDisplayInteraction()
            interaction.cursorView = cursor
            interaction.handleViews = other.handleViews
            interaction.highlightView = other.highlightView
            #expect(old.allSatisfy { $0.superview == nil })
            #expect(interaction.cursorView === cursor && !cursor.isBlinking)
            #expect(interaction.highlightView === other.highlightView && interaction.handleViews.count == 2)
            let band = UIBandSelectionInteraction()
            container.addInteraction(band)
            band.isEnabled = false
            #expect(container.gestureRecognizers?.first?.isEnabled == false)
            band.isEnabled = true
            #expect(container.gestureRecognizers?.first?.isEnabled == true)
            container.removeInteraction(band)
        }

        @Test func textLayoutAndPaginationRecomputeAfterStyleChanges() {
            useTestFonts()
            let editor = UITextView(frame: CGRect(x: 0, y: 0, width: 240, height: 160))
            editor.text = "North\tSouth\nEast\tWest"
            editor.layoutManager.showsInvisibleCharacters = true
            editor.layoutManager.showsControlCharacters = true
            editor.textContainerInset = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
            editor.textContainer.heightTracksTextView = true
            editor.automaticallyAdjustsScrollIndicatorInsets = false
            editor.indicatorStyle = .white
            editor.layoutIfNeeded()
            #expect(editor.layoutManager.showsInvisibleCharacters && editor.layoutManager.showsControlCharacters)
            #expect(editor.textContainer.heightTracksTextView && editor.textContainerInset.left == 12)
            #expect(editor.indicatorStyle == .white && !editor.automaticallyAdjustsScrollIndicatorInsets)
            let formatter = UISimpleTextPrintFormatter()
            formatter.text = String(repeating: editor.text + "\n", count: 24)
            let document = UIPrintPageRenderer()
            document.printFormatters = [formatter]
            formatter.font = .systemFont(ofSize: 12)
            let compact = document.numberOfPages
            formatter.font = .systemFont(ofSize: 32)
            formatter.color = .blue
            #expect(compact >= 1 && document.numberOfPages > compact && formatter.color == .blue)
            let label = UILabel()
            label.text = "Preview"
            label.highlightedTextColor = .red
            label.isEnabled = false
            label.isHighlighted = true
            #expect(!label.isEnabled && label.isHighlighted && label.text == "Preview")
            let progress = UIProgressView(progressViewStyle: .default)
            progress.progress = 0.75
            progress.progressViewStyle = .bar
            #expect(progress.progressViewStyle == .bar && progress.progress == 0.75)
        }

        @Test func mailAndMessageContextsKeepIndependentReplyMetadata() {
            let mail = UIMailConversationContext()
            let receipt = UIMailConversationContext.MailEntry()
            #expect(mail.responseSubject.isEmpty && !mail.responseHasCustomSignature)
            #expect(mail.responseSecondaryRecipientIdentifiers.isEmpty && receipt.kind == .none)
            #expect(receipt.responseSecondaryRecipientIdentifiers.isEmpty)
            receipt.kind = .transaction
            receipt.entryIdentifier = "invoice"
            receipt.responseSecondaryRecipientIdentifiers = ["guest"]
            mail.responseSubject = "Receipt"
            mail.responseHasCustomSignature = true
            mail.responseSecondaryRecipientIdentifiers = receipt.responseSecondaryRecipientIdentifiers
            mail.entries = [receipt]
            let thread = UIMessageConversationContext()
            let message = UIMessageConversationContext.MessageEntry()
            #expect(!thread.isJunk && message.dataKind == .text && !message.wasSentBySelf)
            message.text = mail.responseSubject
            message.wasSentBySelf = true
            thread.entries = [message]
            #expect(thread.entries.first?.text == "Receipt" && thread.entries.first !== mail.entries.first)
            #expect(mail.responseSecondaryRecipientIdentifiers == ["guest"])
        }

        @Test func updatingTheAnimatedTargetDoesNotInstallAnActiveScene() {
            let restrictions = UISceneSizeRestrictions()
            #expect(restrictions.minimumSize == .zero && restrictions.allowsFullScreen)
            #expect(restrictions.maximumSize.width == CGFloat.greatestFiniteMagnitude)
            restrictions.minimumSize = CGSize(width: 280, height: 360)
            let canvas = UIView(frame: CGRect(origin: .zero, size: restrictions.minimumSize))
            let badge = UIView(frame: CGRect(x: 0, y: 0, width: 36, height: 36))
            canvas.addSubview(badge)
            let target = UISnapBehavior(item: badge, snapTo: .zero)
            let motion = UIDynamicItemBehavior()
            motion.addItem(badge)
            motion.angularResistance = 0.3
            motion.isAnchored = true
            target.snapPoint = canvas.center
            #expect(target.snapPoint == CGPoint(x: 140, y: 180) && motion.isAnchored && motion.angularResistance == 0.3)
            let display = UIUpdateLink(view: canvas)
            let rate = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            display.preferredFrameRateRange = rate
            #expect(display.preferredFrameRateRange.isEqual(to: rate) && !display.isEnabled)
            let options = UIScene.OpenExternalURLOptions()
            let close = UIWindowSceneDestructionRequestOptions()
            #expect(!options.universalLinksOnly && close.windowDismissalAnimation == .standard)
            options.universalLinksOnly = true
            close.windowDismissalAnimation = .commit
            #expect(options.universalLinksOnly && close.windowDismissalAnimation == .commit)
        }

        @Test func dialogAndCalendarExposeUpdatedAccessibilityMetadata() throws {
            let calendar = UICalendarView()
            calendar.wantsDateDecorations = false
            let label = UIAccessibilityElement(accessibilityContainer: calendar)
            label.accessibilityIdentifier = "calendar-day"
            calendar.accessibilityElements = [label]
            let confirm = UIAlertAction(title: "Choose", style: .default)
            confirm.accessibilityIdentifier = label.accessibilityIdentifier
            let dialog = UIAlertController(title: "Trip date", message: nil, preferredStyle: .alert)
            dialog.addAction(confirm)
            #expect(!calendar.wantsDateDecorations && dialog.actions.first?.accessibilityIdentifier == "calendar-day")
            let old = try #require(UIAlertView(coder: NSCoder()))
            old.message = "Selected"
            #expect(old.message == "Selected")
        }
    }
}
