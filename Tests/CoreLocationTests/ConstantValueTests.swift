// Constants keep iOS's values, which apps may compare against what they're given.

import CoreLocation
import Testing

@Suite struct CoreLocationConstantValueTests {
    @Test func accuraciesHaveIOSValues() {
        #expect(kCLLocationAccuracyReduced == 6_380_000)
        #expect(kCLLocationAccuracyThreeKilometers == 3000)
        #expect(kCLErrorUserInfoAlternateRegionKey == "kCLErrorUserInfoAlternateRegionKey")
    }
}
