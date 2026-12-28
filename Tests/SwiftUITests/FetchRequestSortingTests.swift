import CoreData
import Foundation
import Testing
@testable import SwiftUI

private final class ParcelRecord: NSManagedObject {
    var aisle: String { value(forKey: "aisle") as? String ?? "" }
    var name: String { value(forKey: "name") as? String ?? "" }
}

private struct ParcelSearch: View {
    let request: FetchRequest<ParcelRecord>
    var body: some View {
        VStack {
            ForEach(request.wrappedValue, id: \.objectID) { Text($0.name) }
        }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct FetchRequestSortingTests {
        @Test func unsetEntityAndSortDescriptorsStartWithEmptyResults() {
            let native = NSFetchRequest<ParcelRecord>()
            let request = FetchRequest(fetchRequest: native)
            let sections = SectionedFetchRequest(fetchRequest: native, sectionIdentifier: \ParcelRecord.aisle)
            #expect(request.wrappedValue.isEmpty)
            #expect(request.wrappedValue.nsSortDescriptors.isEmpty)
            #expect(request.wrappedValue.sortDescriptors.isEmpty)
            #expect(request.projectedValue.wrappedValue.nsSortDescriptors.isEmpty)
            #expect(sections.wrappedValue.isEmpty)
            #expect(sections.wrappedValue.nsSortDescriptors.isEmpty)
            #expect(sections.projectedValue.wrappedValue.nsSortDescriptors.isEmpty)
            #expect(sections.projectedValue.wrappedValue.sortDescriptors.isEmpty)
            let configuration = request.projectedValue
            configuration.wrappedValue.sortDescriptors = [SortDescriptor(\ParcelRecord.name)]
            #expect(request.wrappedValue.nsSortDescriptors.count == 1)
            #expect(native.sortDescriptors == nil)
        }

        @Test func unchangedParentRequestPreservesUserSortingUntilTheFetchLimitChanges() async throws {
            let entity = NSEntityDescription()
            entity.name = "ParcelRecord"
            entity.managedObjectClassName = "SwiftUITests.ParcelRecord"
            entity.properties = ["name", "aisle"].map { name in
                let property = NSAttributeDescription()
                property.name = name
                property.attributeType = .stringAttributeType
                return property
            }
            let model = NSManagedObjectModel()
            model.entities = [entity]
            let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
            try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
            let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
            context.persistentStoreCoordinator = coordinator
            for name in ["Envelope", "Box"] {
                let item = ParcelRecord(entity: entity, insertInto: context)
                item.setValue(name, forKey: "name")
                item.setValue("A", forKey: "aisle")
            }
            try context.save()
            func query(_ limit: Int) -> FetchRequest<ParcelRecord> {
                let request = NSFetchRequest<ParcelRecord>(entityName: "ParcelRecord")
                request.fetchLimit = limit
                return FetchRequest(fetchRequest: request)
            }
            let first = query(0)
            let host = Hosted(ParcelSearch(request: first).environment(\.managedObjectContext, context))
            #expect(Set(host.texts) == ["Envelope", "Box"])
            first.wrappedValue.sortDescriptors = [SortDescriptor(\ParcelRecord.name)]
            await host.settle()
            #expect(host.texts == ["Box", "Envelope"])
            let same = query(0)
            host.controller.rootView = ParcelSearch(request: same).environment(\.managedObjectContext, context)
            await host.settle()
            #expect(same.wrappedValue.nsSortDescriptors.count == 1)
            #expect(host.texts == ["Box", "Envelope"])
            let narrowed = query(1)
            host.controller.rootView = ParcelSearch(request: narrowed).environment(\.managedObjectContext, context)
            await host.settle()
            #expect(narrowed.wrappedValue.nsSortDescriptors.isEmpty)
            #expect(host.texts.count == 1)
            #expect(["Box", "Envelope"].contains(host.texts.first ?? ""))
        }
    }
}
