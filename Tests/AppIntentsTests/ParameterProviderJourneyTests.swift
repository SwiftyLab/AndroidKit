@testable import AppIntents
import CoreLocation
import Foundation
import Testing
import UniformTypeIdentifiers

private struct MenuOptions<T: _IntentValue & Sendable>: DynamicOptionsProvider {
    let items: [T]
    init() { items = [] }
    init(_ value: T) { items = [value] }
    func results() async throws -> [T] { items }
}

private struct PassThrough<T: _IntentValue & Sendable>: Resolver {
    func resolve(from input: T, context: IntentParameterContext<T>) async throws -> T? { input }
}

private struct ReadingListFile: FileEntity {
    let id: FileEntityIdentifier
    static let supportedContentTypes: [UTType] = [.plainText]
    static let defaultQuery = ReadingFileQuery()
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Reading list"
    var displayRepresentation: DisplayRepresentation { "List" }
}

private struct ReadingFileQuery: EntityQuery {
    func suggestedEntities() async throws -> [ReadingListFile] {
        [ReadingListFile(id: .draft(identifier: "summer"))]
    }
    func entities(for identifiers: [FileEntityIdentifier]) async throws -> [ReadingListFile] {
        identifiers.map(ReadingListFile.init)
    }
}

private enum BindingKind: String, AppEntity, AppEnum {
    typealias ID = String
    typealias DefaultQuery = _RawRepresentableStringQuery<BindingKind>
    static var defaultResolverSpecification: EmptyResolverSpecification<BindingKind> { .init() }
    case soft, hard
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Binding"
    static let caseDisplayRepresentations: [BindingKind: DisplayRepresentation] = [.soft: "Paperback", .hard: "Hardback"]
    var localizedStringResource: LocalizedStringResource { displayRepresentation.title }
}

@Suite struct ParameterProviderJourneyTests {
    // Exercise the same values through generic and Codable forms, which select different overloads.
    private func genericFields<T: _IntentValue & Sendable>(_ value: T) -> [IntentParameter<T>]
    where T.ValueType == T, T.UnwrappedType == T {
        typealias Field = IntentParameter<T>
        let menu = MenuOptions(value), resolve = PassThrough<T>()
        return [
            Field(description: "Book", default: value, optionsProvider: menu),
            Field(description: "Book", default: value, optionsProvider: menu, resolvers: { resolve }),
            Field(description: "Book", default: value, resolvers: { resolve }),
            Field(description: "Book", optionsProvider: menu),
            Field(description: "Book", optionsProvider: menu, resolvers: { resolve }),
            Field(description: "Book", resolvers: { resolve }),
            Field(title: "Book", default: value, optionsProvider: menu),
            Field(title: "Book", default: value, optionsProvider: menu, resolvers: { resolve }),
            Field(title: "Book", default: value, resolvers: { resolve }),
            Field(title: "Book", optionsProvider: menu),
            Field(title: "Book", optionsProvider: menu, resolvers: { resolve }),
            Field(title: "Book", resolvers: { resolve })
        ]
    }

    private func codableFields<T: _IntentValue & Sendable & Codable>(_ value: T) -> [IntentParameter<T>]
    where T.ValueType == T, T.UnwrappedType == T {
        typealias Field = IntentParameter<T>
        let menu = MenuOptions(value), resolve = PassThrough<T>()
        return [
            Field(description: "Book", default: value, optionsProvider: menu),
            Field(description: "Book", default: value, optionsProvider: menu, resolvers: { resolve }),
            Field(description: "Book", default: value, resolvers: { resolve }),
            Field(title: "Book", default: value, optionsProvider: menu),
            Field(title: "Book", default: value, optionsProvider: menu, resolvers: { resolve }),
            Field(title: "Book", default: value, resolvers: { resolve })
        ]
    }

    @Test func unselectedTitlesAndSuggestedTitlesRemainDistinct() async throws {
        let sample = "Spring"
        for (index, field) in (genericFields(sample) + codableFields(sample)).enumerated() {
            let hasDefault = index >= 12 || index % 6 < 3
            #expect(field.defaultValue == (hasDefault ? sample : nil))
            let choices = try await field._choices()
            #expect(choices == (index % 3 == 2 ? nil : [sample]))
            if index % 3 == 0 {
                #expect(field._resolvers.isEmpty)
            } else {
                let resolver = try #require(field._resolvers.first as? PassThrough<String>)
                let resolved = try await resolver.resolve(from: "Winter", context: field._context)
                #expect(resolved == "Winter")
            }
        }
    }

