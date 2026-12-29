@testable import Sonas
import Testing

// MARK: - MoonPhaseWrapTests

/// The new moon spans the end and the start of the cycle. The old bucketing sent everything from 0.8125 to 1 to
/// the waning crescent, so the last sixteenth of the cycle, which is the new moon, was named wrongly.
@Suite("MoonPhase from a fraction of the cycle")
struct MoonPhaseWrapTests {
    @Test(arguments: [
        (0.9375, MoonPhase.newMoon),
        (0.95, MoonPhase.newMoon),
        (0.999, MoonPhase.newMoon),
        (1.0, MoonPhase.newMoon),
        (0.9374, MoonPhase.waningCrescent),
        (0.8125, MoonPhase.waningCrescent)
    ])
    func `given a fraction near the end of the cycle when init then the new moon wraps round`(
        fraction: Double, expected: MoonPhase
    ) {
        #expect(MoonPhase(fraction: fraction) == expected)
    }

    @Test(arguments: [
        (1.25, MoonPhase.firstQuarter),
        (-0.5, MoonPhase.fullMoon),
        (Double.nan, MoonPhase.newMoon),
        (Double.infinity, MoonPhase.newMoon)
    ])
    func `given a fraction outside the cycle when init then it wraps or falls back to the new moon`(
        fraction: Double, expected: MoonPhase
    ) {
        #expect(MoonPhase(fraction: fraction) == expected)
    }
}
