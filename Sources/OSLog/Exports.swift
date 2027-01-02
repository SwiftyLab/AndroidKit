// `import OSLog` brings Foundation along, as on iOS. FoundationNetworking doesn't come: `os` re-exports this
// module, and packages that check `canImport(os)` (swift-syntax, swift-java) shouldn't have to link it.
@_exported import Foundation
