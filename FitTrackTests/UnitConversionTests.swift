import XCTest
@testable import FitTrack

final class UnitConversionTests: XCTestCase {
    func testWeightConversionsMatchReactConstants() {
        XCTAssertEqual(UnitConverter.displayWeight(100, unit: .lbs), 220.5, accuracy: 0.01)
        XCTAssertEqual(UnitConverter.canonicalWeight(220.5, unit: .lbs), 100.0, accuracy: 0.01)
        XCTAssertEqual(UnitConverter.displayWeight(75.5, unit: .kg), 75.5, accuracy: 0.01)
    }

    func testDistanceAndLengthConversions() {
        XCTAssertEqual(UnitConverter.displayDistance(10, unit: .miles), 6.2, accuracy: 0.01)
        XCTAssertEqual(UnitConverter.canonicalDistance(6.2, unit: .miles), 10.0, accuracy: 0.01)

        XCTAssertEqual(UnitConverter.displayLength(100, unit: .in), 39.4, accuracy: 0.01)
        XCTAssertEqual(UnitConverter.canonicalLength(39.4, unit: .in), 100.1, accuracy: 0.01)
    }
}
