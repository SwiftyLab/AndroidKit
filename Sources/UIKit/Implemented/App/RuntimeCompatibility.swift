// What UIKit adds to the stand-ins for the ObjC runtime in UIKitFoundationShims: responders hear key-value
// observing notifications through the `observeValue(forKeyPath:of:change:context:)` they declare, and
// `responds(to:)` knows the getters apps test views for.
import Foundation
import UIKitFoundationShims

extension UIResponder: KeyValueObserving {}

extension UITableViewCell: _SelectorRespondingClass {
    nonisolated public static var _respondedSelectorNames: Set<String> { ["contentView"] }
}

extension UICollectionViewCell: _SelectorRespondingClass {
    nonisolated public static var _respondedSelectorNames: Set<String> { ["contentView"] }
}

extension UITableViewHeaderFooterView: _SelectorRespondingClass {
    nonisolated public static var _respondedSelectorNames: Set<String> { ["contentView"] }
}

extension UIVisualEffectView: _SelectorRespondingClass {
    nonisolated public static var _respondedSelectorNames: Set<String> { ["contentView"] }
}

extension UIScrollView: _SelectorRespondingClass {
    nonisolated public static var _respondedSelectorNames: Set<String> {
        ["contentOffset", "setContentOffset:", "contentSize", "setContentSize:", "contentInset", "setContentInset:"]
    }
}