    @Test func suggestedBookCanComeFromOneProviderOrTheFullCatalog() async throws {
        typealias Field = IntentParameter<BookEntity>
        let book = BookQuery.catalog[0], query = BookQuery()
        let menu = MenuOptions(book), resolve = PassThrough<BookEntity>()
        let fields = [
            Field(description: "Read", default: book, requestDisambiguationDialog: "Which?", optionsProvider: menu),
            Field(description: "Read", default: book, requestDisambiguationDialog: "Which?", optionsProvider: menu, resolvers: { resolve }),
            Field(description: "Read", default: book, query: query),
            Field(description: "Read", default: book, requestDisambiguationDialog: "Which?", resolvers: { resolve }),
            Field(title: "Read", default: book, requestDisambiguationDialog: "Which?", optionsProvider: menu),
            Field(title: "Read", default: book, requestDisambiguationDialog: "Which?", optionsProvider: menu, resolvers: { resolve }),
            Field(title: "Read", default: book, query: query),
            Field(title: "Read", default: book, requestDisambiguationDialog: "Which?", resolvers: { resolve }),
            Field(title: "Read", requestDisambiguationDialog: "Which?", optionsProvider: menu),
            Field(title: "Read", requestDisambiguationDialog: "Which?", optionsProvider: menu, resolvers: { resolve })
        ]
        for (index, field) in fields.enumerated() {
            let ids = try await field._choices()?.map(\.id)
            let expected: [String]? = index % 4 == 2 ? BookQuery.catalog.map(\.id) : (index % 4 == 3 ? nil : [book.id])
            #expect(ids == expected)
            #expect(field.defaultValue?.id == (index < 8 ? book.id : nil))
            #expect(field._resolvers.count == index % 2)
        }
    }

    @Test func restrictedEnumChoicesAreAlsoAppliedToEntityEnums() async throws {
        typealias Genre = IntentParameter<GenreEnum>
        let genre = GenreEnum.poetry, genres = MenuOptions(genre)
        let genreFields = [
            Genre(description: "Genre", default: genre, supportedValues: [genre], optionsProvider: genres),
            Genre(description: "Genre", default: genre, supportedValues: [genre], resolvers: { PassThrough<GenreEnum>() }),
            Genre(title: "Genre", default: genre, supportedValues: [genre], optionsProvider: genres),
            Genre(title: "Genre", default: genre, supportedValues: [genre], resolvers: { PassThrough<GenreEnum>() })
        ]
        typealias Binding = IntentParameter<BindingKind>
        let binding = BindingKind.hard, bindings = MenuOptions(binding)
        let bindingFields = [
            Binding(description: "Binding", default: binding, supportedValues: [binding], optionsProvider: bindings),
            Binding(description: "Binding", default: binding, supportedValues: [binding], resolvers: { PassThrough<BindingKind>() }),
            Binding(title: "Binding", default: binding, supportedValues: [binding], optionsProvider: bindings),
            Binding(title: "Binding", default: binding, supportedValues: [binding], resolvers: { PassThrough<BindingKind>() })
        ]
        for (index, field) in genreFields.enumerated() {
            let allowed: [GenreEnum]? = field._context._options.value(for: "supportedValues")
            let offered = try await field._choices()
            #expect(allowed == [genre] && field.wrappedValue == genre)
            #expect(offered == (index % 2 == 0 ? allowed : nil) && field._resolvers.count == index % 2)
        }
        for (index, field) in bindingFields.enumerated() {
            let allowed: [BindingKind]? = field._context._options.value(for: "supportedValues")
            let offered = try await field._choices()
            #expect(allowed == [binding] && field.wrappedValue == binding)
            #expect(offered == (index % 2 == 0 ? allowed : nil) && field._resolvers.count == index % 2)
        }
    }

