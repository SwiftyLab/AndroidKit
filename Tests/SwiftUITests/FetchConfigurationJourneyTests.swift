import CoreData
import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

final class FetchedOrder: NSManagedObject {
    var item: String { value(forKey: "item") as? String ?? "" }
    var customer: String { value(forKey: "customer") as? String ?? "" }
}

private struct OrderRows: View {
    let query: FetchRequest<FetchedOrder>
    init(_ request: FetchRequest<FetchedOrder>) { query = request }
    var body: some View {
        VStack { ForEach(query.wrappedValue, id: \.objectID) { Text($0.item) } }
    }
}

private struct CustomerRows: View {
    let query: SectionedFetchRequest<String, FetchedOrder>
    init(_ request: SectionedFetchRequest<String, FetchedOrder>) { query = request }
    var body: some View {
        VStack {
            ForEach(query.wrappedValue) { group in
                Text("[\(group.id)]")
                ForEach(group, id: \.objectID) { Text($0.item) }
            }
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct FetchConfigurationJourneyTests {
    private func orders() throws -> (NSManagedObjectContext, NSEntityDescription) {
        let order = NSEntityDescription()
        order.name = "Order"
        order.managedObjectClassName = "SwiftUITests.FetchedOrder"
        order.properties = ["item", "customer"].map { key in
            let attribute = NSAttributeDescription()
            attribute.name = key
            attribute.attributeType = .stringAttributeType
            return attribute
        }
        let model = NSManagedObjectModel()
        model.entities = [order]
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        for (item, customer) in [("Pie", "Bea"), ("Coffee", "Ada"), ("Tea", "Bea")] {
            let row = FetchedOrder(entity: order, insertInto: context)
            row.setValue(item, forKey: "item")
            row.setValue(customer, forKey: "customer")
        }
        try context.save()
        return (context, order)
    }

    @Test func changingTheProjectedOrderRefetchesRows() async throws {
        typealias Query = FetchRequest<FetchedOrder>
        let (context, entity) = try orders()
        let ascending = [NSSortDescriptor(key: "item", ascending: true)]
        let descending = [SortDescriptor(\FetchedOrder.item, order: .reverse)]
        let native = NSFetchRequest<FetchedOrder>(entityName: "Order")
        native.sortDescriptors = ascending
        let queries = [
            Query(entity: entity, sortDescriptors: ascending),
            Query(sortDescriptors: ascending),
            Query(fetchRequest: native, transaction: Transaction())
        ]
        for var query in queries {
            query.update()
            let host = Hosted(OrderRows(query).environment(\.managedObjectContext, context))
            #expect(host.texts == ["Coffee", "Pie", "Tea"])
            #expect(query.projectedValue.wrappedValue.sortDescriptors.isEmpty)
            query.projectedValue.wrappedValue.sortDescriptors = descending
            await host.settle()
            #expect(query.projectedValue.wrappedValue.sortDescriptors == descending)
            #expect(query.wrappedValue.sortDescriptors == descending)
            #expect(host.texts == ["Tea", "Pie", "Coffee"])
            query.wrappedValue.nsSortDescriptors = ascending
            await host.settle()
            #expect(query.wrappedValue.nsSortDescriptors.count == 1)
            #expect(host.texts == ["Coffee", "Pie", "Tea"])
        }
    }

    @Test func usersCanFilterSortAndRegroupTheSameResults() async throws {
        typealias Query = SectionedFetchRequest<String, FetchedOrder>
        let (context, entity) = try orders()
        let ascending = [NSSortDescriptor(key: "item", ascending: true)]
        let descending = [SortDescriptor(\FetchedOrder.item, order: .reverse)]
        let native = NSFetchRequest<FetchedOrder>(entityName: "Order")
        native.sortDescriptors = ascending
        let queries = [
            Query(entity: entity, sectionIdentifier: \.customer, sortDescriptors: ascending),
            Query(sectionIdentifier: \.customer, sortDescriptors: ascending),
            Query(fetchRequest: native, sectionIdentifier: \.customer, animation: nil),
            Query(fetchRequest: native, sectionIdentifier: \.customer, transaction: Transaction())
        ]
        for query in queries {
            query.update()
            let host = Hosted(CustomerRows(query).environment(\.managedObjectContext, context))
            #expect(host.texts == ["[Ada]", "Coffee", "[Bea]", "Pie", "Tea"])
            let rows = query.wrappedValue
            #expect(rows.sectionIdentifier == \FetchedOrder.customer)
            #expect(rows.nsSortDescriptors.count == 1)
            query.projectedValue.wrappedValue.sortDescriptors = descending
            await host.settle()
            #expect(query.projectedValue.wrappedValue.sortDescriptors == descending)
            #expect(rows.sortDescriptors == descending)
            #expect(host.texts == ["[Bea]", "Tea", "Pie", "[Ada]", "Coffee"])
            rows.nsPredicate = NSPredicate(format: "customer BEGINSWITH %@", "B")
            await host.settle()
            #expect(rows.nsPredicate != nil)
            #expect(host.texts == ["[Bea]", "Tea", "Pie"])
            rows.sectionIdentifier = \.item
            rows.nsSortDescriptors = ascending
            await host.settle()
            #expect(host.texts == ["[Pie]", "Pie", "[Tea]", "Tea"])
            rows.sortDescriptors = descending
            await host.settle()
            #expect(host.texts == ["[Tea]", "Tea", "[Pie]", "Pie"])
        }
    }
}
}
