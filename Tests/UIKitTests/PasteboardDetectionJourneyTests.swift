import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PasteboardDetectionJourneyTests {
        @Test func localBoardKeepsTypedValuesAndSelectedData() throws {
            let board = UIPasteboard.withUniqueName()
            board.setPersistent(false)
            #expect(!board.isPersistent)
            let url = try #require(URL(string: "https://example.org/search"))
            board.urls = [url]
            #expect(board.url == url && UIPasteboard.typeListURL.count == 1)
            #expect(UIPasteboard.typeListColor != UIPasteboard.typeListURL)
            let type = "example.payload"
            let bytes = Data([1, 2, 3])
            board.setValue(bytes, forPasteboardType: type)
            board.addItems([[type: Data([4])]])
            #expect(board.value(forPasteboardType: type) as? Data == bytes)
            #expect(board.data(forPasteboardType: type, inItemSet: IndexSet(integer: 1)) == [Data([4])])
            board.setObjects(["first"])
            #expect(board.string == "first")
            board.setObjects(["second"], localOnly: true, expirationDate: nil)
            #expect(board.string == "second")
        }

        @Test func callbackPatternsAndAsyncValuesSelectTheSameItems() async throws {
            let board = UIPasteboard.withUniqueName()
            let address = "https://example.org/menu"
            board.strings = [address, "blue chairs"]
            let second = IndexSet(integer: 1)
            let patterns: Set<UIPasteboard.DetectionPattern> = [.probableWebURL, .probableWebSearch]
            let paths: Set<PartialKeyPath<UIPasteboard.DetectedValues>> = [\.probableWebURL, \.probableWebSearch]
            let detected = try await board.detectedPatterns(for: paths, inItemSet: second)
            #expect(detected == [[\.probableWebSearch]])
            let values = try await board.detectedValues(for: paths, inItemSet: nil)
            #expect(values.first?.probableWebURL == address && values.last?.probableWebSearch == "blue chairs")
            await withCheckedContinuation { done in
                board.detectPatterns(for: patterns, inItemSet: second) { result in
                    #expect((try? result.get()) == [[.probableWebSearch]])
                    done.resume()
                }
            }
            await withCheckedContinuation { done in
                board.detectValues(for: patterns) { result in
                    #expect((try? result.get()[.probableWebURL] as? String) == address)
                    done.resume()
                }
            }
            await withCheckedContinuation { done in
                board.detectValues(for: patterns, inItemSet: second) { result in
                    #expect((try? result.get().first?[.probableWebSearch] as? String) == "blue chairs")
                    done.resume()
                }
            }
            await withCheckedContinuation { done in
                board.detectPatterns(for: paths) { result in
                    #expect((try? result.get()) == [\.probableWebURL])
                    done.resume()
                }
            }
            await withCheckedContinuation { done in
                board.detectPatterns(for: paths, inItemSet: second) { result in
                    #expect((try? result.get()) == detected)
                    done.resume()
                }
            }
            await withCheckedContinuation { done in
                board.detectValues(for: paths) { result in
                    #expect((try? result.get().probableWebURL) == address)
                    done.resume()
                }
            }
            await withCheckedContinuation { done in
                board.detectValues(for: paths, inItemSet: second) { result in
                    #expect((try? result.get().first?.probableWebSearch) == "blue chairs")
                    done.resume()
                }
            }
        }
    }
}
