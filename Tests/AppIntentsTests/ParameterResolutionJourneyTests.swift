@testable import AppIntents
import Foundation
import Testing
import UniformTypeIdentifiers

private struct ReceiptFile: FileEntity {
    let id: FileEntityIdentifier
    static let supportedContentTypes: [UTType] = [.text]
    static let defaultQuery = ReceiptQuery()
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Receipt"
    var displayRepresentation: DisplayRepresentation { "Receipt" }
}

private struct ReceiptQuery: EntityPropertyQuery {
    typealias Entity = ReceiptFile
    typealias Result = [ReceiptFile]
    typealias ComparatorMappingType = String
    static var sortingOptions: SortingOptions { SortingOptions() }
    static var properties: QueryProperties { QueryProperties {} }
    func entities(for identifiers: [FileEntityIdentifier]) async throws -> [ReceiptFile] { identifiers.map(ReceiptFile.init) }
    func entities(matching comparators: [String], mode: ComparatorMode, sortedBy: [EntityQuerySort<ReceiptFile>],
                  limit: Int?) async throws -> [ReceiptFile] { [] }
}

private enum ReceiptFormat: String, AppEntity, AppEnum {
    typealias ID = String
    typealias DefaultQuery = _RawRepresentableStringQuery<ReceiptFormat>
    static var defaultResolverSpecification: EmptyResolverSpecification<ReceiptFormat> { .init() }
    case summary, detailed
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Format"
    static let caseDisplayRepresentations: [ReceiptFormat: DisplayRepresentation] = [.summary: "Summary", .detailed: "Detailed"]
    var localizedStringResource: LocalizedStringResource { displayRepresentation.title }
}

@Suite struct ParameterResolutionJourneyTests {
    private func verifyDefaults<Value: _IntentValue & Sendable>(_ value: Value) {
        let parameter = IntentParameter<Value>(wrappedValue: value, title: "File")
        let missing = IntentParameter<Value>(description: "Optional", requestValueDialog: "Choose")
        let plain = IntentParameter<Value>(description: "Plain", default: nil)
        let labeled = IntentParameter<Value>(title: "Field", default: nil)
        let dialog = IntentParameter<Value>(title: "Reference", requestDisambiguationDialog: "Which one?")
        #expect(String(localized: parameter.title) == "File" && missing.requestValueDialog != nil)
        #expect(plain.defaultValue == nil && labeled.defaultValue == nil && dialog.requestDisambiguationDialog != nil)
    }

    private func verifyCodable<Value: _IntentValue & Sendable>(_ type: Value.Type) where Value.ValueType: Codable {
        let parameter = IntentParameter<Value>(description: "Receipt", default: nil)
        #expect(parameter.defaultValue == nil && parameter.description != nil)
    }

    @Test func receiptCollectionsKeepDistinctPerWidgetBounds() {
        verifyDefaults("Receipt")
        verifyCodable(String.self)
        let entity = IntentParameter<RackEntity>(description: "Location", default: RackEntity(id: "archive"),
                                                requestDisambiguationDialog: "Which location?")
        #expect(entity.wrappedValue.id == "archive")
        let supported: [ReceiptFormat] = [.summary]
        let settings = [
            IntentParameter<ReceiptFormat>(description: "Mode", default: .summary, supportedValues: supported),
            IntentParameter<ReceiptFormat>(title: "Mode", default: .summary, supportedValues: supported)
        ]
        for setting in settings {
            let options: [ReceiptFormat]? = setting._context._options.value(for: "supportedValues")
            #expect(options == supported && setting.wrappedValue == .summary)
        }
        let file = ReceiptFile(id: .draft(identifier: "draft"))
        let singles = [
            IntentParameter<ReceiptFile>(description: "Source", default: file, supportedContentTypes: [.text]),
            IntentParameter<ReceiptFile>(title: "Source", default: file, supportedContentTypes: [.text])
        ]
        #expect(singles.allSatisfy { $0.wrappedValue.id == file.id })
        let families: [IntentWidgetFamily: IntentCollectionSize] = [.systemSmall: 1, .systemLarge: 3]
        typealias Collection = IntentParameter<[ReceiptFile]>
        let batches = [
            Collection(description: "Files", default: [file], supportedContentTypes: [.text], size: 1),
            Collection(description: "Files", default: [file], supportedContentTypes: [.text], size: families),
            Collection(title: "Files", default: [file], supportedContentTypes: [.text], size: 1),
            Collection(title: "Files", default: [file], supportedContentTypes: [.text], size: families)
        ]
        for (index, batch) in batches.enumerated() {
            #expect(batch.wrappedValue.first?.id == file.id)
            let types: [UTType]? = batch._context._options.value(for: "supportedContentTypes")
            #expect(types == [.text])
            if index.isMultiple(of: 2) {
                let size: IntentCollectionSize? = batch._context._options.value(for: "size")
                #expect(size == 1)
            } else {
                let sizes: [IntentWidgetFamily: IntentCollectionSize]? = batch._context._options.value(for: "size")
                #expect(sizes == families)
            }
        }
    }
}
