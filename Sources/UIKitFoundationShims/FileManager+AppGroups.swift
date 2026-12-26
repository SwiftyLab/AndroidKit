import Foundation

// App group containers, which swift-corelibs-foundation lacks. On iOS an app group is a folder that an app and its
// extensions share. An Android app has no extensions, so each group is a folder of the app's own, under its files
// folder (Foundation's home directory there), laid out as macOS lays group containers out:
// `~/Library/Group Containers/<identifier>`.

extension FileManager {
    /// The folder for the app group `groupIdentifier`, created if it doesn't exist yet, as iOS creates it the first
    /// time.
    ///
    /// iOS returns `nil` when the app isn't entitled to the group. Android has no entitlements, so this returns `nil`
    /// only for an empty identifier, one that isn't a single path component, or a folder it can't create.
    public func containerURL(forSecurityApplicationGroupIdentifier groupIdentifier: String) -> URL? {
        guard !groupIdentifier.isEmpty, groupIdentifier != ".", groupIdentifier != "..",
            !groupIdentifier.contains("/"), !groupIdentifier.contains("\0")
        else { return nil }
        let url = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Group Containers", isDirectory: true)
            .appendingPathComponent(groupIdentifier, isDirectory: true)
        do {
            try createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        return url
    }
}
