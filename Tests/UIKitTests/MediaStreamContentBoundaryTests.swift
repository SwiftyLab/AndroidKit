#if os(Android)
import Android
#else
import Glibc
#endif
import Foundation
import Testing
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite struct MediaStreamContentBoundaryTests {
        private final class Library: MediaServices {
            var onLibraryChange: (() -> Void)?
            func permission(_ permission: MediaPermission) -> MediaPermissionGrant { .granted }
            func requestPermission(_ permission: MediaPermission, completion: @escaping (MediaPermissionGrant) -> Void) -> Bool { false }
            func libraryAssets(images: Bool, videos: Bool) -> [LibraryAsset] { [] }
            func libraryAssets(identifiers: [String]) -> [LibraryAsset] { [] }
            func saveToLibrary(path: String, mimeType: String, isVideo: Bool) -> String? { nil }
            func loadImage(identifier: String, maxWidth: Int, maxHeight: Int, to path: String,
                           completion: @escaping (Bool) -> Void) -> Bool { false }
            func loadImageNow(identifier: String, maxWidth: Int, maxHeight: Int, to path: String) -> Bool { false }
            func makePlayer() -> (any MediaPlayerHandle)? { nil }

            func copyOriginal(identifier: String, to path: String) -> Bool {
                switch identifier {
                case "stream":
                    guard let writer = FileHandle(forWritingAtPath: path) else { return false }
                    defer { try? writer.close() }
                    do { try writer.write(contentsOf: Data("sample".utf8)); return true }
                    catch { return false }
                case "file": return FileManager.default.createFile(atPath: path, contents: Data("sample".utf8))
                default: return false
                }
            }
        }

        @Test func aNonseekableMediaSourceDoesNotPreventTheNextRegularFileBeingTruncated() throws {
            let library = Library()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let file = folder.appendingPathComponent("file")
            // The Android shell cannot create a named FIFO in its test directory.
            // Reopen our own anonymous pipe so the service receives a nonseekable file.
            var descriptors: [Int32] = [-1, -1]
            try #require(pipe(&descriptors) == 0)
            defer { close(descriptors[0]); close(descriptors[1]) }
            let stream = "/proc/self/fd/\(descriptors[0])"
            try #require(library.copyOriginalPrefix(identifier: "stream", maxLength: 3, to: stream))
            let reader = FileHandle(fileDescriptor: descriptors[0], closeOnDealloc: false)
            #expect(throws: (any Error).self) { try reader.seekToEnd() }
            #expect(try reader.read(upToCount: 6) == Data("sample".utf8))
            #expect(library.copyOriginalPrefix(identifier: "file", maxLength: 3, to: file.path))
            #expect(try Data(contentsOf: file) == Data("sam".utf8))
        }
    }
}
