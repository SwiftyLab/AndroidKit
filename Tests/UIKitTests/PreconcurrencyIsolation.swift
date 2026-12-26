import UIKit

// UIKit's types are main-actor isolated, but iOS apps see them as pre-concurrency API: Swift 5 code (this
// target's mode) may reach them from nonisolated code with no diagnostic. These helpers are nonisolated on
// purpose, so this file only compiles while AndroidKit's UIKit keeps that leniency. PreconcurrencyIsolationTests
// runs them. (No `import Testing` here: with it and a plain import, the compiler looks for Swift Testing's
// CoreGraphics overlay, which Linux lacks.)

func nonisolatedFrame(_ view: UIView) -> CGRect { view.frame }

func nonisolatedHide(_ view: UIView) { view.isHidden = true; view.alpha = 0.5 }

func nonisolatedShowAlert(over host: UIViewController) -> UIAlertController {
    let alert = UIAlertController(title: "Title", message: nil, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
    host.present(alert, animated: false)
    return alert
}

func nonisolatedDismiss(_ host: UIViewController) { host.dismiss(animated: false) }

/// A section provider whose closure isn't on the main actor, as on iOS, that builds layout values in it.
func nonisolatedCompositionalLayout() -> UICollectionViewCompositionalLayout {
    UICollectionViewCompositionalLayout { _, _ in
        let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(40))
        let item = NSCollectionLayoutItem(layoutSize: size)
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = 4
        return section
    }
}

extension UICollectionViewCell {
    static var nonisolatedTestReuseIdentifier: String { String(describing: self) }
}

/// A nonisolated value type that uses a cell's main-actor static, as app helpers do.
struct NonisolatedCellRegistrar {
    func register(in collectionView: UICollectionView) -> String {
        let id = UICollectionViewCell.nonisolatedTestReuseIdentifier
        collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: id)
        return id
    }
}
