// Types written with the schema, entity property and union value macros, as an app writes them for iOS: they
// compile, conform to what the schema implies, and get their titles and display representations from it.

@testable import AppIntents
import Foundation
import Testing

// MARK: Fixtures

struct AlbumEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Album"
    static let defaultQuery = AlbumQuery()
    let id: String
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    @ComputedProperty(title: "Name in Capitals")
    var shoutedName: String { name.uppercased() }

    @ComputedProperty
    var nameLength: Int { name.count }

    @DeferredProperty
    var remoteSize: Int {
        get async throws { 42 }
    }
}

struct AlbumQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [AlbumEntity] {
        identifiers.map { AlbumEntity(id: $0, name: $0) }
    }
}

@AppIntent(schema: .photos.createAlbum)
struct CreateAlbumIntent {
    @Parameter var name: String

    func perform() async throws -> some IntentResult { .result() }
}

@AppIntent(schema: .photos.openAlbum)
struct OpenAlbumIntent {
    @Parameter var target: AlbumEntity

    func perform() async throws -> some IntentResult { .result() }
}

@AppIntent(.tool)
struct SummarizeIntent: AppIntent {
    static let title: LocalizedStringResource = "Summarize"
    func perform() async throws -> some IntentResult { .result() }
}

@AppEntity(schema: .photos.asset)
struct PhotoAssetEntity {
    static let defaultQuery = PhotoAssetQuery()
    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

struct PhotoAssetQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [PhotoAssetEntity] {
        identifiers.map { PhotoAssetEntity(id: $0) }
    }
}

@AppEnum(schema: .photos.assetType)
enum AssetKind: String {
    case photo, livePhoto, video
}

@available(*, deprecated)
@AssistantIntent(schema: .photos.createAlbum)
struct LegacyCreateAlbumIntent {
    func perform() async throws -> some IntentResult { .result() }
}

@UnionValue
enum AlbumOrText {
    case album(AlbumEntity)
    case text(String)
}

// MARK: Tests

@Suite struct SchemaMacroTests {
    @Test func schemaIntentConformsAndTakesItsTitleFromTheSchema() {
        let intent: any AppIntent = CreateAlbumIntent()
        #expect(intent is any AssistantSchemaIntent)
        #expect(CreateAlbumIntent.__appSchemaIntent.identifier == "photos.createAlbum")
        #expect(String(localized: CreateAlbumIntent.title) == "Create Album")
        #expect(CreateAlbumIntent.isAssistantOnly == false)
    }

    @Test func anOpenSchemaWithATargetIsAnOpenIntent() {
        let intent: any AppIntent = OpenAlbumIntent()
        #expect(intent is any OpenIntent)
        // A create schema doesn't make an open intent.
        #expect(!(CreateAlbumIntent() as any AppIntent is any OpenIntent))
    }

    @Test func toolTraitMakesAToolIntent() {
        #expect(SummarizeIntent() as any AppIntent is any ToolIntent)
        #expect(AppIntentTraits.tool.contains(.tool))
        #expect(!AppIntentTraits().contains(.tool))
        #expect(AppEntityTraits([.generable]) == .generable)
    }

    @Test func schemaEntityAndEnumGetDisplayRepresentations() {
        #expect(PhotoAssetEntity.__appSchemaEntity.identifier == "photos.asset")
        #expect(String(localized: PhotoAssetEntity.typeDisplayRepresentation.name) == "Asset")
        #expect(String(localized: AssetKind.typeDisplayRepresentation.name) == "Asset Type")
        let titles = AssetKind.caseDisplayRepresentations.mapValues { String(localized: $0.title) }
        #expect(titles == [.photo: "Photo", .livePhoto: "Live Photo", .video: "Video"])
    }

    @available(*, deprecated)
    @Test func assistantSchemaIntentRecordsItsSchema() {
        #expect(LegacyCreateAlbumIntent.__assistantSchemaIntent == "photos.createAlbum")
        #expect(String(localized: LegacyCreateAlbumIntent.title) == "Create Album")
    }

    @Test func schemaValuesNameTheirDomainAndMember() {
        #expect(AppSchema(.mail.sendDraft).identifier == "mail.sendDraft")
        #expect(AppSchema(.reader.document).identifier == "reader.document")
        #expect(_assistantSchemaIdentifier(intent: .photos.search) == "photos.search")
    }

    @Test func computedPropertiesGetEntityProperties() {
        let album = AlbumEntity(id: "a", name: "Trip")
        #expect(album.$shoutedName.wrappedValue == "TRIP")
        #expect(String(localized: album.$shoutedName.title) == "Name in Capitals")
        #expect(album.$nameLength.wrappedValue == 4)
        #expect(String(localized: album.$nameLength.title) == "Name Length")
        // A deferred property's value comes only when asked for, asynchronously.
        #expect(album.$remoteSize._currentValue == nil)
    }

    @Test func unionValueNamesItsCases() {
        #expect(AlbumOrText.Cases.allCases == [.album, .text])
        #expect(AlbumOrText.allIntentValueTypes.count == 2)
        let value = AlbumOrText.text("hi")
        #expect(value.asIntentValue as? String == "hi")
        #expect(String(localized: AlbumOrText.caseDisplayRepresentations[.album]!.title) == "Album")
        #expect(String(localized: AlbumOrText.Cases.typeDisplayRepresentation.name) == "Album Or Text")
    }

    @Test func wordsSplitNames() {
        #expect(_words("createAlbum") == "Create Album")
        #expect(_words("URLBookmark") == "URL Bookmark")
        #expect(_words("PhotoAssetEntity") == "Photo Asset Entity")
    }
}
