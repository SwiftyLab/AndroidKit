import Foundation

/// A parsed .xib or .storyboard file.
public final class IBDocument {
    public enum Kind { case xib, storyboard }

    public let kind: Kind
    /// The name apps load it by: the file name without its extension.
    public let name: String
    public let path: String
    public let root: IBNode
    /// Whether the file is in a `Base.lproj` folder, so its strings are looked up in `<name>.strings` tables.
    public let isLocalized: Bool

    /// Every element with an `id`, by id.
    private(set) var objectsByID: [String: IBNode] = [:]
    /// Colors from the asset catalog the document names, with the values Interface Builder saved for them.
    private(set) var namedColors: [String: IBNode] = [:]
    /// Images the document names: whether each is an SF Symbol.
    private(set) var systemImages = Set<String>()

    public convenience init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url)
        try self.init(data: data, path: url.path)
    }

    public init(data: Data, path: String) throws {
        root = try XMLTreeReader.read(data)
        self.path = path
        let file = (path as NSString).lastPathComponent
        name = (file as NSString).deletingPathExtension
        kind = file.hasSuffix(".storyboard") || root.attributes["type"]?.contains("Storyboard") == true ? .storyboard : .xib
        isLocalized = (path as NSString).deletingLastPathComponent.hasSuffix("Base.lproj")
        for node in root.subtree {
            if let id = node.attributes["id"] { objectsByID[id] = node }
        }
        if let resources = root.child(named: "resources") {
            resources.handled = true
            for r in resources.children {
                r.handled = true
                r.consumed.formUnion(r.attributes.keys)
                switch r.name {
                case "namedColor":
                    if let n = r.attributes["name"] { namedColors[n] = r.child(named: "color") }
                    for c in r.descendants { c.handled = true; c.consumed.formUnion(c.attributes.keys) }
                case "image", "systemImage":
                    if r.attributes["catalog"] == "system" || r.name == "systemImage", let n = r.attributes["name"] { systemImages.insert(n) }
                    for c in r.descendants { c.handled = true; c.consumed.formUnion(c.attributes.keys) }
                default:
                    for c in r.descendants { c.handled = true; c.consumed.formUnion(c.attributes.keys) }
                }
            }
        }
    }

    func object(_ id: String) -> IBNode? { objectsByID[id] }

    /// The top-level `objects` of a xib.
    var objects: IBNode? { root.child(named: "objects") }
    /// A storyboard's scenes.
    var scenes: [IBNode] { root.child(named: "scenes")?.children(named: "scene") ?? [] }

    /// Every element, for the coverage report.
    var allNodes: [IBNode] { root.subtree }
}
