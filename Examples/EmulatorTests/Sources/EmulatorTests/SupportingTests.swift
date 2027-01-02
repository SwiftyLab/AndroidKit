import CoreData
import CoreText
import DeveloperToolsSupport
import LinkPresentation
import Symbols
import UIKit
import UniformTypeIdentifiers

@MainActor
func testSupportingModules(imageURL: URL) async throws {
    let type = UTType(filenameExtension: imageURL.pathExtension)
    try check("UniformTypeIdentifiers", type == UTType(mimeType: "image/png") && type?.conforms(to: .image) == true)
    let metadata = try await LPMetadataProvider().startFetchingMetadata(for: imageURL)
    try check("LinkPresentation", metadata.title == imageURL.lastPathComponent
              && metadata.imageProvider?.hasItemConformingToTypeIdentifier(UTType.png.identifier) == true)

    let image = UIImageView(image: UIImage(contentsOfFile: imageURL.path))
    image.addSymbolEffect(ScaleSymbolEffect.scale.down, animated: false)
    let scaled = image.transform.a < 1
    image.removeAllSymbolEffects(animated: false)
    try check("Symbols", scaled && image.transform == .identity)

    let text = NSAttributedString(string: "Workshop", attributes: [.font: UIFont.systemFont(ofSize: 16)])
    let line = CTLineCreateWithAttributedString(text)
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    try check("CoreText", CTLineGetGlyphCount(line) > 0 && CTLineGetStringRange(line).length == text.length && width > 0)

    // Library declarations retain the snippets' types without executing the snippets.
    var calls = 0
    func snippet() -> Int { calls += 1; return calls }
    @LibraryContentBuilder func library() -> [LibraryItem] {
        LibraryItem(snippet(), category: .control)
        [LibraryItem(snippet(), category: .layout)]
    }
    try check("DeveloperToolsSupport", library().count == 2 && calls == 0)

    try testPersistence()
}

// Reopen the on-disk store with a second coordinator so a cached object can't satisfy the fetch.
@MainActor
private func testPersistence() throws {
    // Both bundle models define Workshop with different fields. A named container
    // must pick just one. Merging both is ambiguous and must leave an empty model.
    let model = NSPersistentContainer(name: "Roster").managedObjectModel
    let archive = NSPersistentContainer(name: "Archive").managedObjectModel
    try check("Named bundle models", model.entitiesByName["Workshop"]?.attributesByName["title"] != nil
              && archive.entitiesByName["Workshop"]?.attributesByName["caption"] != nil
              && model.entitiesByName["Workshop"]?.attributesByName["caption"] == nil)
    try check("Conflicting bundle models", NSManagedObjectModel.mergedModel(from: nil) == nil
              && NSPersistentContainer(name: "Missing").managedObjectModel.entities.isEmpty)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("workshops-\(UUID().uuidString).sqlite")
    defer { try? FileManager.default.removeItem(at: url) }

    func context() throws -> NSManagedObjectContext {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        return context
    }

    let writer = try context()
    let workshop = NSEntityDescription.insertNewObject(forEntityName: "Workshop", into: writer)
    workshop.setValue("Printmaking", forKey: "title")
    try writer.save()


    let reader = try context()
    let request = NSFetchRequest<NSManagedObject>(entityName: "Workshop")
    let results = try reader.fetch(request)
    try check("CoreData", results.count == 1 && (results.first?.value(forKey: "title") as? String) == "Printmaking")
}
