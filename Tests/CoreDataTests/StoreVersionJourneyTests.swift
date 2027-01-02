import CoreData
import Foundation
import Testing

@Suite struct StoreVersionJourneyTests {
    @Test func historicalStoreVersionThresholdsKeepTheirPublishedValues() {
        // Compare as numbers. The suffix after a decimal point isn't a semantic version.
        let desktop = [
            NSCoreDataVersionNumber10_4, NSCoreDataVersionNumber10_4_3, NSCoreDataVersionNumber10_5,
            NSCoreDataVersionNumber10_5_3, NSCoreDataVersionNumber10_6, NSCoreDataVersionNumber10_6_2,
            NSCoreDataVersionNumber10_6_3, NSCoreDataVersionNumber10_7, NSCoreDataVersionNumber10_7_2,
            NSCoreDataVersionNumber10_7_3, NSCoreDataVersionNumber10_7_4, NSCoreDataVersionNumber10_8,
            NSCoreDataVersionNumber10_8_2, NSCoreDataVersionNumber10_9, NSCoreDataVersionNumber10_9_2,
            NSCoreDataVersionNumber10_9_3, NSCoreDataVersionNumber10_10, NSCoreDataVersionNumber10_10_2,
            NSCoreDataVersionNumber10_10_3, NSCoreDataVersionNumber10_11, NSCoreDataVersionNumber10_11_3
        ]
        #expect(desktop == [46, 77, 185, 186, 246, 250, 251, 358.4, 358.12, 358.13, 358.14,
                            407.5, 407.7, 481, 481.1, 481.3, 526, 526.1, 526.2, 640, 641.3])
        let mobile = [
            NSCoreDataVersionNumber_iPhoneOS_3_0, NSCoreDataVersionNumber_iPhoneOS_3_1,
            NSCoreDataVersionNumber_iPhoneOS_3_2, NSCoreDataVersionNumber_iPhoneOS_4_0,
            NSCoreDataVersionNumber_iPhoneOS_4_1, NSCoreDataVersionNumber_iPhoneOS_4_2,
            NSCoreDataVersionNumber_iPhoneOS_4_3, NSCoreDataVersionNumber_iPhoneOS_5_0,
            NSCoreDataVersionNumber_iPhoneOS_5_1, NSCoreDataVersionNumber_iPhoneOS_6_0,
            NSCoreDataVersionNumber_iPhoneOS_6_1, NSCoreDataVersionNumber_iPhoneOS_7_0,
            NSCoreDataVersionNumber_iPhoneOS_7_1, NSCoreDataVersionNumber_iPhoneOS_8_0,
            NSCoreDataVersionNumber_iPhoneOS_8_3, NSCoreDataVersionNumber_iPhoneOS_9_0,
            NSCoreDataVersionNumber_iPhoneOS_9_2, NSCoreDataVersionNumber_iPhoneOS_9_3
        ]
        #expect(mobile == [241, 248, 310.2, 320.5, 320.11, 320.15, 320.17, 386.1, 386.5, 419, 419.1,
                           479.1, 479.3, 519, 519.15, 640, 641.4, 641.6])
        #expect(mobile.allSatisfy { $0 <= NSCoreDataVersionNumber })
    }
}
