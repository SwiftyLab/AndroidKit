#if EMULATOR_COVERAGE
import Foundation

// Android force-stops the process without running LLVM's exit handler. Save the counters while the activity is live.
@_silgen_name("__llvm_profile_get_size_for_buffer")
private func profileSize() -> UInt64
@_silgen_name("__llvm_profile_write_buffer")
private func writeProfile(_ buffer: UnsafeMutablePointer<CChar>) -> Int32

func saveAppCoverage() throws {
    var data = Data(count: Int(profileSize()))
    let status = data.withUnsafeMutableBytes { bytes in
        writeProfile(bytes.bindMemory(to: CChar.self).baseAddress!)
    }
    guard status == 0 else { throw CheckFailure(module: "LLVM profile") }
    try data.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("activity.profraw"), options: .atomic)
    report("coverage saved")
}
#endif
