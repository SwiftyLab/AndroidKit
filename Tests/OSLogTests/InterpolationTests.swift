// OSLogMessage: rendering of each interpolated type, privacy and masks, formats, alignment, and that
// values are evaluated only when written.

import Testing
@_spi(Testing) import OSLog

private let log = Logger(subsystem: "org.example.tests", category: "")

private struct SampleError: Error {
    let code: Int
}

private struct DescribedError: Error, CustomStringConvertible {
    var description: String { "described failure" }
}

private enum Mode: String, CustomStringConvertible {
    case fast, slow
    var description: String { rawValue }
}

private enum PlainEnum { case first }

private struct Point { let x: Int, y: Int }

private final class Counter {
    var reads = 0
    var value: String {
        reads += 1
        return "counted"
    }

    func logValue() {
        log.debug("value \(self.value, privacy: .public)")
    }
}

extension OSLogTests {
    @Suite struct InterpolationTests {
        @Test func plainLiteral() {
            #expect(capturedMessage { log.info("just text") } == "just text")
        }

        @Test func stringsAreHiddenByDefaultAndNumbersShown() {
            let name = "Ada"
            let count = 3
            let message = capturedMessage { log.info("\(name) has \(count) items, \(2.5) km, \(true)") }
            #expect(message == "<private> has 3 items, 2.500000 km, true")
        }

        @Test func revealingShowsPrivateValues() {
            let name = "Ada"
            let message = capturedMessage(revealing: true) {
                log.info("\(name) \(name, privacy: .private) \(name, privacy: .sensitive) \(name, privacy: .private(mask: .hash))")
            }
            #expect(message == "Ada Ada Ada Ada")
        }

        @Test func explicitPrivacy() {
            let name = "Ada"
            let id = 42
            let message = capturedMessage {
                log.notice("\(name, privacy: .public) \(id, privacy: .private) \(name, privacy: .sensitive) \(id, privacy: .auto) \(name, privacy: .auto)")
            }
            #expect(message == "Ada <private> <private> 42 <private>")
        }

        @Test func hashMaskIsStableAndDistinguishesValues() {
            let first = capturedMessage { log.info("\("alpha", privacy: .private(mask: .hash))") }
            let again = capturedMessage { log.info("\("alpha", privacy: .private(mask: .hash))") }
            let other = capturedMessage { log.info("\("beta", privacy: .sensitive(mask: .hash))") }
            #expect(first == again)
            #expect(first != other)
            #expect(first?.hasPrefix("<mask.hash: '") == true)
            #expect(first?.hasSuffix("'>") == true)
            // FNV-1a 64 of the empty string, in base64.
            #expect(capturedMessage { log.info("\("", privacy: .private(mask: .hash))") } == "<mask.hash: 'y/Kc5IQiIyU='>")
        }

        @Test func autoWithHashMaskHidesStringsOnly() {
            let message = capturedMessage { log.info("\("x", privacy: .auto(mask: .hash)) \(7, privacy: .auto(mask: .hash))") }
            #expect(message?.hasPrefix("<mask.hash: '") == true)
            #expect(message?.hasSuffix(" 7") == true)
        }

        @Test func errorsTypesEnumsAndOtherValues() {
            let error: any Error = SampleError(code: 7)
            let described = DescribedError()
            let optional: String? = nil
            let message = capturedMessage {
                log.error(
                    "\(error, privacy: .public) | \(described, privacy: .public) | \(SampleError(code: 1), privacy: .public) | \(Point.self, privacy: .public) | \(Mode.fast, privacy: .public) | \(PlainEnum.first, privacy: .public) | \(Point(x: 1, y: 2), privacy: .public) | \(optional, privacy: .public) | \(optional ?? "none", privacy: .public)"
                )
            }
            #expect(message == "SampleError(code: 7) | described failure | SampleError(code: 1) | Point | fast | first | Point(x: 1, y: 2) | nil | none")
        }

        @Test func dynamicValuesAreHiddenByDefault() {
            let error: any Error = SampleError(code: 7)
            let message = capturedMessage { log.error("\(error) \(Mode.slow) \(Point.self)") }
            #expect(message == "<private> <private> <private>")
        }

        @Test func integerFormats() {
            let message = capturedMessage {
                log.info(
                    "\(255, format: .hex) \(255, format: .hex(includePrefix: true, uppercase: true)) \(8, format: .octal) \(8, format: .octal(includePrefix: true)) \(5, format: .decimal(minDigits: 3)) \(5, format: .decimal(explicitPositiveSign: true)) \(-5, format: .decimal(explicitPositiveSign: true, minDigits: 2)) \(UInt8(200)) \(Int64.min)"
                )
            }
            #expect(message == "ff 0XFF 10 010 005 +5 -05 200 -9223372036854775808")
        }

        @Test func floatFormats() {
            let value = 3.14159
            let message = capturedMessage {
                log.info(
                    "\(value) \(value, format: .fixed(precision: 2)) \(value, format: .exponential(precision: 1)) \(value, format: .hybrid) \(1.5, format: .hex) \(value, format: .fixed(precision: 1, explicitPositiveSign: true)) \(Float(0.25))"
                )
            }
            #expect(message == "3.141590 3.14 3.1e+00 3.14159 0x1.8p+0 +3.1 0.250000")
        }

