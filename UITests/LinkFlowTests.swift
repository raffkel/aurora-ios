import XCTest

/// Весь путь человека: включить расширение в «Настройках», открыть ссылку, оказаться в Aurora.
final class LinkFlowTests: XCTestCase {
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    private let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let aurora = XCUIApplication(bundleIdentifier: "app.aurora.browser")

    override func setUp() { continueAfterFailure = false }

    func testLinkGoesFromSafariToAurora() throws {
        aurora.launch()
        // Первый запуск Safari: без него раздел расширений бывает пуст.
        safari.launch()
        sleep(5)
        settings.launch()
        for name in ["Apps", "Safari", "Extensions", "Открывать в Aurora"] { try tap(name, in: settings) }
        turnOn(settings.switches.firstMatch)
        try allowAllSites()

        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "https://example.com/")))
        // Пока Safari дорисовывает вопрос, нажатие может пройти мимо кнопки.
        for _ in 0..<3 where aurora.state != .runningForeground {
            try waitForOpenButton().tap()
            if aurora.wait(for: .runningForeground, timeout: 10) { break }
        }
        XCTAssertEqual(aurora.state, .runningForeground, "Aurora не открылась")
        XCTAssertTrue(aurora.buttons["Адрес: example.com"].waitForExistence(timeout: 20), aurora.debugDescription)
        sleep(6)
    }

    private func tap(_ name: String, in app: XCUIApplication) throws {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
        _ = found.waitForExistence(timeout: 6)
        // У строки за краем экрана спрашивать isHittable нельзя: тест обрывается.
        func isReady() -> Bool {
            found.exists && !found.frame.isEmpty && app.frame.insetBy(dx: 0, dy: 60).contains(CGPoint(x: found.frame.midX, y: found.frame.midY)) && found.isHittable
        }
        for _ in 0..<12 where !isReady() { app.swipeUp() }
        guard isReady() else {
            XCTFail("нет «\(name)»\n" + app.debugDescription)
            return
        }
        found.tap()
        sleep(2)
    }

    private func turnOn(_ control: XCUIElement) {
        XCTAssertTrue(control.waitForExistence(timeout: 8), settings.debugDescription)
        if control.value as? String == "0" {
            control.switches.firstMatch.exists ? control.switches.firstMatch.tap() : control.tap()
        }
        sleep(2)
        print("РАСШИРЕНИЕ\n" + settings.debugDescription)
    }

    private func allowAllSites() throws {
        let rows = settings.cells.matching(NSPredicate(format: "label CONTAINS[c] 'All Websites' OR label CONTAINS[c] 'Other Websites'"))
        settings.swipeUp()
        guard rows.firstMatch.waitForExistence(timeout: 6) else {
            XCTFail("нет разрешения для всех сайтов\n" + settings.debugDescription)
            return
        }
        rows.firstMatch.tap()
        try tap("Allow", in: settings)
    }

    private func waitForOpenButton() throws -> XCUIElement {
        for _ in 0..<20 {
            for app in [safari, springboard] {
                let button = app.buttons["Open"].firstMatch
                if button.exists, button.isHittable { return button }
            }
            sleep(1)
        }
        XCTFail("Safari не предложил Aurora\n" + safari.debugDescription)
        throw XCTSkip("нет кнопки")
    }
}
