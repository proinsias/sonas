import CoreLocation
import Foundation
@testable import Sonas
import Testing

// MARK: - AQIContractTests (T047)

/// Serves one reply to Open-Meteo's air-quality host and records the request. Its state is static, so the
/// suite that uses it is `.serialized`.
final class AQIURLProtocolStub: URLProtocol {
    nonisolated(unsafe) static var responseJSON: String = ""
    nonisolated(unsafe) static var statusCode: Int = 200
    nonisolated(unsafe) static var lastRequest: URLRequest?

    override static func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "air-quality-api.open-meteo.com"
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.lastRequest = request
        guard let url = request.url,
              let response = HTTPURLResponse(
                  url: url, statusCode: Self.statusCode,
                  httpVersion: nil, headerFields: nil,
              )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.responseJSON.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// The Open-Meteo AQI call in `WeatherService`, through the stub network. WeatherKit itself needs an
/// entitlement, so the AQI part is called on its own; it is what makes a failure here non-fatal to the weather.
@MainActor
@Suite("AQI Contract Tests", .serialized)
struct AQIContractTests {
    private let dublin = CLLocationCoordinate2D(latitude: 53.35, longitude: -6.26)

    init() {
        AQIURLProtocolStub.statusCode = 200
        AQIURLProtocolStub.responseJSON = ""
        AQIURLProtocolStub.lastRequest = nil
    }

    private func makeService() -> WeatherService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AQIURLProtocolStub.self]
        return WeatherService(session: URLSession(configuration: config))
    }

    @Test
    func `given AQI stub returns us_aqi 42 when the AQI is fetched then it is 42`() async {
        AQIURLProtocolStub.responseJSON = #"{"current":{"us_aqi":42}}"#

        let aqi = await makeService().fetchAQI(coordinate: dublin)

        #expect(aqi == 42)
    }

    @Test
    func `given AQI stub returns HTTP 500 when the AQI is fetched then it is nil and nothing throws`() async {
        AQIURLProtocolStub.statusCode = 500
        AQIURLProtocolStub.responseJSON = #"{"current":{"us_aqi":42}}"#

        let aqi = await makeService().fetchAQI(coordinate: dublin)

        #expect(aqi == nil)
    }

    @Test
    func `given AQI stub returns a null us_aqi when the AQI is fetched then it is nil`() async {
        AQIURLProtocolStub.responseJSON = #"{"current":{"us_aqi":null}}"#

        let aqi = await makeService().fetchAQI(coordinate: dublin)

        #expect(aqi == nil)
    }

    @Test
    func `given AQI stub returns a body that is not JSON when the AQI is fetched then it is nil`() async {
        AQIURLProtocolStub.responseJSON = "not json"

        let aqi = await makeService().fetchAQI(coordinate: dublin)

        #expect(aqi == nil)
    }

    @Test
    func `given a coordinate when the AQI is fetched then the request asks for the US AQI there`() async throws {
        AQIURLProtocolStub.responseJSON = #"{"current":{"us_aqi":42}}"#

        _ = await makeService().fetchAQI(coordinate: dublin)

        let request = try #require(AQIURLProtocolStub.lastRequest)
        let url = try #require(request.url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let query = Dictionary(items.map { ($0.name, $0.value ?? "") }) { first, _ in first }
        #expect(query["current"] == "us_aqi")
        #expect(query["latitude"].flatMap(Double.init) == dublin.latitude)
        #expect(query["longitude"].flatMap(Double.init) == dublin.longitude)
        // The weather waits for this call, so it must give up well before URLSession's default 60 s.
        #expect(request.timeoutInterval == WeatherService.aqiTimeout)
    }
}
