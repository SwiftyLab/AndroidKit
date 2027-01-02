// Keys keep iOS's values, which apps may read out of notifications' user info by string.

import CoreData
import Foundation
import Testing

@Suite struct CoreDataConstantValueTests {
    @Test func keysHaveIOSValues() {
        #expect(NSManagedObjectContextQueryGenerationKey == "newQueryGeneration")
        #expect(NSManagedObjectContext.NotificationKey.queryGeneration.rawValue == NSManagedObjectContextQueryGenerationKey)
        #expect(NSPersistentHistoryTrackingKey == "NSPersistentHistoryTrackingKey")
    }
}
