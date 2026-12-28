import Foundation
import Rasterizer
import Testing
import UIKitPlatform
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct FocusAndPreviewJourneyTests {
        @Test func focusTransferRunsCoordinatedChangesOnce() {
            let parent = UIView()
            let old = UIButton()
            let new = UIButton()
            parent.addSubview(old)
            parent.addSubview(new)
            let guide = UIFocusGuide()
            guide.preferredFocusedView = new
            #expect(guide.preferredFocusedView === new && parent.contains(new))
            let context = UICollectionViewFocusUpdateContext()
            context._configure(previous: old, next: new, heading: .right)
            context._previousIndexPath = IndexPath(item: 0, section: 0)
            context._nextIndexPath = IndexPath(item: 1, section: 0)
            #expect(context.previouslyFocusedItem === old && context.nextFocusedItem === new)
            #expect(context.previouslyFocusedIndexPath?.item == 0 && context.nextFocusedIndexPath?.item == 1)
            let hint = UIFocusMovementHint()
            #expect(hint.movementDirection == .zero && hint.rotation == .zero && hint.translation == .zero)
            #expect(CATransform3DIsIdentity(hint.perspectiveTransform) && CATransform3DIsIdentity(hint.interactionTransform))
            let halo = UIFocusHaloEffect(rect: parent.bounds)
            let outline = UIFocusHaloEffect(path: UIBezierPath(rect: new.bounds))
            #expect(halo._shape != nil && outline._shape != nil)
            var events: [String] = []
            let coordinator = UIFocusAnimationCoordinator()
            coordinator.addCoordinatedAnimations({ events.append("both") })
            coordinator.addCoordinatedFocusingAnimations({ _ in events.append("enter") })
            coordinator.addCoordinatedUnfocusingAnimations({ _ in events.append("leave") })
            UIView.performWithoutAnimation {
                coordinator._run()
                coordinator._run()
            }
            #expect(events == ["leave", "enter", "both"])
        }

        @Test func menuUpdatesStayDormantWithoutAPresentation() {
            let source = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 60))
            let edit = UIEditMenuInteraction()
            let menu = UIContextMenuInteraction()
            source.addInteraction(edit)
            source.addInteraction(menu)
            let config = UIEditMenuConfiguration()
            #expect(config.identifier != UIEditMenuConfiguration().identifier)
            edit.reloadVisibleMenu()
            edit.updateVisibleMenuPosition(animated: false)
            var calls = 0
            menu.updateVisibleMenu { existing in calls += 1; return existing }
            #expect(calls == 0 && menu.location(in: source) == .zero)
            let target = UIPreviewTarget(container: source, center: source.center, transform: .identity)
            let standalone = UITargetedPreview()
            let retargeted = standalone.retargetedPreview(with: target)
            #expect(retargeted.view === standalone.view && retargeted.target.container === source)
            #expect(UIPreviewTarget().center == .zero)
            let params = UIPreviewParameters(textLineRects: [NSValue(cgRect: source.bounds)])
            #expect(UITargetedPreview(view: source, parameters: params, target: target).parameters === params)
            source.removeInteraction(edit)
            source.removeInteraction(menu)
        }

        private final class Sender: NSObject, UIDragInteractionDelegate, UITextDragDelegate,
                                    UITableViewDragDelegate, UICollectionViewDragDelegate {
            func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] { [] }
            func tableView(_ tableView: UITableView, itemsForBeginning session: any UIDragSession, at indexPath: IndexPath) -> [UIDragItem] { [] }
            func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: any UIDragSession,
                                at indexPath: IndexPath) -> [UIDragItem] { [] }
        }

        @Test func dragDefaultsKeepTextSuggestionsButAddNoExtraRows() {
            let sender = Sender()
            let window = UIWindow()
            let drag = UIDragInteraction(delegate: sender)
            let session = _DragSession(interaction: drag, window: window, location: .zero)
            let index = IndexPath(item: 0, section: 0)
            let table = UITableView()
            let grid = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
            #expect(!session.canLoadObjects(ofClass: String.self))
            #expect(sender.dragInteraction(drag, itemsForAddingTo: session, withTouchAt: .zero).isEmpty)
            #expect(sender.tableView(table, itemsForAddingTo: session, at: index, point: .zero).isEmpty)
            #expect(sender.collectionView(grid, itemsForAddingTo: session, at: index, point: .zero).isEmpty)
            let item = UIDragItem()
            let request = _TextDragRequest(dragRange: UITextRange(), dragSession: session, existingItems: [],
                                           isSelected: true, suggestedItems: [item])
            #expect(sender.textDraggableView(UITextView(), itemsForDrag: request).first === item)
        }

        @Test func readAPNGThroughBothFileAPIs() async throws {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12))
            let png = try #require(renderer.image { $0.fill($0.format.bounds) }.pngData())
            let saved = Platforms.current
            let platform = HeadlessPlatform()
            platform.imageDecoder = { data in
                guard Data(data) == png else { return nil }
                return Bitmap(width: 12, height: 12)
            }
            Platforms.current = platform
            defer { Platforms.current = saved }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            try png.write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            platform.assetDirectory = url.deletingLastPathComponent().path
            let asset = url.lastPathComponent
            _ = try #require(UIImage(named: asset))
            let literal = UIImage(imageLiteralResourceName: asset)
            #expect(literal.cgImage?.width == 12)
            let reader = UIImageReader(configuration: .init())
            let read: (URL) -> UIImage? = reader.image(contentsOf:)
            let first = try #require(read(url))
            let second = await reader.image(contentsOf: url)
            #expect(first.size == CGSize(width: 12, height: 12) && first.size == second?.size)
            let picker = try #require(UIImagePickerController(coder: NSCoder()))
            picker.takePicture()
            #expect(!picker.startVideoCapture())
            picker.stopVideoCapture()
            let modes = UIImagePickerController.availableCaptureModes(for: .front)
            #expect((modes != nil) == UIImagePickerController.isCameraDeviceAvailable(.front))
        }

        @Test func unattachedWebViewKeepsASinglePage() throws {
            let web = try #require(UIWebView(coder: NSCoder()))
            let base = try #require(URL(string: "https://example.org/"))
            web.load(Data("<p>Excerpt</p>".utf8), mimeType: "text/html", textEncodingName: "utf-8", baseURL: base)
            web.reload()
            web.stopLoading()
            web.goBack()
            web.goForward()
            #expect(!web.canGoBack && !web.canGoForward && web.pageCount == 1)
            #expect(web.scrollView.contentOffset == .zero)
        }
    }
}
