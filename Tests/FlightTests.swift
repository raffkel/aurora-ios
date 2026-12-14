import XCTest
@testable import Aurora

final class FlightTests: XCTestCase {
    private let path = FlightPath(page: CGRect(x: 0, y: 60, width: 400, height: 700), card: CGRect(x: 16, y: 120, width: 180, height: 190))

    func testStartsAsWholePageAndLandsOnCard() {
        XCTAssertEqual(path.frame(0), path.page)
        let landed = path.frame(1)
        XCTAssertEqual(landed.origin, path.card.origin)
        XCTAssertEqual(landed.width, path.card.width, accuracy: 0.001)
        XCTAssertEqual(landed.height, path.card.height, accuracy: 0.001)
        XCTAssertEqual(path.scale(1), 0.45, accuracy: 0.0001)
    }

    func testEmptyPageDoesNotDivideByZero() {
        XCTAssertEqual(FlightPath(page: .zero, card: path.card).scale(1), 1)
    }
}
