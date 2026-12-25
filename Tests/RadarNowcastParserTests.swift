import XCTest

final class RadarNowcastParserTests: XCTestCase {
    func testParsesAndSortsTimeseriesWithRadarCoverage() throws {
        let data = Data("""
        {
          "properties": {
            "meta": { "radar_coverage": "ok" },
            "timeseries": [
              {
                "time": "2026-11-24T07:10:00Z",
                "data": {
                  "instant": { "details": { "precipitation_rate": 0.8 } },
                  "next_1_hours": { "details": { "precipitation_amount": 0.4 } }
                }
              },
              {
                "time": "2026-11-24T07:05:00Z",
                "data": {
                  "instant": { "details": { "precipitation_rate": 0.2 } },
                  "next_1_hours": { "details": { "precipitation_amount": 0.1 } }
                }
              }
            ]
          }
        }
        """.utf8)

        let result = try RadarNowcastParser.parse(data)

        XCTAssertEqual(result.coverage, .ok)
        XCTAssertEqual(result.points.count, 2)
        XCTAssertEqual(result.points[0].time, ISO8601DateFormatter().date(from: "2026-11-24T07:05:00Z"))
        XCTAssertEqual(result.points[0].precipitationRate, 0.2)
        XCTAssertEqual(result.points[1].amountNextHour, 0.4)
    }

    func testMissingOrNonNumericMeasurementsRemainUnknown() throws {
        let data = Data("""
        {
          "properties": {
            "meta": { "radar_coverage": "no coverage" },
            "timeseries": [{
              "time": "2026-11-24T07:05:00Z",
              "data": {
                "instant": { "details": { "precipitation_rate": "not-a-number" } },
                "next_1_hours": { "details": {} }
              }
            }]
          }
        }
        """.utf8)

        let result = try RadarNowcastParser.parse(data)

        XCTAssertEqual(result.coverage, .noCoverage)
        XCTAssertNil(result.points.first?.precipitationRate)
        XCTAssertNil(result.points.first?.amountNextHour)
    }

    func testNegativeMeasurementsAreClampedToZero() throws {
        let data = Data("""
        {
          "properties": {
            "timeseries": [{
              "time": "2026-11-24T07:05:00Z",
              "data": {
                "instant": { "details": { "precipitation_rate": -0.4 } },
                "next_1_hours": { "details": { "precipitation_amount": -1.2 } }
              }
            }]
          }
        }
        """.utf8)

        let result = try RadarNowcastParser.parse(data)

        XCTAssertEqual(result.coverage, .unknown)
        XCTAssertEqual(result.points.first?.precipitationRate, 0)
        XCTAssertEqual(result.points.first?.amountNextHour, 0)
    }

    func testPrecipitationStatusIsUnknownWhenEveryMeasurementIsMissing() throws {
        let data = Data("""
        {
          "properties": {
            "meta": { "radar_coverage": "ok" },
            "timeseries": [{
              "time": "2026-11-24T07:05:00Z",
              "data": {
                "instant": { "details": {} },
                "next_1_hours": { "details": {} }
              }
            }]
          }
        }
        """.utf8)

        let result = try RadarNowcastParser.parse(data)
        XCTAssertEqual(result.precipitationStatus, .unknown)
    }

    func testPrecipitationStatusDistinguishesRainFromDryForecast() throws {
        func result(rate: Double) throws -> RadarNowcastResult {
            let data = Data("""
            {
              "properties": {
                "meta": { "radar_coverage": "ok" },
                "timeseries": [{
                  "time": "2026-11-24T07:05:00Z",
                  "data": {
                    "instant": { "details": { "precipitation_rate": \(rate) } }
                  }
                }]
              }
            }
            """.utf8)
            return try RadarNowcastParser.parse(data)
        }

        XCTAssertEqual(try result(rate: 0.0).precipitationStatus, .noPrecipitation)
        XCTAssertEqual(try result(rate: 0.2).precipitationStatus, .precipitation)
    }

    func testRepresentativePointsCoverTheEntireTwoHourForecast() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let points = (0..<24).map { index in
            NowcastPoint(
                time: start.addingTimeInterval(Double(index * 5 * 60)),
                precipitationRate: Double(index),
                amountNextHour: nil
            )
        }

        let sampled = RadarNowcastParser.representativePoints(from: points)

        XCTAssertEqual(sampled.count, 6)
        XCTAssertEqual(sampled.first, points.first)
        XCTAssertEqual(sampled.last, points.last)
        XCTAssertGreaterThan(sampled[1].time, sampled[0].time.addingTimeInterval(5 * 60))
        XCTAssertEqual(sampled.map(\.precipitationRate), [0.0, 5.0, 9.0, 14.0, 18.0, 23.0])
    }

    func testRepresentativePointsHandleSmallAndEmptySeries() {
        let point = NowcastPoint(time: Date(), precipitationRate: 0.4, amountNextHour: nil)

        XCTAssertEqual(RadarNowcastParser.representativePoints(from: []), [])
        XCTAssertEqual(RadarNowcastParser.representativePoints(from: [point]), [point])
        XCTAssertEqual(RadarNowcastParser.representativePoints(from: [point], maximumCount: 0), [])
        XCTAssertEqual(RadarNowcastParser.representativePoints(from: [point], maximumCount: 1), [point])
    }

    func testCoordinateParametersUseFourDecimalPlacesAndPOSIXDecimalSeparator() {
        XCTAssertEqual(
            RadarNowcastParser.coordinateParameter(61.734567, validRange: -90...90),
            "61.7346"
        )
        XCTAssertEqual(
            RadarNowcastParser.coordinateParameter(-17.123456, validRange: -180...180),
            "-17.1235"
        )
    }

    func testCoordinateParametersRejectInvalidValues() {
        XCTAssertNil(RadarNowcastParser.coordinateParameter(.nan, validRange: -90...90))
        XCTAssertNil(RadarNowcastParser.coordinateParameter(.infinity, validRange: -180...180))
        XCTAssertNil(RadarNowcastParser.coordinateParameter(91, validRange: -90...90))
        XCTAssertNil(RadarNowcastParser.coordinateParameter(-181, validRange: -180...180))
    }

    func testMalformedDocumentThrows() {
        XCTAssertThrowsError(try RadarNowcastParser.parse(Data("{}".utf8)))
    }
}
