import CoreLocation
@testable import Sonas
import Testing

// MARK: - WeatherServiceTests (T051)

@MainActor
@Suite("Weather Service Unit Tests")
struct WeatherServiceTests {
    // MARK: - T051.1: MoonPhase from WeatherKit fraction value

    @Test
    func `given fraction 0 0 when moon phase initialised then returns new moon`() {
        let phase = MoonPhase(fraction: 0.0)
        #expect(phase == .newMoon)
    }

    @Test
    func `given fraction 0 49 when moon phase initialised then returns full moon`() {
        let phase = MoonPhase(fraction: 0.49)
        #expect(phase == .fullMoon)
    }

    @Test
    func `given fraction 0 95 when moon phase initialised then returns new moon`() {
        // 0.95 is inside the new moon's eighth, which runs from 0.9375 round to 0.0625.
        let phase = MoonPhase(fraction: 0.95)
        #expect(phase == .newMoon)
    }

    // MARK: - T051.2: the mock carries an AQI (the real AQI call is tested in AQIContractTests)

    @Test
    func `given WeatherServiceMock when fetchWeather_called_then_airQualityIndex_is_non_nil_from_fixture`(
    ) async throws {
        // WeatherServiceMock fixture has airQualityIndex = 42
        let service = WeatherServiceMock()
        let (snapshot, _) = try await service.fetchWeather(
            for: CLLocationCoordinate2D(latitude: 53.3, longitude: -6.2),
        )
        #expect(snapshot.airQualityIndex == 42)
    }

    // MARK: - T051.3: WeatherServiceError.locationNotConfigured when coordinate is nil

    @Test
    func `given invalid coordinate when fetchWeather_called_then_throws_locationNotConfigured`() async throws {
        let service = WeatherService()
        let invalidCoord = CLLocationCoordinate2D(latitude: 999, longitude: 999)
        let error = await #expect(throws: WeatherServiceError.self) {
            _ = try await service.fetchWeather(for: invalidCoord)
        }

        // Any WeatherServiceError used to pass, `.weatherKitUnavailable` included.
        guard case .locationNotConfigured? = error else {
            Issue.record("Expected locationNotConfigured, got \(String(describing: error))")
            return
        }
    }

    // MARK: - T051.4: AQICategory mapping

    @Test
    func `given us aqi 42 when AQI category initialised then returns good`() {
        #expect(AQICategory(usAQI: 42) == .good)
    }

    @Test
    func `given us aqi 160 when AQI category initialised then returns unhealthy`() {
        #expect(AQICategory(usAQI: 160) == .unhealthy)
    }
}

// MARK: - Forecast day ids

@Suite("Weather forecast day ids")
struct WeatherForecastDayIDTests {
    private func calendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: identifier))
        return calendar
    }

    /// Ireland in summer is UTC+1: the day starts at 23:00 UTC the evening before, which GMT formatting
    /// wrote as the previous date.
    @Test
    func `given Dublin in July when a forecast day id is made then it is the local date`() throws {
        let noonUTC = try #require(ISO8601DateFormatter().date(from: "2027-07-10T12:00:00Z"))
        let cal = try calendar("Europe/Dublin")

        #expect(WeatherService.dayID(for: noonUTC, calendar: cal) == "2027-07-10")
    }

    @Test
    func `given Auckland when a forecast day id is made late in the UTC day then it is the local date`() throws {
        let eveningUTC = try #require(ISO8601DateFormatter().date(from: "2027-07-10T20:00:00Z"))
        let cal = try calendar("Pacific/Auckland")

        #expect(WeatherService.dayID(for: eveningUTC, calendar: cal) == "2027-07-11")
    }

    @Test
    func `given New York when a forecast day id is made then it is the local date`() throws {
        let morningUTC = try #require(ISO8601DateFormatter().date(from: "2027-01-10T03:00:00Z"))
        let cal = try calendar("America/New_York")

        #expect(WeatherService.dayID(for: morningUTC, calendar: cal) == "2027-01-09")
    }
}
