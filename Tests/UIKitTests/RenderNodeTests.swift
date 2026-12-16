import Testing
@testable import UIKit

extension SharedStateTests {
@Suite struct RenderNodeTests {
    /// A layer animating one property keeps the model value of every other one, optional colors included.
    @Test func animatingLayerKeepsItsColors() throws {
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 10, height: 10)
        layer.backgroundColor = UIColor.red.cgColor
        layer.borderColor = UIColor.blue.cgColor
        layer.borderWidth = 1
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = 0
        move.toValue = 100
        move.duration = 10
        layer.add(move, forKey: "move")
        let node = try #require(layer._renderNode(at: CACurrentMediaTime() + 1))
        #expect(node.backgroundColor != nil)
        #expect(node.borderColor.b > 0.9)
    }
}
}
