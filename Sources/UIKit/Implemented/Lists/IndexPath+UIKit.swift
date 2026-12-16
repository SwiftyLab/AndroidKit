import Foundation

// UIKit's index path members: Foundation on Linux and Android has `IndexPath` but not these, which
// iOS's UIKit overlay adds. A table's index path is [section, row], a collection view's [section, item].
extension IndexPath {
    public init(row: Int, section: Int) { self.init(indexes: [section, row]) }
    public init(item: Int, section: Int) { self.init(indexes: [section, item]) }

    public var section: Int {
        get { precondition(count == 2, "UIKit: invalid index path for use with UITableView or UICollectionView"); return self[0] }
        set { precondition(count == 2, "UIKit: invalid index path for use with UITableView or UICollectionView"); self[0] = newValue }
    }

    public var row: Int {
        get { precondition(count == 2, "UIKit: invalid index path for use with UITableView"); return self[1] }
        set { precondition(count == 2, "UIKit: invalid index path for use with UITableView"); self[1] = newValue }
    }

    public var item: Int {
        get { precondition(count == 2, "UIKit: invalid index path for use with UICollectionView"); return self[1] }
        set { precondition(count == 2, "UIKit: invalid index path for use with UICollectionView"); self[1] = newValue }
    }
}
