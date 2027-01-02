import Foundation

/// What a module's Swift files import and use, as far as the Android build setup needs to know.
public struct SourceScan: Equatable {
    /// Imported modules, with the number of files that import each.
    public var imports: [String: Int] = [:]
    /// The API uses that decide the Android libraries (see `Usage`), with the number of files for each.
    public var usage: [Usage: Int] = [:]
    public var swiftFiles = 0
    /// `.storyboard` and `.xib` files.
    public var interfaceBuilderDocuments = 0
    /// Swift files under the module's folders that the Xcode target doesn't build, relative to the repository.
    public var otherSwiftFiles: [String] = []

    public enum Usage: String, CaseIterable, Comparable, Sendable {
        case reviewRequest = "review requests"
        case purchases = "in-app purchases"
        case applePay = "Apple Pay"
        case identityDocuments = "identity documents"
        case deviceCheck = "DeviceCheck"
        case ageRange = "age ranges"
        case remoteNotifications = "remote notifications"
        case haptics = "haptics"

        public static func < (a: Usage, b: Usage) -> Bool { a.rawValue < b.rawValue }

        var pattern: NSRegularExpression {
            let source: String
            switch self {
            case .reviewRequest: source = #"\brequestReview\b|SKStoreReviewController"#
            case .purchases: source = #"\bProduct\.products\b|\.purchase\(|\bTransaction\.(updates|currentEntitlements|unfinished|all)\b|SKPaymentQueue|SKProductsRequest"#
            case .applePay: source = #"\bPKPayment(Request|AuthorizationController|AuthorizationViewController|Button)\b"#
            case .identityDocuments: source = #"\bPKIdentity(Authorization|Request|Button|Document)"#
            case .deviceCheck: source = #"\bDCDevice\b|\bDCAppAttestService\b"#
            case .ageRange: source = #"\bAgeRangeService\b|requestAgeRange"#
            case .remoteNotifications: source = #"registerForRemoteNotifications|didRegisterForRemoteNotificationsWithDeviceToken"#
            case .haptics: source = #"UI(Impact|Notification|Selection)FeedbackGenerator"#
            }
            return try! NSRegularExpression(pattern: source)
        }
    }

    static let importPattern = try! NSRegularExpression(
        pattern: #"^[ \t]*(?:@[A-Za-z_]+(?:\([^)]*\))?[ \t]+)*import[ \t]+(?:(?:typealias|struct|class|enum|protocol|let|var|func)[ \t]+)?([A-Za-z_][A-Za-z0-9_]*)"#,
        options: [.anchorsMatchLines])

    /// Scans the Swift files under `folders` (relative to `repository`). `targetFiles`, when the Xcode target lists its
    /// files, are the ones it builds: others found in the folders are reported, not scanned.
    public static func scan(folders: [String], repository: String, targetFiles: [String]?) -> SourceScan {
        var scan = SourceScan()
        let built = targetFiles.map(Set.init)
        let fm = FileManager.default
        for folder in folders {
            let root = (repository as NSString).appendingPathComponent(folder)
            guard let walker = fm.enumerator(atPath: root) else { continue }
            while let item = walker.nextObject() as? String {
                let name = (item as NSString).lastPathComponent
                let ext = (name as NSString).pathExtension
                if ["xcodeproj", "xcworkspace", "build", "xcassets", "framework", "xcframework"].contains(ext)
                    || name == ".build" || name.hasPrefix(".") {
                    walker.skipDescendants()
                    continue
                }
                if ext == "storyboard" || ext == "xib" { scan.interfaceBuilderDocuments += 1; continue }
                guard ext == "swift" else { continue }
                let relative = folder.isEmpty ? item : folder + "/" + item
                if let built, !built.contains(relative) { scan.otherSwiftFiles.append(relative); continue }
                guard let text = try? String(contentsOfFile: root + "/" + item, encoding: .utf8) else { continue }
                scan.add(text)
            }
        }
        scan.otherSwiftFiles.sort()
        return scan
    }

    mutating func add(_ text: String) {
        swiftFiles += 1
        let range = NSRange(text.startIndex..., in: text)
        var seen: Set<String> = []
        for match in Self.importPattern.matches(in: text, range: range) {
            guard let r = Range(match.range(at: 1), in: text) else { continue }
            let module = String(text[r])
            if seen.insert(module).inserted { imports[module, default: 0] += 1 }
        }
        for use in Usage.allCases where use.pattern.firstMatch(in: text, range: range) != nil {
            usage[use, default: 0] += 1
        }
    }
}
