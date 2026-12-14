import XCTest
@testable import DarkModeBuddyCore

final class DMBBrightnessCurveTests: XCTestCase {
    func testWorkedExampleTable() {
        let fixtures: [(Double, Double)] = [(80, 0.70), (50, 0.610), (40, 0.567), (25, 0.476), (10, 0.30)]
        for (ambient, expected) in fixtures {
            let actual = DMBBrightnessCurve.targetBrightness(ambient: ambient, threshold: 50,
                                                             normal: 0.70, minimum: 0.30, responseShape: 0)
            XCTAssertEqual(actual, expected, accuracy: 0.015, "ambient=\(ambient)")
        }
    }

    func testBrightnessAnchors() {
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 80, threshold: 50, normal: 0.7, minimum: 0.3, responseShape: 0), 0.7, accuracy: 0.0001)
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 10, threshold: 50, normal: 0.7, minimum: 0.3, responseShape: 0), 0.3, accuracy: 0.0001)
    }

    func testResponseShapeFunctionsAndIntermediateInterpolation() {
        let minimum = 0.17
        let maximum = 0.83
        let endpoints = DMBBrightnessCurve.ambientEndpoints(threshold: 50)

        func ambient(at x: Double) -> Double {
            exp(log(endpoints.dark) + x * (log(endpoints.bright) - log(endpoints.dark)))
        }

        func normalizedBrightness(at x: Double, shape: Double) -> Double {
            let target = DMBBrightnessCurve.targetBrightness(ambient: ambient(at: x), threshold: 50,
                                                              normal: maximum, minimum: minimum,
                                                              responseShape: shape)
            return (target - minimum) / (maximum - minimum)
        }

        let x = 0.25
        let leftCurve = x * x / (x * x + (1 - x) * (1 - x))
        let root = sqrt(x)
        let rightCurve = root / (root + sqrt(1 - x))
        XCTAssertEqual(normalizedBrightness(at: x, shape: -1), leftCurve, accuracy: 1e-12)
        XCTAssertEqual(normalizedBrightness(at: x, shape: 0), x, accuracy: 1e-12)
        XCTAssertEqual(normalizedBrightness(at: x, shape: 1), rightCurve, accuracy: 1e-12)
        XCTAssertEqual(normalizedBrightness(at: x, shape: -0.4), 0.6 * x + 0.4 * leftCurve, accuracy: 1e-12)
        XCTAssertEqual(normalizedBrightness(at: x, shape: 0.4), 0.6 * x + 0.4 * rightCurve, accuracy: 1e-12)

        for shape in [-1.0, -0.4, 0.0, 0.4, 1.0] {
            XCTAssertEqual(normalizedBrightness(at: 0, shape: shape), 0, accuracy: 1e-12)
            XCTAssertEqual(normalizedBrightness(at: 0.5, shape: shape), 0.5, accuracy: 1e-12)
            XCTAssertEqual(normalizedBrightness(at: 1, shape: shape), 1, accuracy: 1e-12)
            XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: ambient(at: 0.5), threshold: 50,
                                                                 normal: maximum, minimum: minimum,
                                                                 responseShape: shape),
                           (minimum + maximum) / 2, accuracy: 1e-12)

            var previous = 0.0
            for step in 0...100 {
                let expectedX = Double(step) / 100
                let current = normalizedBrightness(at: expectedX, shape: shape)
                if shape == 0 {
                    XCTAssertEqual(current, expectedX, accuracy: 1e-12)
                }
                XCTAssertGreaterThanOrEqual(current, previous - 1e-12)
                XCTAssertGreaterThanOrEqual(current, 0)
                XCTAssertLessThanOrEqual(current, 1)
                previous = current
            }
        }
    }

    func testTransitionRangeEndpointsFromHalfToFourTimes() {
        var previousDarkEndpoint = Double.infinity
        var previousBrightEndpoint = 0.0
        var referenceLogCenter: Double?

        for range in [0.5, 1.0, 2.0, 3.0, 4.0] {
            let endpoints = DMBBrightnessCurve.ambientEndpoints(threshold: 50, transitionRange: range)
            XCTAssertLessThan(endpoints.dark, endpoints.bright)
            XCTAssertLessThan(endpoints.dark, previousDarkEndpoint)
            XCTAssertGreaterThan(endpoints.bright, previousBrightEndpoint)

            let logCenter = (log(endpoints.dark) + log(endpoints.bright)) / 2
            if let referenceLogCenter {
                XCTAssertEqual(logCenter, referenceLogCenter, accuracy: 1e-12)
            } else {
                referenceLogCenter = logCenter
            }

            XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: endpoints.dark, threshold: 50,
                                                                 normal: 0.8, minimum: 0.2,
                                                                 responseShape: 0, transitionRange: range),
                           0.2, accuracy: 1e-12)
            XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: endpoints.bright, threshold: 50,
                                                                 normal: 0.8, minimum: 0.2,
                                                                 responseShape: 0, transitionRange: range),
                           0.8, accuracy: 1e-12)

            previousDarkEndpoint = endpoints.dark
            previousBrightEndpoint = endpoints.bright
        }
    }

    func testAmbientGraphPositionValidityAndClamping() throws {
        XCTAssertNil(DMBBrightnessCurve.normalizedAmbientGraphPosition(-1))
        XCTAssertEqual(DMBBrightnessCurve.normalizedAmbientGraphPosition(0), 0)
        XCTAssertEqual(DMBBrightnessCurve.normalizedAmbientGraphPosition(0.005), 0)
        XCTAssertEqual(DMBBrightnessCurve.normalizedAmbientGraphPosition(0.01), 0)
        XCTAssertEqual(DMBBrightnessCurve.normalizedAmbientGraphPosition(30_000), 1)
        XCTAssertEqual(DMBBrightnessCurve.normalizedAmbientGraphPosition(40_000), 1)
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 0, threshold: 50,
                                                             normal: 0.8, minimum: 0.2,
                                                             responseShape: 0),
                       0.2, accuracy: 1e-12)

        let expectedAtOneLux = log(1.0 / 0.01) / log(30_000.0 / 0.01)
        let actualAtOneLux = try XCTUnwrap(DMBBrightnessCurve.normalizedAmbientGraphPosition(1))
        XCTAssertEqual(actualAtOneLux, expectedAtOneLux, accuracy: 1e-12)
    }

    func testEdgeCases() {
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 20, threshold: 0, normal: 0.7, minimum: 0.3, responseShape: 0), 0.7)
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 20, threshold: 50, normal: 0.7, minimum: 0.9, responseShape: 0), 0.7)
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: -1, threshold: 50, normal: 0.7, minimum: 0.3, responseShape: 0), 0.7)
    }
}
