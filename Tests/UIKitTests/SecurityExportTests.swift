import Foundation
import Testing
@testable import UIKit

@Test func uikitReExportsSecurity() {
    let (count, status) = securityNamesThroughUIKit()
    #expect(count == 2)
    #expect(status == 0)
}
