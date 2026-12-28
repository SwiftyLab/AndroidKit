import OSLog

private let logger = Logger(subsystem: "EmulatorTests", category: "suite")

func report(_ message: String) {
    logger.info("\(message, privacy: .public)")
}

struct CheckFailure: Error {
    let module: String
}

func check(_ module: String, _ passed: Bool) throws {
    guard passed else { throw CheckFailure(module: module) }
    report("PASS \(module)")
}
