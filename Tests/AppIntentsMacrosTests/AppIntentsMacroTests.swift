// Expansion tests for AppIntents' macros. AppIntentsTests compiles types written with them.
@testable import AppIntentsMacrosCore
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

final class AppIntentsMacroTests: XCTestCase {
    static let types: [String: Macro.Type] = [
        "AppIntent": AppIntentMacro.self, "AppEntity": AppEntityMacro.self, "AppEnum": AppEnumMacro.self,
        "AssistantIntent": AssistantIntentMacros.self, "ComputedProperty": EntityPropertyMacro.self,
        "DeferredProperty": EntityPropertyMacro.self, "UnionValue": UnionValueMacro.self,
    ]

    /// The macros, each with `conformances` as those the type doesn't have yet.
    func macros(_ conformances: [TypeSyntax] = []) -> [String: MacroSpec] {
        Self.types.mapValues { MacroSpec(type: $0, conformances: conformances) }
    }

    func testSchemaIntentConformsAndRecordsTheSchema() {
        assertMacroExpansion(
            """
            @AppIntent(schema: .photos.createAlbum)
            public struct CreateAlbum {
                var name: String
            }
            """,
            expandedSource: """
            public struct CreateAlbum {
                var name: String
            }

            extension CreateAlbum: AppIntents.AppIntent, AppIntents.AssistantSchemaIntent {
                public nonisolated static var __appSchemaIntent: AppIntents.AppSchema {
                    AppIntents._appSchema(intent: .photos.createAlbum)
                }
            }
            """,
            macroSpecs: macros(["AppIntent", "AssistantSchemaIntent", "OpenIntent", "ShowInAppSearchResultsIntent"]),
            indentationWidth: .spaces(4)
        )
    }

    func testOpenSchemaWithATargetAddsOpenIntent() {
        assertMacroExpansion(
            """
            @AppIntent(schema: .photos.openAsset)
            struct OpenAsset: AppIntent {
                var target: AssetEntity
            }
            """,
            expandedSource: """
            struct OpenAsset: AppIntent {
                var target: AssetEntity
            }

            extension OpenAsset: AppIntents.AssistantSchemaIntent, AppIntents.OpenIntent {
                nonisolated static var __appSchemaIntent: AppIntents.AppSchema {
                    AppIntents._appSchema(intent: .photos.openAsset)
                }
            }
            """,
            macroSpecs: macros(["AssistantSchemaIntent", "OpenIntent", "DeleteIntent", "ShowInAppSearchResultsIntent"]),
            indentationWidth: .spaces(4)
        )
    }

    func testToolTraitAddsOnlyToolIntent() {
        assertMacroExpansion(
            """
            @AppIntent(.tool)
            struct Summarize: AppIntent {}
            """,
            expandedSource: """
            struct Summarize: AppIntent {}

            extension Summarize: AppIntents.ToolIntent {
            }
            """,
            macroSpecs: macros(["ToolIntent"]),
            indentationWidth: .spaces(4)
        )
    }

    func testSchemaEntityAndEnum() {
        assertMacroExpansion(
            """
            @AppEntity(schema: .files.file)
            struct Document {
                var id: FileEntityIdentifier
            }
            @AppEnum(schema: .photos.assetType)
            enum Kind: String {
                case photo
            }
            """,
            expandedSource: """
            struct Document {
                var id: FileEntityIdentifier
            }
            enum Kind: String {
                case photo
            }

            extension Document: AppIntents.AppEntity, AppIntents.AssistantSchemaEntity, AppIntents.FileEntity {
                nonisolated static var __appSchemaEntity: AppIntents.AppSchema {
                    AppIntents._appSchema(entity: .files.file)
                }
            }

            extension Kind: AppIntents.AppEnum, AppIntents.AssistantSchemaEnum {
                nonisolated static var __appSchemaEnum: AppIntents.AppSchema {
                    AppIntents._appSchema(enum: .photos.assetType)
                }
            }
            """,
            macroSpecs: macros(["AppEntity", "AssistantSchemaEntity", "FileEntity", "UniqueAppEntity", "AppEnum", "AssistantSchemaEnum"]),
            indentationWidth: .spaces(4)
        )
    }

    func testDeprecatedAssistantIntent() {
        assertMacroExpansion(
            """
            @AssistantIntent(schema: .system.search)
            struct Search: AppIntent {
                var criteria: StringSearchCriteria
            }
            """,
            expandedSource: """
            struct Search: AppIntent {
                var criteria: StringSearchCriteria
            }

            extension Search: AppIntents.AssistantSchemaIntent, AppIntents.ShowInAppSearchResultsIntent {
                nonisolated static var __assistantSchemaIntent: String {
                    AppIntents._assistantSchemaIdentifier(intent: .system.search)
                }
            }
            """,
            macroSpecs: macros(["AssistantSchemaIntent", "ShowInAppSearchResultsIntent"]),
            indentationWidth: .spaces(4)
        )
    }

    func testComputedAndDeferredProperties() {
        assertMacroExpansion(
            """
            struct Album {
                @ComputedProperty(title: "Count", visibility: .hidden)
                public var photoCount: Int { photos.count }
                @DeferredProperty
                var size: Int {
                    get async throws { 1 }
                }
            }
            """,
            expandedSource: """
            struct Album {
                public var photoCount: Int { photos.count }

                public var $photoCount: AppIntents.EntityProperty<Int> {
                    let property = AppIntents.EntityProperty<Int>(title: "Count", visibility: .hidden)
                    property.wrappedValue = self.photoCount
                    return property
                }
                var size: Int {
                    get async throws { 1 }
                }

                var $size: AppIntents.EntityProperty<Int> {
                    let property = AppIntents.EntityProperty<Int>(title: "Size")
                    return property
                }
            }
            """,
            macroSpecs: macros(),
            indentationWidth: .spaces(4)
        )
    }

    func testUnionValue() {
        assertMacroExpansion(
            """
            @UnionValue
            enum Pick {
                case place(PlaceEntity)
                case note(String)
            }
            """,
            expandedSource: """
            enum Pick {
                case place(PlaceEntity)
                case note(String)
            }

            extension Pick: AppIntents._IntentValueRepresentable, AppIntents.AppUnionValue {
                enum Cases: String, AppIntents.AppUnionValueCasesProviding {
                    case place, note
                    typealias UnionValue = Pick
                }
                static var allIntentValueTypes: [any AppIntents._IntentValue.Type] {
                    [PlaceEntity.self, String.self]
                }
                nonisolated var asIntentValue: any AppIntents._IntentValue {
                    switch self {
                    case .place(let value):
                        return value
                    case .note(let value):
                        return value
                    }
                }
            }
            """,
            macroSpecs: macros(["_IntentValueRepresentable", "AppUnionValue"]),
            indentationWidth: .spaces(4)
        )
    }

    func testUnionValueCaseNeedsOneValue() {
        assertMacroExpansion(
            """
            @UnionValue
            enum Pick {
                case nothing
            }
            """,
            expandedSource: """
            enum Pick {
                case nothing
            }
            """,
            diagnostics: [DiagnosticSpec(message: "Each case of a union value carries exactly one value", line: 3, column: 10)],
            macroSpecs: macros(),
            indentationWidth: .spaces(4)
        )
    }
}