        @Test func booleanFormats() {
            let message = capturedMessage { log.info("\(true) \(false, format: .answer) \(true, format: .answer)") }
            #expect(message == "true NO YES")
        }

        @Test func alignment() {
            let message = capturedMessage {
                log.info("[\("ab", align: .right(columns: 5), privacy: .public)][\(7, align: .left(columns: 3))][\("toolong", align: .left(columns: 2), privacy: .public)]")
            }
            #expect(message == "[   ab][7  ][toolong]")
        }

        @Test func valuesAreEvaluatedOnlyWhenWritten() {
            let counter = Counter()
            let records = captured(minimumType: .info) { counter.logValue() }
            #expect(records.isEmpty)
            #expect(counter.reads == 0)
            let written = captured { counter.logValue() }
            #expect(written.first?.message == "value counted")
            #expect(counter.reads == 1)
        }

        @Test func hiddenValuesAreStillEvaluatedOnce() {
            let counter = Counter()
            _ = captured { log.debug("\(counter.value)") }
            #expect(counter.reads == 1)
        }

        @Test func multilineAndPercentLiteralsPassThrough() {
            let message = capturedMessage {
                log.info("""
                    100% done
                    line \(2)
                    """)
            }
            #expect(message == "100% done\nline 2")
        }

        @Test func integersOfOtherFixedWidthTypesAreShown() {
            // Regression: the `CustomStringConvertible` overload used to win for these and hide them.
            if #available(macOS 15.0, iOS 18.0, *) {
                let wide: Int128 = 7
                let unsignedWide: UInt128 = 8
                #expect(capturedMessage { log.info("v=\(wide) u=\(unsignedWide)") } == "v=7 u=8")
            }
            #expect(capturedMessage { log.info("\(5) \(UInt16(6))") } == "5 6")
        }

        @Test func optionalErrors() {
            let some: (any Error)? = SampleError(code: 3)
            let none: (any Error)? = nil
            let typed: SampleError? = SampleError(code: 4)
            let message = capturedMessage { log.error("\(some, privacy: .public) \(none, privacy: .public) \(typed, privacy: .public) \(some)") }
            #expect(message == "SampleError(code: 3) (null) SampleError(code: 4) <private>")
        }

        @Test func attributesAreAcceptedAndIgnored() {
            let message = capturedMessage {
                log.info("\("a", privacy: .public, attributes: "x") \(1, attributes: "y") \(true, attributes: "z") \(2.0, format: .fixed(precision: 1), attributes: "w")")
            }
            #expect(message == "a 1 true 2.0")
        }

        @Test func int32ExtendedFormats() {
            let address = Int32(bitPattern: UInt32(littleEndian: 0x0100_A8C0)) // 192.168.0.1 in memory order
            let message = capturedMessage {
                log.info("\(address, format: .ipv4Address) \(Int32(0o40755), format: .darwinMode) \(Int32(0o104644), format: .darwinMode) \(Int32(0), format: .secondsSince1970) \(Int32(999), format: .byteCount) \(Int32(1500), format: .byteCount) \(Int32(2048), format: .byteCountIEC) \(Int32(1_500_000), format: .bitrate) \(Int32(1), format: .truth) \(Int32(0), format: .answer)")
            }
            #expect(message == "192.168.0.1 drwxr-xr-x -rwSr--r-- 1970-01-01 00:00:00+0000 999 bytes 1.5 KB 2.0 KiB 1.5 Mbps true NO")
            let errno = capturedMessage { log.info("\(Int32(2), format: .darwinErrno)") }
            #expect(errno?.hasPrefix("[2: ") == true)
        }

        @Test func intExtendedFormats() {
            let message = capturedMessage { log.info("\(3_000_000_000, format: .byteCount) \(1024, format: .bitrateIEC) \(86_400, format: .secondsSince1970)") }
            #expect(message == "3.0 GB 1.0 Kibps 1970-01-02 00:00:00+0000")
        }

        @Test func bytesAndPointers() {
            let uuid: [UInt8] = [0xE6, 0x21, 0xE1, 0xF8, 0xC3, 0x6C, 0x49, 0x5A, 0x93, 0xFC, 0x0C, 0x24, 0x7A, 0x3E, 0x6E, 0x5F]
            let ipv6: [UInt8] = [0xfe, 0x80] + Array(repeating: 0, count: 13) + [1]
            let short: [UInt8] = [0x0a, 0x1b, 0x2c]
            let message = uuid.withUnsafeBytes { uuidBytes in
                ipv6.withUnsafeBytes { ipv6Bytes in
                    short.withUnsafeBytes { shortBytes in
                        capturedMessage {
                            log.info("\(uuidBytes, format: .uuid, privacy: .public) \(ipv6Bytes, format: .ipv6Address, privacy: .public) \(shortBytes, privacy: .public) \(shortBytes.baseAddress!, bytes: 2, privacy: .public) \(shortBytes, format: .uuid, privacy: .public) \(shortBytes)")
                        }
                    }
                }
            }
            #expect(message == "E621E1F8-C36C-495A-93FC-0C247A3E6E5F fe80:0000:0000:0000:0000:0000:0000:0001 0a1b2c 0a1b 0a1b2c <private>")
        }
    }
}
