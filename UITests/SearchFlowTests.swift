import XCTest

/// Путь человека: нажать на адрес, найти, открыть результат, вернуться, поискать сбоку.
final class SearchFlowTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-theme", "dark", "-screen", "new"]
        app.launch()
    }

    func testSearchOpensResultAndComesBack() {
        app.buttons["Поиск или адрес сайта"].firstMatch.tap()
        type("rust", into: app.textFields["Поиск или адрес сайта"])
        XCTAssertTrue(app.buttons["Запрос: rust"].waitForExistence(timeout: 15), app.debugDescription)
        let pictures = app.webViews.links["Картинки"]
        XCTAssertTrue(pictures.waitForExistence(timeout: 20), app.debugDescription)
        pictures.tap()
        // Картинка открывается в просмотре, а на сайт — по кнопке.
        openFirstResult()
        let visit = app.buttons["Перейти на сайт"]
        XCTAssertTrue(visit.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.buttons["Скачать"].exists)
        visit.tap()
        XCTAssertTrue(address.waitForExistence(timeout: 30), app.debugDescription)
        app.buttons["Назад"].tap()
        XCTAssertTrue(app.buttons["Запрос: rust"].waitForExistence(timeout: 15), app.debugDescription)
        // Строка на самой странице тоже нажимается.
        let bar = app.webViews.links["Изменить запрос: rust"]
        XCTAssertTrue(bar.waitForExistence(timeout: 15), app.debugDescription)
        bar.tap()
        XCTAssertTrue(app.textFields["Поиск или адрес сайта"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(app.textFields["Поиск или адрес сайта"].value as? String, "rust")
    }

    func testSidePanelKeepsResults() {
        app.buttons["Поиск сбоку"].tap()
        type("moon", into: app.textFields["Что найти?"])
        openFirstResult()
        XCTAssertTrue(address.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(app.buttons["Закрыть поиск"].exists)
        app.buttons["Поиск сбоку"].tap()
        XCTAssertTrue(result.waitForExistence(timeout: 10), app.debugDescription)
        sleep(3)
        app.buttons["Закрыть поиск"].tap()
        XCTAssertTrue(address.waitForExistence(timeout: 5), app.debugDescription)
    }

    /// Адресная строка с открытым сайтом, какой бы он ни был.
    private var address: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Адрес: '")).firstMatch
    }

    /// Ссылка на результат — первая после четырёх разделов.
    private var result: XCUIElement {
        let chrome = ["Всё", "Картинки", "Видео", "Новости", "Искать в Google"]
        return app.webViews.links.matching(NSPredicate(format: "NOT (label IN %@) AND NOT (label BEGINSWITH 'Изменить запрос')", chrome)).firstMatch
    }

    private func openFirstResult() {
        XCTAssertTrue(result.waitForExistence(timeout: 30), app.debugDescription)
        sleep(2)
        result.tap()
    }

    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 8), app.debugDescription)
        // Новый симулятор закрывает клавиатуру подсказкой о наборе.
        let hint = app.buttons["Continue"]
        if hint.waitForExistence(timeout: 3) { hint.tap() }
        field.tap()
        field.typeText(text + "\n")
    }
}
