import Testing
@testable import UIKit

/// Runs the nonisolated, iOS-style helpers of PreconcurrencyIsolation.swift.
extension SharedStateTests {
@MainActor @Suite struct PreconcurrencyIsolationTests {
    @Test func nonisolatedCodeReachesViews() {
        let view = UIView(frame: CGRect(x: 1, y: 2, width: 30, height: 40))
        #expect(nonisolatedFrame(view) == CGRect(x: 1, y: 2, width: 30, height: 40))
        nonisolatedHide(view)
        #expect(view.isHidden)
        #expect(view.alpha == 0.5)
    }

    @Test func nonisolatedCodePresentsAndDismisses() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let host = UIViewController()
        window.rootViewController = host
        window.makeKeyAndVisible()
        let alert = nonisolatedShowAlert(over: host)
        #expect(host.presentedViewController === alert)
        nonisolatedDismiss(host)
        window.isHidden = true
    }

    @Test func sectionProviderBuildsLayoutValues() {
        let layout = nonisolatedCompositionalLayout()
        let collectionView = UICollectionView(frame: CGRect(x: 0, y: 0, width: 200, height: 200), collectionViewLayout: layout)
        #expect(NonisolatedCellRegistrar().register(in: collectionView) == "UICollectionViewCell")
        #expect(collectionView.collectionViewLayout === layout)
    }
}
}
