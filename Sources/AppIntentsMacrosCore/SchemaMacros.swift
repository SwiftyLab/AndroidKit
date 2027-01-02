// `@AppIntent(schema:)`, `@AppEntity(schema:)`, `@AppEnum(schema:)`, their trait forms, and the deprecated
// `@AssistantIntent(schema:)` family. Each conforms the type to the schema protocol (whose defaults give it a
// title or display representations) and records the schema in a static property. Of the system intent kinds a
// macro may add (open, delete, search, audio playback, URL), it adds the one the schema's name implies, and only
// when the type has what that kind needs (`target`, `entities`, `criteria`, `urlRepresentation`), so the type
// compiles as it does on iOS.
import SwiftSyntax
import SwiftSyntaxMacros

/// What a schema macro's attribute says.
struct SchemaAttribute {
    /// The `schema:` argument: `.photos.createAlbum`.
    var schema: ExprSyntax?
    /// The unlabeled traits argument: `.tool`.
    var traits: ExprSyntax?

    init(_ node: AttributeSyntax) {
        guard case .argumentList(let arguments) = node.arguments else { return }
        for argument in arguments {
            switch argument.label?.text {
            case "schema": schema = argument.expression.trimmed
            case nil: traits = argument.expression.trimmed
            default: break
            }
        }
    }

    /// The names in the schema's member chain: `["photos", "createAlbum"]`.
    var path: [String] {
        var names: [String] = []
        var expression = schema
        while let member = expression?.as(MemberAccessExprSyntax.self) {
            names.insert(member.declName.baseName.text, at: 0)
            expression = member.base
        }
        return names
    }

    /// Whether the traits name `trait` (`.tool`, `[.tool]`, `AppIntentTraits.tool`).
    func hasTrait(_ trait: String) -> Bool {
        guard let traits else { return false }
        return traits.tokens(viewMode: .sourceAccurate).contains { $0.text == trait }
    }
}

/// The names a type declares directly: its properties' and type aliases'.
func memberNames(of declaration: some DeclGroupSyntax) -> Set<String> {
    var names: Set<String> = []
    for member in declaration.memberBlock.members {
        if let variable = member.decl.as(VariableDeclSyntax.self) {
            for binding in variable.bindings {
                if let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text { names.insert(name) }
            }
        } else if let alias = member.decl.as(TypeAliasDeclSyntax.self) {
            names.insert(alias.name.text)
        }
    }
    return names
}

/// The type alias or `id` property type the type gives `ID`, if it names one.
func identifierType(of declaration: some DeclGroupSyntax) -> String? {
    for member in declaration.memberBlock.members {
        if let alias = member.decl.as(TypeAliasDeclSyntax.self), alias.name.text == "ID" {
            return alias.initializer.value.trimmedDescription
        }
        if let variable = member.decl.as(VariableDeclSyntax.self) {
            for binding in variable.bindings where binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text == "id" {
                if let type = binding.typeAnnotation?.type { return type.trimmedDescription }
            }
        }
    }
    return nil
}

/// `public ` when the type is visible outside its module, as its protocol witnesses must then be.
func accessModifier(of declaration: some DeclGroupSyntax) -> String {
    let visible: Set<String> = ["public", "open", "package"]
    for modifier in declaration.modifiers where visible.contains(modifier.name.text) && modifier.detail == nil {
        return modifier.name.text == "package" ? "package " : "public "
    }
    return ""
}

/// The last name of a protocol as the compiler hands it over: `AppIntents.AppIntent` → `AppIntent`.
func protocolName(_ type: TypeSyntax) -> String {
    if let member = type.as(MemberTypeSyntax.self) { return member.name.text }
    return type.trimmedDescription
}

/// An extension of `type` adding those of `wanted` that are in `protocols` (the conformances the type lacks),
/// with `members`; nil when it would add nothing.
func schemaExtension(
    of type: some TypeSyntaxProtocol, wanted: [String], protocols: [TypeSyntax], members: [String]
) throws -> ExtensionDeclSyntax? {
    let missing = Set(protocols.map(protocolName))
    let conformances = wanted.filter(missing.contains).map { "AppIntents.\($0)" }
    guard !conformances.isEmpty || !members.isEmpty else { return nil }
    let clause = conformances.isEmpty ? "" : ": " + conformances.joined(separator: ", ")
    let body = members.map { "    \($0)\n" }.joined()
    return try ExtensionDeclSyntax("extension \(type.trimmed)\(raw: clause) {\n\(raw: body)}")
}

/// Adds no attributes to the members: iOS's macros mark them for the assistant's schema checks.
struct NoMemberAttributes {
    static func attributes() -> [AttributeSyntax] { [] }
}

