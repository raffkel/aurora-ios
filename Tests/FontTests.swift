import SwiftUI
import XCTest
@testable import Aurora

final class FontTests: XCTestCase {
    /// Без файла шрифта система молча подставит свой.
    func testFontsAreBundled() {
        for weight in [Font.Weight.regular, .medium, .semibold, .bold, .heavy] {
            XCTAssertEqual(UIFont(name: Theme.face(weight), size: 17)?.fontName, Theme.face(weight))
            XCTAssertTrue(SearchStyle.fonts.contains(Theme.face(weight)))
        }
        for font in SearchStyle.fonts { XCTAssertNotNil(Bundle.main.url(forResource: font, withExtension: "ttf"), font) }
    }
}
