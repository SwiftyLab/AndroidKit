// lint-allow: description: UTType's description is its identifier on iOS.
import Foundation
import Testing
import UniformTypeIdentifiers

@Suite struct UniformTypeJourneyTests {
    @Test func incomingImageAliasesResolveToTheSamePersistedType() throws {
        let file = try #require(UTType(filenameExtension: "JpG", conformingTo: .image))
        let mime = try #require(UTType(mimeType: "IMAGE/JPG", conformingTo: .image))
        let saved = try JSONEncoder().encode([file, mime, UTType.jpeg])
        let restored = try JSONDecoder().decode([UTType].self, from: saved)
        #expect(Set(restored) == [.jpeg])
        #expect(file.tags[.filenameExtension] == ["jpeg", "jpg", "jpe"])
        #expect(file.tags[.mimeType] == ["image/jpeg", "image/jpg"])
        #expect(file.preferredMIMEType == "image/jpeg" && file.preferredFilenameExtension == "jpeg")
        #expect(file.localizedDescription == "JPEG image" && file.version == nil && file.referenceURL == nil)
        #expect(file.isPublic && file.isDeclared && UTType.package.isPublic)
        #expect(file.supertypes == [.image, .data, .item, .content])
        #expect(file.isSubtype(of: .image) && UTType.data.isSupertype(of: file))
        #expect(!file.isSubtype(of: mime) && !file.isSupertype(of: mime))
        #expect(UTType.types(tag: "jpg", tagClass: .filenameExtension, conformingTo: .text).isEmpty)
    }

    @Test func importedTypesReuseTheOriginalDeclarationAndCaseInsensitiveIdentity() throws {
        let id = "org.example.journey-manifest"
        let declared = UTType(exportedAs: id, conformingTo: .json)
        let imported = UTType(importedAs: id.uppercased(), conformingTo: .image)
        let lookup = try #require(UTType(id.uppercased()))
        #expect(Set([declared, imported, lookup]).count == 1)
        #expect(lookup.description == id)
        #expect(imported.isSubtype(of: .text) && !imported.isSubtype(of: .image))
        #expect(!declared.isPublic && declared.isDeclared && declared.tags.isEmpty)
        let generic = UTType(importedAs: "org.example.journey-attachment")
        #expect(generic.supertypes == [.data, .item])
        #expect(UTType("org.example.journey-unregistered") == nil)
    }

    @Test func unrecognizedTagsKeepTheirOriginalParentAfterRepeatedLookup() throws {
        let tag = "application/x-trip+json"
        let dynamic = try #require(UTType(tag: tag, tagClass: .mimeType, conformingTo: nil))
        let repeatLookup = try #require(UTType(mimeType: tag.uppercased(), conformingTo: .image))
        #expect(dynamic == repeatLookup && dynamic.identifier == "dyn.mime.application_x-trip_json")
        #expect(dynamic.isDynamic && !dynamic.isDeclared && !dynamic.isPublic)
        #expect(repeatLookup.isSubtype(of: .data) && !repeatLookup.isSubtype(of: .image))
        #expect(dynamic.tags == [.mimeType: [tag]])
        #expect(UTType.types(tag: tag, tagClass: .mimeType, conformingTo: nil).isEmpty)
        let external = try #require(UTType("dyn.ext.external-journey"))
        #expect(external.isDynamic && external.tags.isEmpty && external.supertypes.isEmpty)
        #expect(UTType(filenameExtension: "") == nil)
    }
}