    @Test func readingListsRespectFileTypeRestrictionsRegardlessOfSource() async throws {
        typealias Field = IntentParameter<ReadingListFile>
        let query = ReadingFileQuery(), file = ReadingListFile(id: .draft(identifier: "spring"))
        let menu = MenuOptions(file), resolve = PassThrough<ReadingListFile>()
        let fields = [
            Field(description: "List", default: file, supportedContentTypes: [.plainText], optionsProvider: menu),
            Field(description: "List", default: file, supportedContentTypes: [.plainText], optionsProvider: menu, resolvers: { resolve }),
            Field(description: "List", default: file, supportedContentTypes: [.plainText], query: query),
            Field(description: "List", default: file, supportedContentTypes: [.plainText], resolvers: { resolve }),
            Field(title: "List", default: file, supportedContentTypes: [.plainText], optionsProvider: menu),
            Field(title: "List", default: file, supportedContentTypes: [.plainText], optionsProvider: menu, resolvers: { resolve }),
            Field(title: "List", default: file, supportedContentTypes: [.plainText], query: query),
            Field(title: "List", default: file, supportedContentTypes: [.plainText], resolvers: { resolve })
        ]
        for (index, field) in fields.enumerated() {
            let allowed: [UTType]? = field._context._options.value(for: "supportedContentTypes")
            #expect(allowed == [.plainText] && field.wrappedValue.id == file.id)
            let suggested = try await field._choices()?.first?.id
            let expected: FileEntityIdentifier? = index % 4 == 2 ? .draft(identifier: "summer") : (index % 4 == 3 ? nil : file.id)
            #expect(suggested == expected && field._resolvers.count == index % 2)
        }
    }

    @Test func bookAndFileCollectionsPreserveFamilySpecificLimits() async throws {
        typealias Books = IntentParameter<[BookEntity]>
        let book = BookQuery.catalog[0], query = BookQuery(), resolve = PassThrough<[BookEntity]>()
        let fixed: IntentCollectionSize = 2
        let sizes: [IntentWidgetFamily: IntentCollectionSize] = [.systemSmall: 1, .systemMedium: 3]
        let books = [
            Books(description: "Books", default: [book], size: fixed, query: query),
            Books(description: "Books", default: [book], size: sizes, query: query),
            Books(description: "Books", default: [book], size: fixed, resolvers: { resolve }),
            Books(description: "Books", default: [book], size: sizes, resolvers: { resolve }),
            Books(title: "Books", default: [book], size: fixed, query: query),
            Books(title: "Books", default: [book], size: sizes, query: query),
            Books(title: "Books", default: [book], size: fixed, resolvers: { resolve }),
            Books(title: "Books", default: [book], size: sizes, resolvers: { resolve })
        ]
        typealias Files = IntentParameter<[ReadingListFile]>
        let file = ReadingListFile(id: .draft(identifier: "spring"))
        let filesQuery = ReadingFileQuery(), filesResolver = PassThrough<[ReadingListFile]>()
        let types = [UTType.plainText]
        let files = [
            Files(description: "Lists", default: [file], supportedContentTypes: types, size: fixed, query: filesQuery),
            Files(description: "Lists", default: [file], supportedContentTypes: types, size: sizes, query: filesQuery),
            Files(description: "Lists", default: [file], supportedContentTypes: types, size: fixed, resolvers: { filesResolver }),
            Files(description: "Lists", default: [file], supportedContentTypes: types, size: sizes, resolvers: { filesResolver }),
            Files(title: "Lists", default: [file], supportedContentTypes: types, size: fixed, query: filesQuery),
            Files(title: "Lists", default: [file], supportedContentTypes: types, size: sizes, query: filesQuery),
            Files(title: "Lists", default: [file], supportedContentTypes: types, size: fixed, resolvers: { filesResolver }),
            Files(title: "Lists", default: [file], supportedContentTypes: types, size: sizes, resolvers: { filesResolver })
        ]
        func verify<T: AppEntity>(_ fields: [IntentParameter<[T]>], firstID: T.ID, suggested: [T.ID]) async throws {
            for (index, field) in fields.enumerated() {
                let ids = try await field._choices()?.map(\.id)
                #expect(ids == (index % 4 < 2 ? suggested : nil))
                #expect(field.wrappedValue.first?.id == firstID && field._resolvers.count == (index % 4 < 2 ? 0 : 1))
                if index.isMultiple(of: 2) {
                    let limit: IntentCollectionSize? = field._context._options.value(for: "size")
                    #expect(limit == fixed)
                } else {
                    let limits: [IntentWidgetFamily: IntentCollectionSize]? = field._context._options.value(for: "size")
                    #expect(limits == sizes)
                }
            }
        }
        try await verify(books, firstID: book.id, suggested: BookQuery.catalog.map(\.id))
        try await verify(files, firstID: file.id, suggested: [.draft(identifier: "summer")])
    }
}