public struct AppIntentMacro: ExtensionMacro, MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        let attribute = SchemaAttribute(node)
        var wanted: [String] = []
        if attribute.hasTrait("tool") { wanted.append("ToolIntent") }
        var members: [String] = []
        if let schema = attribute.schema {
            wanted += ["AppIntent", "AssistantSchemaIntent"]
            wanted += impliedIntentKinds(path: attribute.path, members: memberNames(of: declaration))
            members.append(
                "\(accessModifier(of: declaration))nonisolated static var __appSchemaIntent: AppIntents.AppSchema "
                    + "{ AppIntents._appSchema(intent: \(schema)) }"
            )
        }
        return try schemaExtension(of: type, wanted: wanted, protocols: protocols, members: members).map { [$0] } ?? []
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        NoMemberAttributes.attributes()
    }

    /// The system intent kinds `path` (`["photos", "openAsset"]`) implies that the type has the members of.
    static func impliedIntentKinds(path: [String], members: Set<String>) -> [String] {
        guard let name = path.last?.lowercased() else { return [] }
        var kinds: [String] = []
        if name.hasPrefix("open"), members.contains("target") { kinds.append("OpenIntent") }
        if name.hasPrefix("delete"), members.contains("entities") { kinds.append("DeleteIntent") }
        if name.hasPrefix("search"), members.contains("criteria") { kinds.append("ShowInAppSearchResultsIntent") }
        if name.hasPrefix("play"), path.first == "audio" || name.contains("audio") { kinds.append("AudioPlaybackIntent") }
        if name.contains("record"), path.first == "audio" || name.contains("audio") { kinds.append("AudioRecordingIntent") }
        if members.contains("urlRepresentation") { kinds.append("URLRepresentableIntent") }
        return kinds
    }
}

public struct AppEntityMacro: ExtensionMacro, MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        let attribute = SchemaAttribute(node)
        var wanted: [String] = []
        if attribute.hasTrait("generable") { wanted.append("GenerableEntity") }
        var members: [String] = []
        if let schema = attribute.schema {
            wanted += ["AppEntity", "AssistantSchemaEntity"]
            if identifierType(of: declaration).map({ $0.hasSuffix("FileEntityIdentifier") }) == true {
                wanted.append("FileEntity")
            }
            if memberNames(of: declaration).contains("urlRepresentation") { wanted.append("URLRepresentableEntity") }
            members.append(
                "\(accessModifier(of: declaration))nonisolated static var __appSchemaEntity: AppIntents.AppSchema "
                    + "{ AppIntents._appSchema(entity: \(schema)) }"
            )
        }
        return try schemaExtension(of: type, wanted: wanted, protocols: protocols, members: members).map { [$0] } ?? []
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        NoMemberAttributes.attributes()
    }
}

public struct AppEnumMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let schema = SchemaAttribute(node).schema else { return [] }
        let member = "\(accessModifier(of: declaration))nonisolated static var __appSchemaEnum: AppIntents.AppSchema "
            + "{ AppIntents._appSchema(enum: \(schema)) }"
        return try schemaExtension(
            of: type, wanted: ["AppEnum", "AssistantSchemaEnum"], protocols: protocols, members: [member]
        ).map { [$0] } ?? []
    }
}

/// `@AssistantIntent(schema:)`, `AssistantIntentMacros` as on iOS.
public struct AssistantIntentMacros: ExtensionMacro, MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        let attribute = SchemaAttribute(node)
        guard let schema = attribute.schema else { return [] }
        var wanted = ["AssistantSchemaIntent"]
        if attribute.path.last?.lowercased().hasPrefix("search") == true,
           memberNames(of: declaration).contains("criteria") {
            wanted.append("ShowInAppSearchResultsIntent")
        }
        let member = "\(accessModifier(of: declaration))nonisolated static var __assistantSchemaIntent: String "
            + "{ AppIntents._assistantSchemaIdentifier(intent: \(schema)) }"
        return try schemaExtension(of: type, wanted: wanted, protocols: protocols, members: [member]).map { [$0] } ?? []
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        NoMemberAttributes.attributes()
    }
}

/// `@AssistantEntity(schema:)`.
public struct AssistantEntityMacros: ExtensionMacro, MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let schema = SchemaAttribute(node).schema else { return [] }
        let member = "\(accessModifier(of: declaration))nonisolated static var __assistantSchemaEntity: String "
            + "{ AppIntents._assistantSchemaIdentifier(entity: \(schema)) }"
        return try schemaExtension(
            of: type, wanted: ["AppEntity", "AssistantSchemaEntity"], protocols: protocols, members: [member]
        ).map { [$0] } ?? []
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        NoMemberAttributes.attributes()
    }
}

/// `@AssistantEnum(schema:)`.
public struct AssistantEnumMacros: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let schema = SchemaAttribute(node).schema else { return [] }
        let member = "\(accessModifier(of: declaration))nonisolated static var __assistantSchemaEnum: String "
            + "{ AppIntents._assistantSchemaIdentifier(enum: \(schema)) }"
        return try schemaExtension(
            of: type, wanted: ["AssistantSchemaEnum"], protocols: protocols, members: [member]
        ).map { [$0] } ?? []
    }
}
