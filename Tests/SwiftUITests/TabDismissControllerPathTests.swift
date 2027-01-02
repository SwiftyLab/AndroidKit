import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct DismissTabPage: View {
    @Environment(\.dismiss) var close
    var body: some View { Button("Finish review") { close() } }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct TabDismissControllerPathTests {
        // The tab container owns the presentation; this child exposes no presenter of its own.
        private final class EmbeddedPage: UIHostingController<DismissTabPage> {
            override var presentingViewController: UIViewController? { nil }
        }

        @Test func environmentDismissClosesThePresentedTabContainer() async throws {
            let host = Hosted(EmptyView())
            let presenter = UIViewController()
            host.window.rootViewController = presenter
            let tabs = UITabBarController()
            let page = EmbeddedPage(rootView: DismissTabPage())
            tabs.viewControllers = [page, UIViewController()]
            tabs.modalPresentationStyle = .fullScreen
            presenter.present(tabs, animated: false)
            host.window.layoutIfNeeded()
            page.view.layoutIfNeeded()
            try #require(page.tabBarController === tabs && presenter.presentedViewController === tabs)
            let close = try #require(host.all(_ButtonControl.self, in: page.view).first)
            close.sendActions(for: .touchUpInside)
            await host.finishTransitions()
            #expect(presenter.presentedViewController == nil)
            #expect(tabs.presentingViewController == nil)
            #expect(tabs.selectedViewController === page)
        }
    }
}
