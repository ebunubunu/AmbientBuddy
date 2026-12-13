import XCTest
@testable import DarkModeBuddyCore

final class DMBBrightnessCurveTests: XCTestCase {
    func testWorkedExampleTable() {
        let fixtures: [(Double, Double)] = [(80, 0.70), (50, 0.61), (40, 0.57), (25, 0.48), (10, 0.30)]
        for (ambient, expected) in fixtures {
            let actual = DMBBrightnessCurve.targetBrightness(ambient: ambient, threshold: 50,
                                                             normal: 0.70, minimum: 0.30, steepness: 1)
            XCTAssertEqual(actual, expected, accuracy: 0.015, "ambient=\(ambient)")
        }
    }

    func testAnchorsAndSteepness() {
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 80, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 1), 0.7, accuracy: 0.0001)
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 10, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 1), 0.3, accuracy: 0.0001)
        let gentle = DMBBrightnessCurve.targetBrightness(ambient: 40, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 0.5)
        let standard = DMBBrightnessCurve.targetBrightness(ambient: 40, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 1)
        let aggressive = DMBBrightnessCurve.targetBrightness(ambient: 40, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 2)
        XCTAssertGreaterThan(gentle, standard)
        XCTAssertGreaterThan(standard, aggressive)
    }

    func testEdgeCases() {
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 20, threshold: 0, normal: 0.7, minimum: 0.3, steepness: 1), 0.7)
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: 20, threshold: 50, normal: 0.7, minimum: 0.9, steepness: 1), 0.7)
        XCTAssertEqual(DMBBrightnessCurve.targetBrightness(ambient: -1, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 1), 0.7)
    }
}
