import Testing
@_spi(Testing) import OSLog

extension OSLogTests {
    @Suite struct FormattingAdditionalServiceTests {
        @Test func emptyPrecisionAndMistypedFlagsDoNotConsumeFollowingFields() {
            let text = capturedMessage {
                os_log("units=%.f enabled=%{public,bool}d code=%d", 2.25, "unknown", 19)
            }
            #expect(text == "units=2 enabled=false code=19")
        }
    }
}
