import CoreData
import Foundation
import Testing

@Suite struct CompositeIndexJourneyTests {
    @Test func changingTheSortOrderRebindsIndexElementsAndPreservesTheExistingCopy() throws {
        let street = NSAttributeDescription()
        street.name = "street"
        street.attributeType = .stringAttributeType
        let city = NSAttributeDescription()
        city.name = "city"
        city.attributeType = .stringAttributeType
        let address = NSCompositeAttributeDescription()
        address.name = "address"
        address.attributeType = .compositeAttributeType
        #expect(address.elements.isEmpty)
        address.elements = [street, city]
        let entity = NSEntityDescription()
        entity.name = "Venue"
        entity.properties = [address]
        let index = NSFetchIndexDescription(name: "Address", elements: nil)
        entity.indexes = [index]
        index.elements = address.elements.map { NSFetchIndexElementDescription(property: $0, collationType: .binary) }
        #expect(index.elements.allSatisfy { $0.indexDescription === index })
        let copy = try #require(index.copy() as? NSFetchIndexDescription)
        index.elements = address.elements.reversed().map { NSFetchIndexElementDescription(property: $0, collationType: .binary) }
        index.elements.first?.isAscending = false
        let model = NSManagedObjectModel()
        model.entities = [entity]
        let stored = try #require(model.entitiesByName["Venue"]?.indexes.first)
        #expect(stored.entity === entity && stored.elements.allSatisfy { $0.indexDescription === stored })
        #expect(stored.elements.compactMap(\.propertyName) == ["city", "street"])
        #expect(copy.elements.compactMap(\.propertyName) == ["street", "city"])
        #expect(copy.elements.allSatisfy { $0.indexDescription === copy && $0.isAscending })
    }
}
