import CoreData
import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private final class UnnamedEntry: NSManagedObject {
    override class func fetchRequest() -> NSFetchRequest<NSFetchRequestResult> {
        NSFetchRequest<NSFetchRequestResult>()
    }
}

private final class UntypedCopyRequest: NSFetchRequest<UnnamedEntry> {
    override func copy(with zone: NSZone? = nil) -> Any {
        NSFetchRequest<NSFetchRequestResult>()
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct HostSceneFallbackTests {
        @Test func aHostedTabDismissesItsPresentedContainerAndKeepsTheRoot() async throws {
            let root = Hosted(Text("Home"))
            let tabs = UITabBarController()
            let details = UIHostingController(rootView: Text("Details"))
            tabs.viewControllers = [details, UIViewController()]
            tabs.modalPresentationStyle = .fullScreen
            root.controller.present(tabs, animated: false)
            await root.finishTransitions()
            let child = try #require(details.view as? _UIHostingView<Text>)
            #expect(child.window === root.window)
            #expect(details.navigationController == nil && details.tabBarController === tabs)
            #expect(tabs.presentingViewController === root.controller)
            child.makeEnvironment().dismiss()
            await root.finishTransitions()
            #expect(root.controller.presentedViewController == nil)
            #expect(root.window.rootViewController === root.controller)
            #expect(root.texts == ["Home"])
        }

        @Test func aStandaloneHostingViewFindsTheTopmostPresentationThroughItsWindow() throws {
            let root = Hosted(Text("Notes"))
            let content = _UIHostingView(rootView: Color.blue)
            content.frame = CGRect(x: 0, y: 0, width: 32, height: 32)
            let node = try #require(content.host.root)
            #expect(presentingController(for: node) == nil)
            root.view.addSubview(content)
            #expect(presentingController(for: node) === root.controller)
            let modal = UIViewController()
            modal.modalPresentationStyle = .overFullScreen
            root.controller.present(modal, animated: false)
            #expect(presentingController(for: node) === modal)
            modal.dismiss(animated: false)
            #expect(presentingController(for: node) === root.controller)
            content.removeFromSuperview()
            #expect(presentingController(for: node) == nil)
        }

        @Test func anExternalPlaceholderDefersMeasurementUntilHostingIsInstalled() {
            let panel = UIHostingController(rootView: Color.green.frame(width: 90, height: 48))
            panel.view = UIView()
            #expect(panel.sizeThatFits(in: .zero) == .zero)
            panel.loadView()
            #expect(panel.sizeThatFits(in: .zero) == CGSize(width: 90, height: 48))
        }

        @Test func invalidErasedMetadataDoesNotSelectATabAndCanBeReplaced() throws {
            struct InvalidTag { let label: String }
            let key = ObjectIdentifier(_TagKey.self)
            let metadata = ObjectIdentifier(_TabMetadataKey.self)
            let invalid = Text("Preview")
                .modifier(_LayoutValueModifier(key: key, value: InvalidTag(label: "draft")))
                .modifier(_LayoutValueModifier(key: metadata, value: "draft"))
            let graph = ViewHost()
            graph.setRootView(invalid)
            let node = try #require(graph.root)
            #expect(node.tag == nil && node.tabMetadata == nil)
            #expect(ContainerValues(of: invalid).tag(for: String.self) == nil)
            #expect(_TagReader.tag(of: invalid) == nil)
            let repaired = Text("Preview").tag("draft")
                .modifier(_LayoutValueModifier(key: metadata, value: _TabMetadata(isDisabled: true)))
            graph.setRootView(repaired)
            #expect(graph.root?.tag == AnyHashable("draft"))
            #expect(graph.root?.tabMetadata?.isDisabled == true)
            #expect(ContainerValues(of: repaired).hasTag("draft"))
            #expect(_TagReader.tag(of: repaired) == AnyHashable("draft"))
        }

        @Test func aScrollReportOmitsCollapsedTargetsAsTheyAreRestored() async {
            var updates: [[Int]] = []
            func rows(_ hidden: Bool) -> some View {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { i in
                            Color.blue.frame(width: hidden && i == 1 ? 0 : 40, height: hidden && i == 1 ? 0 : 24)
                        }
                    }
                }
                .onScrollTargetVisibilityChange(idType: Int.self) { ids in updates.append(ids) }
            }
            let host = Hosted(rows(true), size: CGSize(width: 200, height: 240))
            await host.settle()
            #expect(updates.last == [0, 2])
            host.controller.rootView = rows(false)
            await host.settle()
            #expect(updates.last == [0, 1, 2])
        }

        @Test func anUntypedFetchCopyStillUsesTheManagedObjectRequest() throws {
            let entity = NSEntityDescription()
            entity.name = "UnnamedEntry"
            let attribute = NSAttributeDescription()
            attribute.name = "title"
            attribute.attributeType = .stringAttributeType
            entity.properties = [attribute]
            let model = NSManagedObjectModel()
            model.entities = [entity]
            let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
            try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
            let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
            context.persistentStoreCoordinator = coordinator
            let row = UnnamedEntry(entity: entity, insertInto: context)
            row.setValue("Preview", forKey: "title")
            let request = _FetchSpec<UnnamedEntry>.entityRequest(UnnamedEntry.self, [], nil)
            #expect(request.entityName == "UnnamedEntry")
            #expect(try context.fetch(request).first === row)
            let custom = UntypedCopyRequest(entityName: "UnnamedEntry")
            let spec = _FetchSpec(request: custom)
            let filtered = spec.with(sortDescriptors: [], values: [], predicate: NSPredicate(value: false))
            #expect(filtered.request === custom)
            #expect(try context.fetch(filtered.request).isEmpty)
            #expect(try context.fetch(request).first === row)
        }
    }
}
