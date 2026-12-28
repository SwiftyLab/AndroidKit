import Testing
import UIKitPlatform

@Suite struct AccessibilityTreeDiffTests {
    @Test func equalSizedSiblingsPreferTheLowerIDRegardlessOfDictionaryOrder() {
        let one = AccessibilityNode(id: 1, frame: SIMD4(0, 0, 4, 6))
        let two = AccessibilityNode(id: 2, frame: SIMD4(0, 0, 6, 4))
        for nodes in [[one, two], [two, one]] {
            let tree = AccessibilityTree(roots: nodes.map(\.id), nodes: Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) }))
            #expect(tree.hitTest(x: 2, y: 2) == one.id)
            #expect(tree.hitTest(x: 5, y: 1) == two.id)
            #expect(tree.children(of: 99).isEmpty)
        }
    }

    @Test func missingEditableValuesBehaveLikeEmptyTextInBothDirections() {
        func field(_ value: String?) -> AccessibilityTree {
            let node = AccessibilityNode(id: 1, role: .textField, value: value, isEditable: true)
            return AccessibilityTree(roots: [1], nodes: [1: node])
        }
        let empty = field(nil)
        let typed = field("😀a")
        #expect(typed.changes(from: empty) == [.text(id: 1, before: "", from: 0, removed: 0, added: 3)])
        #expect(empty.changes(from: typed) == [.text(id: 1, before: "😀a", from: 0, removed: 3, added: 0)])
        #expect(empty.changes(from: field("")).isEmpty)
    }
}
