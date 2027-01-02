import Foundation
import IBCodegenCore

// Any bytes as a storyboard or xib: the reader refuses what isn't a document, and what it reads, the generator turns
// into Swift, without crashing either way.
@_cdecl("LLVMFuzzerTestOneInput")
public func fuzz(_ bytes: UnsafeRawPointer, _ count: Int) -> CInt {
    let data = Data(bytes: bytes, count: count)
    for path in ["Fuzz.storyboard", "Fuzz.xib"] {
        guard let document = try? IBDocument(data: data, path: path) else { continue }
        _ = Generator.generate([document], options: GeneratorOptions())
    }
    return 0
}
