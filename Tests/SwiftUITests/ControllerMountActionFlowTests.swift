import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct EmbeddedDismissButton: View {
    @Environment(\.dismiss) var dismiss
    var body: some View { Button("Return to list") { dismiss() } }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct ControllerMountActionFlowTests {
        @Test func anEmbeddedViewFindsItsNavigationControllerThroughTheResponderChain() async throws {
            let host = Hosted(EmptyView())
            let root = UIViewController()
            let navigation = UINavigationController(rootViewController: root)
            host.window.rootViewController = navigation
            let detail = UIViewController()
            let container = UIView(frame: host.window.bounds)
            detail.view.addSubview(container)
            let embedded = _UIHostingView(rootView: EmbeddedDismissButton())
            embedded.frame = container.bounds
            container.addSubview(embedded)
            navigation.pushViewController(detail, animated: false)
            host.window.layoutIfNeeded()
            embedded.layoutIfNeeded()
            #expect(navigation.topViewController === detail)
            #expect(embedded.hostingController == nil)
            let button = try #require(host.all(_ButtonControl.self, in: embedded).first)
            button.sendActions(for: .touchUpInside)
            await host.finishTransitions()
            #expect(navigation.viewControllers.count == 1)
            #expect(navigation.topViewController === root)
        }

        @Test func aLateDestinationPopulatesTheExistingScreenAndPopUpdatesThePath() async throws {
            let host = Hosted(EmptyView())
            let root = UIViewController()
            let navigation = UINavigationController(rootViewController: root)
            host.window.rootViewController = navigation
            let routing = NavigationContext()
            var path: [AnyHashable] = []
            routing.path = ({ path }, { path = $0 })
            routing.navigationController = navigation
            navigation.delegate = routing
            routing.push(value: AnyHashable(17))
            await host.finishTransitions()
            #expect(path == [AnyHashable(17)])
            let placeholder = try #require(navigation.topViewController as? UIHostingController<AnyView>)
            #expect(placeholder.rootView.view is EmptyView)
            routing.register(Int.self, environment: EnvironmentValues()) { value in
                AnyView(Text(verbatim: "Order \(value)"))
            }
            placeholder.view.layoutIfNeeded()
            #expect(navigation.topViewController === placeholder)
            #expect(host.all(UILabel.self, in: placeholder.view).first?.attributedText?.string == "Order 17")
            navigation.popViewController(animated: false)
            await host.settle()
            #expect(navigation.topViewController === root)
            #expect(path.isEmpty)
        }

        @Test func movingTheToolbarBetweenOwnersThenUnmountingClearsTheFinalButtons() throws {
            let host = Hosted(EmptyView())
            let first = UIViewController()
            let second = UIViewController()
            let content = Text("Document").toolbar {
                ToolbarItem(placement: .topBarLeading) { Text("Back") }
                ToolbarItem(placement: .topBarTrailing) { Text("Share") }
            }
            let embedded = _UIHostingView(rootView: AnyView(content))
            host.view.addSubview(embedded)
            embedded.frame = host.view.bounds
            embedded.host.viewController = first
            embedded.layoutIfNeeded()
            #expect(first.navigationItem.leftBarButtonItems?.count == 1)
            let original = try #require(first.navigationItem.rightBarButtonItems?.first?.customView)
            embedded.host.viewController = second
            embedded.rootView = AnyView(content)
            embedded.layoutIfNeeded()
            #expect(second.navigationItem.rightBarButtonItems?.first?.customView === original)
            #expect(second.navigationItem.leftBarButtonItems?.count == 1)
            embedded.rootView = AnyView(Text("Closed"))
            embedded.layoutIfNeeded()
            #expect(second.navigationItem.rightBarButtonItems?.isEmpty != false)
            #expect(second.navigationItem.leftBarButtonItems?.isEmpty != false)
            #expect(host.texts.contains("Closed"))
        }
    }
}

extension SwiftUISharedStateTests.ControllerMountActionFlowTests {
    @Test func replacingAStackOfToolbarModifiersRetiresBothOwnersBeforeRemount() {
        let host = Hosted(EmptyView())
        let controller = UIViewController()
        let content = Text("Draft")
            .toolbar { ToolbarItem(placement: .topBarLeading) { Text("Cancel") } }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Text("Publish") } }
        let embedded = _UIHostingView(rootView: AnyView(content))
        host.view.addSubview(embedded)
        embedded.frame = host.view.bounds
        embedded.host.viewController = controller
        embedded.layoutIfNeeded()
        let item = controller.navigationItem
        #expect(item.leftBarButtonItems?.count == 1 && item.rightBarButtonItems?.count == 1)
        embedded.rootView = AnyView(Text("Published"))
        embedded.layoutIfNeeded()
        #expect(item.leftBarButtonItems?.isEmpty != false && item.rightBarButtonItems?.isEmpty != false)
        embedded.rootView = AnyView(content)
        embedded.layoutIfNeeded()
        #expect(item.leftBarButtonItems?.count == 1 && item.rightBarButtonItems?.count == 1)
        #expect(host.texts.contains("Draft"))
    }
}
